/// Keep in sync with pubspec.yaml. Checked by the update tests.
const appVersion = '0.4.3';
const releasesUrl = 'https://github.com/ganeshapp/Tal/releases';
final latestReleaseUri = Uri.https(
  'api.github.com',
  '/repos/ganeshapp/Tal/releases/latest',
);

enum Installer {
  android('android-arm64.apk'),
  mac('arm64.dmg');

  const Installer(this.suffix);
  final String suffix;
}

class UpdateFailure implements Exception {
  final String message;
  const UpdateFailure(this.message);
}

class TalRelease {
  final String version, notes, name, digest;
  final int size;
  final Installer installer;
  const TalRelease._(
    this.version,
    this.notes,
    this.name,
    this.digest,
    this.size,
    this.installer,
  );

  Uri get uri => Uri.parse('$releasesUrl/download/v$version/$name');

  static const invalid = UpdateFailure(
    'GitHub returned incomplete release details. Try again later.',
  );
  static const unavailable = UpdateFailure(
    'A verified installer for this device is not available yet.',
  );
  static const mismatch = UpdateFailure(
    'The download didn’t match the release. Nothing was installed.',
  );

  // Tal publishes stable tags of the form v0.4.10. Never select by date,
  // lexical order, or the first file in a release.
  static TalRelease? latest(
    Object? json,
    Installer target, {
    String installed = appVersion,
  }) {
    if (json is! Map || json['draft'] != false || json['prerelease'] != false) {
      throw invalid;
    }
    final tag = json['tag_name'];
    if (tag is! String ||
        !RegExp(
          r'^v(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})$',
        ).hasMatch(tag)) {
      throw invalid;
    }
    final version = tag.substring(1);
    final local = installed.split('.').map(int.parse).toList();
    final remote = version.split('.').map(int.parse).toList();
    for (var i = 0; i < 3; i++) {
      if (remote[i] > local[i]) break;
      if (remote[i] < local[i] || i == 2) return null;
    }
    final name = 'Tal-$version-${target.suffix}';
    final assets = json['assets'];
    if (assets is! List) throw invalid;
    final matches = assets.whereType<Map>().where((a) => a['name'] == name);
    if (matches.length != 1) throw unavailable;
    final file = matches.single;
    final bytes = file['size'], digest = file['digest'];
    if (file['state'] != 'uploaded' ||
        file['browser_download_url'] != '$releasesUrl/download/$tag/$name' ||
        bytes is! int ||
        bytes <= 0 ||
        bytes > 1000000000 ||
        digest is! String ||
        !RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(digest)) {
      throw unavailable;
    }
    final body = json['body'];
    return TalRelease._(
      version,
      body is String ? _summary(body) : '',
      name,
      digest.substring(7),
      bytes,
      target,
    );
  }

  // Release notes are untrusted plain text. Keep the human-written summary
  // and changes, without the download links or build instructions.
  static String _summary(String body) {
    if (body.length > 4096) body = body.substring(0, 4096);
    final text =
        body
            .split(
              RegExp(
                r'^#{1,6}\s+(Downloads|Verification|Source|Installation)\b',
                multiLine: true,
                caseSensitive: false,
              ),
            )
            .first
            .replaceAll(RegExp(r'^#{1,6}\s+', multiLine: true), '')
            .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]+\)'), (m) => m[1]!)
            .replaceAll('**', '')
            .replaceAll('`', '')
            .replaceAll(RegExp(r'^[*-] ', multiLine: true), '• ')
            .trim();
    return text.length <= 1600 ? text : '${text.substring(0, 1600)}…';
  }
}

abstract interface class Updates {
  Future<TalRelease?> check();
  Future<bool> canInstall();
  Future<bool> requestPermission();
  Future<bool> downloadAndInstall(
    TalRelease release,
    void Function(int bytes) progress,
    void Function() onVerified,
  );
  void close();
}
