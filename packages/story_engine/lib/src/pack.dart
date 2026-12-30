import 'dart:typed_data';

import 'issues.dart';
import 'model.dart';

/// A pack whose files, hashes, schema and references have been checked.
/// Obtain one from `loadPack`.
final class StoryPack {
  const StoryPack({
    required this.manifest,
    required this.story,
    required this.mediaBytes,
  });

  final PackManifest manifest;
  final StoryDef story;

  /// Media id to verified file bytes.
  final Map<String, Uint8List> mediaBytes;
}

final class PackFormatException implements Exception {
  const PackFormatException(this.issues);
  final List<Issue> issues;

  @override
  String toString() => 'PackFormatException:\n${issues.join('\n')}';
}
