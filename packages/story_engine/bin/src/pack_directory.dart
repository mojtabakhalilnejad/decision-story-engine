import 'dart:io';
import 'dart:typed_data';

import 'package:story_engine/story_engine.dart';

/// Reads a pack folder without following links or loading oversized files.
Map<String, Uint8List> readPackDirectory(String path) {
  final root = Directory(path);
  if (!root.existsSync()) throw FileSystemException('no such folder', path);
  final prefix = root.absolute.uri.path;
  final files = <String, Uint8List>{};
  for (final entity in root.listSync(recursive: true, followLinks: false)) {
    final name = Uri.decodeComponent(
      entity.absolute.uri.path.substring(prefix.length),
    );
    if (entity is Link) {
      throw FileSystemException('links are not allowed', name);
    }
    if (entity is! File) continue;
    if (entity.lengthSync() > Limits.storyBytes) {
      throw FileSystemException('file is too large', name);
    }
    files[name] = entity.readAsBytesSync();
  }
  return files;
}
