import 'dart:io';

import 'package:story_engine/story_engine.dart';

import 'src/pack_directory.dart';
import 'src/persian_help.dart';

/// Exit code 0: valid. 1: the pack has errors. 2: wrong usage or unreadable.
Future<void> main(List<String> arguments) async {
  final persian = arguments.contains('--fa');
  final chapters = arguments.contains('--chapters');
  final paths = arguments.where((a) => !a.startsWith('--')).toList();
  final options = arguments.where((a) => a.startsWith('--'));
  if (paths.isEmpty ||
      options.any((a) => !{'--fa', '--chapters'}.contains(a))) {
    stderr.writeln(
      'usage: dart run story_engine:validate [--fa] [--chapters] <pack folder>...',
    );
    exitCode = 2;
    return;
  }
  for (final path in paths) {
    final ValidationResult result;
    try {
      result = validatePack(await readPackDirectory(path));
    } on FileSystemException catch (e) {
      stderr.writeln('${e.path}: ${e.message}');
      exitCode = 2;
      return;
    }
    for (final issue in result.issues) {
      stdout.writeln(issue);
      if (persian) stdout.writeln('  ${persianHelp[issue.code]}');
    }
    final report = result.report;
    stdout.writeln(
      '${result.isValid ? 'VALID' : 'INVALID'} $path'
      '${report == null ? '' : ' (${report.states} of ${Limits.exploredStates} states, '
                '${report.transitions} of ${Limits.exploredTransitions} steps, '
                '${report.reachedEndings.length} endings reached)'}',
    );
    if (chapters && report != null) {
      // Ids of facts, so keep it as private as the story.
      for (final c in report.chapters) {
        stdout.writeln(
          '  ${c.id}: ${c.states} states, ${c.entries} ways to start'
          '${c.carried.isEmpty ? '' : ', differing at least in ${c.carried.join(', ')}'}',
        );
      }
    }
    if (!result.isValid) exitCode = 1;
  }
}
