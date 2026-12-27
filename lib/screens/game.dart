import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/bot_timing.dart';
import '../core/chess.dart';
import '../core/device.dart';
import '../core/engine.dart';
import '../core/openings.dart';
import '../core/store.dart';
import '../theme.dart';
import '../widgets/chess_board.dart';
import '../widgets/chess_controls.dart';
import '../widgets/game_result.dart';
import 'journal.dart';

class GameScreen extends StatefulWidget {
  final AppStore store;
  final EngineService engines;
  final GameRecord record;
  final String? lesson;

  /// A drill or a position being tried out. It is kept in Games once it is
  /// finished, but it never takes the place of the game in progress.
  final bool practice;
  final DateTime Function()? clock;
  const GameScreen({
    super.key,
    required this.store,
    required this.engines,
    required this.record,
    this.lesson,
    this.practice = false,
    this.clock,
  });
  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver {
  late ChessPosition pos;
  bool thinking = false,
      slow = false,
      flipped = false,
      observing = false,
      paused = false,
      blunder = false,
      resultCard = false;
  int generation = 0;
  String? error, hint, coachMessage, premove;
  int? viewingPly;
  Evaluation? evaluation;
  Timer? resultTimer, slowTimer, clockTimer;

  /// Time already used on the current move, and when it last started counting.
  int spent = 0;
  DateTime? counting;
  bool warned = false;
  final ValueNotifier<int> clockTick = ValueNotifier(0);

  GameRecord get record => widget.record;
  AppStore get store => widget.store;
  bool get finished => record.result != '*' || pos.over;
  bool get atLive => viewingPly == null || viewingPly == record.moves.length;
  int get shownPly => atLive ? record.moves.length : viewingPly!;
  DateTime _now() => widget.clock?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    pos = record.position();
    flipped = !record.humanWhite;
    // A failure here is reported when the bot's move is actually needed.
    widget.engines.warmUp(record).then((_) {}, onError: (Object _) {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _startClock();
      if (!finished) _bot();
      if (store.evaluation == 'always') _observe();
    });
  }

  @override
  void dispose() {
    generation++;
    resultTimer?.cancel();
    slowTimer?.cancel();
    clockTimer?.cancel();
    clockTick.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    paused = state != AppLifecycleState.resumed;
    if (paused) {
      generation++;
      _setThinking(false);
      _stopClock();
      store.save();
    } else if (mounted) {
      setState(() {});
      _startClock();
      _bot();
    }
  }

  // --- Clocks -------------------------------------------------------------

  /// Like Lichess, time starts to run once both sides have moved.
  bool get _clockRuns =>
      record.timed && !finished && !paused && record.moves.length >= 2;

  int _timeLeft(bool white) {
    final base = record.clockFor(white);
    if (finished || pos.whiteTurn != white) return base;
    final since =
        counting == null ? 0 : _now().difference(counting!).inMilliseconds;
    return max(0, base - spent - since);
  }

  void _startClock() {
    clockTimer?.cancel();
    if (!_clockRuns) return;
    counting ??= _now();
    clockTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      final left = _timeLeft(pos.whiteTurn);
      clockTick.value++;
      if (left <= 0) {
        _flag();
      } else if (!warned &&
          left <= 10000 &&
          pos.whiteTurn == record.humanWhite) {
        warned = true;
        Device.play(Sound.lowTime);
      }
    });
  }

  void _stopClock() {
    clockTimer?.cancel();
    if (counting != null) {
      spent += _now().difference(counting!).inMilliseconds;
      counting = null;
    }
  }

  void _flag() {
    final loserWhite = pos.whiteTurn;
    final winner = pos.rules.turn.opposite;
    final result =
        pos.rules.hasInsufficientMaterial(winner)
            ? '1/2-1/2'
            : loserWhite
            ? '0-1'
            : '1-0';
    _finish(result, result == '1/2-1/2' ? 'Insufficient material' : 'Time');
  }

  // --- Moves --------------------------------------------------------------

  void _setThinking(bool value) {
    thinking = value;
    slowTimer?.cancel();
    slow = false;
    if (value) {
      slowTimer = Timer(const Duration(milliseconds: 1600), () {
        if (mounted && thinking) setState(() => slow = true);
      });
    }
  }

  void _humanMove(String move) {
    if (finished || thinking || pos.whiteTurn != record.humanWhite) return;
    final before = record.copy();
    if (!_apply(move)) return;
    if (store.evaluation != 'off') {
      unawaited(_observe(before: before, token: generation));
    }
    if (!finished) unawaited(_bot());
  }

  bool _apply(String uci) {
    final move = pos.canonical(uci);
    if (move == null) return false;
    final mover = pos.whiteTurn, capture = pos.san(move).contains('x');
    if (record.timed) {
      final left = _timeLeft(mover);
      record.clocks.add(
        record.moves.length < 2
            ? record.clockFor(mover)
            : left + record.clockIncrement * 1000,
      );
    }
    spent = 0;
    counting = null;
    pos.play(move);
    record.moves.add(move);
    if (!record.chess960) {
      record.opening = openingLibrary.at(pos.fen)?.name ?? record.opening;
    }
    record.reviews = [];
    viewingPly = null;
    hint = null;
    error = null;
    Device.play(capture ? Sound.capture : Sound.move);
    Device.tick();
    if (pos.over) {
      _finish(pos.result, pos.outcome!);
    } else {
      if (!widget.practice) store.active = record;
      store.save();
      _startClock();
    }
    setState(() {});
    return true;
  }

  void _finish(String result, String ending) {
    generation++;
    _setThinking(false);
    clockTimer?.cancel();
    record.result = result;
    record.ending = ending;
    premove = null;
    coachMessage = null;
    observing = false;
    evaluation = terminalEvaluation(pos) ?? evaluation;
    store.archive(record);
    // Let the last move land and be seen before the card covers the board.
    resultTimer?.cancel();
    resultTimer = Timer(Duration(milliseconds: pos.over ? 900 : 350), () {
      if (!mounted) return;
      Device.play(switch (record.outcome) {
        'Won' => Sound.win,
        'Lost' => Sound.lose,
        _ => Sound.draw,
      });
      Device.thud();
      setState(() => resultCard = true);
    });
    setState(() {});
  }

  Future<void> _bot() async {
    if (finished || pos.whiteTurn == record.humanWhite || thinking || paused) {
      return;
    }
    final token = generation;
    final watch = Stopwatch()..start();
    setState(() {
      _setThinking(true);
      error = null;
    });
    try {
      final move = await widget.engines.choose(record.copy());
      if (!mounted || generation != token || paused) return;
      final previous = record.moves.isEmpty ? null : record.moves.last;
      final wait =
          store.naturalDelay
              ? botDelay(
                legalMoves: pos.legal.length,
                ply: record.moves.length,
                recapture:
                    previous != null &&
                    previous.substring(2, 4) == move.substring(2, 4),
                clockLeft: record.timed ? _timeLeft(pos.whiteTurn) : null,
              )
              : Duration.zero;
      final rest = wait - watch.elapsed;
      if (rest > Duration.zero) {
        await Future<void>.delayed(rest);
        if (!mounted || generation != token || paused) return;
      }
      _setThinking(false);
      if (!_apply(move)) {
        throw StateError('The engine returned an invalid move.');
      }
      final queued = premove;
      premove = null;
      if (!finished && queued != null && pos.canonical(queued) != null) {
        _humanMove(queued);
      }
      if (store.evaluation == 'always') unawaited(_observe());
    } catch (e) {
      if (mounted && generation == token) {
        setState(() {
          _setThinking(false);
          error =
              'The local opponent could not finish its move. Your game is saved.\n$e';
        });
      }
    }
  }

  Future<void> _observe({GameRecord? before, int? token}) async {
    final version = token ?? generation;
    final mode = store.evaluation;
    if (finished) {
      setState(() => evaluation = terminalEvaluation(pos) ?? evaluation);
      return;
    }
    if (mode == 'off') return;
    final snapshot = record.copy();
    setState(() => observing = true);
    try {
      Evaluation? prior;
      if (mode == 'blunder' && before != null) {
        prior = await widget.engines.evaluate(before, depth: 12);
      }
      final next = await widget.engines.evaluate(snapshot, depth: 12);
      if (!mounted || generation != version) return;
      if (mode == 'always' && snapshot.moves.length != record.moves.length) {
        return;
      }
      final swing =
          prior == null
              ? 0
              : (prior.cp - next.cp) * (record.humanWhite ? 1 : -1);
      setState(() {
        evaluation = next;
        blunder = swing > 200;
        observing = false;
        coachMessage =
            blunder ? 'That move lost more than 2 pawns of value.' : null;
      });
    } catch (_) {
      if (mounted && generation == version) {
        setState(() {
          observing = false;
          coachMessage =
              'The local evaluation is unavailable. You can keep playing.';
        });
      }
    }
  }

  void _undo() {
    if (record.moves.isEmpty) return;
    resultTimer?.cancel();
    resultCard = false;
    premove = null;
    viewingPly = null;
    record.result = '*';
    record.ending = '';
    store.games.removeWhere((g) => g.id == record.id);
    if (!widget.practice) store.active = record;
    generation++;
    _setThinking(false);
    error = null;
    hint = null;
    coachMessage = null;
    evaluation = null;
    observing = false;
    record.moves.removeLast();
    pos = record.position();
    if (pos.whiteTurn != record.humanWhite && record.moves.isNotEmpty) {
      record.moves.removeLast();
      pos = record.position();
    }
    if (record.clocks.length > record.moves.length) {
      record.clocks.length = record.moves.length;
    }
    spent = 0;
    counting = null;
    warned = false;
    record.reviews = [];
    record.opening = openingLibrary.identify(record);
    store.save();
    setState(() {});
    _startClock();
    _bot();
    if (store.evaluation == 'always') _observe();
  }

  Future<void> _hint() async {
    if (thinking || finished || observing) return;
    setState(() => observing = true);
    final token = generation;
    final fen = pos.fen;
    try {
      final e = await widget.engines.evaluate(record.copy());
      if (mounted && token == generation && pos.fen == fen) {
        setState(() {
          hint = e.best.length >= 4 ? e.best : null;
          coachMessage =
              e.best.isEmpty ? null : 'Stockfish likes ${pos.san(e.best)}.';
        });
      }
    } catch (_) {
      if (mounted) toast(context, 'The local coach is unavailable. Try again.');
    } finally {
      if (mounted) setState(() => observing = false);
    }
  }

  void _review() {
    setState(() => resultCard = false);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => AnalysisScreen(
              store: store,
              engines: widget.engines,
              record: record,
            ),
      ),
    );
  }

  // --- Browsing -----------------------------------------------------------

  void _view(int ply) => setState(() {
    final target = ply.clamp(0, record.moves.length);
    viewingPly = target == record.moves.length ? null : target;
  });

  KeyEventResult _key(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        _view(shownPly - 1);
      case LogicalKeyboardKey.arrowRight:
        _view(shownPly + 1);
      case LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.home:
        _view(0);
      case LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.end:
        _view(record.moves.length);
      case LogicalKeyboardKey.keyF:
        setState(() => flipped = !flipped);
      case LogicalKeyboardKey.escape when premove != null || resultCard:
        setState(() {
          premove = null;
          resultCard = false;
        });
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // --- Layout -------------------------------------------------------------

  Widget _clockFace(bool white) => ValueListenableBuilder(
    valueListenable: clockTick,
    builder: (_, __, ___) {
      final left =
          finished && record.ending == 'Time' && pos.whiteTurn == white
              ? 0
              : _timeLeft(white);
      final active = !finished && pos.whiteTurn == white;
      final low = left < 20000;
      final fill =
          !active
              ? sage
              : low
              ? const Color(0xFFB53A35)
              : forest;
      return Container(
        constraints: const BoxConstraints(minWidth: 76),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          clockText(left),
          style: TextStyle(
            fontSize: 18,
            height: 1.25,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
            color:
                !active
                    ? (low ? bad : ink)
                    : low
                    ? Colors.white
                    : onForest,
          ),
        ),
      );
    },
  );

  Widget _strip(bool top) {
    final white = top == flipped, bot = white != record.humanWhite;
    final active = !finished && pos.whiteTurn == white;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: PlayerStrip(
        name: white ? record.whiteName : record.blackName,
        white: white,
        active: active,
        fen: record.fenAt(shownPly),
        status:
            finished
                ? null
                : bot
                ? (thinking && slow ? 'thinking…' : null)
                : premove != null
                ? 'Premove set'
                : active && !record.timed
                ? (pos.inCheck ? 'Check!' : 'Your move')
                : null,
        clock: record.timed ? _clockFace(white) : null,
      ),
    );
  }

  Widget _board(double side) {
    final showEval =
        store.evaluation == 'always' ||
        store.evaluation == 'postMove' ||
        store.evaluation == 'blunder' && blunder;
    final value = terminalEvaluation(pos) ?? evaluation;
    final shown = atLive ? pos : record.boardAt(shownPly);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(width: side, child: _strip(true)),
        if (store.evaluation != 'off')
          SizedBox(
            width: side,
            height: 6,
            child:
                showEval && atLive
                    ? EvaluationBar(
                      cp: value?.cp,
                      mate: value?.mate,
                      flipped: flipped,
                      loading: observing,
                    )
                    : null,
          ),
        SizedBox.square(
          dimension: side,
          child: Stack(
            alignment: Alignment.center,
            children: [
              ChessBoard(
                position: shown,
                flipped: flipped,
                coordinates: store.coordinates,
                interactive: atLive && !finished,
                playerWhite: record.humanWhite,
                onMove: _humanMove,
                premove: premove,
                onPremove:
                    store.premoves ? (m) => setState(() => premove = m) : null,
                onCancelPremove: () => setState(() => premove = null),
                lastMove: shownPly > 0 ? record.moves[shownPly - 1] : null,
                arrows: hint != null && atLive ? [BoardArrow(hint!)] : const [],
                marks: atLive ? resultMarks(record, pos) : const {},
              ),
              if (resultCard) ...[
                Positioned.fill(
                  child: GestureDetector(
                    onTap: () => setState(() => resultCard = false),
                    child: const ColoredBox(color: Color(0x73101713)),
                  ),
                ),
                GameResultCard(
                  record: record,
                  onReview: _review,
                  onClose: () => setState(() => resultCard = false),
                ),
              ],
            ],
          ),
        ),
        SizedBox(width: side, child: _strip(false)),
      ],
    );
  }

  Widget? _notice() {
    final text =
        error ??
        (atLive
            ? coachMessage
            : 'Looking at move ${(shownPly + 1) ~/ 2} of ${(record.moves.length + 1) ~/ 2}');
    if (text == null || finished && atLive) return null;
    return Container(
      color: error != null ? bad.withValues(alpha: .12) : sage,
      padding: const EdgeInsets.only(left: 12),
      constraints: const BoxConstraints(minHeight: 40),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, height: 1.3, color: ink),
            ),
          ),
          if (error != null)
            TextButton(onPressed: _bot, child: const Text('Try again'))
          else if (!atLive)
            TextButton(
              onPressed: () => setState(() => viewingPly = null),
              child: const Text('Back to the game'),
            )
          else
            IconButton(
              tooltip: 'Dismiss',
              onPressed: () => setState(() => coachMessage = null),
              icon: const Icon(Icons.close, size: 17),
            ),
        ],
      ),
    );
  }

  Widget _bar() {
    Widget button(IconData icon, String name, VoidCallback? action) => Expanded(
      child: IconButton(
        tooltip: name,
        onPressed: action,
        icon: Icon(icon, size: 23),
      ),
    );
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          button(Icons.flag_outlined, 'Resign', finished ? null : _resign),
          button(
            Icons.undo,
            'Take back',
            record.moves.isNotEmpty ? _undo : null,
          ),
          button(
            Icons.lightbulb_outline,
            'Hint',
            finished || thinking || observing ? null : _hint,
          ),
          button(
            Icons.chevron_left,
            'Previous move',
            shownPly > 0 ? () => _view(shownPly - 1) : null,
          ),
          button(
            Icons.chevron_right,
            'Next move',
            atLive ? null : () => _view(shownPly + 1),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      toolbarHeight: 46,
      title: Text(
        record.opening.isNotEmpty
            ? record.opening
            : record.chess960
            ? 'Chess960'
            : 'Play',
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
      actions: [
        IconButton(
          tooltip: 'Flip board',
          onPressed: () => setState(() => flipped = !flipped),
          icon: const Icon(Icons.swap_vert, size: 22),
        ),
        PopupMenuButton<VoidCallback>(
          tooltip: 'More',
          onSelected: (action) => action(),
          itemBuilder:
              (_) => [
                PopupMenuItem(
                  value: _evalOptions,
                  child: const Text('Evaluation bar'),
                ),
                PopupMenuItem(
                  value: () {
                    store.sounds = !store.sounds;
                    store.save();
                  },
                  child: Text(
                    store.sounds ? 'Turn sound off' : 'Turn sound on',
                  ),
                ),
                PopupMenuItem(
                  value: () {
                    Clipboard.setData(ClipboardData(text: record.pgn()));
                    toast(context, 'PGN copied');
                  },
                  child: const Text('Copy PGN'),
                ),
              ],
        ),
      ],
    ),
    body: Focus(
      autofocus: true,
      onKeyEvent: _key,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= 780 && c.maxWidth > c.maxHeight * 1.05;
            final frame = 80.0 + (store.evaluation == 'off' ? 0 : 6);
            final table = MoveTable(
              record: record,
              cursor: shownPly,
              onSelect: _view,
              showPlayers: wide,
            );
            final notice = _notice();
            final foot = [
              if (notice != null) notice,
              if (finished) GameResultBanner(record: record, onReview: _review),
              _bar(),
            ];
            final lesson =
                widget.lesson == null
                    ? null
                    : Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                      child: Text(
                        widget.lesson!,
                        maxLines: wide ? null : 3,
                        overflow: wide ? null : TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, height: 1.4, color: ink),
                      ),
                    );
            if (wide) {
              final side = max(
                160.0,
                min(c.maxHeight - frame - 12, c.maxWidth - 24 - 300),
              );
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _board(side),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6, bottom: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (lesson != null) lesson,
                            Expanded(child: table),
                            ...foot,
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }
            final extra = finished ? 64.0 : (notice == null ? 0.0 : 44.0);
            final side = max(
              120.0,
              min(c.maxWidth, c.maxHeight - frame - 52 - 36 - extra),
            );
            final room = c.maxHeight - side - frame - 52 - extra;
            final roomy = room >= (lesson == null ? 132 : 200);
            return Column(
              children: [
                if (!roomy)
                  MoveStrip(record: record, cursor: shownPly, onSelect: _view),
                _board(side),
                if (roomy) ...[
                  if (lesson != null) lesson,
                  Expanded(child: table),
                ] else
                  Expanded(
                    child: SingleChildScrollView(
                      child: lesson ?? const SizedBox(),
                    ),
                  ),
                ...foot,
              ],
            );
          },
        ),
      ),
    ),
  );

  Future<void> _evalOptions() async {
    await showDialog<void>(
      context: context,
      builder:
          (context) => SimpleDialog(
            title: const Text('Evaluation bar'),
            children: [
              for (final e in evaluationModes.entries)
                RadioListTile<String>(
                  value: e.key,
                  groupValue: store.evaluation,
                  title: Text(e.value),
                  onChanged: (v) {
                    store.evaluation = v!;
                    store.save();
                    Navigator.pop(context);
                  },
                ),
            ],
          ),
    );
    if (mounted) {
      setState(() => blunder = false);
      if (store.evaluation == 'always') _observe();
    }
  }

  Future<void> _resign() async {
    final yes = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Resign this game?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep playing'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Resign'),
              ),
            ],
          ),
    );
    if (yes != true || !mounted || finished) return;
    _finish(record.humanWhite ? '0-1' : '1-0', 'Resignation');
  }
}

const evaluationModes = {
  'off': 'Off',
  'always': 'Always visible',
  'postMove': 'After your move',
  'blunder': 'Only after a drop of more than 2 pawns',
};
