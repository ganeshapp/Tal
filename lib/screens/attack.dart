import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/chess.dart';
import '../core/device.dart';
import '../core/engine.dart';
import '../core/pressure.dart';
import '../core/store.dart';
import '../core/tal_positions.dart';
import '../theme.dart';
import '../widgets/chess_board.dart';
import '../widgets/chess_controls.dart';
import '../widgets/pressure_card.dart';
import 'game.dart';
import 'puzzles.dart';

/// Positions with a sacrifice in them that are still a fight afterwards.
List<Puzzle> attackPositions(AppStore store) =>
    store.puzzles
        .where(
          (p) =>
              p.themes.contains('sacrifice') &&
              !p.themes.contains('endgame') &&
              !p.themes.contains('mateIn1') &&
              (p.rating - store.rating).abs() <= 400,
        )
        .toList();

class AttackHub extends StatefulWidget {
  final AppStore store;
  final EngineService engines;
  const AttackHub({super.key, required this.store, required this.engines});
  @override
  State<AttackHub> createState() => _AttackHubState();
}

class _AttackHubState extends State<AttackHub> {
  List<TalPosition> positions = const [];
  bool listed = false;
  AppStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    TalPosition.load().then((all) {
      if (mounted) setState(() => positions = all);
    });
  }

  void _open(int index) => Navigator.push(
    context,
    MaterialPageRoute(
      builder:
          (_) => TalDecisionScreen(
            store: store,
            engines: widget.engines,
            positions: positions,
            index: index,
          ),
    ),
  );

  void _attack() {
    final choices = attackPositions(store);
    if (choices.isEmpty) return;
    final start = choices[Random().nextInt(choices.length)].start();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => GameScreen(
              store: store,
              engines: widget.engines,
              practice: true,
              lesson:
                  'There is a sacrifice in this position. Find it, or attack in your own way, and win the game.',
              record: GameRecord(
                id: DateTime.now().microsecondsSinceEpoch.toString(),
                startFen: start.fen,
                date: DateTime.now().toIso8601String(),
                title: 'Maia ${store.rating}',
                rating: store.rating,
                humanWhite: start.whiteTurn,
                opening: 'Attack lab',
              ),
            ),
      ),
    );
  }

  Widget _heading(String text) => Text(
    text,
    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
  );
  Widget _note(String text) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 12),
    child: Text(
      text,
      style: TextStyle(fontSize: 13, height: 1.45, color: muted),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final seen = store.decisions;
      final found = positions.where((p) => seen[p.id] == true).length;
      final next = positions.indexWhere((p) => !seen.containsKey(p.id));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _heading('Tal’s decisions'),
          _note(
            '${positions.length} moments from Tal’s own games. Find the move, then see what Stockfish thinks of it and how often people miss the defense.'
            '${seen.isEmpty ? '' : '\nSeen ${positions.where((p) => seen.containsKey(p.id)).length} · Found $found'}',
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: positions.isEmpty ? null : () => _open(max(0, next)),
                icon: const Icon(Icons.play_arrow),
                label: Text(
                  next < 0 && positions.isNotEmpty
                      ? 'Start again'
                      : seen.isEmpty
                      ? 'Start'
                      : 'Continue',
                ),
              ),
              OutlinedButton(
                onPressed: () => setState(() => listed = !listed),
                child: Text(listed ? 'Hide the list' : 'All positions'),
              ),
            ],
          ),
          if (listed)
            for (final (i, p) in positions.indexed)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                minTileHeight: 48,
                leading: Icon(
                  switch (seen[p.id]) {
                    true => Icons.check_rounded,
                    false => Icons.close_rounded,
                    null => Icons.circle_outlined,
                  },
                  color: switch (seen[p.id]) {
                    true => good,
                    false => bad,
                    null => line,
                  },
                ),
                title: Text(p.players, style: const TextStyle(fontSize: 15)),
                subtitle: Text(p.event, style: TextStyle(color: muted)),
                onTap: () => _open(i),
              ),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 12),
          _heading('Attack lab'),
          _note(
            'You get a position with a sacrifice in it, and Maia ${store.rating} defends. Nobody checks your moves: win the game.',
          ),
          OutlinedButton.icon(
            onPressed: widget.engines.nativeSupported ? _attack : null,
            icon: const Icon(Icons.bolt),
            label: const Text('Start an attack'),
          ),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 12),
          _heading('Attacking puzzles'),
          _note('Rated, like your other puzzles.'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final theme in const [
                'sacrifice',
                'queenSacrifice',
                'kingsideAttack',
                'exposedKing',
                'doubleCheck',
                'quietMove',
              ])
                ActionChip(
                  label: Text(puzzleThemeName(theme)),
                  onPressed:
                      () => openPuzzle(
                        context,
                        store,
                        engines: widget.engines,
                        theme: theme,
                      ),
                ),
            ],
          ),
        ],
      );
    },
  );
}

class TalDecisionScreen extends StatefulWidget {
  final AppStore store;
  final EngineService engines;
  final List<TalPosition> positions;
  final int index;
  const TalDecisionScreen({
    super.key,
    required this.store,
    required this.engines,
    required this.positions,
    this.index = 0,
  });
  @override
  State<TalDecisionScreen> createState() => _TalDecisionScreenState();
}

class _TalDecisionScreenState extends State<TalDecisionScreen> {
  static const allowed = 3;
  late int index = widget.index;
  late TalPosition item;
  late GameRecord game;
  late int cursor;
  final tries = <String>[];
  String? wrong;
  bool revealed = false, found = false;
  int version = 0;
  Timer? timer;
  Evaluation? tal, mine;
  Pressure? pressure;
  bool measuring = false;
  String? failure;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    version++;
    timer?.cancel();
    super.dispose();
  }

  void _load() {
    version++;
    timer?.cancel();
    item = widget.positions[index];
    game = item.record(rating: widget.store.rating);
    cursor = item.ply;
    tries.clear();
    wrong = failure = null;
    revealed = found = measuring = false;
    tal = mine = null;
    pressure = null;
  }

  String _san(String move) => game.boardAt(item.ply).san(move);

  void _move(String move) {
    if (revealed || wrong != null) return;
    if (move == item.move) {
      _reveal(true);
      return;
    }
    tries.add(move);
    setState(() => wrong = move);
    Device.play(Sound.wrong);
    Device.thud();
    final token = version;
    timer = Timer(const Duration(milliseconds: 800), () {
      if (!mounted || token != version) return;
      if (tries.length >= allowed) {
        _reveal(false);
      } else {
        setState(() => wrong = null);
      }
    });
  }

  void _reveal(bool success) {
    timer?.cancel();
    wrong = null;
    revealed = true;
    found = success;
    cursor = item.ply + 1;
    final seen = widget.store.decisions;
    seen[item.id] = success || (seen[item.id] ?? false);
    widget.store.save();
    Device.play(
      success
          ? Sound.right
          : _san(item.move).contains('x')
          ? Sound.capture
          : Sound.move,
    );
    Device.tick();
    setState(() {});
    _measure();
  }

  Future<void> _measure() async {
    if (!widget.engines.nativeSupported) return;
    final token = version;
    final after = item.record(plies: item.ply + 1, rating: widget.store.rating);
    setState(() {
      measuring = true;
      failure = null;
    });
    try {
      final value = await widget.engines.evaluate(after, depth: 16, lines: 1);
      if (!mounted || token != version) return;
      setState(() => tal = value);
      if (tries.isNotEmpty) {
        final other = item.record(plies: item.ply)..moves.add(tries.last);
        final value = await widget.engines.evaluate(other, depth: 16, lines: 1);
        if (!mounted || token != version) return;
        setState(() => mine = value);
      }
      final result = await measurePressure(
        widget.engines,
        after,
        rating: widget.store.rating,
      );
      if (!mounted || token != version) return;
      setState(() => pressure = result);
    } catch (_) {
      if (mounted && token == version) {
        setState(() => failure = 'The engines did not answer.');
      }
    } finally {
      if (mounted && token == version) setState(() => measuring = false);
    }
  }

  void _step(int ply) {
    if (!revealed) return;
    final target = ply.clamp(0, item.moves.length);
    if (target == cursor) return;
    if (target == cursor + 1) {
      Device.play(
        game.sans[target - 1].contains('x') ? Sound.capture : Sound.move,
      );
    }
    setState(() => cursor = target);
  }

  void _next() => setState(() {
    index = (index + 1) % widget.positions.length;
    _load();
  });

  void _playOut() {
    final start = game.boardAt(item.ply + 1);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => GameScreen(
              store: widget.store,
              engines: widget.engines,
              practice: true,
              lesson:
                  'You have Tal’s side after ${item.numbered(_san(item.move))}. Make it work.',
              record: GameRecord(
                id: DateTime.now().microsecondsSinceEpoch.toString(),
                startFen: start.fen,
                date: DateTime.now().toIso8601String(),
                title: 'Maia ${widget.store.rating}',
                rating: widget.store.rating,
                humanWhite: item.talWhite,
                opening: item.players,
              ),
            ),
      ),
    );
  }

  KeyEventResult _key(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent || !revealed) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        _step(cursor - 1);
      case LogicalKeyboardKey.arrowRight:
        _step(cursor + 1);
      case LogicalKeyboardKey.enter:
        _next();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // --- Layout -------------------------------------------------------------

  /// A score from Tal's side, in pawns.
  String _score(Evaluation e) {
    final sign = item.talWhite ? 1 : -1;
    if (e.mate != null) {
      return e.cp * sign > 0 ? 'forced mate' : 'getting mated';
    }
    final pawns = e.cp * sign / 100;
    return '${pawns < 0 ? '−' : '+'}${pawns.abs().toStringAsFixed(1)}';
  }

  String _judgement(Evaluation e) {
    final sign = item.talWhite ? 1 : -1;
    final chances = winningChances(sign * e.cp);
    return chances >= 65
        ? 'It simply works.'
        : chances >= 45
        ? 'About level against the best defense.'
        : 'The best defense is good enough. ${item.opponent} had to find it at the board.';
  }

  Widget _head() {
    final left = allowed - tries.length;
    final (IconData? icon, Color color, String title, String detail) =
        wrong != null
            ? (
              Icons.close_rounded,
              bad,
              'Tal played something else',
              left > 0
                  ? '$left ${left == 1 ? 'try' : 'tries'} left.'
                  : 'Here it comes.',
            )
            : revealed
            ? (
              found ? Icons.check_rounded : Icons.menu_book_outlined,
              found ? good : rust,
              item.numbered(_san(item.move)),
              found ? 'You found Tal’s move.' : 'This is what Tal played.',
            )
            : (
              null,
              muted,
              'What would you play?',
              '${item.talWhite ? 'White' : 'Black'} to move, with Tal’s pieces.${tries.isEmpty ? '' : ' $left ${left == 1 ? 'try' : 'tries'} left.'}',
            );
    return Container(
      key: const ValueKey('tal-feedback'),
      padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
      decoration: BoxDecoration(
        color:
            icon == null
                ? sage.withValues(alpha: .6)
                : color.withValues(alpha: .16),
        border: Border(left: BorderSide(color: color, width: 4)),
      ),
      child: Semantics(
        liveRegion: true,
        child: Row(
          children: [
            if (icon == null)
              PieceImage(piece: item.talWhite ? 'K' : 'k', size: 40)
            else
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                child: Icon(icon, color: paper, size: 26),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 18,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                      color: icon == null ? ink : color,
                    ),
                  ),
                  Text(
                    detail,
                    style: TextStyle(fontSize: 13, height: 1.35, color: ink),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _verdict() {
    final title = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: ink,
    );
    final body = TextStyle(fontSize: 13, height: 1.45, color: ink);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          item.note,
          style: TextStyle(fontSize: 14, height: 1.5, color: ink),
        ),
        const SizedBox(height: 16),
        if (tal != null) ...[
          Text('Stockfish', style: title),
          const SizedBox(height: 2),
          Text(
            '${_san(item.move)}: ${_score(tal!)}. ${_judgement(tal!)}',
            style: body,
          ),
          if (mine != null)
            Text('Your ${_san(tries.last)}: ${_score(mine!)}.', style: body),
          const SizedBox(height: 14),
        ],
        if (pressure != null) ...[
          Text('The defense', style: title),
          const SizedBox(height: 4),
          PressureCard(
            pressure: pressure!,
            position: game.boardAt(item.ply + 1),
          ),
          const SizedBox(height: 14),
        ],
        if (measuring)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: forest,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  tal == null ? 'Stockfish is looking…' : 'Asking Maia…',
                  style: TextStyle(fontSize: 13, color: muted),
                ),
              ],
            ),
          )
        else if (failure != null)
          Row(
            children: [
              Expanded(child: Text(failure!, style: body)),
              TextButton(onPressed: _measure, child: const Text('Try again')),
            ],
          ),
      ],
    );
  }

  Widget _panel() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _head(),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          '${item.white} – ${item.black}\n${item.event}, ${item.year}',
          style: TextStyle(fontSize: 13, height: 1.45, color: muted),
        ),
      ),
      if (revealed) ...[
        _verdict(),
        MoveStrip(record: game, cursor: cursor, onSelect: _step),
        const SizedBox(height: 12),
      ],
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (revealed) ...[
            FilledButton(onPressed: _next, child: const Text('Next position')),
            if (widget.engines.nativeSupported)
              OutlinedButton(
                onPressed: _playOut,
                child: const Text('Play it out'),
              ),
          ] else
            OutlinedButton(
              onPressed: wrong != null ? null : () => _reveal(false),
              child: const Text('Show Tal’s move'),
            ),
        ],
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    var position = game.boardAt(cursor);
    var last = cursor > 0 ? item.moves[cursor - 1] : null;
    var marks = const <String, BoardMark>{};
    if (wrong != null) {
      position = position.copy()..play(wrong!);
      last = wrong;
      marks = {
        wrong!.substring(2, 4): const BoardMark(
          '×',
          Color(0xFFC0392F),
          wash: true,
        ),
      };
    } else if (revealed && found && cursor == item.ply + 1) {
      marks = {
        item.move.substring(2, 4): const BoardMark('✓', Color(0xFF3E7D3A)),
      };
    }
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 48,
        title: const Text(
          'Tal’s decisions',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Text(
                '${index + 1} of ${widget.positions.length}',
                style: TextStyle(fontSize: 14, color: muted),
              ),
            ),
          ),
        ],
      ),
      body: Focus(
        autofocus: true,
        onKeyEvent: _key,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth >= 720 && c.maxWidth > c.maxHeight * 1.05;
              final size =
                  min(
                    wide ? c.maxWidth - 24 - 24 - 340 : c.maxWidth,
                    max(140.0, c.maxHeight - (wide ? 24 : 220)),
                  ).toDouble();
              final board = SizedBox.square(
                dimension: size,
                child: ChessBoard(
                  position: position,
                  flipped: !item.talWhite,
                  playerWhite: item.talWhite,
                  interactive: !revealed && wrong == null,
                  lastMove: last,
                  marks: marks,
                  coordinates: widget.store.coordinates,
                  onMove: _move,
                ),
              );
              return wide
                  ? Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        board,
                        const SizedBox(width: 24),
                        SizedBox(
                          width: 340,
                          child: SingleChildScrollView(child: _panel()),
                        ),
                      ],
                    ),
                  )
                  : Column(
                    children: [
                      Center(child: board),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(12),
                          child: _panel(),
                        ),
                      ),
                    ],
                  );
            },
          ),
        ),
      ),
    );
  }
}
