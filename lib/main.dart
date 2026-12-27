import 'package:flutter/material.dart';
import 'core/device.dart';
import 'core/engine.dart';
import 'core/store.dart';
import 'screens/home.dart';
import 'theme.dart';
import 'widgets/chess_board.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final store = await AppStore.load();
    BoardStyle.pieces = store.pieceSet;
    await BoardStyle.preload();
    Device.loadSounds();
    runApp(TalApp(store: store, engines: createEngines()));
  } catch (error) {
    runApp(
      MaterialApp(
        theme: talTheme(),
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Mark(size: 64),
                  const SizedBox(height: 24),
                  const Text('Tal could not open its local library.'),
                  const SizedBox(height: 12),
                  SelectableText('$error'),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: main, child: const Text('Try again')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class TalApp extends StatefulWidget {
  final AppStore store;
  final EngineService engines;
  const TalApp({super.key, required this.store, required this.engines});
  @override
  State<TalApp> createState() => _TalAppState();
}

class _TalAppState extends State<TalApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    _apply();
    WidgetsBinding.instance.addObserver(this);
    widget.store.addListener(_changed);
  }

  @override
  void dispose() {
    widget.store.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => _changed();

  /// Copies the look from settings and says whether it changed.
  bool _apply() {
    final store = widget.store;
    final dark =
        store.appearance == 'dark' ||
        store.appearance == 'system' &&
            WidgetsBinding.instance.platformDispatcher.platformBrightness ==
                Brightness.dark;
    final next = dark ? Palette.dark : Palette.light;
    Device.soundsOn = store.sounds;
    Device.hapticsOn = store.haptics;
    final changed =
        palette != next ||
        BoardStyle.theme != store.boardTheme ||
        BoardStyle.pieces != store.pieceSet;
    final pieces = BoardStyle.pieces != store.pieceSet;
    palette = next;
    BoardStyle.theme = store.boardTheme;
    BoardStyle.pieces = store.pieceSet;
    if (pieces) BoardStyle.preload().then((_) => _repaint());
    return changed;
  }

  void _changed() {
    if (_apply()) _repaint();
  }

  /// Colours are plain getters, so every widget has to read them again.
  void _repaint() {
    if (!mounted) return;
    void visit(Element element) {
      element.markNeedsBuild();
      element.visitChildren(visit);
    }

    setState(() {});
    (context as Element).visitChildren(visit);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Tal',
    debugShowCheckedModeBanner: false,
    theme: talTheme(),
    home: HomeScreen(store: widget.store, engines: widget.engines),
  );
}
