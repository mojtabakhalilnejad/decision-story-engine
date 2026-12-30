import 'dart:typed_data';

import 'explorer.dart';
import 'issues.dart';
import 'pack.dart';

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
StoryPack loadPack(Map<String, Uint8List> files) => throw UnimplementedError();

/// Everything [loadPack] checks, plus an exhaustive walk of every reachable
/// state. Run it while authoring and in CI.
ValidationResult validatePack(Map<String, Uint8List> files) =>
    throw UnimplementedError();
