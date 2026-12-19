import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/services.dart';

import 'model.dart';

enum Task { opponent, live, hint, review, variation }

abstract interface class Engine {
  Future<Score?> search(Game game, int index, Task task);
  void stop();
  void close();
}

class Stockfish implements Engine {
  Stockfish({this.executable});
  final String? executable;
  Process? _child;
  StreamIterator<String>? _lines;
  bool _thinking = false;
  int _version = 0;
  Future<void> _queue = Future.value();

  Future<String> _path() async {
    if (executable != null) return executable!;
    if (Platform.isAndroid) {
      return (await const MethodChannel('knight/engine')
          .invokeMethod<String>('path'))!;
    }
    final folder = File(Platform.resolvedExecutable).parent.path;
    return '$folder/stockfish${Platform.isWindows ? '.exe' : ''}';
  }

  void _send(String command) => _child!.stdin.writeln(command);
  Future<String> _read() async {
    final lines = _lines!;
    if (!await lines.moveNext().timeout(const Duration(seconds: 12))) {
      throw StateError('Stockfish 已退出');
    }
    return lines.current;
  }

  Future<void> _ready() async {
    if (_child == null) {
      final child = await Process.start(await _path(), []);
      _child = child;
      child.stderr.drain<void>();
      child.stdin.done.catchError((Object _) {});
      _lines = StreamIterator(
        child.stdout.transform(utf8.decoder).transform(const LineSplitter()),
      );
      _send('uci');
      while (await _read() != 'uciok') {}
      _send('setoption name Threads value 1');
      _send('setoption name Hash value 32');
    }
    _send('isready');
    while (await _read() != 'readyok') {}
  }

  @override
  void stop() {
    _version++;
    if (_thinking) {
      _thinking = false;
      try {
        _send('stop');
      } catch (_) {
        _reset();
      }
    }
  }

  void _reset() {
    _thinking = false;
    _child?.kill();
    _child = null;
    _lines?.cancel();
    _lines = null;
  }

  @override
  void close() {
    stop();
    _reset();
  }

  // Each cancelled search still owns stdout until its bestmove is consumed.
  @override
  Future<Score?> search(Game game, int index, Task task) {
    stop();
    final version = _version;
    final work = _queue.then((_) async {
      if (version != _version) return null;
      try {
        await _ready();
        if (version != _version) return null;
        final pos = game.frames[index].pos;
        final level = game.options.level;
        final skill = task == Task.opponent
            ? const [0, 5, 10, 15, 20][level]
            : 20;
        final budget = switch (task) {
          Task.opponent =>
            'movetime ${const [260, 410, 620, 960, 1450][level]}',
          Task.hint => 'nodes 90000',
          Task.live => 'nodes 21000',
          Task.review => 'nodes 60000',
          Task.variation => 'nodes 200000',
        };
        final moves = game.frames
            .skip(1)
            .take(index)
            .map((f) => f.move!.uci)
            .join(' ');
        _send('setoption name Skill Level value $skill');
        if (task == Task.review) _send('setoption name Clear Hash');
        _send('position fen ${game.frames.first.pos.fen} moves $moves');
        _thinking = true;
        _send('go $budget');
        final pattern = RegExp(r'\bscore (cp|mate) (-?\d+)');
        RegExpMatch? score;
        List<String> variation = const [];
        while (true) {
          final line = await _read();
          if (line.startsWith('bestmove ')) {
            _thinking = false;
            if (version != _version) return null;
            final best = line.split(' ')[1];
            if (!pos.isLegal(NormalMove.fromUci(best)) || score == null) {
              throw StateError('引擎返回了无效着法');
            }
            return Score.fromEngine(
              int.parse(score[2]!),
              score[1] == 'mate',
              pos.turn,
              best,
              line: variation.firstOrNull == best ? variation : const [],
            );
          }
          if (line.contains('multipv 1 ') && !line.contains('bound')) {
            final match = pattern.firstMatch(line);
            if (match == null) continue;
            score = match;
            if (task == Task.variation && line.contains(' pv ')) {
              variation = line
                  .split(' pv ')
                  .last
                  .trim()
                  .split(' ')
                  .take(8)
                  .toList();
            }
          }
        }
      } catch (_) {
        _reset();
        if (version == _version) rethrow;
        return null;
      }
    });
    _queue = work.then<void>((_) {}, onError: (Object _) {});
    return work;
  }
}

// Cloud scores are white-relative. Keep the review budget and opponent
// strength reproducible by always using the local engine for those tasks.
class PracticeEngine implements Engine {
  PracticeEngine(this.local, this.online);
  final Engine local;
  final bool Function() online;
  int _generation = 0;
  HttpClient? _client;
  DateTime _retry = DateTime(2000);
  @override
  void stop() {
    _generation++;
    _client?.close(force: true);
    local.stop();
  }

  @override
  void close() {
    stop();
    local.close();
  }

  Future<Score> _cloud(HttpClient client, Position pos) async {
    final req = await client.getUrl(
      Uri.https('lichess.org', '/api/cloud-eval', {'fen': pos.fen}),
    );
    final response = await req.close();
    if (response.statusCode != 200) {
      throw HttpException('${response.statusCode}');
    }
    final json = jsonDecode(await response.transform(utf8.decoder).join());
    final pv = json['pvs'][0];
    final best = (pv['moves'] as String).split(' ').first;
    final move = NormalMove.fromUci(best);
    if (!pos.isLegal(move)) throw const FormatException();
    return Score.fromEngine(
      pv['mate'] ?? pv['cp'],
      pv['mate'] != null,
      Side.white,
      standardMove(pos, move).uci,
      source: 'Lichess 云端',
    );
  }

  @override
  Future<Score?> search(Game game, int index, Task task) async {
    stop();
    final generation = _generation;
    if (online() &&
        (task == Task.live || task == Task.hint) &&
        DateTime.now().isAfter(_retry)) {
      final client = HttpClient()..userAgent = 'KnightStudio/1.2';
      _client = client;
      try {
        final score = await _cloud(
          client,
          game.frames[index].pos,
        ).timeout(const Duration(milliseconds: 1800));
        return generation == _generation ? score : null;
      } catch (_) {
        if (generation != _generation) return null;
        _retry = DateTime.now().add(const Duration(minutes: 1));
      } finally {
        client.close(force: true);
      }
    }
    return local.search(game, index, task);
  }
}
