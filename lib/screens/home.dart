import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../core/chess.dart';
import '../core/engine.dart';
import '../core/store.dart';
import '../theme.dart';
import '../widgets/chess_board.dart';
import 'game.dart';
import 'training.dart';
import 'journal.dart';
import 'settings.dart';

class HomeScreen extends StatefulWidget {
  final AppStore store;
  final EngineService engines;
  const HomeScreen({super.key, required this.store, required this.engines});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int tab = 0;
  static const labels = ['Play', 'Practice', 'Games', 'Settings'];
  static const icons = [
    Icons.play_circle_outline,
    Icons.school_outlined,
    Icons.history,
    Icons.tune,
  ];
  void _open(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder:
        (context, _) => LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= 900;
            final body = switch (tab) {
              1 => TrainingHub(store: widget.store, engines: widget.engines),
              2 => JournalScreen(store: widget.store, engines: widget.engines),
              3 => SettingsScreen(store: widget.store, engines: widget.engines),
              _ => _play(),
            };
            return Scaffold(
              appBar:
                  wide
                      ? null
                      : AppBar(
                        toolbarHeight: 48,
                        title: const Row(
                          children: [
                            Mark(size: 27),
                            SizedBox(width: 10),
                            Text(
                              'Tal',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
              body: SafeArea(
                child:
                    wide
                        ? Row(
                          children: [
                            NavigationRail(
                              selectedIndex: tab,
                              onDestinationSelected:
                                  (i) => setState(() => tab = i),
                              extended: true,
                              leading: const Padding(
                                padding: EdgeInsets.symmetric(vertical: 20),
                                child: Row(
                                  children: [
                                    Mark(size: 32),
                                    SizedBox(width: 10),
                                    Text(
                                      'Tal',
                                      style: TextStyle(
                                        fontSize: 24,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              destinations: List.generate(
                                4,
                                (i) => NavigationRailDestination(
                                  icon: Icon(icons[i]),
                                  label: Text(labels[i]),
                                ),
                              ),
                            ),
                            const VerticalDivider(width: 1),
                            // Short pages start at the top, so the heading
                            // stays put when its tabs change length.
                            Expanded(
                              child: Align(
                                alignment: Alignment.topCenter,
                                child: body,
                              ),
                            ),
                          ],
                        )
                        : body,
              ),
              bottomNavigationBar:
                  wide
                      ? null
                      : NavigationBar(
                        height: 64,
                        selectedIndex: tab,
                        onDestinationSelected: (i) => setState(() => tab = i),
                        destinations: List.generate(
                          4,
                          (i) => NavigationDestination(
                            icon: Icon(icons[i], size: 21),
                            label: labels[i],
                          ),
                        ),
                      ),
            );
          },
        ),
  );
  Widget _play() => SingleChildScrollView(
    padding: const EdgeInsets.all(20),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.store.storageError != null)
              Text(widget.store.storageError!, style: TextStyle(color: rust)),
            if (widget.store.active != null) ...[
              Card(
                child: ListTile(
                  leading: const Icon(Icons.play_arrow),
                  title: Text('Continue vs ${widget.store.active!.botName}'),
                  subtitle: Text(
                    '${widget.store.active!.humanWhite ? 'White' : 'Black'} · ${(widget.store.active!.moves.length / 2).ceil()} moves',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap:
                      () => _open(
                        GameScreen(
                          store: widget.store,
                          engines: widget.engines,
                          record: widget.store.active!,
                        ),
                      ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (widget.store.unreviewed case final game?) ...[
              _ReviewNudge(
                game: game,
                onTap:
                    () => _open(
                      AnalysisScreen(
                        store: widget.store,
                        engines: widget.engines,
                        record: game,
                      ),
                    ),
              ),
              const SizedBox(height: 16),
            ],
            const Text(
              'New game',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            GameSetup(store: widget.store, engines: widget.engines),
            if (widget.store.games.isNotEmpty) ...[
              const SizedBox(height: 24),
              Row(
                children: [
                  const Text(
                    'Recent games',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => setState(() => tab = 2),
                    child: const Text('All games'),
                  ),
                ],
              ),
              for (final game in widget.store.games.take(3))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${game.whiteName}  –  ${game.blackName}',
                    style: const TextStyle(fontSize: 13),
                  ),
                  subtitle: Text(
                    '${openingName(game)} · ${game.date.substring(0, 10)}',
                    style: const TextStyle(fontSize: 11),
                  ),
                  trailing: Text(game.result),
                  onTap:
                      () => _open(
                        AnalysisScreen(
                          store: widget.store,
                          engines: widget.engines,
                          record: game,
                        ),
                      ),
                ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// After a game the way on is its review, so an unreviewed one is offered
/// ahead of the next game.
class _ReviewNudge extends StatelessWidget {
  final GameRecord game;
  final VoidCallback onTap;
  const _ReviewNudge({required this.game, required this.onTap});
  @override
  Widget build(BuildContext context) => Material(
    color: sage,
    borderRadius: BorderRadius.circular(10),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            BoardPreview(
              fen: game.fenAt(game.moves.length),
              flipped: !game.humanWhite,
              lastMove: game.moves.lastOrNull,
              size: 72,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Review your last game',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: ink,
                    ),
                  ),
                  Text(
                    '${game.outcome} against ${game.botName} · ${(game.moves.length / 2).ceil()} moves',
                    style: TextStyle(fontSize: 12, color: ink),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: forest),
          ],
        ),
      ),
    ),
  );
}

const timeControls = {
  '': 'No clock',
  '3+2': '3 min + 2 sec',
  '5+3': '5 min + 3 sec',
  '10+0': '10 min',
  '15+10': '15 min + 10 sec',
  '30+0': '30 min',
};

class GameSetup extends StatefulWidget {
  final AppStore store;
  final EngineService engines;
  const GameSetup({super.key, required this.store, required this.engines});
  @override
  State<GameSetup> createState() => _GameSetupState();
}

class _GameSetupState extends State<GameSetup> {
  late int rating = widget.store.rating;
  late String clock =
      timeControls.containsKey(widget.store.clock) ? widget.store.clock : '';
  String side = 'White';
  bool chess960 = false, starting = false;

  Widget _choice<T>(
    String label,
    T value,
    Map<T, String> options,
    ValueChanged<T> onChanged,
  ) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: TextStyle(fontSize: 12, color: muted)),
      const SizedBox(width: 12),
      DropdownButton<T>(
        value: value,
        dropdownColor: surface,
        items: [
          for (final option in options.entries)
            DropdownMenuItem(
              value: option.key,
              child: Text(option.value, style: const TextStyle(fontSize: 14)),
            ),
        ],
        onChanged: (v) => setState(() => onChanged(v as T)),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => Surface(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 24,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _choice('Opponent', rating, {
              for (var r = chess960 ? 1400 : 600; r <= 2600; r += 100)
                r: '${chess960 ? 'Stockfish' : 'Maia 3'} · $r',
            }, (v) => rating = v),
            _choice('Clock', clock, timeControls, (v) => clock = v),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'White', label: Text('White')),
                ButtonSegment(value: 'Random', label: Text('Random')),
                ButtonSegment(value: 'Black', label: Text('Black')),
              ],
              selected: {side},
              onSelectionChanged: (s) => setState(() => side = s.first),
              showSelectedIcon: false,
            ),
          ],
        ),
        Row(
          children: [
            Checkbox(
              value: chess960,
              onChanged:
                  (v) => setState(() {
                    chess960 = v!;
                    if (chess960 && rating < 1400) rating = 1400;
                  }),
            ),
            const Text('Chess960', style: TextStyle(fontSize: 13)),
            if (chess960)
              Expanded(
                child: Text(
                  ' · Stockfish opponent',
                  style: TextStyle(color: muted, fontSize: 12),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed:
              widget.engines.nativeSupported && !starting ? _start : null,
          icon: const Icon(Icons.play_arrow, size: 20),
          label: Text(starting ? 'Starting…' : 'Play'),
        ),
        if (!widget.engines.nativeSupported)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Bot play requires the desktop or Android app.',
              style: TextStyle(fontSize: 11, color: muted),
            ),
          ),
      ],
    ),
  );
  Future<void> _start() async {
    setState(() => starting = true);
    final white = side == 'Random' ? Random().nextBool() : side == 'White';
    final position = ChessPosition(
      chess960: chess960,
      seed: chess960 ? Random().nextInt(960) : null,
    );
    final time = clock.isEmpty ? const ['0', '0'] : clock.split('+');
    final game = GameRecord(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      startFen: position.fen,
      date: DateTime.now().toIso8601String(),
      title: chess960 ? 'Stockfish $rating' : 'Maia $rating',
      rating: rating,
      humanWhite: white,
      chess960: chess960,
      clockBase: int.parse(time[0]) * 60,
      clockIncrement: int.parse(time[1]),
    );
    if (widget.store.active != null) widget.store.archive(widget.store.active!);
    widget.store.active = game;
    widget.store.rating = rating;
    widget.store.clock = clock;
    unawaited(widget.store.save());
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder:
            (_) => GameScreen(
              store: widget.store,
              engines: widget.engines,
              record: game,
            ),
      ),
    );
    if (mounted) setState(() => starting = false);
  }
}
