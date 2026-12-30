import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'explorer.dart';
import 'image_info.dart';
import 'issues.dart';
import 'limits.dart';
import 'model.dart';
import 'pack.dart';
import 'parser.dart';
import 'references.dart';

final class ValidationResult {
  const ValidationResult(this.issues, this.report);

  final List<Issue> issues;

  /// Null when the pack was too broken to explore.
  final ExplorationReport? report;

  bool get isValid => !issues.any((i) => i.isError);
}

/// Checks files, schema, references and media, and returns a playable pack.
/// Cheap enough to run on the phone. [files] maps pack-relative paths to
/// bytes. Throws [PackFormatException] listing every problem found.
StoryPack loadPack(Map<String, Uint8List> files) {
  final (:pack, :issues) = _load(files);
  if (pack == null) throw PackFormatException(issues);
  return pack;
}

/// Everything [loadPack] checks, plus an exhaustive walk of every reachable
/// state. Run it while authoring and in CI.
ValidationResult validatePack(Map<String, Uint8List> files) {
  final (:pack, :issues) = _load(files);
  if (pack == null) return ValidationResult(issues, null);
  final result = explore(pack.story);
  return ValidationResult([...issues, ...result.issues], result.report);
}

({StoryPack? pack, List<Issue> issues}) _load(Map<String, Uint8List> files) {
  final parser = PackParser();
  // Before anything is parsed or hashed.
  final size = files.values.fold(0, (sum, bytes) => sum + bytes.length);
  if (files.length > Limits.packFiles || size > Limits.packTotalBytes) {
    parser.error(
      'E_LIMIT',
      'pack',
      'more than ${Limits.packFiles} files or ${Limits.packTotalBytes} bytes',
    );
    return (pack: null, issues: parser.issues);
  }
  final manifestBytes = files['manifest.json'];
  final storyBytes = files['story.json'];
  for (final name in const ['manifest.json', 'story.json']) {
    if (!files.containsKey(name)) {
      parser.error('E_MISSING_FILE', name, 'is missing');
    }
  }
  if (manifestBytes == null || storyBytes == null) {
    return (pack: null, issues: parser.issues);
  }

  final manifest = parser.manifest(manifestBytes);
  final story = parser.story(storyBytes);
  if (manifest != null) _checkFiles(manifest, files, parser);
  if (manifest != null && story != null && parser.issues.isEmpty) {
    // Only on a cleanly parsed story: a skipped element would otherwise show
    // up a second time as a broken reference.
    parser.issues.addAll(checkReferences(manifest, story));
  }
  if (manifest == null ||
      story == null ||
      parser.issues.any((i) => i.isError)) {
    return (pack: null, issues: parser.issues);
  }
  return (
    pack: StoryPack(
      manifest: manifest,
      story: story,
      mediaBytes: {for (final m in manifest.media.values) m.id: files[m.path]!},
    ),
    issues: parser.issues,
  );
}

void _checkFiles(
  PackManifest manifest,
  Map<String, Uint8List> files,
  PackParser parser,
) {
  _checkHash(
    files['story.json']!,
    manifest.storyBytes,
    manifest.storySha256,
    'story.json',
    parser,
  );
  final allowed = {'manifest.json', 'story.json'};
  var total = 0;
  for (final media in manifest.media.values) {
    if (!allowed.add(media.path)) {
      parser.error('E_DUPLICATE', media.path, 'is listed twice');
      continue;
    }
    final bytes = files[media.path];
    if (bytes == null) {
      parser.error('E_MISSING_FILE', media.path, 'is missing');
      continue;
    }
    total += bytes.length;
    _checkHash(bytes, media.bytes, media.sha256, media.path, parser);
    final info = readImageInfo(bytes);
    final isPng = bytes.isNotEmpty && bytes[0] == 0x89;
    if (info == null || isPng != media.path.endsWith('.png')) {
      parser.error(
        'E_MEDIA_FORMAT',
        media.path,
        'is not a still image of the type its name says',
      );
    } else if (info.width != media.width || info.height != media.height) {
      parser.error(
        'E_MEDIA_SIZE',
        media.path,
        'has other dimensions than the manifest says',
      );
    }
  }
  if (total > Limits.mediaTotalBytes) {
    parser.error(
      'E_LIMIT',
      'media',
      'larger than ${Limits.mediaTotalBytes} bytes in total',
    );
  }
  for (final path in files.keys) {
    if (!allowed.contains(path)) {
      parser.error('E_EXTRA_FILE', path, 'is not listed in the manifest');
    }
  }
}

void _checkHash(
  Uint8List bytes,
  int size,
  String hash,
  String at,
  PackParser parser,
) {
  if (bytes.length != size || sha256.convert(bytes).toString() != hash) {
    parser.error(
      'E_HASH',
      at,
      'does not match the size or hash in the manifest',
    );
  }
}
