import 'dart:math';
import 'package:flutter/material.dart';
import '../core/puzzles.dart';
import '../theme.dart';

/// One line: the rating after each rated puzzle. Point at it or drag across it
/// to read a single puzzle.
class RatingChart extends StatefulWidget {
  final List<PuzzleAttempt> attempts;
  const RatingChart({super.key, required this.attempts});
  @override
  State<RatingChart> createState() => _RatingChartState();
}

class _RatingChartState extends State<RatingChart> {
  static const height = 170.0, left = 38.0, right = 14.0, bottom = 22.0;
  int? chosen;

  @override
  void didUpdateWidget(covariant RatingChart old) {
    super.didUpdateWidget(old);
    if (chosen != null && chosen! >= widget.attempts.length) chosen = null;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) {
      final list = widget.attempts;
      void choose(Offset p) {
        final part = (p.dx - left) / max(1, c.maxWidth - left - right);
        setState(
          () =>
              chosen = (part * (list.length - 1)).round().clamp(
                0,
                list.length - 1,
              ),
        );
      }

      final a = chosen == null ? null : list[chosen!];
      return Semantics(
        label:
            'Rating went from ${list.first.before.round()} to ${list.last.after.round()} over ${list.length} rated puzzles.',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MouseRegion(
              onHover: (e) => choose(e.localPosition),
              onExit: (_) => setState(() => chosen = null),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => choose(d.localPosition),
                onHorizontalDragUpdate: (d) => choose(d.localPosition),
                child: CustomPaint(
                  size: Size(c.maxWidth, height),
                  painter: _RatingPainter(
                    [list.first.before, for (final a in list) a.after],
                    chosen == null ? null : chosen! + 1,
                    _day(list.first.date),
                    _day(list.last.date),
                    palette,
                  ),
                ),
              ),
            ),
            SizedBox(
              height: 20,
              child: Text(
                a == null
                    ? 'Point at the line, or drag across it, to see one puzzle.'
                    : '${_day(a.date)} · ${a.after.round()} (${a.delta < 0 ? '−' : '+'}${a.delta.abs()}) · puzzle rated ${a.puzzleRating}, ${a.success ? 'solved' : 'missed'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: a == null ? muted : ink),
              ),
            ),
          ],
        ),
      );
    },
  );
  static String _day(DateTime date) =>
      date.toLocal().toIso8601String().substring(0, 10);
}

class _RatingPainter extends CustomPainter {
  final List<double> values;
  final int? chosen;
  final String from, to;
  final Palette colors;
  _RatingPainter(this.values, this.chosen, this.from, this.to, this.colors);

  void _text(
    Canvas canvas,
    String text,
    Offset at, {
    Color? color,
    bool bold = false,
    double align = 0,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: 11,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          color: color ?? colors.muted,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      at - Offset(painter.width * align, painter.height / 2),
    );
    painter.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    const l = _RatingChartState.left;
    final w = size.width - l - _RatingChartState.right;
    final h = size.height - _RatingChartState.bottom - 14;
    final low = values.reduce(min), high = values.reduce(max);
    // A quiet month should look quiet, so the scale never gets too fine.
    final span = max(60.0, high - low);
    final step = [
      20,
      50,
      100,
      200,
      500,
    ].firstWhere((s) => span / s <= 4, orElse: () => 1000);
    final bottom = (((low + high - span) / 2) / step).floor() * step;
    var top = (((low + high + span) / 2) / step).ceil() * step;
    if (top == bottom) top += step;
    double y(double v) => 14 + h - (v - bottom) / (top - bottom) * h;
    double x(int i) =>
        l + (values.length < 2 ? 0 : i / (values.length - 1) * w);
    for (var v = bottom; v <= top; v += step) {
      canvas.drawLine(
        Offset(l, y(v.toDouble())),
        Offset(l + w, y(v.toDouble())),
        Paint()
          ..color = colors.line
          ..strokeWidth = 1,
      );
      _text(canvas, '$v', Offset(l - 8, y(v.toDouble())), align: 1);
    }
    final path = Path()..moveTo(x(0), y(values.first));
    for (var i = 1; i < values.length; i++) {
      path.lineTo(x(i), y(values[i]));
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = colors.forest
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    final at = chosen ?? values.length - 1;
    final point = Offset(x(at), y(values[at]));
    if (chosen != null) {
      canvas.drawLine(
        Offset(point.dx, 14),
        Offset(point.dx, 14 + h),
        Paint()
          ..color = colors.muted
          ..strokeWidth = 1,
      );
    }
    canvas.drawCircle(point, 6, Paint()..color = colors.paper);
    canvas.drawCircle(point, 4, Paint()..color = colors.forest);
    // On the side of the point that the line does not come from.
    final under = at > 0 && values[at - 1] > values[at] && point.dy < h;
    _text(
      canvas,
      '${values[at].round()}',
      Offset(
        point.dx.clamp(l + 14, l + w),
        under ? point.dy + 14 : max(6, point.dy - 14),
      ),
      color: colors.ink,
      bold: true,
      align: point.dx > l + w - 16 ? 1 : .5,
    );
    final foot = size.height - 8;
    _text(canvas, from, Offset(l, foot));
    if (to != from) _text(canvas, to, Offset(l + w, foot), align: 1);
  }

  @override
  bool shouldRepaint(covariant _RatingPainter old) =>
      old.chosen != chosen ||
      old.colors != colors ||
      old.values.length != values.length ||
      old.values.last != values.last;
}
