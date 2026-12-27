import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'storage.dart';

Future<Storage> openStorage() async {
  final support = await getApplicationSupportDirectory();
  return FileStorage(Directory('${support.path}/library'));
}

/// One JSON file per record. A write goes to a temporary file first and is
/// then renamed, so losing power cannot leave half a game behind.
class FileStorage implements Storage {
  final Directory root;
  FileStorage(this.root);
  File _file(String name) => File('${root.path}/$name.json');

  @override
  Future<Map<String, String>> readAll() async {
    final records = <String, String>{};
    if (!await root.exists()) return records;
    final files = [
      await for (final item in root.list(recursive: true))
        if (item is File && item.path.endsWith('.json')) item,
    ];
    await Future.wait([
      for (final file in files)
        () async {
          final name = file.path.substring(
            root.path.length + 1,
            file.path.length - 5,
          );
          if (name.startsWith('recovery/')) return;
          records[name] = await file.readAsString();
        }(),
    ]);
    return records;
  }

  @override
  Future<void> write(String name, String value) async {
    final file = _file(name), part = File('${file.path}.part');
    await file.parent.create(recursive: true);
    await part.writeAsString(value, flush: true);
    await part.rename(file.path);
  }

  @override
  Future<void> delete(String name) async {
    final file = _file(name);
    if (await file.exists()) await file.delete();
  }

  @override
  Future<void> quarantine(String name, String value) async {
    await write(
      'recovery/${name.replaceAll('/', '_')}-${DateTime.now().millisecondsSinceEpoch}',
      value,
    );
    await delete(name);
  }
}
