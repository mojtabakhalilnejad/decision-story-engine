import 'dart:convert';
import 'dart:io';

import 'package:story_engine/story_engine.dart';

import 'save_store.dart';

/// One file per pack. A save replaces the old one by rename, so a crash while
/// writing leaves the previous save intact.
///
/// Only regular files directly inside `<root>/saves` are touched: pack ids
/// cannot form a path, and links are refused, also in place of the root.
final class FileSaveStore implements SaveStore {
  FileSaveStore(this._directory);

  static final _packId = RegExp(r'^[a-z][a-z0-9_]{1,47}$');

  final Future<Directory> Function() _directory;

  Future<File> _file(String packId) async {
    if (!_packId.hasMatch(packId)) {
      throw ArgumentError('not a pack id');
    }
    final root = await _directory();
    if (!root.isAbsolute) throw ArgumentError('the save folder is relative');
    // With a slash or a dot at the end, the system would look behind a link.
    final path = root.path.replaceFirst(RegExp(r'(?<=[^/])(/+\.?)+$'), '');
    await _refuseUnless(FileSystemEntityType.directory, path);
    final saves = '$path/saves';
    await _refuseUnless(FileSystemEntityType.directory, saves);
    return File('$saves/$packId.dsesave');
  }

  /// Passes when nothing is at [path] or it is exactly a [type].
  static Future<void> _refuseUnless(
    FileSystemEntityType type,
    String path,
  ) async {
    final found = await FileSystemEntity.type(path, followLinks: false);
    if (found != type && found != FileSystemEntityType.notFound) {
      throw FileSystemException('unexpected kind of file', path);
    }
  }

  @override
  Future<String?> read(String packId) async {
    final file = await _file(packId);
    await _refuseUnless(FileSystemEntityType.file, file.path);
    if (!await file.exists()) return null;
    if (await file.length() > Limits.saveBytes) {
      throw const SaveException(SaveProblem.corrupt);
    }
    // Bounded as well, in case the file grew since.
    final bytes = <int>[];
    await for (final part in file.openRead(0, Limits.saveBytes + 1)) {
      bytes.addAll(part);
    }
    if (bytes.length > Limits.saveBytes) {
      throw const SaveException(SaveProblem.corrupt);
    }
    try {
      return utf8.decode(bytes);
    } on FormatException {
      throw const SaveException(SaveProblem.corrupt);
    }
  }

  @override
  Future<void> write(String packId, String save) async {
    final bytes = utf8.encode(save);
    if (bytes.length > Limits.saveBytes) throw ArgumentError('save too large');
    final file = await _file(packId);
    await file.parent.create();
    final temporary = File('${file.path}.tmp');
    await _refuseUnless(FileSystemEntityType.file, temporary.path);
    await temporary.writeAsBytes(bytes, flush: true);
    await temporary.rename(file.path);
  }
}
