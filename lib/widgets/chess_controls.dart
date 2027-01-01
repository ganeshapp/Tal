import 'dart:math';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../core/chess.dart';
import '../theme.dart';
import 'chess_board.dart';

const reviewLabels = [
  'Book',
  'Brilliant',
  'Great',
  'Best',
  'Excellent',
  'Good',
  'Inaccuracy',
  'Mistake',
  'Blunder',
  'Miss',
];
const reviewSymbols = {
  'Book': '',
  'Brilliant': '!!',
  'Great': '!',
  'Tricky': '!?',
  'Best': '★',
  'Excellent': '✓✓',
  'Good': '✓',
  'Inaccuracy': '?!',
  'Mistake': '?',
  'Blunder': '??',
  'Miss': '×',
};

/// For text; the shades follow the background.
Color reviewColor(String label) {
  final dark = palette.brightness == Brightness.dark;
  return switch (label) {
    'Book' => Color(dark ? 0xFFC3A98C : 0xFF7A6550),
    'Brilliant' => Color(dark ? 0xFF3FC3C9 : 0xFF067A80),
    'Tricky' => Color(dark ? 0xFFC7AAFF : 0xFF7244A8),
    'Great' => Color(dark ? 0xFF7DB5E6 : 0xFF2F6FA8),
    'Inaccuracy' => Color(dark ? 0xFFDDB64A : 0xFF8F6A0A),
    'Mistake' => Color(dark ? 0xFFEB9C55 : 0xFFB35F17),
    'Blunder' || 'Miss' => bad,
    _ => good,
  };
}

/// For a badge with white text on the board, the same in both appearances.
Color reviewBadge(String label) => switch (label) {
  'Brilliant' => const Color(0xFF067A80),
  'Tricky' => const Color(0xFF7244A8),
  'Great' => const Color(0xFF2F6FA8),
  'Inaccuracy' => const Color(0xFFB07F12),
  'Mistake' => const Color(0xFFC96A1B),
  'Blunder' || 'Miss' => const Color(0xFFB53A35),
  _ => const Color(0xFF3E7D3A),
};
String evaluationText(int? cp, [int? mate]) =>
    cp == null
        ? '—'
        : mate == 0 && cp.abs() >= 100000
        ? (cp > 0 ? '1–0' : '0–1')
        : mate != null
        ? '${mate < 0 ? '−' : ''}M${mate.abs()}'
        : cp.abs() >= 100000
        ? (cp > 0 ? 'M' : '−M')
        : '${cp >= 0 ? '+' : ''}${(cp / 100).toStringAsFixed(1)}';

/// A thin line across the board: the lighter part is White's winning chances.
/// It starts on the side of the person playing.
class EvaluationBar extends StatelessWidget {
  final int? cp, mate;
  final bool flipped, loading;
  final double thickness;
  const EvaluationBar({
    super.key,
    this.cp,
    this.mate,
    this.flipped = false,
    this.loading = false,
    this.thickness = 6,
  });
  @override
  Widget build(BuildContext context) {
    final white = cp == null ? .5 : winningChances(cp!) / 100;
    return Semantics(
      label:
          cp == null
              ? 'Evaluation unavailable'
              : 'White winning chances ${(white * 100).toStringAsFixed(0)} percent',
      child: Tooltip(
        message:
            cp == null
                ? 'Analysis pending'
                : 'White ${(white * 100).toStringAsFixed(1)}% · ${evaluationText(cp, mate)}',
        child: SizedBox(
          height: thickness,
          child: LayoutBuilder(
            builder:
                (_, c) => Stack(
                  children: [
                    const Positioned.fill(
                      child: ColoredBox(color: Color(0xFF39413C)),
                    ),
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeOut,
                      top: 0,
                      bottom: 0,
                      left: flipped ? null : 0,
                      right: flipped ? 0 : null,
                      width: c.maxWidth * white,
                      child: const ColoredBox(color: Color(0xFFF1EEDC)),
                    ),
                    // The halfway mark, so a small edge can be seen.
                    Positioned(
                      left: c.maxWidth / 2 - 1,
                      top: 0,
                      bottom: 0,
                      width: 2,
                      child: const ColoredBox(color: Color(0xFFB9763F)),
                    ),
                    if (loading && cp == null)
                      const Positioned.fill(
                        child: LinearProgressIndicator(
                          backgroundColor: Colors.transparent,
                        ),
                      ),
                  ],
                ),
          ),
        ),
      ),
    );
  }
}

String clockText(int milliseconds) {
  final ms = max(0, milliseconds);
  if (ms < 20000) {
    // Tenths matter now; round down so the clock never shows time that is gone.
    return '0:${(ms ~/ 1000).toString().padLeft(2, '0')}.${ms % 1000 ~/ 100}';
  }
  final s = (ms / 1000).ceil();
  return s >= 3600
      ? '${s ~/ 3600}:${(s ~/ 60 % 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}'
      : '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

class PlayerStrip extends StatelessWidget {
  final String name;
  final bool white, active;
  final String? status, fen;

  /// Rebuilt on its own while a clock runs, so the board is left alone.
  final Widget? clock;
  final double height;
  const PlayerStrip({
    super.key,
    required this.name,
    required this.white,
    this.active = false,
    this.status,
    this.fen,
    this.clock,
    this.height = 40,
  });
  @override
  Widget build(BuildContext context) {
    final balance = fen == null ? null : materialBalance(fen!);
    final won =
        balance == null
            ? const <String>[]
            : (white ? balance.white : balance.black);
    final lead = balance == null ? 0 : (white ? balance.lead : -balance.lead);
    return SizedBox(
      height: height,
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: white ? Colors.white : const Color(0xFF1D2420),
              shape: BoxShape.circle,
              border: Border.all(color: active ? forest : muted, width: 1.5),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      height: 1.2,
                      color: ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (won.isNotEmpty)
                  Container(
                    // Black pieces need something behind them in the dark.
                    decoration:
                        palette.brightness == Brightness.dark
                            ? BoxDecoration(
                              color: const Color(0xFF7D9682),
                              borderRadius: BorderRadius.circular(4),
                            )
                            : null,
                    padding: const EdgeInsets.fromLTRB(1, 0, 6, 0),
                    child: Row(
                      children: [
                        for (final piece in won.take(8))
                          SizedBox(
                            width: 11,
                            height: 19,
                            child: OverflowBox(
                              minWidth: 0,
                              minHeight: 0,
                              maxWidth: 17,
                              maxHeight: 17,
                              alignment: Alignment.centerLeft,
                              child: PieceImage(piece: piece, size: 17),
                            ),
                          ),
                      ],
                    ),
                  ),
                if (lead > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Text(
                      '+$lead',
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ),
              ],
            ),
          ),
          if (status != null)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(
                status!,
                style: TextStyle(fontSize: 12, color: active ? forest : muted),
              ),
            ),
          if (clock != null)
            Padding(padding: const EdgeInsets.only(left: 10), child: clock!),
        ],
      ),
    );
  }
}

/// One line of moves for screens with no room for the table.
class MoveStrip extends StatefulWidget {
  final GameRecord record;
  final int cursor;
  final ValueChanged<int> onSelect;
  const MoveStrip({
    super.key,
    required this.record,
    required this.cursor,
    required this.onSelect,
  });
  @override
  State<MoveStrip> createState() => _MoveStripState();
}

class _MoveStripState extends State<MoveStrip> {
  final _current = GlobalKey();
  @override
  void initState() {
    super.initState();
    _show();
  }

  @override
  void didUpdateWidget(covariant MoveStrip old) {
    super.didUpdateWidget(old);
    _show();
  }

  void _show() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final context = _current.currentContext;
    if (context != null && context.mounted) {
      // Only this strip moves, not the page it is in.
      final box = context.findRenderObject();
      if (box == null) return;
      Scrollable.of(context).position.ensureVisible(
        box,
        alignment: .8,
        duration: const Duration(milliseconds: 150),
      );
    }
  });

  @override
  Widget build(BuildContext context) {
    final fields = widget.record.startFen.split(' ');
    final offset = fields[1] == 'b' ? 1 : 0, first = int.parse(fields[5]);
    final sans = widget.record.sans;
    return SizedBox(
      height: 36,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            for (var i = 0; i < sans.length; i++) ...[
              if (i == 0 || (i + offset).isEven)
                Text(
                  '${first + (i + offset) ~/ 2}.${(i + offset).isEven ? '' : '..'}',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
              InkWell(
                key: i + 1 == widget.cursor ? _current : null,
                onTap: () => widget.onSelect(i + 1),
                child: Container(
                  height: 36,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  color: i + 1 == widget.cursor ? sage : null,
                  child: Text(
                    sans[i],
                    style: TextStyle(
                      fontSize: 13,
                      color: ink,
                      fontWeight:
                          i + 1 == widget.cursor
                              ? FontWeight.w700
                              : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class MoveTable extends StatefulWidget {
  final GameRecord record;
  final int cursor;
  final ValueChanged<int> onSelect;
  final String? filter;
  final bool? filterWhite;
  final bool showPlayers;
  const MoveTable({
    super.key,
    required this.record,
    required this.cursor,
    required this.onSelect,
    this.filter,
    this.filterWhite,
    this.showPlayers = true,
  });
  @override
  State<MoveTable> createState() => _MoveTableState();
}

class _MoveTableState extends State<MoveTable> {
  final controller = ScrollController();
  List<int> _rows = [];
  double _rowHeight = 44;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MoveTable old) {
    super.didUpdateWidget(old);
    if (old.cursor != widget.cursor ||
        old.filter != widget.filter ||
        old.filterWhite != widget.filterWhite ||
        old.record.id != widget.record.id) {
      _scroll();
    }
  }

  @override
  void initState() {
    super.initState();
    _scroll();
  }

  void _scroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !controller.hasClients || _rows.isEmpty) return;
      final row =
          (max(0, widget.cursor - 1) +
              (widget.record.startFen.split(' ')[1] == 'b' ? 1 : 0)) ~/
          2;
      final index = _rows.indexOf(row);
      if (index < 0) return;
      final offset = index * _rowHeight;
      final view = controller.position.viewportDimension;
      // Engine updates never pull a manually scrolled list back to the cursor.
      // Navigation scrolls only when the newly selected row is off screen.
      if (offset < controller.offset ||
          offset + _rowHeight > controller.offset + view) {
        controller.animateTo(
          (offset - (view - _rowHeight) / 2).clamp(
            0,
            controller.position.maxScrollExtent,
          ),
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final record = widget.record, sans = record.sans;
    final offset = record.startFen.split(' ')[1] == 'b' ? 1 : 0,
        firstNumber = int.parse(record.startFen.split(' ')[5]);
    final reviews = {for (final r in record.reviews) r.ply: r};
    _rowHeight = 44 * max(1.0, MediaQuery.textScalerOf(context).scale(1));
    bool matches(int i) =>
        i >= 0 &&
        i < sans.length &&
        (widget.filter == null ||
            reviews[i]?.matches(widget.filter!) == true) &&
        (widget.filterWhite == null ||
            widget.filterWhite == ((i + offset) % 2 == 0));
    _rows = [
      for (var row = 0; row < (sans.length + offset + 1) ~/ 2; row++)
        if (matches(row * 2 - offset) || matches(row * 2 + 1 - offset)) row,
    ];
    Widget cell(int i) {
      if (i < 0 || i >= sans.length) return const Expanded(child: SizedBox());
      final review = reviews[i], selected = widget.cursor == i + 1;
      return Expanded(
        child: Semantics(
          selected: selected,
          label:
              '${(i + offset) % 2 == 0 ? 'White' : 'Black'} ${firstNumber + (i + offset) ~/ 2}. ${sans[i]}${review == null ? '' : ', ${review.label}'}',
          child: Material(
            color: selected ? sage : Colors.transparent,
            child: InkWell(
              key: ValueKey('move-ply-${i + 1}'),
              onTap: () => widget.onSelect(i + 1),
              child: Container(
                height: _rowHeight,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(
                      color: selected ? forest : Colors.transparent,
                      width: 3,
                    ),
                  ),
                ),
                child: Opacity(
                  opacity: matches(i) ? 1 : .38,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          sans[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      if (review?.trick != null)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Tooltip(
                            message: 'Tricky',
                            child: Text(
                              '!?',
                              style: TextStyle(
                                color: reviewColor('Tricky'),
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                      if (review != null)
                        Tooltip(
                          message: review.label,
                          child:
                              review.label == 'Book'
                                  ? Icon(
                                    Icons.menu_book_outlined,
                                    size: 15,
                                    color: reviewColor('Book'),
                                  )
                                  : Text(
                                    reviewSymbols[review.label] ?? '',
                                    style: TextStyle(
                                      color: reviewColor(review.label),
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                                  ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        if (widget.showPlayers)
          Container(
            height: 30,
            color: sage.withValues(alpha: .45),
            padding: const EdgeInsets.only(left: 34),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'White · ${record.whiteName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
                Expanded(
                  child: Text(
                    'Black · ${record.blackName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child:
              _rows.isEmpty
                  ? Center(
                    child: Text(
                      sans.isEmpty ? 'No moves yet' : 'No matching moves',
                      style: TextStyle(color: muted),
                    ),
                  )
                  : Scrollbar(
                    controller: controller,
                    thumbVisibility: true,
                    interactive: true,
                    thickness: 3,
                    radius: const Radius.circular(2),
                    child: ListView.builder(
                      key: const ValueKey('move-list'),
                      controller: controller,
                      padding: EdgeInsets.zero,
                      itemExtent: _rowHeight,
                      itemCount: _rows.length,
                      itemBuilder: (_, index) {
                        final row = _rows[index];
                        return ColoredBox(
                          color:
                              index.isEven
                                  ? surface.withValues(alpha: .6)
                                  : Colors.transparent,
                          child: Row(
                            children: [
                              SizedBox(
                                width: 34,
                                child: Text(
                                  '${firstNumber + row}.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: muted, fontSize: 12),
                                ),
                              ),
                              cell(row * 2 - offset),
                              cell(row * 2 + 1 - offset),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
        ),
      ],
    );
  }
}

class EvaluationGraph extends StatelessWidget {
  final List<double?> points;
  final int cursor;
  final ValueChanged<int> onSelect;
  const EvaluationGraph({
    super.key,
    required this.points,
    required this.cursor,
    required this.onSelect,
  });
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) {
      void select(Offset p) => onSelect(
        (p.dx / c.maxWidth * max(1, points.length - 1)).round().clamp(
          0,
          points.length - 1,
        ),
      );
      return Semantics(
        label: 'Evaluation graph. Drag to choose a move.',
        child: Listener(
          onPointerSignal: (event) {
            if (event is PointerScrollEvent) {
              onSelect(
                (cursor + (event.scrollDelta.dy > 0 ? 1 : -1)).clamp(
                  0,
                  points.length - 1,
                ),
              );
            }
          },
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => select(d.localPosition),
              onHorizontalDragStart: (d) => select(d.localPosition),
              onHorizontalDragUpdate: (d) => select(d.localPosition),
              child: CustomPaint(
                painter: _GraphPainter(points, cursor),
                size: Size.infinite,
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _GraphPainter extends CustomPainter {
  final List<double?> points;
  final int cursor;
  _GraphPainter(this.points, this.cursor);
  @override
  void paint(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = surface);
    for (final v in [.25, .5, .75]) {
      c.drawLine(
        Offset(0, s.height * v),
        Offset(s.width, s.height * v),
        Paint()
          ..color = line
          ..strokeWidth = 1,
      );
    }
    final path = Path();
    var started = false;
    for (var i = 0; i < points.length; i++) {
      if (points[i] == null) {
        started = false;
        continue;
      }
      final x = i / max(1, points.length - 1) * s.width,
          y = 4 + (1 - points[i]! / 100) * (s.height - 8);
      if (!started) {
        path.moveTo(x, y);
        started = true;
      } else {
        path.lineTo(x, y);
      }
    }
    c.drawPath(
      path,
      Paint()
        ..color = forest
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final x = cursor / max(1, points.length - 1) * s.width;
    c.drawLine(
      Offset(x, 0),
      Offset(x, s.height),
      Paint()
        ..color = rust
        ..strokeWidth = 1,
    );
    if (cursor < points.length && points[cursor] != null) {
      c.drawCircle(
        Offset(x, 4 + (1 - points[cursor]! / 100) * (s.height - 8)),
        4,
        Paint()..color = rust,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GraphPainter old) => true;
}
