import 'dart:math';

import 'package:dartchess/dartchess.dart';

typedef Json = Map<String, dynamic>;
// Name, training line, and minimum number of plies identifying the opening.
const openings = [
  ('意大利开局', 'e4 e5 Nf3 Nc6 Bc4 Bc5 c3 Nf6', 5),
  ('西班牙开局', 'e4 e5 Nf3 Nc6 Bb5 a6 Ba4 Nf6', 5),
  ('后翼弃兵', 'd4 d5 c4 e6 Nc3 Nf6 Bg5 Be7', 3),
  ('西西里防御', 'e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6', 2),
  ('法兰西防御', 'e4 e6 d4 d5 Nc3 Nf6 Bg5 Be7', 2),
  ('卡罗康防御', 'e4 c6 d4 d5 Nc3 dxe4 Nxe4 Bf5', 2),
  ('苏格兰开局', 'e4 e5 Nf3 Nc6 d4 exd4 Nxd4 Bc5', 5),
  ('维也纳开局', 'e4 e5 Nc3 Nf6 f4 d5 fxe5 Nxe4', 3),
  ('王翼弃兵', 'e4 e5 f4 exf4 Nf3 g5 h4 g4', 3),
  ('英格兰开局', 'c4 e5 Nc3 Nf6 g3 d5 cxd5 Nxd5', 1),
  ('斯堪的纳维亚防御', 'e4 d5 exd5 Qxd5 Nc3 Qa5 d4 Nf6', 2),
  ('伦敦体系', 'd4 d5 Nf3 Nf6 Bf4 e6 e3 Bd6', 5),
];

final _prefixes = {
  for (final (name, line, length) in openings)
    line.split(' ').take(length).join(' '): name,
};

const levels = ['入门', '初级', '中级', '高级', '挑战'];
const grades = ['普通', '不精准', '失误', '严重失误'];
const draw = '1/2-1/2';
String sideName(Side s) => s == Side.white ? '白方' : '黑方';
String win(Side s) => s == Side.white ? '1-0' : '0-1';
String number(Position p) =>
    '${p.fullmoves}${p.turn == Side.white ? '.' : '...'}';
String dateLabel(DateTime date) =>
    date.toIso8601String().substring(0, 10).replaceAll('-', '.');
String notation(Position p, Move m) => p.makeSan(m).$2;

// Dartchess also accepts castling by dragging the king onto its rook. UCI
// (without Chess960) always needs the king's actual destination.
NormalMove standardMove(Position p, Move m) {
  final move = m as NormalMove;
  if (p.board.roleAt(move.from) == Role.king &&
      p.board.bySide(p.turn).has(move.to)) {
    return NormalMove(
      from: move.from,
      to: Square(move.from + (move.to > move.from ? 2 : -2)),
    );
  }
  return move;
}

class Score {
  const Score(
    this.white, {
    this.mate,
    this.best,
    this.line = const [],
    this.source = 'Stockfish 18',
  });
  final double white;
  final int?
  mate; // Positive distances favor white, negative distances favor black.
  final String? best;
  final String source;
  // Only populated by an on-demand variation search, never archived.
  final List<String> line;
  factory Score.fromEngine(
    int value,
    bool isMate,
    Side pov,
    String? move, {
    List<String> line = const [],
    String source = 'Stockfish 18',
  }) {
    final n = pov == Side.white ? value : -value;
    if (isMate) {
      return Score(
        n > 0 ? 100 : 0,
        mate: n,
        best: move,
        line: line,
        source: source,
      );
    }
    return Score(
      100 / (1 + exp(-0.00368208 * n)),
      best: move,
      line: line,
      source: source,
    );
  }
  String get label => mate == null
      ? '${white.toStringAsFixed(1)}%'
      : '${mate! > 0 ? '白' : '黑'} M${mate!.abs()}';
  Json toJson() => {'w': white, 'm': mate, 'b': best, 's': source};
  factory Score.fromJson(Json j) => Score(
    (j['w'] as num).toDouble(),
    mate: j['m'],
    best: j['b'],
    source: j['s'],
  );
}

double lossFor(Side mover, double before, double after) =>
    max(0, mover == Side.white ? before - after : after - before);
int grade(double loss) => switch (loss) {
  >= 20 => 3,
  >= 10 => 2,
  >= 5 => 1,
  _ => 0,
};

class Settings {
  Settings({
    this.ai = true,
    this.level = 1,
    this.color = 0,
    this.minutes = 10,
    this.increment = 5,
    this.assist = false,
    this.bar = true,
    this.coords = true,
    this.palette = 0,
    this.cloud = false,
    this.dark = true,
    this.pieceSet = 0,
  });
  bool ai, assist, bar, coords, cloud, dark;
  int pieceSet;
  int level, color, minutes, increment, palette;
  Json toJson() => {
    'ai': ai,
    'level': level,
    'color': color,
    'minutes': minutes,
    'increment': increment,
    'assist': assist,
    'bar': bar,
    'coords': coords,
    'palette': palette,
    'cloud': cloud,
    'dark': dark,
    'pieces': pieceSet,
  };
  factory Settings.fromJson(Json j) => Settings(
    ai: j['ai'],
    level: j['level'],
    color: j['color'],
    minutes: j['minutes'],
    increment: j['increment'],
    assist: j['assist'],
    bar: j['bar'],
    coords: j['coords'],
    palette: j['palette'],
    cloud: j['cloud'],
    dark: j['dark'] ?? true,
    pieceSet: j['pieces'] ?? 0,
  );
}

// An entry holds a position and the move that led to it. Hints belong to
// the outgoing move, even when the player ignores the recommendation.
class Frame {
  Frame(this.pos, this.clocks, {this.move, this.san = '', List<String>? hints})
    : hints = hints ?? [];
  final Position pos;
  final NormalMove? move;
  final String san;
  final List<int> clocks;
  final List<String> hints;
  Score? score;
  String note = '';
  late final int material = pos.board.pieces.fold<int>(0, (sum, entry) {
    final piece = entry.$2;
    final points = switch (piece.role) {
      Role.pawn => 1,
      Role.knight || Role.bishop => 3,
      Role.rook => 5,
      Role.queen => 9,
      Role.king => 0,
    };
    return sum + (piece.color == Side.white ? points : -points);
  });
  late final String key = pos.fen.split(' ').take(4).join(' ');
  Json toJson() => {
    'move': move?.uci,
    'clock': clocks,
    'hints': hints,
    'score': score,
    if (note.isNotEmpty) 'note': note,
  };
}

// In a locked pawn ending, grant each king all squares reachable even if
// the opposing king steps aside. Unless a pawn can move or be captured,
// no legal sequence can give check, even with cooperative play.
bool lockedPawns(Position pos) {
  final b = pos.board;
  if (pos.isCheck ||
      pos.epSquare != null ||
      b.pawns.isEmpty ||
      b.occupied.size != b.pawns.size + 2) {
    return false;
  }
  for (final side in Side.values) {
    final enemy = b.piecesOf(side.opposite, Role.pawn);
    for (final pawn in b.piecesOf(side, Role.pawn).squares) {
      final to = Square(pawn + (side == Side.white ? 8 : -8));
      if (!b.pawns.has(to) || pawnAttacks(side, pawn).isIntersected(enemy)) {
        return false;
      }
    }
    final start = b.kingOf(side)!;
    final queue = [start];
    final visited = {start};
    while (queue.isNotEmpty) {
      for (final to in kingAttacks(queue.removeLast()).squares) {
        if (!visited.add(to) || pawnAttacks(side, to).isIntersected(enemy)) {
          continue;
        }
        if (enemy.has(to)) return false;
        if (!b.pawns.has(to)) queue.add(to);
      }
    }
  }
  return true;
}

typedef Exercise = ({Game game, int ply});

class Game {
  Game({
    required this.options,
    this.human = Side.white,
    Position start = Chess.initial,
    DateTime? created,
    this.imported = false,
    this.headers = const {},
    this.parent,
  }) : created = created ?? DateTime.now(),
       frames = [Frame(start, List.filled(2, options.minutes * 60000))] {
    remaining = List.of(last.clocks);
  }
  final Settings options;
  final Side human;
  final DateTime created;
  late DateTime lastPlayed = created;
  final bool imported;
  final Map<String, String> headers;
  final String? parent;
  final List<Frame> frames;
  final List<Json> discarded = [];
  late List<int> remaining;
  String? result;
  String reason = '';
  bool favorite = false;
  String title = '';
  final mastered = <int>{};
  String get displayTitle => title.isEmpty ? mode : title;
  String get resultText => switch (result) {
    '1-0' => '白胜',
    '0-1' => '黑胜',
    draw => '和棋',
    '*' => '未完局',
    _ => '进行中',
  };
  String? openingAt(int index) {
    if (frames.first.pos != Chess.initial) return null;
    String? name;
    final prefix = <String>[];
    for (final f in frames.skip(1).take(min(index, 5))) {
      prefix.add(f.san);
      name = _prefixes[prefix.join(' ')] ?? name;
    }
    return name;
  }

  bool matches(String query) {
    final words = query.toLowerCase().trim().split(RegExp(r'\s+'));
    final content = [
      title,
      mode,
      resultText,
      openingAt(ply) ?? '',
      reason,
      name(Side.white),
      name(Side.black),
      dateLabel(created),
      ...headers.values,
      ...frames.map((f) => f.san),
      ...frames.map((f) => f.note),
    ].join(' ').toLowerCase();
    return words.every(content.contains);
  }

  Iterable<int> get notes sync* {
    for (int i = 0; i < frames.length; i++) {
      if (frames[i].note.isNotEmpty) yield i;
    }
  }

  String moveLabel(int index) => index == 0
      ? '初始局面'
      : '${number(frames[index - 1].pos)} ${frames[index].san}';

  // For solo practice the coach focuses on the player's own turns.
  List<int> get keyMoves {
    final indexes = <int>[
      for (int i = 1; i <= ply; i++)
        if ((!options.ai || frames[i - 1].pos.turn == human) &&
            (loss(i) ?? 0) >= 5)
          i,
    ];
    indexes.sort((a, b) => loss(b)!.compareTo(loss(a)!));
    return indexes;
  }

  // A review can still be computing. Only offer fully evaluated moves.
  Iterable<int> get mistakes sync* {
    if (!review || imported || parent != null) return;
    for (int i = 1; i <= ply; i++) {
      final before = frames[i - 1];
      if (options.ai && before.pos.turn != human) continue;
      final best = before.score?.best;
      if (best != null && best != frames[i].move!.uci && (loss(i) ?? 0) >= 10) {
        yield i;
      }
    }
  }

  // Follow captures on the actual line, so custom starts, en passant
  // and captures of promoted pieces work at every review cursor.
  Iterable<PieceKind> captures(Side side, int index) sync* {
    for (int i = 1; i <= index; i++) {
      final before = frames[i - 1].pos;
      if (before.turn != side) continue;
      final move = frames[i].move!;
      final captured = before.board.pieceAt(move.to);
      if (captured != null) {
        yield PieceKind.values.firstWhere(
          (p) => p.side == captured.color && p.role == captured.role,
        );
      } else if (before.epSquare == move.to &&
          before.board.roleAt(move.from) == Role.pawn) {
        yield side == Side.white ? PieceKind.blackPawn : PieceKind.whitePawn;
      }
    }
  }

  String get id => created.microsecondsSinceEpoch.toString();
  bool get review => result != null;
  bool get assist => options.ai || options.assist;
  int get ply => frames.length - 1;
  Frame get last => frames.last;
  Position get pos => last.pos;
  bool get aiTurn => options.ai && pos.turn != human;
  String get mode => imported
      ? '导入棋谱'
      : parent != null
      ? '分支练习'
      : options.ai
      ? 'AI 对练 · ${levels[options.level]}'
      : '双人对弈 · ${options.minutes}+${options.increment}';
  String name(Side side) {
    if (imported) {
      final name = headers[side == Side.white ? 'White' : 'Black'];
      if (name != null && name != '?') return name;
      return sideName(side);
    }
    if (!options.ai) return '${sideName(side)}棋手';
    return side == human ? '我' : 'Stockfish 18';
  }

  int get hintCount =>
      frames.fold<int>(0, (n, f) => n + f.hints.length) +
      discarded.fold<int>(0, (n, d) => n + (d['hints'] as List).length);
  double? loss(int i) {
    if (i < 1) return null;
    final before = frames[i - 1], after = frames[i];
    if (before.score == null || after.score == null) return null;
    return lossFor(before.pos.turn, before.score!.white, after.score!.white);
  }

  int occurrences(String key) => frames.where((f) => f.key == key).length;
  String? get claim => pos.halfmoves >= 100
      ? '50 回合规则'
      : occurrences(last.key) >= 3
      ? '三次重复局面'
      : null;
  // A claim can also be made by declaring a legal move before playing it.
  Map<String, String> prospectiveClaims() {
    if (pos.halfmoves < 99 && ply < 7) return {};
    final repeated = <String, int>{};
    for (final f in frames) {
      repeated.update(f.key, (n) => n + 1, ifAbsent: () => 1);
    }
    final claims = <String, String>{};
    if (pos.halfmoves < 99 && !repeated.values.any((n) => n >= 2)) {
      return claims;
    }
    for (final entry in pos.legalMoves.entries) {
      for (final to in entry.value.squares) {
        final m = NormalMove(from: entry.key, to: to);
        if (!pos.isLegal(m)) continue;
        final (after, san) = pos.makeSan(m);
        if (after.halfmoves >= 100) claims[san] = '50 回合规则';
        if ((repeated[Frame(after, []).key] ?? 0) >= 2) claims[san] = '三次重复局面';
      }
    }
    return claims;
  }

  void finish(String outcome, String cause) {
    result = outcome;
    reason = cause;
  }

  void adjudicate() {
    if (pos.isCheckmate) {
      finish(win(pos.turn.opposite), '将死');
    } else if (pos.isStalemate) {
      finish(draw, '逼和');
    } else if (pos.isInsufficientMaterial) {
      finish(draw, '子力不足');
    } else if (lockedPawns(pos)) {
      finish(draw, '封锁死局');
    } else if (pos.halfmoves >= 150) {
      finish(draw, '75 回合规则');
    } else if (occurrences(last.key) >= 5) {
      finish(draw, '五次重复局面');
    }
  }

  void concede(Side loser, String cause) {
    final other = loser.opposite;
    finish(
      pos.hasInsufficientMaterial(other) ? draw : win(other),
      '${sideName(loser)}$cause',
    );
  }

  void append(Move m, {List<int>? clocks}) {
    final normalized = standardMove(pos, m);
    final (next, san) = pos.makeSan(normalized);
    frames.add(
      Frame(next, List.of(clocks ?? remaining), move: normalized, san: san),
    );
  }

  int get undoTarget => ply - (!options.ai || aiTurn ? 1 : 2);
  void undo() {
    final target = undoTarget;
    if (target < 0 || review) return;
    for (int i = target; i < frames.length; i++) {
      final f = frames[i];
      if (f.hints.isNotEmpty) {
        discarded.add({
          'at': number(f.pos),
          'fen': f.pos.fen,
          'hints': List.of(f.hints),
          'move': i < ply ? frames[i + 1].san : null,
        });
        f.hints.clear();
      }
    }
    frames.removeRange(target + 1, frames.length);
    remaining = List.of(last.clocks);
  }

  Game branch(int index) {
    final settings = Settings.fromJson(options.toJson())..ai = true;
    final copy = Game(
      options: settings,
      human: frames[index].pos.turn,
      start: frames.first.pos,
      parent: id,
    );
    for (final f in frames.skip(1).take(index)) {
      copy.append(f.move!);
    }
    return copy;
  }

  static const profile = 'sf18-n60000-v1';
  Json toJson() => {
    'created': created.toUtc().toIso8601String(),
    'lastPlayed': lastPlayed.toUtc().toIso8601String(),
    'options': options,
    'human': human.index,
    'initial': frames.first.pos.fen,
    'frames': frames,
    'remaining': remaining,
    'result': result,
    'reason': reason,
    'title': title,
    'favorite': favorite,
    'mastered': mastered.toList(),
    'imported': imported,
    'headers': headers,
    'parent': parent,
    'discarded': discarded,
    'profile': profile,
  };
  factory Game.fromJson(Json j) {
    final game = Game(
      options: Settings.fromJson(j['options']),
      human: Side.values[j['human']],
      created: DateTime.parse(j['created']).toLocal(),
      start: Chess.fromSetup(Setup.parseFen(j['initial'])),
      imported: j['imported'],
      headers: Map.from(j['headers']),
      parent: j['parent'],
    );
    game.lastPlayed = DateTime.parse(j['lastPlayed'] ?? j['created']).toLocal();
    final options = game.options;
    if (options.level < 0 ||
        options.level >= levels.length ||
        options.color < 0 ||
        options.color > 2 ||
        options.minutes < 1 ||
        options.minutes > 1440 ||
        options.increment < 0 ||
        options.increment > 3600) {
      throw const FormatException('对局设置无效');
    }
    List<int> clocks(Object? raw) {
      final values = List<int>.from(raw as List);
      if (values.length != 2 || values.any((time) => time < 0)) {
        throw const FormatException('棋钟记录无效');
      }
      return values;
    }

    NormalMove legal(String uci) {
      final move = NormalMove.fromUci(uci);
      if (move.uci != uci || !game.pos.isLegal(move)) {
        throw const FormatException('着法与棋盘不符');
      }
      return move;
    }

    final frames = j['frames'] as List;
    if (frames.isEmpty || frames.first['move'] != null) {
      throw const FormatException('缺少起始局面');
    }
    for (final (index, data) in frames.indexed) {
      final times = clocks(data['clock']);
      if (index == 0) {
        game.last.clocks.setAll(0, times);
      } else {
        game.append(legal(data['move']), clocks: times);
      }
      game.last.note = data['note'] ?? '';
      for (final hint in data['hints']) {
        game.last.hints.add(legal(hint).uci);
      }
      if (j['profile'] == profile && data['score'] != null) {
        final score = Score.fromJson(data['score']);
        if (!score.white.isFinite || score.white < 0 || score.white > 100) {
          throw const FormatException('胜率记录无效');
        }
        if (score.best != null) legal(score.best!);
        game.last.score = score;
      }
    }
    game.remaining = clocks(j['remaining']);
    for (final discarded in List<Json>.from(j['discarded'])) {
      List<String>.from(discarded['hints']);
      game.discarded.add(discarded);
    }
    game.result = j['result'];
    if (![null, '1-0', '0-1', draw, '*'].contains(game.result) ||
        !game.review && (game.imported || game.pos.isGameOver)) {
      throw const FormatException('对局结果无效');
    }
    game.reason = j['reason'];
    game.favorite = j['favorite'] ?? false;
    game.title = j['title'] ?? '';
    game.mastered.addAll(List<int>.from(j['mastered'] ?? []));
    if (game.mastered.any((i) => i < 1 || i > game.ply)) {
      throw const FormatException('订正记录无效');
    }
    return game;
  }
}
