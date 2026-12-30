import 'dart:io';

import 'package:story_engine/story_engine.dart';

import 'src/pack_directory.dart';

/// Exit code 0: valid. 1: the pack has errors. 2: wrong usage or unreadable.
void main(List<String> arguments) {
  if (arguments.isEmpty) {
    stderr.writeln('usage: dart run story_engine:validate <pack folder>...');
    exitCode = 2;
    return;
  }
  for (final path in arguments) {
    final ValidationResult result;
    try {
      result = validatePack(readPackDirectory(path));
    } on FileSystemException catch (e) {
      stderr.writeln('${e.path}: ${e.message}');
      exitCode = 2;
      return;
    }
    result.issues.forEach(stdout.writeln);
    final report = result.report;
    stdout.writeln(
      '${result.isValid ? 'VALID' : 'INVALID'} $path'
      '${report == null ? '' : ' (${report.states} states, '
                '${report.reachedEndings.length} endings reached)'}',
    );
    if (!result.isValid) exitCode = 1;
  }
}
