import 'dart:math';

/// How long the bot waits before showing its move. Long enough to follow, short
/// enough that a game keeps its rhythm: usually well under a second and a half.
Duration botDelay({
  required int legalMoves,
  required int ply,
  bool recapture = false,
  int? clockLeft,
  Random? random,
}) {
  final r = random ?? Random();
  int between(int low, int high) => low + r.nextInt(high - low + 1);
  final obvious = recapture || legalMoves <= 3;
  var ms =
      obvious
          ? between(250, 500)
          : ply < 12
          ? between(300, 800)
          : legalMoves > 30 && r.nextInt(8) == 0
          ? between(1400, 2200)
          : between(450, 1300);
  if (clockLeft != null) ms = min(ms, max(100, clockLeft ~/ 30));
  return Duration(milliseconds: ms);
}
