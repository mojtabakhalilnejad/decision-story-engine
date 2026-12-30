import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:story_engine/story_engine.dart';

/// Reads a pack folder. Links, special files, too many files and too many
/// bytes are refused from the listing, before any file is opened. The folder
/// itself must not be a link either.
Future<Map<String, Uint8List>> readPackDirectory(String path) async {
  // With a slash or a dot at the end, the system would look behind a link.
  final plain = path.replaceFirst(RegExp(r'(?<=[^/])(/+\.?)+$'), '');
  switch (FileSystemEntity.typeSync(plain, followLinks: false)) {
    case FileSystemEntityType.directory:
      break;
    case FileSystemEntityType.notFound:
      throw FileSystemException('no such folder', path);
    default:
      throw FileSystemException('is a link or not a folder', path);
  }
  final root = Directory(plain);
  final prefix = root.absolute.uri.path;
  final found = <String, File>{};
  var entries = 0;
  var total = 0;
  await for (final entity in root.list(recursive: true, followLinks: false)) {
    final name = Uri.decodeComponent(
      entity.absolute.uri.path.substring(prefix.length),
    );
    // The files plus the media folder.
    if (++entries > Limits.packFiles + 1) {
      throw FileSystemException('has too many files', path);
    }
    if (entity is Directory) continue;
    final stat = entity.statSync();
    if (entity is! File || stat.type != FileSystemEntityType.file) {
      throw FileSystemException('is a link or a special file', name);
    }
    total += stat.size;
    if (stat.size > _limitOf(name) || total > Limits.packTotalBytes) {
      throw FileSystemException('is too large', name);
    }
    found[name] = entity;
  }
  return readBounded(found);
}

/// Reads [files], holding what is really read to the limit of each file and to
/// [maxTotal], in case files grew after they were listed.
Map<String, Uint8List> readBounded(
  Map<String, File> files, {
  int maxTotal = Limits.packTotalBytes,
}) {
  var left = maxTotal;
  final out = <String, Uint8List>{};
  for (final MapEntry(key: name, value: file) in files.entries) {
    final bytes = _readAtMost(file, min(_limitOf(name), left), name);
    left -= bytes.length;
    out[name] = bytes;
  }
  return out;
}

int _limitOf(String name) => switch (name) {
  'manifest.json' => Limits.manifestBytes,
  'story.json' => Limits.storyBytes,
  _ => Limits.mediaFileBytes,
};

Uint8List _readAtMost(File file, int limit, String name) {
  final input = file.openSync();
  try {
    final bytes = input.readSync(limit + 1);
    if (bytes.length > limit) throw FileSystemException('is too large', name);
    return bytes;
  } finally {
    input.closeSync();
  }
}
