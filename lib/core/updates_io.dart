import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data' show BytesBuilder;
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'updates.dart';

Updates createUpdates() =>
    GitHubUpdates(Platform.isAndroid ? Installer.android : Installer.mac);

const _timeout = Duration(seconds: 25);
const _offline = UpdateFailure(
  'Couldn’t reach GitHub. Check your connection and try again.',
);
const _untrusted = UpdateFailure(
  'Couldn’t verify the secure connection to GitHub. Check your device clock or try another network.',
);
const _noStorage = UpdateFailure(
  'Couldn’t save the update. Check available storage and try again.',
);

class GitHubUpdates implements Updates {
  GitHubUpdates(this.target);
  final Installer target;
  static const _channel = MethodChannel('tal/device');
  HttpClient? _client;
  bool _closed = false;

  @override
  void close() {
    _closed = true;
    _client?.close(force: true);
  }

  void _ensureActive() {
    if (_closed) throw const UpdateFailure('Update cancelled.');
  }

  static bool trustedRedirect(Uri uri) =>
      uri.scheme == 'https' &&
      uri.userInfo.isEmpty &&
      uri.port == 443 &&
      const {
        'release-assets.githubusercontent.com',
        'objects.githubusercontent.com',
        'github-releases.githubusercontent.com',
      }.contains(uri.host);

  /// The metadata endpoint and initial asset URL are fixed. Follow only
  /// HTTPS redirects to GitHub's own release storage, without credentials.
  Future<HttpClientResponse> _get(Uri uri, {required bool asset}) async {
    _ensureActive();
    final client =
        _client ??=
            HttpClient()
              ..connectionTimeout = _timeout
              ..userAgent = 'Tal/$appVersion';
    for (var redirects = 0; redirects <= 3; redirects++) {
      final request = await client.getUrl(uri).timeout(_timeout);
      request.followRedirects = false;
      request.headers.set(
        'Accept',
        asset ? 'application/octet-stream' : 'application/vnd.github+json',
      );
      final response = await request.close().timeout(_timeout);
      if (response.statusCode == 200) return response;
      if (response.statusCode == 429 || response.statusCode == 403) {
        throw const UpdateFailure(
          'GitHub is limiting requests. Try again later.',
        );
      }
      if (asset && response.isRedirect) {
        final location = response.headers.value('location');
        final next = location == null ? null : Uri.tryParse(location);
        if (next != null && trustedRedirect(next)) {
          await response.drain<void>().timeout(_timeout);
          uri = next;
          continue;
        }
      }
      throw asset ? TalRelease.unavailable : _offline;
    }
    throw TalRelease.unavailable;
  }

  @override
  Future<TalRelease?> check() async {
    try {
      final response = await _get(latestReleaseUri, asset: false);
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(_timeout)) {
        if (bytes.length + chunk.length > 1024 * 1024) throw TalRelease.invalid;
        bytes.add(chunk);
      }
      return TalRelease.latest(
        jsonDecode(utf8.decode(bytes.takeBytes())),
        target,
      );
    } on FormatException {
      throw TalRelease.invalid;
    } on HandshakeException {
      throw _untrusted;
    } on IOException {
      throw _offline;
    } on TimeoutException {
      throw _offline;
    } finally {
      _client?.close(force: true);
      _client = null;
    }
  }

  @override
  Future<bool> canInstall() async =>
      target == Installer.mac ||
      await _channel.invokeMethod<bool>('canInstallUpdate') == true;

  @override
  Future<bool> requestPermission() async =>
      await _channel.invokeMethod<bool>('allowUpdates') == true;

  @override
  Future<bool> downloadAndInstall(
    TalRelease release,
    void Function(int bytes) progress,
    void Function() onVerified,
  ) async {
    if (release.installer != target) throw TalRelease.unavailable;
    Directory? folder;
    try {
      final cache = await getApplicationCacheDirectory();
      final root = await Directory(
        '${cache.path}/tal-updates',
      ).create(recursive: true);
      // Only a manual download may clean up remnants of an interrupted install.
      await for (final entry in root.list(followLinks: false)) {
        if (entry is Directory &&
            entry.path.startsWith('${root.path}/job-') &&
            DateTime.now().difference((await entry.stat()).modified).inHours >=
                1) {
          await _remove(entry);
        }
      }
      _ensureActive();
      folder = await root.createTemp('job-');
      final file = File('${folder.path}/${release.name}');
      final response = await _get(release.uri, asset: true);
      if (response.contentLength != -1 &&
          response.contentLength != release.size) {
        throw TalRelease.mismatch;
      }
      await writeVerified(file, release, response.timeout(_timeout), progress);
      _ensureActive();
      onVerified();
      return await _channel.invokeMethod<bool>('installUpdate', {
            'path': file.path,
            'version': release.version,
          }) ==
          true;
    } on FileSystemException {
      throw _noStorage;
    } on HandshakeException {
      throw _untrusted;
    } on IOException {
      throw _offline;
    } on TimeoutException {
      throw _offline;
    } finally {
      _client?.close(force: true);
      _client = null;
      if (folder != null) await _remove(folder);
    }
  }

  static Future<void> _remove(Directory folder) async {
    try {
      await folder.delete(recursive: true);
    } on FileSystemException {
      // Android may have cleared cache or restarted Tal during installation.
    }
  }

  /// Keep the 200+ MB installer off the Dart heap. Verify the bytes on disk
  /// on a worker before the platform sees the file.
  Future<void> writeVerified(
    File file,
    TalRelease release,
    Stream<List<int>> chunks,
    void Function(int bytes) progress,
  ) async {
    final output = await file.open(mode: FileMode.write);
    var received = 0;
    try {
      await for (final chunk in chunks) {
        _ensureActive();
        received += chunk.length;
        if (received > release.size) throw TalRelease.mismatch;
        await output.writeFrom(chunk);
        progress(received);
      }
    } finally {
      await output.close();
    }
    _ensureActive();
    if (received != release.size) throw TalRelease.mismatch;
    final path = file.path;
    final digest = await Isolate.run(() => _digest(path));
    if (digest != release.digest) throw TalRelease.mismatch;
  }

  static Future<String> _digest(String path) async =>
      (await sha256.bind(File(path).openRead()).single).toString();
}
