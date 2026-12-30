import 'dart:io';

import 'package:story_engine/story_engine.dart';

import 'src/pack_directory.dart';

/// Prints chapter and ending titles, so do not run it on a private story where
/// the output is public.
Future<void> main(List<String> arguments) async {
  if (arguments.length != 1) {
    stderr.writeln('usage: dart run story_engine:playtest <pack folder>');
    exitCode = 2;
    return;
  }
  try {
    final report = playtest(loadPack(await readPackDirectory(arguments[0])));
    void row(String name, Spread s) => stdout.writeln(
      '$name: ${s.median.round()} (${s.low.round()} to ${s.high.round()})',
    );
    stdout.writeln('${report.games} random games, median (lowest to highest)');
    row('minutes', report.minutes);
    row('decisions', report.decisions);
    row('notebook entries', report.notes);
    report.chapterMinutes.forEach((name, s) => row('minutes in $name', s));
    report.endings.forEach(
      (name, count) => stdout.writeln('ending "$name": $count games'),
    );
    if (report.unfinished > 0) {
      stdout.writeln('${report.unfinished} games never reached an ending');
    }
  } on PackFormatException catch (e) {
    e.issues.forEach(stderr.writeln);
    exitCode = 1;
  } on FileSystemException catch (e) {
    stderr.writeln('${e.path}: ${e.message}');
    exitCode = 2;
  }
}
