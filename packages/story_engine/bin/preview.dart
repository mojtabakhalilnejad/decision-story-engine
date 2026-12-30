import 'dart:io';

import 'package:story_engine/story_engine.dart';

import 'src/pack_directory.dart';

/// Writes to a file instead of the terminal, so that a private story does not
/// end up in a log by accident.
Future<void> main(List<String> arguments) async {
  if (arguments.length != 2) {
    stderr.writeln(
      'usage: dart run story_engine:preview <pack folder> <file.html>',
    );
    exitCode = 2;
    return;
  }
  try {
    final pack = loadPack(await readPackDirectory(arguments[0]));
    File(arguments[1]).writeAsStringSync(storyPreview(pack));
  } on PackFormatException catch (e) {
    e.issues.forEach(stderr.writeln);
    exitCode = 1;
  } on FileSystemException catch (e) {
    stderr.writeln('${e.path}: ${e.message}');
    exitCode = 2;
  }
}
