import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/chess.dart';
import '../core/device.dart';
import '../core/engine.dart';
import '../core/store.dart';
import '../theme.dart';
import '../widgets/chess_board.dart';
import '../widgets/rating_chart.dart';
import 'game.dart';

void openPuzzle(
  BuildContext context,
  AppStore store, {
  EngineService? engines,
  String mode = 'standard',
  String? theme,
  int? offset,
  int minutes = 3,
  String? puzzleId,
}) {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder:
          (_) => PuzzleScreen(
            store: store,
            engines: engines,
            mode: mode,
            theme: theme ?? store.puzzleProgress.theme,
            offset: offset ?? store.puzzleProgress.offset,
            minutes: minutes,
            puzzleId: puzzleId,
          ),
    ),
  );
}

class PuzzleHub extends StatefulWidget {
  final AppStore store;
  final EngineService? engines;
  const PuzzleHub({super.key, required this.store, this.engines});
  @override
  State<PuzzleHub> createState() => _PuzzleHubState();
}

class _PuzzleHubState extends State<PuzzleHub> {
  int minutes = 3;

  String _today(PuzzleProgress p) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final played = p.attempts.where((a) => !a.date.isBefore(today)).toList();
    if (played.isEmpty) {
      return '${p.attempts.length} played in all${p.rating.provisional ? ' · Provisional rating' : ''}';
    }
    final change = played.fold(0, (sum, a) => sum + a.delta);
    return 'Today: ${played.length} played, ${played.where((a) => a.success).length} solved, ${PuzzleSessionStrip.signed(change)}';
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final p = widget.store.puzzleProgress;
      final target = puzzleTarget(p.rating.rating, p.offset);
      final count =
          widget.store.puzzles
              .where(
                (v) =>
                    (p.theme == 'mix' || v.themes.contains(p.theme)) &&
                    (v.rating - target).abs() <= 100 &&
                    !p.exposed.contains(v.id),
              )
              .length;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Puzzle rating  ${p.rating.label}',
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      _today(p),
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Puzzle dashboard',
                onPressed:
                    () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder:
                            (_) => PuzzleDashboard(
                              store: widget.store,
                              engines: widget.engines,
                            ),
                      ),
                    ),
                icon: const Icon(Icons.insights_outlined),
              ),
            ],
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () => _chooseTheme(context, widget.store),
            icon: const Icon(Icons.filter_list),
            label: Text(puzzleThemeName(p.theme)),
          ),
          const SizedBox(height: 16),
          const Text(
            'Difficulty',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final offset in [-200, -100, 0, 100, 200])
                ChoiceChip(
                  label: Text(
                    offset == 0
                        ? 'Your rating'
                        : '${offset > 0 ? '+' : ''}$offset',
                  ),
                  selected: p.offset == offset,
                  showCheckmark: false,
                  onSelected: (_) {
                    p.offset = offset;
                    widget.store.save();
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Target $target · Range ${max(400, target - 100)}–${min(3199, target + 100)} · $count unseen',
            style: TextStyle(color: muted, fontSize: 12),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed:
                count > 0
                    ? () => openPuzzle(
                      context,
                      widget.store,
                      engines: widget.engines,
                    )
                    : null,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Solve puzzles'),
          ),
          if (count == 0)
            Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'No unseen puzzles in this range. Change the theme or difficulty, or replay from your dashboard.',
                style: TextStyle(fontSize: 12, color: muted),
              ),
            ),
          const SizedBox(height: 28),
          const Divider(),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Puzzle Storm',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                ),
              ),
              for (final m in [3, 5])
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: ChoiceChip(
                    label: Text('$m min'),
                    selected: minutes == m,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => minutes = m),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Progressively harder · Best: ${p.stormBests[minutes] ?? 0}',
            style: TextStyle(color: muted, fontSize: 12),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed:
                () => openPuzzle(
                  context,
                  widget.store,
                  mode: 'storm',
                  theme: 'mix',
                  minutes: minutes,
                ),
            icon: const Icon(Icons.bolt),
            label: const Text('Start Storm'),
          ),
          const SizedBox(height: 20),
          const Text(
            'Puzzle Streak',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(
            'Until the first mistake · Best: ${p.streakBest}',
            style: TextStyle(color: muted, fontSize: 12),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed:
                () => openPuzzle(
                  context,
                  widget.store,
                  mode: 'streak',
                  theme: 'mix',
                ),
            icon: const Icon(Icons.all_inclusive),
            label: const Text('Start Streak'),
          ),
          const SizedBox(height: 12),
          Text(
            'Storm, Streak and replays do not change your puzzle rating.',
            style: TextStyle(color: muted, fontSize: 12),
          ),
        ],
      );
    },
  );
}

Future<void> _chooseTheme(BuildContext context, AppStore store) async {
  final counts = <String, int>{};
  for (final p in store.puzzles) {
    for (final t in p.themes) {
      counts[t] = (counts[t] ?? 0) + 1;
    }
  }
  final keys =
      counts.keys.toList()
        ..sort((a, b) => puzzleThemeName(a).compareTo(puzzleThemeName(b)));
  var query = '';
  final theme = await showDialog<String>(
    context: context,
    builder:
        (context) => StatefulBuilder(
          builder:
              (context, setState) => AlertDialog(
                title: const Text('Puzzle themes'),
                content: SizedBox(
                  width: 440,
                  height: 440,
                  child: Column(
                    children: [
                      TextField(
                        autofocus: true,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          hintText: 'Search themes',
                        ),
                        onChanged:
                            (v) => setState(() => query = v.toLowerCase()),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: ListView(
                          children: [
                            ListTile(
                              title: const Text('Mixed puzzles'),
                              trailing: Text('${store.puzzles.length}'),
                              onTap: () => Navigator.pop(context, 'mix'),
                            ),
                            for (final t in keys.where(
                              (t) => puzzleThemeName(
                                t,
                              ).toLowerCase().contains(query),
                            ))
                              ListTile(
                                dense: true,
                                title: Text(puzzleThemeName(t)),
                                trailing: Text('${counts[t]}'),
                                onTap: () => Navigator.pop(context, t),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
        ),
  );
  if (theme != null) {
    store.puzzleProgress.theme = theme;
    await store.save();
  }
}

class PuzzleScreen extends StatefulWidget {
  final AppStore store;

  /// Needed only to play a solved position on against Maia.
  final EngineService? engines;
  final String mode, theme;
  final int offset, minutes;
  final String? puzzleId;
  final DateTime Function()? clock;
  const PuzzleScreen({
    super.key,
    required this.store,
    this.engines,
    this.mode = 'standard',
    this.theme = 'mix',
    this.offset = 0,
    this.minutes = 3,
    this.puzzleId,
    this.clock,
  });
  @override
  State<PuzzleScreen> createState() => _PuzzleScreenState();
}

enum _Feedback { none, wrong, right, solved, late, assisted }

class _PuzzleScreenState extends State<PuzzleScreen> {
  DateTime _now() => widget.clock?.call() ?? DateTime.now();
  final used = <String>{};

  /// This run of Storm or Streak, for its tick and cross strip.
  final run = <PuzzleAttempt>[];
  Puzzle? puzzle;
  ChessPosition? pos;
  PuzzleAttempt? attempt;
  final Stopwatch elapsed = Stopwatch();
  int step = 1, score = 0, seconds = 0, version = 0, solutionPly = 0;
  bool busy = false,
      solved = false,
      ended = false,
      revealed = false,
      firstExposure = false,
      started = false,
      solverWhite = true;
  _Feedback feedback = _Feedback.none;
  String? hint, lastMove;
  Map<String, BoardMark> marks = const {};
  DateTime? deadline;
  Timer? timer, transition;
  Completer<bool>? pendingTransition;

  /// Waits, or returns false as soon as something else takes over.
  Future<bool> _pause(int milliseconds) {
    _cancelTransition();
    final done = Completer<bool>();
    pendingTransition = done;
    transition = Timer(Duration(milliseconds: milliseconds), () {
      if (!done.isCompleted) done.complete(true);
    });
    return done.future;
  }

  void _cancelTransition() {
    transition?.cancel();
    if (pendingTransition != null && !pendingTransition!.isCompleted) {
      pendingTransition!.complete(false);
    }
  }

  bool get timed => widget.mode == 'storm';
  bool get speed => timed || widget.mode == 'streak';
  bool get done => solved || revealed || ended;
  PuzzleProgress get progress => widget.store.puzzleProgress;
  @override
  void initState() {
    super.initState();
    seconds = widget.minutes * 60;
    if (!timed) {
      started = true;
      _load();
    }
  }

  void _load() {
    version++;
    final target =
        speed
            ? speedPuzzleTarget(score)
            : puzzleTarget(progress.rating.rating, widget.offset);
    final explicit = widget.puzzleId;
    puzzle =
        explicit != null && used.isEmpty
            ? widget.store.puzzles.where((p) => p.id == explicit).firstOrNull
            : selectPuzzle(
              widget.store.puzzles,
              target: target,
              theme: speed ? 'mix' : widget.theme,
              exclude: {
                ...used,
                if (!speed && widget.mode != 'replay') ...progress.exposed,
              },
            );
    if (puzzle == null) {
      if (speed) {
        _end();
      }
      return;
    }
    used.add(puzzle!.id);
    firstExposure = !progress.exposed.contains(puzzle!.id);
    progress.exposed.add(puzzle!.id);
    scheduleMicrotask(widget.store.save);
    pos = ChessPosition(fen: puzzle!.fen);
    solverWhite = !pos!.whiteTurn;
    step = 0;
    solved = false;
    revealed = false;
    attempt = null;
    feedback = _Feedback.none;
    hint = null;
    marks = const {};
    lastMove = null;
    solutionPly = 1;
    _introduce();
  }

  /// Shows the position first, then the opponent's move that sets it up.
  Future<void> _introduce() async {
    final token = version;
    busy = true;
    if (!await _pause(speed ? 220 : 450)) return;
    if (!mounted || token != version || ended || _expired()) return;
    setState(() {
      _play(puzzle!.moves.first);
      busy = false;
    });
    elapsed
      ..reset()
      ..start();
  }

  void _play(String move) {
    final capture = pos!.san(move).contains('x');
    pos!.play(move);
    lastMove = move;
    step++;
    Device.play(capture ? Sound.capture : Sound.move);
  }

  void _startStorm() {
    deadline = _now().add(Duration(minutes: widget.minutes));
    started = true;
    _load();
    setState(() {});
    timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted || ended) return;
      final remaining = max(
        0,
        (deadline!.difference(_now()).inMilliseconds / 1000).ceil(),
      );
      if (remaining == 0) {
        _end();
      } else if (seconds != remaining) {
        if (remaining == 10) Device.play(Sound.lowTime);
        setState(() => seconds = remaining);
      }
    });
  }

  bool _expired() {
    if (timed && deadline != null && !_now().isBefore(deadline!)) {
      _end();
      return true;
    }
    return false;
  }

  void _record(bool success, {bool assisted = false}) {
    if (attempt != null || puzzle == null) return;
    attempt = progress.record(
      puzzle!,
      success: success,
      assisted: assisted,
      mode: widget.mode,
      firstExposure: firstExposure,
      elapsed: elapsed.elapsed,
    );
    run.add(attempt!);
    if (attempt!.success) widget.store.solved.add(puzzle!.id);
    widget.store.save();
  }

  Future<void> _move(String move) async {
    if (busy || done || puzzle == null || _expired()) return;
    final candidate = pos!.copy();
    if (!candidate.play(move)) return;
    final mate = candidate.checkmate;
    if (move != puzzle!.moves[step] && !mate) {
      await _wrong(move, candidate);
      return;
    }
    hint = null;
    _play(move);
    marks = {move.substring(2, 4): const BoardMark('✓', Color(0xFF3E7D3A))};
    Device.tick();
    if (mate || step >= puzzle!.moves.length) {
      _solved();
      return;
    }
    feedback = _Feedback.right;
    busy = true;
    setState(() {});
    final token = version;
    if (!await _pause(speed ? 220 : 420)) return;
    if (!mounted || token != version || ended || _expired()) return;
    marks = const {};
    _play(puzzle!.moves[step]);
    busy = false;
    if (step >= puzzle!.moves.length) {
      _solved();
    } else {
      setState(() {});
    }
  }

  /// The wrong move is played on the board and marked, then taken back.
  Future<void> _wrong(String move, ChessPosition after) async {
    _record(false);
    final before = pos!, previous = lastMove;
    pos = after;
    lastMove = move;
    hint = null;
    feedback = _Feedback.wrong;
    marks = {
      move.substring(2, 4): const BoardMark('×', Color(0xFFC0392F), wash: true),
    };
    Device.play(Sound.wrong);
    Device.thud();
    if (widget.mode == 'streak') {
      _end();
      return;
    }
    if (timed) {
      deadline = deadline!.subtract(const Duration(seconds: 5));
      if (_expired()) return;
    }
    busy = true;
    setState(() {});
    final token = version;
    if (!await _pause(timed ? 600 : 800)) return;
    if (!mounted || token != version || ended) return;
    if (timed) {
      setState(_load);
      return;
    }
    setState(() {
      pos = before;
      lastMove = previous;
      marks = const {};
      busy = false;
    });
  }

  void _solved() {
    _record(true);
    elapsed.stop();
    solved = true;
    busy = false;
    feedback = attempt!.success ? _Feedback.solved : _Feedback.late;
    Device.play(Sound.right);
    if (attempt!.success) score++;
    setState(() {});
    if (speed) {
      final token = version;
      _pause(500).then((_) {
        if (mounted && token == version && !ended && !_expired()) {
          setState(_load);
        }
      });
    }
  }

  void _end() {
    if (ended) return;
    version++;
    timer?.cancel();
    _cancelTransition();
    elapsed.stop();
    ended = true;
    busy = false;
    if (timed) {
      seconds = max(
        0,
        deadline == null
            ? seconds
            : (deadline!.difference(_now()).inMilliseconds / 1000).ceil(),
      );
      progress.stormBests[widget.minutes] = max(
        progress.stormBests[widget.minutes] ?? 0,
        score,
      );
      if (feedback != _Feedback.wrong) Device.play(Sound.draw);
    } else {
      progress.streakBest = max(progress.streakBest, score);
    }
    widget.store.save();
    if (mounted) setState(() {});
  }

  void _hint() {
    _record(false, assisted: true);
    setState(() {
      hint = puzzle!.moves[step].substring(0, 2);
      feedback = _Feedback.assisted;
    });
  }

  void _solution() {
    _record(false, assisted: true);
    version++;
    _cancelTransition();
    busy = false;
    revealed = true;
    _showSolution(ended ? 1 : max(1, step));
  }

  void _showSolution(int ply) {
    final forward = ply == solutionPly + 1;
    solutionPly = ply.clamp(1, puzzle!.moves.length);
    pos = ChessPosition(fen: puzzle!.fen);
    var capture = false;
    for (final m in puzzle!.moves.take(solutionPly)) {
      capture = pos!.san(m).contains('x');
      pos!.play(m);
    }
    lastMove = puzzle!.moves[solutionPly - 1];
    marks = const {};
    hint = null;
    if (forward) Device.play(capture ? Sound.capture : Sound.move);
    setState(() {});
  }

  void _next() => setState(_load);

  /// Plays the finished combination out, with the winning side.
  void _playOn() {
    final position = pos!.copy();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => GameScreen(
              store: widget.store,
              engines: widget.engines!,
              practice: true,
              lesson: 'The combination is over. Now win the game it leads to.',
              record: GameRecord(
                id: DateTime.now().microsecondsSinceEpoch.toString(),
                startFen: position.fen,
                date: DateTime.now().toIso8601String(),
                title: 'Maia ${widget.store.rating}',
                rating: widget.store.rating,
                humanWhite: solverWhite,
                opening: 'Puzzle played out',
              ),
            ),
      ),
    );
  }

  @override
  void dispose() {
    version++;
    timer?.cancel();
    _cancelTransition();
    elapsed.stop();
    super.dispose();
  }

  KeyEventResult _key(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent || speed) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (revealed && key == LogicalKeyboardKey.arrowRight) {
      if (solutionPly < puzzle!.moves.length) _showSolution(solutionPly + 1);
    } else if (revealed && key == LogicalKeyboardKey.arrowLeft) {
      if (solutionPly > 1) _showSolution(solutionPly - 1);
    } else if (solved &&
        (key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.space ||
            key == LogicalKeyboardKey.arrowRight)) {
      _next();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // --- Layout -------------------------------------------------------------

  Widget _feedbackPanel() {
    final a = attempt, side = solverWhite ? 'White' : 'Black';
    final delta =
        a != null && a.rated
            ? '${a.delta >= 0 ? '+' : '−'}${a.delta.abs()}'
            : null;
    final (IconData? icon, Color color, String title, String detail) = switch ((
      feedback,
      revealed,
    )) {
      (_, true) => (
        Icons.menu_book_outlined,
        muted,
        'Solution',
        'Step through the moves below.',
      ),
      (_Feedback.wrong, _) => (
        Icons.close_rounded,
        bad,
        'Not the move',
        timed
            ? 'Five seconds lost.'
            : widget.mode == 'streak'
            ? 'That ends the streak.'
            : 'Try something else, or see the solution.',
      ),
      (_Feedback.right, _) => (
        Icons.check_rounded,
        good,
        'Best move',
        'Keep going…',
      ),
      (_Feedback.solved, _) => (
        Icons.check_rounded,
        good,
        'Solved',
        a?.rated == true
            ? 'Puzzle rating ${progress.rating.label}'
            : 'Not rated: you have seen this puzzle before.',
      ),
      (_Feedback.late, _) => (
        Icons.check_rounded,
        muted,
        'Found it',
        'The first try is the one that counts.',
      ),
      (_Feedback.assisted, _) => (
        Icons.lightbulb_outline,
        rust,
        'Move the marked piece',
        'A hint counts as a miss for the rating.',
      ),
      _ => (null, muted, 'Your turn', 'Find the best move for $side.'),
    };
    return AnimatedContainer(
      key: const ValueKey('puzzle-feedback'),
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
      decoration: BoxDecoration(
        color:
            icon == null || color == muted
                ? sage.withValues(alpha: .6)
                : color.withValues(alpha: .16),
        border: Border(left: BorderSide(color: color, width: 4)),
      ),
      child: Semantics(
        liveRegion: true,
        child: Row(
          children: [
            if (icon == null)
              PieceImage(piece: solverWhite ? 'K' : 'k', size: 40)
            else
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                child: Icon(icon, color: paper, size: 28),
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
                      color: icon == null || color == muted ? ink : color,
                    ),
                  ),
                  Text(
                    detail,
                    style: TextStyle(fontSize: 13, height: 1.35, color: ink),
                  ),
                ],
              ),
            ),
            if (delta != null)
              TweenAnimationBuilder<double>(
                key: ValueKey(a!.id),
                tween: Tween(begin: .4, end: 1),
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutBack,
                builder:
                    (_, t, child) => Transform.scale(scale: t, child: child),
                child: Text(
                  delta,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: a.delta >= 0 ? good : bad,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _status() {
    final session = speed ? run : progress.session(DateTime.now());
    final a = attempt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ended) ...[
          Text(
            '${timed ? 'Storm' : 'Streak'} finished · $score solved',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
        ] else if (speed) ...[
          Row(
            children: [
              Text(
                '$score solved',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (timed)
                Text(
                  '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color:
                        feedback == _Feedback.wrong || seconds <= 10
                            ? bad
                            : ink,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
        ],
        if (!ended || feedback == _Feedback.wrong || revealed) _feedbackPanel(),
        const SizedBox(height: 12),
        PuzzleSessionStrip(
          attempts: session,
          ratings: speed,
          waiting: attempt == null && !done,
          onTap:
              speed && !ended
                  ? null
                  : (a) => openPuzzle(
                    context,
                    widget.store,
                    engines: widget.engines,
                    mode: 'replay',
                    puzzleId: a.id,
                  ),
        ),
        const SizedBox(height: 12),
        if (revealed) ...[
          Wrap(
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(
                tooltip: 'Previous solution move',
                onPressed:
                    solutionPly > 1
                        ? () => _showSolution(solutionPly - 1)
                        : null,
                icon: const Icon(Icons.chevron_left),
              ),
              ..._solutionButtons(),
              IconButton(
                tooltip: 'Next solution move',
                onPressed:
                    solutionPly < puzzle!.moves.length
                        ? () => _showSolution(solutionPly + 1)
                        : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (!speed && (solved || revealed))
              FilledButton(onPressed: _next, child: const Text('Next puzzle')),
            if (solved &&
                !speed &&
                !pos!.over &&
                widget.engines?.nativeSupported == true)
              OutlinedButton(
                onPressed: _playOn,
                child: const Text('Play on against Maia'),
              ),
            if (!speed && !solved && !revealed)
              OutlinedButton(
                onPressed: busy ? null : _hint,
                child: const Text('Hint'),
              ),
            if ((!speed || ended) && !revealed)
              OutlinedButton(
                onPressed: busy ? null : _solution,
                child: const Text('View solution'),
              ),
            if (!speed && a != null && !solved && !revealed)
              OutlinedButton(
                onPressed: busy ? null : _next,
                child: const Text('Skip'),
              ),
            if (ended)
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Done'),
              ),
          ],
        ),
        if (done || a != null) ...[
          const SizedBox(height: 12),
          Text(
            // The themes would give the move away while it is still open.
            [
              'Puzzle rated ${puzzle!.rating}',
              if (done)
                ...puzzle!.themes
                    .where(puzzleThemeNames.containsKey)
                    .map(puzzleThemeName)
                    .take(4),
            ].join(' · '),
            style: TextStyle(fontSize: 12, height: 1.4, color: muted),
          ),
        ] else if (!speed && !(firstExposure && widget.mode == 'standard'))
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              'You have seen this puzzle before, so it is not rated.',
              style: TextStyle(fontSize: 12, color: muted),
            ),
          ),
      ],
    );
  }

  List<Widget> _solutionButtons() {
    final position = ChessPosition(fen: puzzle!.fen);
    final buttons = <Widget>[];
    for (var i = 0; i < puzzle!.moves.length; i++) {
      final san = position.san(puzzle!.moves[i]);
      position.play(puzzle!.moves[i]);
      if (i == 0) continue;
      final ply = i + 1;
      buttons.add(
        ChoiceChip(
          label: Text(san),
          selected: solutionPly == ply,
          showCheckmark: false,
          onSelected: (_) => _showSolution(ply),
        ),
      );
    }
    return buttons;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      toolbarHeight: 48,
      title: Text(
        timed
            ? 'Storm · ${widget.minutes} min'
            : widget.mode == 'streak'
            ? 'Puzzle Streak'
            : puzzleThemeName(widget.theme),
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
      actions: [
        if (speed && started && !ended)
          TextButton(onPressed: _end, child: const Text('End run'))
        else if (!speed)
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Text(
                progress.rating.label,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    ),
    body:
        !started
            ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${widget.minutes} minutes',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Puzzles get harder as you solve.\nWrong move: −5 seconds.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _startStorm,
                    child: const Text('Start timer'),
                  ),
                ],
              ),
            )
            : puzzle == null
            ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      ended
                          ? 'Run complete · $score solved'
                          : 'No unseen puzzles in this rating range.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Choose another theme or difficulty in Practice.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Back to practice'),
                    ),
                  ],
                ),
              ),
            )
            : Focus(
              autofocus: true,
              onKeyEvent: _key,
              child: SafeArea(
                child: LayoutBuilder(
                  builder: (context, c) {
                    final wide =
                        c.maxWidth >= 720 && c.maxWidth > c.maxHeight * 1.05;
                    final size =
                        min(
                          wide ? c.maxWidth - 24 - 24 - 340 : c.maxWidth,
                          max(140.0, c.maxHeight - (wide ? 24 : 220)),
                        ).toDouble();
                    final board = SizedBox.square(
                      dimension: size,
                      child: ChessBoard(
                        position: pos!,
                        flipped: !solverWhite,
                        playerWhite: solverWhite,
                        interactive: !busy && !done,
                        lastMove: lastMove,
                        hint: hint,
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
                                child: SingleChildScrollView(child: _status()),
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
                                child: _status(),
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

/// Ticks and crosses for this sitting, with what each did to the rating.
class PuzzleSessionStrip extends StatelessWidget {
  final List<PuzzleAttempt> attempts;

  /// Shows puzzle ratings instead of rating changes, for unrated runs.
  final bool ratings, waiting;
  final ValueChanged<PuzzleAttempt>? onTap;
  const PuzzleSessionStrip({
    super.key,
    required this.attempts,
    this.ratings = false,
    this.waiting = false,
    this.onTap,
  });
  static String signed(int n) => n < 0 ? '−${-n}' : '+$n';
  @override
  Widget build(BuildContext context) {
    final solved = attempts.where((a) => a.success).length;
    final total = attempts.fold(0, (sum, a) => sum + a.delta);
    Widget cell(IconData icon, Color color, String text, VoidCallback? tap) =>
        InkWell(
          onTap: tap,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            width: 42,
            margin: const EdgeInsets.only(right: 4),
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(
              color: color.withValues(alpha: .15),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Column(
              children: [
                Icon(icon, size: 19, color: color),
                Text(
                  text,
                  style: TextStyle(fontSize: 11, height: 1.3, color: ink),
                ),
              ],
            ),
          ),
        );
    return Column(
      key: const ValueKey('puzzle-session'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            text: ratings ? 'This run' : 'This session',
            children: [
              if (attempts.isNotEmpty) ...[
                TextSpan(text: '  ·  $solved of ${attempts.length} solved'),
                if (!ratings && attempts.any((a) => a.rated))
                  TextSpan(
                    text: '  ·  ${signed(total)}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: total < 0 ? bad : good,
                    ),
                  ),
              ],
            ],
          ),
          style: TextStyle(fontSize: 13, color: ink),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 42,
          child: ListView(
            scrollDirection: Axis.horizontal,
            // The newest is always in view, at the right-hand end.
            reverse: attempts.length > 6,
            children: () {
              final cells = [
                for (final a in attempts)
                  Semantics(
                    label:
                        '${a.success ? 'Solved' : 'Missed'}${a.rated ? ', ${signed(a.delta)}' : ''}',
                    excludeSemantics: true,
                    button: onTap != null,
                    child: cell(
                      a.success ? Icons.check_rounded : Icons.close_rounded,
                      a.success ? good : bad,
                      ratings
                          ? '${a.puzzleRating}'
                          : a.rated
                          ? signed(a.delta)
                          : '–',
                      onTap == null ? null : () => onTap!(a),
                    ),
                  ),
                if (waiting) cell(Icons.more_horiz_rounded, muted, 'now', null),
              ];
              return attempts.length > 6 ? cells.reversed.toList() : cells;
            }(),
          ),
        ),
      ],
    );
  }
}

class PuzzleDashboard extends StatefulWidget {
  final AppStore store;
  final EngineService? engines;
  const PuzzleDashboard({super.key, required this.store, this.engines});
  @override
  State<PuzzleDashboard> createState() => _PuzzleDashboardState();
}

class _PuzzleDashboardState extends State<PuzzleDashboard> {
  int days = 30;
  String section = 'Overview';

  void _open({String? theme, String mode = 'standard', String? id}) =>
      openPuzzle(
        context,
        widget.store,
        engines: widget.engines,
        theme: theme,
        mode: mode,
        puzzleId: id,
      );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Puzzle dashboard')),
    body: ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final progress = widget.store.puzzleProgress;
        final now = DateTime.now();
        final since =
            days == 1
                ? DateTime(now.year, now.month, now.day)
                : now.subtract(Duration(days: days));
        final attempts =
            progress.attempts
                .where((a) => days == 0 || a.date.isAfter(since))
                .toList();
        final rated = attempts.where((a) => a.rated).toList();
        final solved = attempts.where((a) => a.success).length;
        final change =
            rated.isEmpty
                ? 0
                : rated.last.after.round() - rated.first.before.round();
        final best = rated.fold(0.0, (m, a) => max(m, a.after)).round();
        final minutes =
            (attempts.fold(0, (sum, a) => sum + a.milliseconds) / 60000)
                .round();
        final stats =
            <String, ({int played, int solved, PuzzleRating rating})>{};
        for (final t in progress.themes.keys) {
          final rows = rated.where((a) => a.themes.contains(t)).toList();
          if (rows.isNotEmpty) {
            stats[t] = (
              played: rows.length,
              solved: rows.where((a) => a.success).length,
              rating: progress.themes[t]!,
            );
          }
        }
        final ranked =
            stats.keys.toList()..sort(
              (a, b) =>
                  stats[a]!.rating.rating.compareTo(stats[b]!.rating.rating),
            );
        if (section == 'Strengths') {
          ranked.setAll(0, ranked.reversed.toList());
        }
        final failed = <String>{
          for (final a in attempts.where((a) => !a.success)) a.id,
        };
        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Puzzle rating',
                              style: TextStyle(fontSize: 13, color: muted),
                            ),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  progress.rating.label,
                                  style: TextStyle(
                                    fontSize: 38,
                                    height: 1.15,
                                    fontWeight: FontWeight.w700,
                                    color: ink,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                if (rated.isNotEmpty)
                                  Text(
                                    PuzzleSessionStrip.signed(change),
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      color: change < 0 ? bad : good,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      DropdownButton<int>(
                        value: days,
                        dropdownColor: surface,
                        items: [
                          for (final d
                              in const {
                                1: 'Today',
                                7: '7 days',
                                30: '30 days',
                                90: '90 days',
                                0: 'All time',
                              }.entries)
                            DropdownMenuItem(
                              value: d.key,
                              child: Text(d.value),
                            ),
                        ],
                        onChanged: (d) => setState(() => days = d!),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  LayoutBuilder(
                    builder: (_, c) {
                      final columns = c.maxWidth >= 720 ? 5 : 2;
                      final width =
                          (c.maxWidth - 10 * (columns - 1)) / columns - .01;
                      return Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          _tile(
                            width,
                            'Puzzles played',
                            '${attempts.length}',
                            '${rated.length} rated',
                          ),
                          _tile(
                            width,
                            'Solved',
                            attempts.isEmpty
                                ? '—'
                                : '${(100 * solved / attempts.length).round()}%',
                            '$solved solved, ${attempts.length - solved} missed',
                          ),
                          _tile(
                            width,
                            'Rating change',
                            rated.isEmpty
                                ? '—'
                                : PuzzleSessionStrip.signed(change),
                            rated.isEmpty
                                ? 'No rated puzzles yet'
                                : '${rated.first.before.round()} to ${rated.last.after.round()}',
                          ),
                          _tile(
                            width,
                            'Best rating',
                            rated.isEmpty ? '—' : '$best',
                            'In this period',
                          ),
                          _tile(
                            width,
                            'Time spent',
                            minutes >= 60
                                ? '${minutes ~/ 60} h ${minutes % 60} min'
                                : '$minutes min',
                            attempts.isEmpty
                                ? ''
                                : '${(attempts.fold(0, (s, a) => s + a.milliseconds) / 1000 / attempts.length).round()} s per puzzle',
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 18),
                  if (rated.length >= 2) ...[
                    Text(
                      'Rating after each rated puzzle',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    RatingChart(attempts: rated),
                    const SizedBox(height: 18),
                  ],
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final s in [
                        'Overview',
                        'Improve',
                        'Strengths',
                        'History',
                      ])
                        ChoiceChip(
                          label: Text(s),
                          selected: section == s,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => section = s),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (attempts.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Text('No puzzles in this period yet.'),
                    ),
                  if (section == 'Overview') ...[
                    if (failed.isNotEmpty) ...[
                      OutlinedButton.icon(
                        onPressed:
                            () => _open(mode: 'replay', id: failed.first),
                        icon: const Icon(Icons.replay),
                        label: Text(
                          'Replay a missed puzzle (${failed.length})',
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (progress.themes.isNotEmpty)
                      Center(
                        child: SizedBox(
                          width: 450,
                          height: 340,
                          child: CustomPaint(
                            painter: _RadarPainter(progress.themes),
                          ),
                        ),
                      ),
                    Text(
                      'Theme ratings use all rated attempts. ? indicates a provisional rating.',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ],
                  if (section == 'Improve' || section == 'Strengths') ...[
                    Text(
                      'Theme rating · Attempts and solve rate for the selected period',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                    const SizedBox(height: 10),
                    for (final t in ranked)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(puzzleThemeName(t)),
                        subtitle: Text(
                          '${stats[t]!.played} played · ${(100 * stats[t]!.solved / stats[t]!.played).round()}% solved',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              stats[t]!.rating.label,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
                        onTap: () => _open(theme: t),
                      ),
                  ],
                  if (section == 'History') ...[
                    Text(
                      'Tap an attempt to replay it without changing your rating.',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                    for (final a in attempts.reversed.take(200))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          a.success
                              ? Icons.check_circle_outline
                              : Icons.cancel_outlined,
                          color: a.success ? good : bad,
                        ),
                        title: Text(
                          '${a.puzzleRating} · ${a.themes.where(puzzleThemeNames.containsKey).map(puzzleThemeName).take(2).join(' · ')}',
                        ),
                        subtitle: Text(
                          '${a.date.toLocal().toString().substring(0, 16)} · ${a.mode}${a.assisted ? ' · Hint used' : ''}',
                        ),
                        trailing: Text(
                          a.rated
                              ? PuzzleSessionStrip.signed(a.delta)
                              : 'Unrated',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color:
                                !a.rated
                                    ? muted
                                    : a.delta < 0
                                    ? bad
                                    : good,
                          ),
                        ),
                        onTap: () => _open(mode: 'replay', id: a.id),
                      ),
                    if (attempts.length > 200)
                      Text(
                        'Showing the latest 200 attempts. Narrow the date range to see a smaller period.',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
  Widget _tile(double width, String label, String value, String detail) =>
      Container(
        width: width,
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        decoration: BoxDecoration(
          color: surface,
          border: Border.all(color: line),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 12, color: muted)),
            FittedBox(
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 24,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  color: ink,
                ),
              ),
            ),
            Text(
              detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: muted),
            ),
          ],
        ),
      );
}

class _RadarPainter extends CustomPainter {
  final Map<String, PuzzleRating> ratings;
  _RadarPainter(this.ratings);
  static const axes = [
    'discoveredAttack',
    'advancedPawn',
    'endgame',
    'fork',
    'mate',
    'pin',
    'sacrifice',
    'kingsideAttack',
  ];
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2),
        radius = min(size.width * .31, size.height * .34);
    Offset point(int i, double fraction) =>
        center +
        Offset(
              cos(-pi / 2 + 2 * pi * i / axes.length),
              sin(-pi / 2 + 2 * pi * i / axes.length),
            ) *
            radius *
            fraction;
    final grid =
        Paint()
          ..color = line
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1;
    for (var ring = 1; ring <= 4; ring++) {
      final path = Path();
      for (var i = 0; i < axes.length; i++) {
        final p = point(i, ring / 4);
        if (i == 0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      path.close();
      canvas.drawPath(path, grid);
    }
    for (var i = 0; i < axes.length; i++) {
      canvas.drawLine(center, point(i, 1), grid);
      final r = ratings[axes[i]];
      final label = TextPainter(
        text: TextSpan(
          text: '${puzzleThemeName(axes[i])}\n${r?.label ?? '—'}',
          style: TextStyle(fontFamily: 'Inter', color: ink, fontSize: 11),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 110);
      final p = point(i, 1.34);
      label.paint(
        canvas,
        Offset(
          (p.dx - label.width / 2).clamp(0, size.width - label.width),
          (p.dy - label.height / 2).clamp(0, size.height - label.height),
        ),
      );
    }
    // Unknown themes have gaps, not fictitious 1500 scores or zero ability.
    final stroke =
        Paint()
          ..color = forest
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5;
    for (var i = 0; i < axes.length; i++) {
      final current = ratings[axes[i]],
          next = ratings[axes[(i + 1) % axes.length]];
      if (current == null) continue;
      final p = point(i, ((current.rating - 400) / 2800).clamp(0, 1));
      if (next != null) {
        canvas.drawLine(
          p,
          point(
            (i + 1) % axes.length,
            ((next.rating - 400) / 2800).clamp(0, 1),
          ),
          stroke,
        );
      }
      canvas.drawCircle(p, 4, Paint()..color = forest);
    }
    final scale = TextPainter(
      text: TextSpan(
        text: '400 → 3200',
        style: TextStyle(fontFamily: 'Inter', fontSize: 10, color: muted),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    scale.paint(canvas, Offset(4, size.height - 14));
  }

  @override
  bool shouldRepaint(covariant _RadarPainter oldDelegate) => true;
}
