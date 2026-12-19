import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';
import 'package:chess_studio/engine.dart';
import 'package:chess_studio/library.dart';
import 'package:chess_studio/model.dart';

void main() {
  test('PGN mainline including castling and annotations', () {
    final g = importPgn(
      '1. e4 e5 2. Nf3 {a} Nc6 3. Bb5 (3. Bc4 Nf6) a6 4. Ba4 Nf6 5. O-O *',
    );
    expect(g.last.move!.uci, 'e1g1');
    expect(importPgn(exportPgn(g)).pos.fen, g.pos.fen);
    expect(() => importPgn('1. e5 *'), throwsFormatException);
    expect(() => importPgn('1. e4 *\n\n1. d4 *'), throwsFormatException);
  });
  test('draw claim, mandatory draw and history after undo', () {
    final g = Game(options: Settings(ai: false));
    for (int i = 0; i < 16; i++) {
      if (i == 7) expect(g.prospectiveClaims(), contains('Ng8'));
      if (i == 8) expect(g.claim, '三次重复局面');
      g.append(g.pos.parseSan(['Nf3', 'Nf6', 'Ng1', 'Ng8'][i % 4])!);
      g.adjudicate();
    }
    expect(g.result, draw);
    final x = Game(options: Settings());
    x.last.hints.add('e2e4');
    x.append(x.pos.parseSan('e4')!);
    x.undo();
    expect(x.hintCount, 1);
    expect(x.last.hints, isEmpty);
  });
  test('thresholds and perspective', () {
    expect(lossFor(Side.black, 35, 52), 17);
    expect(lossFor(Side.white, 35, 52), 0);
    expect([5.0, 10.0, 20.0].map(grade), [1, 2, 3]);
    expect(Score.fromEngine(1, true, Side.black, null).mate, -1);
  });
  test('Stockfish interruption and mate', () async {
    final engine = Stockfish(
      executable: File('engine/windows/stockfish.exe').absolute.path,
    );
    addTearDown(engine.close);
    final game = importPgn('1. f3 e5 2. g4 *');
    final first = engine.search(game, 0, Task.opponent);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    final second = engine.search(game, 3, Task.review);
    expect(await first, isNull);
    final score = await second;
    expect(score?.mate, -1);
    expect(score?.best, 'd8h4');
    final study = Game(options: Settings());
    final variation = await engine.search(study, 0, Task.variation);
    expect(variation!.line.length, inInclusiveRange(2, 8));
    expect(variation.line.first, variation.best);
    for (final uci in variation.line) {
      final move = NormalMove.fromUci(uci);
      expect(study.pos.isLegal(move), isTrue);
      study.append(move);
    }
    for (int level = 0; level < 5; level++) {
      game.options.level = level;
      final ai = await engine.search(game, 0, Task.opponent);
      expect(Chess.initial.isLegal(NormalMove.fromUci(ai!.best!)), true);
    }
  }, skip: !Platform.isWindows);
}
