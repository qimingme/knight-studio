import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:path_provider/path_provider.dart';

import 'model.dart';

// The archive is portable across platforms. Device-specific preferences
// (in particular the opt-in to network access) stay on the receiving device.
class PracticeBackup {
  PracticeBackup(this.games, this.solved);
  final List<Game> games;
  final Set<String> solved;

  Uint8List encode() => utf8.encode(
    jsonEncode({
      'format': 'Knight Studio',
      'version': 1,
      'games': games,
      'solved': solved.toList(),
    }),
  );

  static PracticeBackup decode(Uint8List bytes) {
    try {
      final data = jsonDecode(utf8.decode(bytes)) as Json;
      if (data['format'] != 'Knight Studio' || data['version'] != 1) {
        throw const FormatException();
      }
      final games = List<Json>.from(data['games']).map(Game.fromJson).toList();
      if (games.map((game) => game.id).toSet().length != games.length) {
        throw const FormatException();
      }
      return PracticeBackup(games, Set<String>.from(data['solved']));
    } catch (_) {
      throw const FormatException('无法读取备份，请选择完整的 Knight Studio 练习备份文件。');
    }
  }
}

class Library {
  Library(this.directory);
  final Directory directory;
  final List<Game> games = [];
  Settings settings = Settings();
  bool autoCheckUpdates = false;
  DateTime? lastUpdateCheck;
  String? lastRelease;
  final solved = <String>{};
  String? error;
  Game? get recentGame {
    Game? recent;
    for (final game in games) {
      if (!game.review &&
          (recent == null || game.lastPlayed.isAfter(recent.lastPlayed))) {
        recent = game;
      }
    }
    return recent;
  }

  List<Exercise> get exercises => [
    for (final game in games)
      for (final ply in game.mistakes) (game: game, ply: ply),
  ];
  static Future<Library> open() async {
    final root = await getApplicationSupportDirectory();
    final directory = await Directory('${root.path}/practice')
        .create(recursive: true);
    return read(directory);
  }

  static Future<Library> read(Directory directory) async {
    final lib = Library(directory);
    await for (final file in directory.list()) {
      if (file is! File || !file.path.endsWith('.json')) continue;
      try {
        final json = jsonDecode(await file.readAsString());
        if (file.path.endsWith('settings.json')) {
          lib.settings = Settings.fromJson(json['preferences']);
          lib.autoCheckUpdates = json['autoCheckUpdates'] == true;
          if (json['lastRelease'] is String) {
            lib.lastRelease = json['lastRelease'];
          }
          lib.lastUpdateCheck = DateTime.tryParse(
            json['lastUpdateCheck']?.toString() ?? '',
          );
          lib.solved.addAll(List<String>.from(json['solved']));
        } else {
          lib.games.add(Game.fromJson(json));
        }
      } catch (_) {
        lib.error = '有一条本地记录无法读取，原文件已保留';
      }
    }
    lib.games.sort((a, b) => b.created.compareTo(a.created));
    return lib;
  }

  PracticeBackup pending(PracticeBackup backup) {
    final existing = games.map((g) => g.id).toSet();
    return PracticeBackup(
      backup.games.where((g) => !existing.contains(g.id)).toList(),
      backup.solved.difference(solved),
    );
  }

  // Each completed write is immediately reflected in memory. Re-selecting
  // a backup after an interruption will only retry the remaining records.
  Future<void> merge(PracticeBackup backup) async {
    final incoming = pending(backup);
    try {
      for (final game in incoming.games) {
        final path = '${directory.path}/${game.id}.json';
        final temp = File('$path.$pid.import');
        await temp.writeAsString(jsonEncode(game), flush: true);
        if (await File(path).exists()) {
          await temp.delete();
          throw FileSystemException('本地已有同名文件', path);
        }
        await temp.rename(path);
        games.add(game);
      }
      if (incoming.solved.isNotEmpty) {
        final combined = solved.union(incoming.solved);
        if (!_savePreferences(combined)) {
          throw const FileSystemException('训练进度保存失败');
        }
        solved.addAll(combined);
      }
    } finally {
      games.sort((a, b) => b.created.compareTo(a.created));
    }
  }

  bool _savePreferences(Set<String> progress) => _save('settings', {
    'preferences': settings,
    'solved': progress.toList(),
    'autoCheckUpdates': autoCheckUpdates,
    'lastRelease': lastRelease,
    'lastUpdateCheck': lastUpdateCheck?.toUtc().toIso8601String(),
  });

  void savePreferences() => _savePreferences(solved);
  void save(Game g) {
    if (!games.contains(g)) games.insert(0, g);
    _save(g.id, g);
  }

  // Only the changed game is replaced. A reader always sees a complete snapshot.
  bool _save(String name, Object data) {
    try {
      final path = '${directory.path}/$name.json';
      final temp = File('$path.$pid.tmp');
      temp.writeAsStringSync(jsonEncode(data), flush: true);
      temp.renameSync(path);
      return true;
    } on FileSystemException {
      error = '本地保存失败，请检查可用空间和写入权限';
      return false;
    }
  }
}

const outcomes = {'1-0', '0-1', '1/2-1/2', '*'};
Game importPgn(String text) {
  final tags = <String, String>{};
  const multi = FormatException('请一次导入一局棋谱');
  final header = RegExp(r'\[([A-Za-z0-9_]+)\s+"((?:\\.|[^"\\])*)"\s*\]');
  final raw = text
      .replaceAll('\uFEFF', '')
      .replaceAll(RegExp(r'^%.*|;[^\n]*', multiLine: true), ' ')
      .replaceAll(RegExp(r'\{[^}]*\}'), ' ');
  final body = raw.replaceAllMapped(header, (m) {
    if (tags.containsKey(m[1])) throw multi;
    tags[m[1]!] = m[2]!.replaceAllMapped(RegExp(r'\\(.)'), (v) => v[1]!);
    return ' ';
  });
  final moves = StringBuffer();
  int depth = 0;
  for (final ch in body.split('')) {
    if (ch == '(') {
      depth++;
      moves.write(' ');
    } else if (ch == ')') {
      if (--depth < 0) throw const FormatException('变例括号不匹配');
    } else if (depth == 0) {
      moves.write(ch);
    }
  }
  if (depth != 0) throw const FormatException('变例括号不匹配');
  Position start = Chess.initial;
  if (tags['SetUp'] == '1' || tags.containsKey('FEN')) {
    try {
      start = Chess.fromSetup(Setup.parseFen(tags['FEN']!));
    } catch (_) {
      throw const FormatException('起始局面 FEN 无效');
    }
  }
  final g = Game(
    options: Settings(ai: false),
    start: start,
    imported: true,
    headers: tags,
  );
  g.adjudicate();
  final tokens = moves
      .toString()
      .replaceAll(RegExp(r'\$\d+'), ' ')
      .replaceAll(RegExp(r'\d+\.+|\.{3}|[!?]+'), ' ')
      .trim()
      .split(RegExp(r'\s+'));
  String? outcome;
  for (final token in tokens) {
    if (token.isEmpty || token == 'e.p.') continue;
    if (outcome != null) throw multi;
    if (outcomes.contains(token)) {
      outcome = token;
      continue;
    }
    final san = token.replaceAll('0', 'O');
    final move = g.pos.parseSan(san);
    if (g.review || move == null || !g.pos.isLegal(move)) {
      throw FormatException(
        '第 ${g.pos.fullmoves} 回合，${sideName(g.pos.turn)}着法无效 · $token',
      );
    }
    g.append(move);
    g.adjudicate();
  }
  if (g.ply == 0 && !tags.containsKey('FEN') && tags.isEmpty) {
    throw const FormatException('没有找到棋谱');
  }
  outcome ??= tags['Result'] ?? g.result ?? '*';
  if (!outcomes.contains(outcome) ||
      (tags.containsKey('Result') && tags['Result'] != outcome) ||
      (g.result != null && outcome != g.result && outcome != '*')) {
    throw const FormatException('棋谱的赛果与局面或结果标签不一致');
  }
  if (!g.review) g.finish(outcome, outcome == '*' ? '未完局' : '导入棋谱');
  return g;
}

String exportPgn(Game g) {
  final result = g.result ?? '*';
  final tags = {
    'Event': 'Knight Studio',
    'Site': 'Local',
    'Date': dateLabel(g.created),
    'Round': '-',
    'White': g.name(Side.white),
    'Black': g.name(Side.black),
    'Result': result,
    ...g.headers,
  };
  tags['Result'] = result;
  if (g.frames.first.pos.fen != Chess.initial.fen) {
    tags['SetUp'] = '1';
    tags['FEN'] = g.frames.first.pos.fen;
  }
  final out = StringBuffer();
  for (final entry in tags.entries) {
    final value = entry.value.replaceAll('\\', '\\\\').replaceAll('"', '\\"');
    out.writeln('[${entry.key} "$value"]');
  }
  out.writeln();
  int width = 0;
  for (int i = 1; i <= g.ply; i++) {
    final before = g.frames[i - 1].pos;
    final prefix = before.turn == Side.white || i == 1
        ? '${number(before)} '
        : '';
    final part = '$prefix${g.frames[i].san} ';
    if (width + part.length > 72) {
      out.writeln();
      width = 0;
    }
    out.write(part);
    width += part.length;
  }
  out.writeln(result);
  return out.toString();
}

Game practicePosition(String fen, Settings prefs) {
  late Position pos;
  try {
    pos = Chess.fromSetup(Setup.parseFen(fen.trim()));
  } catch (_) {
    throw const FormatException('FEN 局面无效，请检查双方的王、轮走方和易位权。');
  }
  final options = Settings.fromJson(prefs.toJson())..ai = true;
  final game = Game(options: options, human: pos.turn, start: pos)
    ..title = '自定义局面';
  game.adjudicate();
  if (game.review) throw FormatException('该局面已终局（${game.reason}），请更换 FEN。');
  return game;
}
