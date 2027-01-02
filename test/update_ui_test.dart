import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tal/core/updates.dart';
import 'package:tal/widgets/app_updates.dart';

TalRelease newer([Installer target = Installer.android]) {
  final name = 'Tal-1.2.3-${target.suffix}';
  return TalRelease.latest(
    {
      'tag_name': 'v1.2.3',
      'prerelease': false,
      'draft': false,
      'body': 'New training positions',
      'assets': [
        {
          'name': name,
          'state': 'uploaded',
          'digest': 'sha256:${'a' * 64}',
          'size': 2000000,
          'browser_download_url': '$releasesUrl/download/v1.2.3/$name',
        },
      ],
    },
    target,
    installed: '1.2.2',
  )!;
}

class FakeUpdates implements Updates {
  TalRelease? release;
  bool allowed = true, offline = false, closed = false;
  int checks = 0, downloads = 0, grants = 0;
  late final transfer = Completer<bool>();
  late final verification = Completer<void>();
  @override
  Future<TalRelease?> check() async {
    checks++;
    if (offline) throw const UpdateFailure('Offline');
    return release;
  }

  @override
  Future<bool> canInstall() async => allowed;

  @override
  Future<bool> requestPermission() async {
    grants++;
    return allowed;
  }

  @override
  Future<bool> downloadAndInstall(
    TalRelease file,
    void Function(int) progress,
    VoidCallback onVerified,
  ) async {
    downloads++;
    progress(file.size ~/ 2);
    await verification.future;
    if (closed) return false;
    progress(file.size);
    onVerified();
    return transfer.future;
  }

  @override
  void close() => closed = true;
}

void main() {
  late FakeUpdates client;
  int creates = 0;
  setUp(() {
    client = FakeUpdates();
    creates = 0;
  });
  Future<void> settings(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CheckForUpdates(
            create: () {
              creates++;
              return client;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets('opening Settings and waiting never create a client or poll', (
    tester,
  ) async {
    await settings(tester);
    await tester.pump(const Duration(days: 10));
    expect(creates, 0);
    expect(client.checks, 0);
    await tap(tester, 'Check for updates');
    expect(find.text('You’re up to date'), findsOneWidget);
    expect(client.checks, 1);
    await tap(tester, 'Close');
    expect(client.closed, isTrue);
    await tester.pump(const Duration(days: 1));
    expect(client.checks, 1);
  });
  testWidgets('offline check offers a manual retry', (tester) async {
    client.offline = true;
    await settings(tester);
    await tap(tester, 'Check for updates');
    expect(find.text('Offline'), findsOneWidget);
    client.offline = false;
    await tap(tester, 'Try again');
    expect(client.checks, 2);
    expect(client.downloads, 0);
    expect(find.text('You’re up to date'), findsOneWidget);
  });
  testWidgets('checking does not grant permission or download on its own', (
    tester,
  ) async {
    client.release = newer();
    client.allowed = false;
    await settings(tester);
    await tap(tester, 'Check for updates');
    expect(client.grants, 0);
    expect(find.text('New training positions'), findsOneWidget);
    expect(find.text('Download and update'), findsNothing);
    await tap(tester, 'Allow installs');
    expect(find.text('Allow installs'), findsOneWidget);
    client.allowed = true;
    await tap(tester, 'Allow installs');
    expect(find.text('Download and update'), findsOneWidget);
    await tap(tester, 'Later');
    expect(client.downloads, 0);
  });
  for (final systemBack in [true, false]) {
    testWidgets('${systemBack ? "Back" : "Cancel"} closes an active transfer', (
      tester,
    ) async {
      client.release = newer();
      await settings(tester);
      await tap(tester, 'Check for updates');
      await tap(tester, 'Download and update');
      expect(client.downloads, 1);
      expect(find.text('1.0 of 2.0 MB'), findsOneWidget);
      if (systemBack) {
        await tester.binding.handlePopRoute();
      } else {
        await tester.tap(find.text('Cancel'));
      }
      expect(client.closed, isTrue);
      client.verification.complete();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });
  }
  testWidgets(
    'Android returns to the offer if the system prompt is dismissed',
    (tester) async {
      client.release = newer();
      await settings(tester);
      await tap(tester, 'Check for updates');
      await tap(tester, 'Download and update');
      client.verification.complete();
      await tester.pumpAndSettle();
      expect(find.text('Opening Android installer…'), findsOneWidget);
      client.transfer.complete(false);
      await tester.pumpAndSettle();
      expect(find.text('Download and update'), findsOneWidget);
      expect(client.downloads, 1);
    },
  );
  testWidgets('macOS offers a DMG and explains the final manual step', (
    tester,
  ) async {
    client.release = newer(Installer.mac);
    await settings(tester);
    await tap(tester, 'Check for updates');
    expect(client.downloads, 0);
    await tap(tester, 'Download DMG');
    client.verification.complete();
    client.transfer.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('Disk image saved'), findsOneWidget);
    expect(find.textContaining('Applications'), findsOneWidget);
    expect(client.grants, 0);
  });
}
