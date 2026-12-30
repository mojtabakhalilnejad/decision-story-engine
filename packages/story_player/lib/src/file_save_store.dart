import 'dart:io';

import 'save_store.dart';

/// One file per pack. A save replaces the old one by rename, so a crash while
/// writing leaves the previous save intact.
final class FileSaveStore implements SaveStore {
  FileSaveStore(this._directory);

  final Future<Directory> Function() _directory;

  Future<File> _file(String packId) async =>
      File('${(await _directory()).path}/saves/$packId.dsesave');

  @override
  Future<String?> read(String packId) async {
    final file = await _file(packId);
    return await file.exists() ? file.readAsString() : null;
  }

  @override
  Future<void> write(String packId, String save) async {
    final file = await _file(packId);
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(save, flush: true);
    await temporary.rename(file.path);
  }
}
