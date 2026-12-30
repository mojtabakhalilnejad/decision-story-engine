import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import '../bin/src/persian_help.dart';

void main() {
  test('every issue code has Persian help, and no other', () {
    final codes = {
      for (final file in Directory('lib/src').listSync().whereType<File>())
        for (final match in RegExp(
          "'([EW]_[A-Z_]+)'",
        ).allMatches(file.readAsStringSync()))
          match[1]!,
    };
    expect(persianHelp.keys.toSet(), codes);
  });

  test('--fa explains an issue below it', () async {
    final folder = Directory.systemTemp.createTempSync('dse');
    addTearDown(() => folder.deleteSync(recursive: true));
    final result = await Process.run(Platform.resolvedExecutable, [
      'bin/validate.dart',
      '--fa',
      folder.path,
    ], stdoutEncoding: utf8);
    expect(result.exitCode, 1);
    expect(result.stdout, contains(persianHelp['E_MISSING_FILE']));
  });
}
