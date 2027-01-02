import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../core/chess.dart';
import '../core/device.dart';
import '../core/engine.dart';
import '../core/store.dart';
import '../core/updates.dart';
import '../theme.dart';
import '../widgets/app_updates.dart';
import '../widgets/chess_board.dart';
import 'game.dart' show evaluationModes;

class SettingsScreen extends StatelessWidget {
  final AppStore store;
  final EngineService engines;
  const SettingsScreen({super.key, required this.store, required this.engines});

  void _set(VoidCallback change) {
    change();
    store.save();
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    ),
  );

  Widget _switch(
    String title,
    String? detail,
    bool value,
    ValueChanged<bool> change,
  ) => SwitchListTile.adaptive(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    subtitle:
        detail == null
            ? null
            : Text(detail, style: TextStyle(fontSize: 12, color: muted)),
    value: value,
    onChanged: (v) => _set(() => change(v)),
  );

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(20),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Settings',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
            ),
            Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Tal $appVersion',
                  style: TextStyle(color: muted, fontSize: 13),
                ),
                if (!kIsWeb &&
                    (defaultTargetPlatform == TargetPlatform.android ||
                        defaultTargetPlatform == TargetPlatform.macOS))
                  const CheckForUpdates(),
              ],
            ),
            _heading('Appearance'),
            Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'system', label: Text('System')),
                  ButtonSegment(value: 'light', label: Text('Light')),
                  ButtonSegment(value: 'dark', label: Text('Dark')),
                ],
                selected: {store.appearance},
                showSelectedIcon: false,
                onSelectionChanged:
                    (s) => _set(() => store.appearance = s.first),
              ),
            ),
            _heading('Board'),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final theme in boardThemes.entries)
                  _Swatch(
                    label: theme.value.name,
                    selected: store.boardTheme == theme.key,
                    onTap: () => _set(() => store.boardTheme = theme.key),
                    child: SizedBox(
                      width: 56,
                      height: 28,
                      child: Row(
                        children: [
                          Expanded(
                            child: ColoredBox(
                              color: theme.value.scheme.lightSquare,
                              child: const SizedBox.expand(),
                            ),
                          ),
                          Expanded(
                            child: ColoredBox(
                              color: theme.value.scheme.darkSquare,
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            _heading('Pieces'),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final set in pieceSets.entries)
                  _Swatch(
                    label: set.key == 'cburnett' ? 'Classic' : set.value.label,
                    selected: store.pieceSet == set.key,
                    onTap: () => _set(() => store.pieceSet = set.key),
                    child: ColoredBox(
                      color: BoardStyle.scheme.darkSquare,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final piece in const ['N', 'q'])
                            PieceImage(piece: piece, size: 38, set: set.value),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _switch(
              'Coordinates',
              null,
              store.coordinates,
              (v) => store.coordinates = v,
            ),
            const Divider(),
            _heading('Playing'),
            _switch('Sound', null, store.sounds, (v) => store.sounds = v),
            if (defaultTargetPlatform != TargetPlatform.macOS)
              _switch(
                'Vibration',
                null,
                store.haptics,
                (v) => store.haptics = v,
              ),
            _switch(
              'Premoves',
              'Set your next move while the bot is thinking.',
              store.premoves,
              (v) => store.premoves = v,
            ),
            _switch(
              'Natural thinking time',
              'The bot takes about a second. Turn off for immediate replies.',
              store.naturalDelay,
              (v) => store.naturalDelay = v,
            ),
            const Divider(),
            _heading('Game review'),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Your review level'),
              subtitle: Text(
                'Estimates how hard replies are for you. Reviews refresh when reopened after a change.',
                style: TextStyle(fontSize: 12, color: muted),
              ),
              trailing: DropdownButton<int>(
                value: store.reviewRating,
                menuMaxHeight: 320,
                onChanged: (value) {
                  if (value != null) _set(() => store.reviewRating = value);
                },
                items: [
                  for (final rating in maiaRatings)
                    DropdownMenuItem(value: rating, child: Text('$rating')),
                ],
              ),
            ),
            const Divider(),
            _heading('Evaluation bar during a game'),
            for (final entry in evaluationModes.entries)
              RadioListTile<String>(
                contentPadding: EdgeInsets.zero,
                value: entry.key,
                groupValue: store.evaluation,
                title: Text(entry.value, style: const TextStyle(fontSize: 13)),
                onChanged: (v) => _set(() => store.evaluation = v!),
              ),
            const Divider(),
            _heading('Your data'),
            Text(
              '${_count(store.games.length, 'game')} and ${_count(store.puzzleProgress.attempts.length, 'puzzle attempt')} are kept on this device only. A backup file also carries them to your other device.',
              style: TextStyle(fontSize: 12, height: 1.5, color: muted),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _backup(context),
                  icon: const Icon(Icons.save_alt, size: 18),
                  label: const Text('Save a backup'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _restore(context),
                  icon: const Icon(Icons.restore, size: 18),
                  label: const Text('Add from a backup'),
                ),
                OutlinedButton.icon(
                  onPressed:
                      store.games.isEmpty ? null : () => _exportGames(context),
                  icon: const Icon(Icons.description_outlined, size: 18),
                  label: const Text('Export games as PGN'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Divider(),
            _heading('Engines'),
            const Text(
              'Maia 3 · 23M · 600–2600\nStockfish 18 · game analysis and Chess960',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 8),
            Text(
              'Maia’s rating guides its predictions. Standard games use Maia. Chess960 uses Stockfish’s strength setting.\n\nGreat marks a critical decision. Brilliant recognizes a sound piece sacrifice. Tricky marks a position where Maia favors replies that Stockfish can punish. The bot uses its own level in review.',
              style: TextStyle(fontSize: 12, height: 1.5, color: muted),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _licenses(context),
                icon: const Icon(Icons.info_outline, size: 18),
                label: const Text('Licenses & sources'),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  static String _day() => DateTime.now().toIso8601String().substring(0, 10);

  Future<void> _backup(BuildContext context) async {
    try {
      final saved = await Device.saveText(
        'tal-backup-${_day()}.json',
        'application/json',
        store.backup(),
      );
      if (saved && context.mounted) toast(context, 'Backup saved');
    } catch (e) {
      if (context.mounted) toast(context, 'The backup was not saved. $e');
    }
  }

  Future<void> _exportGames(BuildContext context) async {
    try {
      final saved = await Device.saveText(
        'tal-games-${_day()}.pgn',
        'application/x-chess-pgn',
        '${store.games.map((g) => g.pgn()).join('\n\n')}\n',
      );
      if (saved && context.mounted) {
        toast(context, '${store.games.length} games exported');
      }
    } catch (e) {
      if (context.mounted) toast(context, 'The games were not exported. $e');
    }
  }

  Future<void> _restore(BuildContext context) async {
    try {
      final text = await Device.openText();
      if (text == null) return;
      final added = await store.restore(text);
      if (!context.mounted) return;
      final nothing = added.games + added.attempts + added.mistakes == 0;
      await showDialog<void>(
        context: context,
        builder:
            (context) => AlertDialog(
              title: Text(nothing ? 'Nothing new' : 'Added to this device'),
              content: Text(
                nothing
                    ? 'Everything in that backup was already here.'
                    : '${_count(added.games, 'game')}\n${_count(added.attempts, 'puzzle attempt')}\n${_count(added.mistakes, 'mistake')} to practice\n\nNothing on this device was removed. Your puzzle rating comes from whichever device has solved more rated puzzles.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Done'),
                ),
              ],
            ),
      );
    } catch (_) {
      if (context.mounted) {
        toast(context, 'That file is not a Tal backup. Nothing was changed.');
      }
    }
  }

  void _licenses(BuildContext context) => showDialog<void>(
    context: context,
    builder:
        (context) => AlertDialog(
          title: const Text('Licenses & sources'),
          content: const SingleChildScrollView(
            child: Text(
              'Maia 3 — CSSLab, AGPL-3.0\nMonroe et al., Chessformer: A Unified Architecture for Chess Modeling, ICLR 2026\nhttps://github.com/CSSLab/maia3\n\nStockfish — GPL-3.0\nONNX Runtime — MIT\nchessground and dartchess, the Lichess board and rules — GPL-3.0\nLichess puzzles and opening names — CC0\n\nPieces: Colin M.L. Burnett and Armando Hernandez Marroquin — GPL-2.0-or-later; Alexis Luengas — Apache-2.0; therealqtpi — AGPL-3.0\nMove and capture sounds: Enigmahack — AGPL-3.0\nInter and Lora — SIL OFL\n\nTal source and reproducible builds:\nhttps://github.com/ganeshapp/Tal',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
  );
}

class _Swatch extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  const _Swatch({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
  });
  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: selected ? sage : null,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? forest : line,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            ClipRRect(borderRadius: BorderRadius.circular(4), child: child),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(fontSize: 11, color: ink)),
          ],
        ),
      ),
    ),
  );
}

String _count(int n, String thing) => '$n $thing${n == 1 ? '' : 's'}';
