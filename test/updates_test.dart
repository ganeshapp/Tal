import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tal/core/updates.dart';
import 'package:tal/core/updates_io.dart';

const payload = [0, 1, 2, 3, 4];
Map<String, Object> asset(Installer type, String version) {
  final name = 'Tal-$version-${type.suffix}';
  return {
    'name': name,
    'browser_download_url': '$releasesUrl/download/v$version/$name',
    'state': 'uploaded',
    'size': payload.length,
    'digest': 'sha256:${sha256.convert(payload)}',
  };
}

Map<String, Object> metadata([String version = '0.4.10']) => {
  'tag_name': 'v$version',
  'draft': false,
  'prerelease': false,
  'body':
      '### Changes\n\n- **New** [idea](https://example.com)\n## Downloads\nIgnore',
  'assets': [asset(Installer.mac, version), asset(Installer.android, version)],
};

TalRelease? parse(
  Map<String, Object> json, {
  Installer target = Installer.android,
}) => TalRelease.latest(json, target, installed: '0.4.9');

void main() {
  test('Settings and updater use the app version in pubspec', () {
    final version =
        RegExp(
          r'^version: ([^+\s]+)\+\d+$',
          multiLine: true,
        ).firstMatch(File('pubspec.yaml').readAsStringSync())![1];
    expect(appVersion, version);
    expect(
      latestReleaseUri.toString(),
      'https://api.github.com/repos/ganeshapp/Tal/releases/latest',
    );
  });

  test('compares all three numbers and ignores equal and older releases', () {
    for (final v in ['0.4.9', '0.4.2', '0.3.99']) {
      expect(parse(metadata(v)), isNull);
    }
    for (final v in ['0.4.10', '0.10.0', '1.0.0']) {
      expect(parse(metadata(v))?.version, v);
    }
  });

  test('only stable Tal tags are considered', () {
    for (final changes in <Map<String, Object>>[
      {'tag_name': 'v1.0.0-rc1'},
      {'tag_name': 'v01.0.0'},
      {'tag_name': 'v1.0'},
      {'tag_name': 'v1.0.0/other'},
      {'tag_name': 12},
      {'prerelease': true},
      {'draft': true},
      {'assets': 'unavailable'},
    ]) {
      expect(
        () => parse({...metadata(), ...changes}),
        throwsA(same(TalRelease.invalid)),
      );
    }
  });

  test('selects exactly the current platform and presents plain text', () {
    final release = parse(metadata())!;
    expect(release.name, 'Tal-0.4.10-android-arm64.apk');
    expect(
      release.uri.toString(),
      'https://github.com/ganeshapp/Tal/releases/download/v0.4.10/Tal-0.4.10-android-arm64.apk',
    );
    expect(release.notes, 'Changes\n\n• New idea');
    final mac = parse(metadata(), target: Installer.mac)!;
    expect(mac.name, 'Tal-0.4.10-arm64.dmg');
    expect(mac.digest, sha256.convert(payload).toString());
  });

  test(
    'rejects missing, ambiguous, oversized, unverified or foreign assets',
    () {
      final good = asset(Installer.android, '0.4.10');
      for (final assets in [
        [],
        [good, good],
        [asset(Installer.mac, '0.4.10')],
        for (final change in <Map<String, Object>>[
          {'size': 0},
          {'size': 1000000001},
          {'state': 'started'},
          {'digest': 'sha256:123'},
          {'digest': 'unverified'},
          {'browser_download_url': 'https://example.com/update.apk'},
          {'name': 'Tal-0.4.11-android-arm64.apk'},
        ])
          [
            {...good, ...change},
          ],
      ]) {
        expect(
          () => parse({...metadata(), 'assets': assets}),
          throwsA(same(TalRelease.unavailable)),
        );
      }
    },
  );

  test('only HTTPS GitHub release storage can receive a redirect', () {
    const host = 'release-assets.githubusercontent.com';
    expect(
      GitHubUpdates.trustedRedirect(Uri.parse('https://$host/asset?token=123')),
      isTrue,
    );
    for (final url in [
      'http://$host/asset',
      'https://$host.attacker.example/a',
      'https://$host:8443/a',
      'https://$host@other.example/a',
      'https://user@$host/a',
      '/local-file',
    ]) {
      expect(GitHubUpdates.trustedRedirect(Uri.parse(url)), isFalse);
    }
  });

  group('installer download', () {
    final release = parse(metadata())!;
    late GitHubUpdates service;
    late Directory dir;
    late File file;
    setUp(() async {
      service = GitHubUpdates(Installer.android);
      dir = await Directory.systemTemp.createTemp('tal-update-test-');
      file = File('${dir.path}/${release.name}');
    });
    tearDown(() async {
      service.close();
      await dir.delete(recursive: true);
    });
    test(
      'streams bytes to disk, reports progress and verifies SHA-256',
      () async {
        final counts = <int>[];
        await service.writeVerified(
          file,
          release,
          Stream.fromIterable([
            [0, 1],
            [2, 3, 4],
          ]),
          counts.add,
        );
        expect(counts, [2, 5]);
        expect(await file.readAsBytes(), payload);
      },
    );
    test(
      'blocks truncated, oversized and same-length corrupt downloads',
      () async {
        for (final bad in [
          [0, 1],
          [...payload, 5],
          [1, 1, 2, 3, 4],
        ]) {
          await expectLater(
            service.writeVerified(file, release, Stream.value(bad), (_) {}),
            throwsA(same(TalRelease.mismatch)),
          );
        }
      },
    );
    test('cancel stops writes before the next chunk', () async {
      await expectLater(
        service.writeVerified(
          file,
          release,
          Stream.fromIterable([
            [0, 1],
            [2, 3, 4],
          ]),
          (_) => service.close(),
        ),
        throwsA(isA<UpdateFailure>()),
      );
      expect(await file.readAsBytes(), [0, 1]);
    });
    test('cancelling a completed transfer still blocks verification', () async {
      await expectLater(
        service.writeVerified(
          file,
          release,
          Stream.value(payload),
          (_) => service.close(),
        ),
        throwsA(isA<UpdateFailure>()),
      );
    });
    test(
      'rejects an installer belonging to another platform before any I/O',
      () async {
        await expectLater(
          service.downloadAndInstall(
            parse(metadata(), target: Installer.mac)!,
            (_) {},
            () {},
          ),
          throwsA(same(TalRelease.unavailable)),
        );
      },
    );
  });
}
