import 'package:flutter/material.dart';
import '../core/chess.dart';
import '../core/pressure.dart';
import '../theme.dart';

/// The share of players who go wrong, and what they tend to play.
class PressureCard extends StatelessWidget {
  final Pressure pressure;
  final ChessPosition position;
  const PressureCard({
    super.key,
    required this.pressure,
    required this.position,
  });
  @override
  Widget build(BuildContext context) {
    final p = pressure;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          p.verdict,
          style: TextStyle(
            fontSize: 14,
            height: 1.35,
            fontWeight: FontWeight.w600,
            color: ink,
          ),
        ),
        if (!p.decided && p.legal > 1) ...[
          const SizedBox(height: 6),
          Semantics(
            label: '${p.percent} percent go wrong',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: p.wrong,
                minHeight: 6,
                color: rust,
                backgroundColor: line,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            p.detail,
            style: TextStyle(fontSize: 12, height: 1.4, color: muted),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 14,
            runSpacing: 2,
            children: [
              for (final r in p.replies.take(4))
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${position.san(r.move)} ',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      TextSpan(text: '${(r.chance * 100).round()}% '),
                      TextSpan(
                        text: r.loss >= Pressure.mistake ? '✗' : '✓',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: r.loss >= Pressure.mistake ? bad : good,
                        ),
                      ),
                    ],
                  ),
                  style: TextStyle(fontSize: 13, height: 1.5, color: ink),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
