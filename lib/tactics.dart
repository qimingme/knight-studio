import 'package:dartchess/dartchess.dart';

import 'model.dart';

Iterable<NormalMove> legalReplies(Position pos) sync* {
  for (final entry in pos.legalMoves.entries) {
    final from = entry.key;
    for (final to in entry.value.squares) {
      if (pos.board.roleAt(from) == Role.pawn && (to < 8 || to >= 56)) {
        for (final role in [Role.queen, Role.rook, Role.bishop, Role.knight]) {
          yield NormalMove(from: from, to: to, promotion: role);
        }
      } else {
        yield standardMove(pos, NormalMove(from: from, to: to));
      }
    }
  }
}

NormalMove? mateInOne(Position pos) =>
    legalReplies(pos).where((move) => pos.play(move).isCheckmate).firstOrNull;

// A valid first move must mate against every reply. Pick the first
// refutation for feedback or a legal defense for the second board.
({NormalMove reply, bool forced})? defense(Position pos) {
  NormalMove? first;
  for (final reply in legalReplies(pos)) {
    first ??= reply;
    if (mateInOne(pos.play(reply)) == null) {
      return (reply: reply, forced: false);
    }
  }
  if (first == null) return null;
  return (reply: first, forced: true);
}
