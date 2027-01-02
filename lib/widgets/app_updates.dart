import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/updates.dart';
import '../core/updates_stub.dart'
    if (dart.library.io) '../core/updates_io.dart';
import '../theme.dart';

/// No client is created until the user taps the button.
class CheckForUpdates extends StatelessWidget {
  const CheckForUpdates({super.key, this.create = createUpdates});
  final Updates Function() create;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: const Icon(Icons.system_update_alt, size: 18),
    label: const Text('Check for updates'),
    onPressed:
        () => showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => _UpdateDialog(create: create),
        ),
  );
}

enum _Step {
  checking,
  current,
  offer,
  permission,
  downloading,
  verifying,
  opening,
  finished,
  error,
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.create});
  final Updates Function() create;
  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  late Updates _client;
  _Step step = _Step.checking;
  TalRelease? release;
  String detail = '';
  int received = 0;
  bool closed = false;

  @override
  void initState() {
    super.initState();
    _client = widget.create();
    _run(_check);
  }

  @override
  void dispose() {
    _cancel();
    super.dispose();
  }

  void _cancel() {
    if (closed) return;
    closed = true;
    _client.close();
  }

  void _show(_Step next, [String message = '']) {
    if (!mounted || closed) return;
    setState(() {
      step = next;
      detail = message;
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } on UpdateFailure catch (e) {
      _show(_Step.error, e.message);
    } on PlatformException catch (e) {
      _show(_Step.error, e.message ?? 'Couldn’t start the installer.');
    } catch (_) {
      _show(_Step.error, 'Couldn’t complete the update. Try again later.');
    }
  }

  Future<void> _check() async {
    _show(_Step.checking);
    release = await _client.check();
    if (!mounted || closed) return;
    if (release == null) {
      _show(_Step.current);
    } else {
      _show(await _client.canInstall() ? _Step.offer : _Step.permission);
    }
  }

  Future<void> _allow() async {
    final granted = await _client.requestPermission();
    _show(granted ? _Step.offer : _Step.permission);
  }

  Future<void> _download() async {
    final file = release!;
    received = 0;
    _show(_Step.downloading);
    final done = await _client.downloadAndInstall(file, (count) {
      if (!mounted || closed) return;
      if (count == file.size) {
        _show(_Step.verifying);
      } else if (count - received >= 256 * 1024) {
        setState(() => received = count);
      }
    }, () => _show(_Step.opening));
    if (done) {
      _show(
        _Step.finished,
        file.installer == Installer.mac
            ? 'Open the saved disk image, quit Tal and drag Tal into Applications.'
            : 'Reopen Tal to use the update.',
      );
    } else {
      _show(_Step.offer);
    }
  }

  @override
  Widget build(BuildContext context) {
    final file = release;
    final offer = step == _Step.offer || step == _Step.permission;
    final busy =
        step == _Step.checking ||
        step == _Step.downloading ||
        step == _Step.verifying;
    final title = switch (step) {
      _Step.checking => 'Checking GitHub…',
      _Step.current => 'You’re up to date',
      _Step.offer || _Step.permission => 'Tal ${file!.version} available',
      _Step.downloading => 'Downloading Tal ${file!.version}',
      _Step.verifying => 'Verifying update…',
      _Step.opening =>
        file!.installer == Installer.mac
            ? 'Save disk image'
            : 'Opening Android installer…',
      _Step.finished =>
        file!.installer == Installer.mac
            ? 'Disk image saved'
            : 'Update installed',
      _Step.error => 'Update unavailable',
    };
    return PopScope<void>(
      canPop: step != _Step.opening,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _cancel();
      },
      child: AlertDialog(
        title: Text(title),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (busy)
              LinearProgressIndicator(
                value: step == _Step.downloading ? received / file!.size : null,
              ),
            if (step == _Step.downloading)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  '${(received / 1e6).toStringAsFixed(1)} of ${(file!.size / 1e6).toStringAsFixed(1)} MB',
                ),
              ),
            if (step == _Step.current)
              const Text('Installed version  $appVersion'),
            if (offer && file != null) ...[
              Text(
                '$appVersion → ${file.version}   ·   ${(file.size / 1e6).ceil()} MB   ·   GitHub',
                style: TextStyle(color: muted, fontSize: 13),
              ),
              if (step == _Step.permission)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'Android needs permission to install updates from Tal. Enable “Allow from this source” and return here to start the download.',
                  ),
                ),
              if (file.installer == Installer.mac)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'Save the disk image, then drag Tal into Applications.',
                  ),
                ),
              if (file.notes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text(
                    file.notes,
                    style: const TextStyle(fontSize: 14, height: 1.4),
                  ),
                ),
            ],
            if (detail.isNotEmpty) Text(detail),
          ],
        ),
        actions: [
          if (step != _Step.opening)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                busy
                    ? 'Cancel'
                    : offer
                    ? 'Later'
                    : 'Close',
              ),
            ),
          if (step == _Step.error)
            FilledButton(
              onPressed: () => _run(_check),
              child: const Text('Try again'),
            ),
          if (step == _Step.permission)
            FilledButton(
              onPressed: () => _run(_allow),
              child: const Text('Allow installs'),
            ),
          if (step == _Step.offer)
            FilledButton(
              onPressed: () => _run(_download),
              child: Text(
                file!.installer == Installer.mac
                    ? 'Download DMG'
                    : 'Download and update',
              ),
            ),
        ],
      ),
    );
  }
}
