import 'dart:async';
import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

import 'engine.dart';
import 'library.dart';
import 'model.dart';

class Session extends ChangeNotifier {
  Session(this.library, this.engine);
  final Library library;
  final Engine engine;
  Settings get prefs => library.settings;
  Game? current;
  Game get game => current!;
  int cursor = 0;
  bool preview = false, paused = false, asking = false;
  int get displayed => preview ? cursor - 1 : cursor;
  Side orientation = Side.white;
  Score? live;
  String? engineError;
  NormalMove? hint;
  final _elapsed = Stopwatch();
  Timer? _ticker, _playback;
  bool get replaying => _playback != null;
  bool fastReplay = false;

  void _stopPlayback() {
    _playback?.cancel();
    _playback = null;
  }

  void togglePlayback() {
    if (current == null || !game.review || game.ply == 0) return;
    if (replaying) {
      _stopPlayback();
    } else {
      preview = false;
      if (cursor >= game.ply) cursor = 0;
      _playback = Timer.periodic(
        Duration(milliseconds: fastReplay ? 700 : 1400),
        (_) {
          cursor++;
          if (cursor >= game.ply) _stopPlayback();
          notifyListeners();
        },
      );
    }
    notifyListeners();
  }

  void toggleSpeed() {
    fastReplay = !fastReplay;
    if (replaying) {
      _stopPlayback();
      togglePlayback();
    } else {
      notifyListeners();
    }
  }

  void note(int index, String text) {
    if (!game.review) return;
    game.frames[index].note = text.trim();
    library.save(game);
    notifyListeners();
  }

  void favorite(Game g) {
    g.favorite = !g.favorite;
    library.save(g);
    notifyListeners();
  }

  bool _dirtyReview = false;
  void _saveReview() {
    if (_dirtyReview) {
      library.save(game);
      _dirtyReview = false;
    }
  }

  int _revision = 0;
  bool get canPlay =>
      current != null && !game.review && !game.aiTurn && !paused;
  bool get canUndo =>
      current != null &&
      !game.review &&
      game.assist &&
      game.undoTarget >= 0 &&
      !paused;
  bool get showBar =>
      current != null && (game.review || game.assist && prefs.bar);
  Score? get evaluation => game.review ? game.frames[displayed].score : live;
  NormalMove? get arrow {
    if (!game.review) return hint;
    if (!preview) return null;
    return NormalMove.fromUci(game.frames[displayed].score!.best!);
  }

  void _cancel() {
    _saveReview();
    _stopPlayback();
    _revision++;
    engine.stop();
    _ticker?.cancel();
    _elapsed.stop();
    _elapsed.reset();
    live = null;
    hint = null;
    preview = false;
    asking = false;
    engineError = null;
  }

  void newGame() {
    final color = prefs.color == 2 ? Random().nextInt(2) : prefs.color;
    open(
      Game(
        options: Settings.fromJson(prefs.toJson()),
        human: prefs.ai ? Side.values[color] : Side.white,
      ),
    );
  }

  void open(Game g) {
    if (current != null) pause();
    _cancel();
    current = g;
    orientation = g.human;
    final saved = library.games.contains(g);
    paused = saved && !g.review;
    if (saved) {
      cursor = g.ply;
      notifyListeners();
      if (g.review && g.frames.any((f) => f.score == null)) analyze();
      return;
    }
    _refresh();
  }

  void rematch() {
    final old = game;
    final options = Settings.fromJson(old.options.toJson());
    open(
      Game(
        options: options,
        human: options.ai ? old.human.opposite : Side.white,
        start: old.frames.first.pos,
      ),
    );
  }

  void leave() {
    if (current == null) return;
    pause();
    _cancel();
    current = null;
    paused = false;
    notifyListeners();
  }

  int remaining(Side s) => max(
    0,
    game.remaining[s.index] -
        (game.pos.turn == s ? _elapsed.elapsedMilliseconds : 0),
  );
  bool _settle() {
    if (game.options.ai || game.review) return true;
    final side = game.pos.turn;
    game.remaining[side.index] = remaining(side);
    _elapsed.reset();
    if (game.remaining[side.index] > 0) return true;
    game.concede(side, '超时');
    _refresh();
    return false;
  }

  void pause() {
    _saveReview();
    if (replaying) togglePlayback();
    if (current == null || paused || game.review || !_settle()) return;
    paused = true;
    _cancel();
    library.save(game);
    notifyListeners();
  }

  void resume() {
    if (!paused || current == null) return;
    paused = false;
    _refresh();
  }

  void _refresh() {
    _cancel();
    cursor = game.ply;
    if (!game.review && game.aiTurn) {
      final reason = game.claim ?? game.prospectiveClaims().values.firstOrNull;
      if (reason != null) game.finish(draw, reason);
    }
    if (!game.review) game.lastPlayed = DateTime.now();
    library.save(game);
    if (!game.review && !game.options.ai) {
      _elapsed.start();
      _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (remaining(game.pos.turn) == 0) {
          _settle();
        } else {
          notifyListeners();
        }
      });
    }
    notifyListeners();
    analyze();
  }

  void play(Move move) {
    if (!canPlay || !game.pos.isLegal(move) || !_settle()) return;
    if (!game.options.ai) {
      game.remaining[game.pos.turn.index] += game.options.increment * 1000;
    }
    _move(move);
  }

  void _move(Move move) {
    game.append(move);
    game.adjudicate();
    _refresh();
  }

  void undo() {
    if (canUndo && _settle()) {
      game.undo();
      _refresh();
    }
  }

  void end({String? tie}) {
    if (current == null || game.review || paused || !_settle()) return;
    if (tie == null) {
      game.concede(game.options.ai ? game.human : game.pos.turn, '认输');
    } else {
      game.finish(draw, tie);
    }
    _refresh();
  }

  void jump(int to) {
    _stopPlayback();
    cursor = to.clamp(0, game.ply);
    preview = false;
    notifyListeners();
  }

  void flip() {
    orientation = orientation.opposite;
    notifyListeners();
  }

  void togglePreview() {
    _stopPlayback();
    preview = !preview;
    notifyListeners();
  }

  void preferencesChanged() {
    library.savePreferences();
    notifyListeners();
  }

  Future<void> analyze({bool getHint = false}) async {
    if (current == null ||
        paused ||
        getHint && (!canPlay || asking || !game.assist)) {
      return;
    }
    final revision = ++_revision;
    engineError = null;
    asking = getHint;
    notifyListeners();
    try {
      if (game.review) {
        await _review(revision);
        return;
      }
      if (!getHint && !game.aiTurn && !showBar) return;
      final task = game.aiTurn
          ? Task.opponent
          : getHint
          ? Task.hint
          : Task.live;
      final result = await engine.search(game, game.ply, task);
      if (revision != _revision || result == null) return;
      if (game.aiTurn) {
        _move(NormalMove.fromUci(result.best!));
        return;
      }
      live = result;
      if (getHint) {
        if (!_settle()) return;
        hint = NormalMove.fromUci(result.best!);
        game.last.hints.add(hint!.uci);
        library.save(game);
      }
    } catch (e) {
      if (revision == _revision) {
        _saveReview();
        engineError = '分析中断，点击重试';
        debugPrint('Stockfish: $e');
      }
    } finally {
      if (revision == _revision) {
        asking = false;
        notifyListeners();
      }
    }
  }

  Future<Game?> variation(int index) async {
    _stopPlayback();
    final revision = ++_revision;
    engine.stop();
    final result = await engine.search(game, index, Task.variation);
    if (revision != _revision || result == null) return null;
    final line = Game(options: Settings(), start: game.frames[index].pos);
    line.last.score = result;
    for (final uci in result.line.isEmpty ? [result.best!] : result.line) {
      final move = NormalMove.fromUci(uci);
      if (!line.pos.isLegal(move)) break;
      line.append(move);
      line.adjudicate();
      if (line.review) break;
    }
    return line;
  }

  void endVariation() {
    engine.stop();
    if (game.frames.any((frame) => frame.score == null)) analyze();
  }

  Future<void> _review(int revision) async {
    final g = game;
    // Score board endings directly. A resignation or flag fall must not
    // artificially change the evaluation of the last move.
    if (g.pos.isCheckmate) {
      g.last.score = Score(g.pos.turn == Side.white ? 0 : 100);
    } else if (g.pos.isGameOver ||
        lockedPawns(g.pos) ||
        g.pos.halfmoves >= 150 ||
        g.occurrences(g.last.key) >= 5) {
      g.last.score = const Score(50);
    }
    // Evaluate the visible move first. Save batches during long reviews
    // and flush on navigation, suspend, failure or completion.
    _dirtyReview = g.last.score != null;
    final order = {
      if (cursor > 0) cursor - 1,
      cursor,
      for (var i = 0; i <= g.ply; i++) i,
    };
    int completed = 0;
    for (final i in order) {
      final frame = g.frames[i];
      if (frame.score != null) continue;
      final result = await engine.search(g, i, Task.review);
      if (revision != _revision || result == null) return;
      frame.score = result;
      _dirtyReview = true;
      if (++completed % 8 == 0) _saveReview();
      notifyListeners();
    }
    _saveReview();
  }

  @override
  void dispose() {
    _cancel();
    engine.close();
    super.dispose();
  }
}
