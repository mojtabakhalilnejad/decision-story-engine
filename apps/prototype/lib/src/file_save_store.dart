import 'dart:io';

import 'package:flutter/services.dart';
import 'package:story_player/story_player.dart';

const _channel = MethodChannel('dse/files');

/// The app's private files directory, from `MainActivity`.
Future<Directory> androidFilesDir() async =>
    Directory((await _channel.invokeMethod<String>('filesDir'))!);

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
