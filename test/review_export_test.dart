import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tal/core/chess.dart';
import 'package:tal/core/device.dart';
import 'package:tal/screens/journal.dart';
import 'package:tal/theme.dart';
import 'package:tal/widgets/chess_board.dart';
import 'interaction_test.dart' show setup, ControlledEngine;

void main() {
  const channel = MethodChannel('tal/device');
  late List<Map<Object?, Object?>> saves;
  late GameRecord game;
  bool cancel = false;

  Future<void> open(WidgetTester t) async {
    final store = await setup(t, const Size(360, 800));
    game = GameRecord(
      id: 'e5',
      date: '2027-01-02T08:00:00.123',
      title: 'Maia 3',
      rating: 2100,
      humanWhite: false,
      startFen:
          'r3r1k1/pp1b2pp/2p1pqn1/4Np2/2PP4/1P2Q1P1/P4PBP/R2R2K1 b - - 1 17',
      moves: ['g6e5', 'e3e5', 'f6e5', 'd4e5', 'a8d8'],
    );
    saves = [];
    cancel = false;
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'saveFile') {
        saves.add(call.arguments as Map<Object?, Object?>);
        return !cancel;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await t.runAsync(BoardStyle.preload);
    await t.pumpWidget(
      MaterialApp(
        theme: talTheme(),
        home: AnalysisScreen(
          store: store,
          engines: ControlledEngine(),
          record: game,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tapTool(WidgetTester t, String label) async {
    await t.tap(find.byTooltip(label));
    await t.pumpAndSettle();
  }

  Future<void> export(WidgetTester t, String label) async {
    await tapTool(t, 'Analysis options');
    await t.tap(find.text(label));
    await t.pumpAndSettle();
  }

  testWidgets('Save a single PGN from a branch, cancel and retry', (t) async {
    await open(t);
    final pgn = game.pgn();
    t.widget<ChessBoard>(find.byType(ChessBoard)).onMove!('e8d8');
    await t.pumpAndSettle();
    expect(find.text('Game'), findsOneWidget);
    cancel = true;
    await export(t, 'Save game as PGN');
    expect(find.text('PGN saved'), findsNothing);
    cancel = false;
    await export(t, 'Save game as PGN');
    expect(saves, hasLength(2));
    final file = saves.last;
    expect(file['name'], 'Tal-2027-01-02-080000.pgn');
    expect(file['mime'], 'application/x-chess-pgn');
    expect(utf8.decode(file['bytes'] as Uint8List), '$pgn\n');
    expect(pgn, contains('17... Nxe5 18. Qxe5 Qxe5 19. dxe5 Rad8'));
    expect(find.text('PGN saved'), findsOneWidget);
    expect(find.text('Game'), findsOneWidget);
    expect(game.pgn(), pgn);
    await Device.saveText('copy.json', 'application/json', '♞ José');
    expect(utf8.decode(saves.last['bytes'] as Uint8List), '♞ José');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('PNG captures the selected position and pauses autoplay', (
    t,
  ) async {
    await open(t);
    await tapTool(t, 'End (End)');
    await tapTool(t, 'Previous (←)');
    final before = t.widget<ChessBoard>(find.byType(ChessBoard));
    expect(before.flipped, isTrue);
    expect(before.lastMove, 'd4e5');
    await t.tap(find.byTooltip('Autoplay (Space)'));
    await t.pump();
    await export(t, 'Save board as PNG');
    // The raster thread and PNG encoder run outside the fake widget clock.
    for (var i = 0; i < 100 && saves.isEmpty; ++i) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await t.pump();
    }
    await t.pumpAndSettle();
    expect(saves, hasLength(1));
    final file = saves.single;
    expect(file['name'], 'Tal-2027-01-02-080000-19w-dxe5.png');
    expect(file['mime'], 'image/png');
    final bytes = file['bytes'] as Uint8List;
    expect(bytes.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
    final data = ByteData.sublistView(bytes);
    expect(data.getUint32(16), 1600);
    expect(data.getUint32(20), 1600);
    expect(find.text('PNG saved'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    expect(t.widget<ChessBoard>(find.byType(ChessBoard)).lastMove, 'd4e5');
    expect(find.byTooltip('Autoplay (Space)'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
