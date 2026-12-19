import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chessground/chessground.dart' show Chessboard;
import 'package:dartchess/dartchess.dart' hide File;
import 'package:chess_studio/main.dart';
import 'package:chess_studio/engine.dart';
import 'package:chess_studio/library.dart';
import 'package:chess_studio/model.dart';
import 'package:chess_studio/session.dart';
import 'package:chess_studio/training.dart';
import 'package:chess_studio/tactics.dart';
import 'package:chess_studio/ui.dart';

class TestEngine implements Engine {
  @override
  void close() {}
  @override
  void stop() {}
  @override
  Future<Score?> search(Game g, int i, Task task) async {
    final move = g.frames.length > i + 1
        ? g.frames[i + 1].move!.uci
        : i == 0
        ? 'e2e4'
        : 'e7e5';
    await Future<void>.delayed(const Duration(milliseconds: 15));
    if (task == Task.variation) {
      return const Score(52, best: 'e2e4', line: ['e2e4', 'e7e5', 'g1f3']);
    }
    return Score(i.isEven ? 51 : 33, best: move);
  }
}

Game annotatedGame() {
  final game = Game(options: Settings());
  game.append(NormalMove.fromUci('f2f3'));
  game.append(NormalMove.fromUci('e7e5'));
  game.frames[0].score = const Score(56, best: 'e2e4');
  game.frames[1].score = const Score(40, best: 'e7e5');
  game.frames[2].score = const Score(35, best: 'e2e4');
  game.finish('0-1', '白方认输');
  return game;
}

void main() {
  test('Backup roundtrip, interrupted merge, retry, local precedence and validation', () async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final lib = Library(dir);
    final game = annotatedGame()..favorite = true;
    game.frames[1].note = '不要漏看斜线';
    game.frames.first.hints.add('e2e4');
    game.mastered.add(1);
    final branch = game.branch(1);
    final bytes = PracticeBackup([game, branch], {'底线突破'}).encode();
    final backup = await compute(PracticeBackup.decode, bytes);
    final blocked = File('${dir.path}/${branch.id}.json')
      ..writeAsStringSync('blocked');
    await expectLater(lib.merge(backup), throwsA(isA<FileSystemException>()));
    expect(blocked.readAsStringSync(), 'blocked');
    expect(lib.games.single.id, game.id);
    blocked.deleteSync();
    expect(lib.pending(backup).games.single.id, branch.id);
    lib.games.first.title = '本机记录';
    lib.save(lib.games.first);
    lib.solved.add('意大利开局');
    await lib.merge(await compute(PracticeBackup.decode, bytes));
    await lib.merge(backup);
    final restored = await Library.read(dir);
    expect(restored.error, isNull);
    expect(restored.games.length, 2);
    expect(restored.recentGame!.parent, game.id);
    final original = restored.games.singleWhere((g) => g.id == game.id);
    expect(original.matches('斜线'), isTrue);
    expect(original.notes, [1]);
    expect(original.favorite, isTrue);
    expect(original.title, '本机记录');
    expect(original.mastered, {1});
    expect(original.hintCount, 1);
    expect(restored.solved, {'底线突破', '意大利开局'});
    expect(restored.settings.cloud, isFalse);
    for (final mutation in <void Function(Json)>[
      (g) => g['frames'][1]['move'] = 'f2f7',
      (g) => g['frames'][0]['score']['b'] = 'a1a8',
      (g) => g['frames'][1]['clock'] = [],
      (g) => g['remaining'] = [1, -1],
      (g) => g['frames'][0]['score']['w'] = 110,
      (g) => g['options']['level'] = 10,
    ]) {
      final obj = jsonDecode(utf8.decode(bytes));
      mutation(obj['games'][0]);
      expect(
        () => PracticeBackup.decode(utf8.encode(jsonEncode(obj))),
        throwsFormatException,
      );
    }
  });

  test(
    'Older snapshots restore paused, with no clock drift or AI move',
    () async {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final game = Game(options: Settings(ai: false));
      game.remaining[0] = 45000;
      final raw = jsonDecode(jsonEncode(game)) as Json;
      raw.remove('lastPlayed');
      raw['created'] = game.created.toIso8601String();
      File('${dir.path}/${game.id}.json').writeAsStringSync(jsonEncode(raw));
      final lib = await Library.read(dir);
      final session = Session(lib, TestEngine());
      addTearDown(session.dispose);
      expect(lib.recentGame!.id, game.id);
      session.open(lib.recentGame!);
      expect(session.paused, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 55));
      expect(session.remaining(Side.white), 45000);
      session.resume();
      expect(session.canPlay, isTrue);
      session.leave();
      final ai = Game(options: Settings(), human: Side.black);
      lib.save(ai);
      session.open(ai);
      await Future<void>.delayed(const Duration(milliseconds: 55));
      expect(ai.ply, 0);
      session.resume();
      await Future<void>.delayed(const Duration(milliseconds: 55));
      expect(ai.ply, 1);
    },
  );

  test('Every two-move puzzle requires two moves and covers all defenses', () {
    for (final q in combinations) {
      final start = Chess.fromSetup(Setup.parseFen(q.$2));
      expect(mateInOne(start), isNull, reason: q.$1);
      final next = start.play(NormalMove.fromUci(q.$3));
      expect(defense(next)?.forced, true, reason: q.$1);
      for (final reply in legalReplies(next)) {
        final after = next.play(reply);
        expect(after.play(mateInOne(after)!).isCheckmate, true, reason: q.$1);
      }
    }
    final rook = Chess.fromSetup(Setup.parseFen(combinations[3].$2));
    expect(defense(rook.play(NormalMove.fromUci('f3g3')))?.forced, true);
    expect(defense(rook.play(NormalMove.fromUci('f3e3')))?.forced, false);
  });

  testWidgets(
    'Review note, archive link, targeted correction and multi-move lesson',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 760);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final s = Session(Library(dir), TestEngine());
      final game = annotatedGame();
      s.open(game);
      s.jump(1);
      await tester.pumpWidget(Studio(s, version: '1.0.0'));
      await tester.pumpAndSettle();
      Future<void> click(Finder finder) async {
        await tester.ensureVisible(finder.first);
        await tester.pumpAndSettle();
        await tester.tap(finder.first);
        await tester.pumpAndSettle();
      }

      await click(find.text('引擎推演'));
      await click(find.byTooltip('推演下一手'));
      await click(find.byTooltip('推演终点'));
      expect(find.text('3 / 3'), findsOneWidget);
      await click(find.byTooltip('关闭推演'));
      expect(s.cursor, 1);
      expect(s.game.frames[1].san, 'f3');
      await click(find.byTooltip('写笔记'));
      await tester.enterText(find.byType(TextFormField), '注意斜线');
      await click(find.text('保存'));
      expect(game.frames[1].note, '注意斜线');
      await click(find.text('复盘重点'));
      expect(find.text('我的笔记'), findsOneWidget);
      await click(find.text('关闭'));
      await click(find.byTooltip('更多操作'));
      await click(find.text('棋谱'));
      await click(find.text('笔记'));
      await click(find.textContaining('注意斜线'));
      expect(s.cursor, 1);
      await click(find.text('练习这一步'));
      expect(find.text('看答案'), findsOneWidget);
      await click(find.text('战术题'));
      await click(find.text('两步将死'));
      PlayBoard board() => tester.widget<PlayBoard>(find.byType(PlayBoard));
      board().onMove!(NormalMove.fromUci('e2e8'));
      await tester.pump();
      expect(board().last!.uci, 'e2e8');
      expect(board().onMove, isNull);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(board().pos.turn, Side.white);
      expect(board().last!.uci, 'a8e8');
      board().onMove!(NormalMove.fromUci('e1e8'));
      await tester.pumpAndSettle();
      expect(board().pos.isCheckmate, true);
      expect(s.library.solved.contains('引离守卫'), isTrue);
      await click(find.text('统计'));
      await click(find.text('负'));
      expect(s.cursor, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test('History migrates old games and stores titles, stars and progress', () {
    final raw = jsonDecode(jsonEncode(annotatedGame())) as Json;
    for (final key in ['mastered', 'title', 'favorite']) {
      raw.remove(key);
    }
    raw['options'].remove('dark');
    raw['options'].remove('pieces');
    final game = Game.fromJson(raw);
    expect(game.mistakes, [1]);
    expect(game.mastered, isEmpty);
    expect(game.favorite, false);
    expect(game.options.pieceSet, 0);
    game.title = '关键回合';
    game.favorite = true;
    game.mastered.add(1);
    final copy = Game.fromJson(jsonDecode(jsonEncode(game)));
    expect(copy.mastered, contains(1));
    expect(copy.favorite, true);
    expect(copy.matches('关键 f3'), true);
    expect(copy.matches('关键 e4'), false);
    expect(copy.branch(0).mistakes, isEmpty);
  });
  test(
    'Black-to-move practice, checks for terminal positions and material',
    () {
      final g = practicePosition(
        '6k1/5ppp/8/8/8/8/5PPP/4R1K1 b - - 0 1',
        Settings(level: 3),
      );
      expect(g.human, Side.black);
      expect(g.aiTurn, isFalse);
      expect(g.options.level, 3);
      expect(g.last.material, 5);
      expect(
        () => practicePosition('invalid', Settings()),
        throwsFormatException,
      );
      expect(
        () => practicePosition('6k1/8/8/8/8/8/8/6K1 w - - 0 1', Settings()),
        throwsFormatException,
      );
      final ep = importPgn('1. e4 a5 2. e5 d5 3. exd6 *');
      expect(ep.captures(Side.white, 4), isEmpty);
      expect(ep.captures(Side.white, 5), [PieceKind.blackPawn]);
      expect(ep.last.material, 1);
    },
  );
  testWidgets('Replay speed, navigation and independent correction', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1100, 810);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = Session(Library(dir), TestEngine());
    final game = annotatedGame();
    s.open(game);
    await tester.pumpWidget(Studio(s, version: '1.0.0'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(s.cursor, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pump();
    expect(s.cursor, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(s.replaying, true);
    s.toggleSpeed();
    await tester.pump(const Duration(milliseconds: 700));
    expect(s.cursor, 1);
    await tester.pump(const Duration(milliseconds: 700));
    expect(s.cursor, 2);
    expect(s.replaying, false);
    Future<void> click(String name) async {
      await tester.tap(find.text(name).first);
      await tester.pumpAndSettle();
    }

    await click('训练');
    await click('错题本');
    await click('看答案');
    tester.widget<PlayBoard>(find.byType(PlayBoard)).onMove!(
      NormalMove.fromUci('e2e4'),
    );
    await tester.pumpAndSettle();
    expect(game.mastered, isEmpty);
    await click('重试');
    tester.widget<PlayBoard>(find.byType(PlayBoard)).onMove!(
      NormalMove.fromUci('e2e4'),
    );
    await tester.pumpAndSettle();
    expect(game.mastered, {1});
    expect(game.frames[1].san, 'f3');
    await click('回看原局');
    expect(s.cursor, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Small screen theme, text import and favorites', (tester) async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 720);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = Session(Library(dir), TestEngine());
    await tester.pumpWidget(Studio(s, version: '1.0.0'));
    await tester.pumpAndSettle();
    Future<void> click(Finder target) async {
      await tester.ensureVisible(target.first);
      await tester.pumpAndSettle();
      await tester.tap(target.first);
      await tester.pumpAndSettle();
    }

    await click(find.byTooltip('切换浅色'));
    expect(s.prefs.dark, false);
    await click(find.byTooltip('偏好设置'));
    expect(find.text('检查更新'), findsOneWidget);
    expect(s.library.autoCheckUpdates, isFalse);
    await click(find.text('完成'));
    await click(find.byTooltip('导入 PGN 或 FEN'));
    await tester.enterText(find.byType(TextField), '1. e4 e5 *');
    await click(find.text('打开复盘'));
    expect(s.game.ply, 2);
    await click(find.byTooltip('收藏棋局'));
    await click(find.byTooltip('更多操作'));
    await click(find.text('棋谱'));
    await click(find.text('收藏'));
    expect(find.text('导入棋谱'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Nf3');
    await tester.pumpAndSettle();
    expect(find.text('没有找到匹配的棋局'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  test('Sealed pawn chains are dead unless a king can break through', () {
    expect(
      lockedPawns(
        Chess.fromSetup(
          Setup.parseFen('4k3/8/8/p1p1p1p1/P1P1P1P1/8/8/4K3 w - - 0 1'),
        ),
      ),
      isTrue,
    );
    expect(
      lockedPawns(
        Chess.fromSetup(
          Setup.parseFen('4k3/8/8/p1p1p3/P1P1P3/8/8/4K3 w - - 0 1'),
        ),
      ),
      isFalse,
    );
  });
  test('All training positions and opening sequences are playable', () {
    for (final q in puzzles) {
      final p = Chess.fromSetup(Setup.parseFen(q.$2));
      expect(
        p.play(NormalMove.fromUci(q.$3)).isCheckmate,
        isTrue,
        reason: q.$1,
      );
    }
    for (final o in openings) {
      final game = importPgn(o.$2);
      expect(game.ply, 8);
      expect(game.openingAt(o.$3 - 1), isNull);
      expect(game.openingAt(8), o.$1);
      expect(game.matches(o.$1), true);
    }
  });
  test(
    'Special moves, 50/75 move rules, checkmate precedence, and flag fall',
    () {
      Position from(String fen) => Chess.fromSetup(Setup.parseFen(fen));
      final p = from('4kr2/8/8/8/8/8/8/4K2R w K - 0 1');
      expect(p.isLegal(NormalMove.fromUci('e1g1')), false);
      final pin = from('k3r3/8/8/3pP3/8/8/8/4K3 w - d6 0 2');
      expect(pin.isLegal(NormalMove.fromUci('e5d6')), false);
      final promo = from(puzzles.last.$2);
      for (final piece in ['q', 'r', 'b', 'n']) {
        expect(promo.isLegal(NormalMove.fromUci('e7e8$piece')), true);
      }
      for (final half in [100, 150]) {
        final game = Game(
          options: Settings(),
          start: from('4k3/8/8/8/8/8/8/4K2R w - - $half 80'),
        );
        game.adjudicate();
        expect(game.review, half == 150);
        expect(game.claim, isNotNull);
        game.concede(Side.white, '超时');
        expect(game.result, draw);
      }
      final mate = importPgn(
        '[SetUp "1"]\n[FEN "6k1/5ppp/8/8/8/8/5PPP/4R1K1 w - - 149 80"]\n\n80. Re8# 1-0',
      );
      expect(mate.reason, '将死');
      expect(importPgn(exportPgn(mate)).pos.fen, mate.pos.fen);
    },
  );
  test('Real disk roundtrip with interrupted search and undo', () async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final s = Session(Library(dir), TestEngine());
    addTearDown(s.dispose);
    s.newGame();
    await s.analyze(getHint: true);
    await s.analyze(getHint: true);
    s.play(NormalMove.fromUci('e2e4'));
    s.undo();
    s.play(NormalMove.fromUci('d2d4'));
    await Future<void>.delayed(const Duration(milliseconds: 60));
    final json = jsonDecode(
      File('${dir.path}/${s.game.id}.json').readAsStringSync(),
    );
    final game = Game.fromJson(json);
    expect(game.ply, 2);
    expect(game.hintCount, 2);
    expect(game.frames.first.hints, isEmpty);
    expect(game.frames[1].san, 'd4');
    expect(game.last.san, 'e5');
    expect(game.pos.fen, s.game.pos.fen);
  });
  test('Clock increment, pause, time restoration and end of game', () async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final s = Session(Library(dir), TestEngine());
    addTearDown(s.dispose);
    s.prefs
      ..ai = false
      ..assist = true
      ..bar = false;
    s.newGame();
    s.game.remaining[0] -= 8000;
    s.play(NormalMove.fromUci('e2e4'));
    expect(s.remaining(Side.white), inInclusiveRange(596900, 597000));
    expect(s.game.pos.turn, Side.black);
    s.pause();
    final stopped = s.remaining(Side.black);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(s.remaining(Side.black), stopped);
    s.resume();
    s.undo();
    expect(s.game.remaining, [600000, 600000]);
    for (final san in ['f3', 'e5', 'g4', 'Qh4#']) {
      s.play(s.game.pos.parseSan(san)!);
    }
    expect(s.game.result, '0-1');
    expect(s.game.last.score!.white, 0);
    expect(s.canPlay, false);
    final branch = s.game.branch(2);
    expect(branch.human, Side.white);
    expect(branch.parent, s.game.id);
    branch.append(branch.pos.parseSan('e4')!);
    expect(s.game.frames[3].san, 'g4');
  });
  testWidgets('Cloud unavailable falls back to local analysis', (tester) async {
    final engine = PracticeEngine(TestEngine(), () => true);
    addTearDown(engine.close);
    final request = engine.search(Game(options: Settings()), 0, Task.hint);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 200));
    expect((await request)?.best, 'e2e4');
  });
  testWidgets(
    'Resize a timed game across the coordinate and layout breakpoints',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      final s = Session(Library(dir), TestEngine());
      s.prefs
        ..ai = false
        ..assist = true;
      s.newGame();
      await tester.pumpWidget(Studio(s, version: '1.0.0'));
      final board = find.byType(Chessboard);
      expect(tester.getSize(board).width, greaterThan(660));
      final clocks = find.textContaining(RegExp(r'^\d+:\d{2}$'));
      expect(clocks, findsNWidgets(2));
      expect(
        tester.getRect(clocks.first).left,
        greaterThan(tester.getRect(board).right),
      );

      tester.view.physicalSize = const Size(640, 360);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(board).width, greaterThan(280));
      tester.view.physicalSize = const Size(360, 640);
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      await tester.pump();
      final square = tester.getRect(board);
      expect(square.width, square.height);
      expect(square.width, greaterThan(340));
      expect(tester.getRect(clocks.first).bottom, lessThan(square.top));
      expect(tester.getRect(clocks.last).top, greaterThan(square.bottom));
      await tester.tap(find.byTooltip('翻转棋盘'));
      await tester.pump();
      expect(tester.widget<Chessboard>(board).orientation, Side.black);
      await tester.tap(find.byTooltip('提示'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(s.hint?.uci, 'e2e4');
      expect(find.text('撤销').hitTestable(), findsOneWidget);
      await tester.tap(find.text('暂停'));
      await tester.pump();
      expect(s.paused, isTrue);
      await tester.tap(find.text('继续'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(s.paused, isFalse);
      expect(tester.getRect(board), square);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('Short phone keeps training actions and search results visible', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewInsets);
    final s = Session(Library(dir), TestEngine());
    s.library.save(annotatedGame()..title = '对局练习');
    await tester.pumpWidget(Studio(s, version: '1.0.0'));
    await tester.pumpAndSettle();
    expect(find.text('开始对局').hitTestable(), findsOneWidget);
    await tester.tap(find.text('训练'));
    await tester.pumpAndSettle();
    for (final label in ['重试', '提示', '下一题']) {
      expect(find.text(label).hitTestable(), findsOneWidget);
    }
    await tester.tap(find.text('下一题'));
    await tester.pumpAndSettle();
    final board = find.byType(PlayBoard);
    final position = tester.widget<PlayBoard>(board).pos;
    tester.view.resetPadding();
    tester.view.physicalSize = const Size(640, 360);
    await tester.pumpAndSettle();
    expect(tester.widget<PlayBoard>(board).pos, position);
    expect(tester.getSize(board).width, greaterThan(285));
    expect(
      tester.getRect(find.text('提示')).left,
      greaterThan(tester.getRect(board).right),
    );
    await tester.tap(find.text('棋谱'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextField));
    tester.view.viewInsets = const FakeViewPadding(bottom: 186);
    await tester.pumpAndSettle();
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );
    expect(find.text('对局练习').hitTestable(), findsOneWidget);
    await tester.enterText(find.byType(TextField), '无匹配');
    await tester.pumpAndSettle();
    expect(find.text('没有找到匹配的棋局'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  for (final width in [360, 1200]) {
    testWidgets('Practice and review at $width px', (tester) async {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width.toDouble(), 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final s = Session(Library(dir), TestEngine());
      await tester.pumpWidget(Studio(s, version: '1.0.0'));
      await tester.pumpAndSettle();
      Future<void> click(String label) async {
        final finder = find.text(label);
        await tester.ensureVisible(finder.first);
        await tester.pumpAndSettle();
        await tester.tap(finder.first);
        await tester.pumpAndSettle();
      }

      await click('开始对局');
      expect(s.canPlay, isTrue);
      await click('提示');
      expect(s.hint?.uci, 'e2e4');
      await tester.ensureVisible(find.byType(PlayBoard));
      await tester.pumpAndSettle();
      final board = tester.getRect(find.byType(PlayBoard));
      for (final row in [6.5, 4.5]) {
        await tester.tapAt(
          board.topLeft + Offset(board.width * 4.5 / 8, board.height * row / 8),
        );
        await tester.pumpAndSettle();
      }
      expect(s.game.ply, 2);
      await click('撤销');
      expect(s.game.ply, 0);
      s.open(importPgn('1. f3 e5 2. g4 Qh4# 0-1'));
      await tester.pumpAndSettle();
      expect(find.text('对局复盘'), findsOneWidget);
      expect(s.game.frames.every((f) => f.score != null), true);
      s.jump(2);
      await tester.pumpAndSettle();
      s.togglePreview();
      await tester.pumpAndSettle();
      expect(s.displayed, 1);
      if (width == 360) {
        await tester.tap(find.byTooltip('展开复盘'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('上一手 · ←'));
        await tester.pumpAndSettle();
        expect(s.cursor, 1);
        await tester.tap(find.byTooltip('本局着法'));
        await tester.pumpAndSettle();
        await click('g4');
        expect(s.cursor, 3);
        expect(find.byTooltip('关闭着法'), findsNothing);
        await tester.tap(find.byTooltip('更多操作'));
        await tester.pumpAndSettle();
      }
      await click('训练');
      await click('开局练习');
      await click('执黑');
      final training = tester.widget<PlayBoard>(find.byType(PlayBoard));
      expect(training.side, Side.black);
      expect(training.pos.turn, Side.black);
      training.onMove!(NormalMove.fromUci('e7e5'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(tester.widget<PlayBoard>(find.byType(PlayBoard)).pos.ply, 3);
      await click('棋谱');
      await click('统计');
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
