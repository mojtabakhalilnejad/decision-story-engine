import 'dart:io';

import 'package:story_engine/story_engine.dart';
import 'package:test/test.dart';

import '../bin/src/pack_directory.dart';

void main() {
  for (final (id, endings) in [('sample_package', 4), ('sample_tea', 2)]) {
    group(id, () {
      final files = readPackDirectory('../../apps/prototype/assets/packs/$id');

      test('is valid, synthetic and reaches every ending', () {
        final result = validatePack(files);
        expect(result.issues, isEmpty);
        expect(result.report!.reachedEndings, hasLength(endings));
        expect(loadPack(files).manifest.classification, 'synthetic');
      });

      test('random play always ends and survives a restore', () {
        final pack = loadPack(files);
        for (var seed = 0; seed < 200; seed++) {
          final s = StorySession.start(pack, seed: seed);
          for (var step = 0; !s.isFinished; step++) {
            expect(step, lessThan(200));
            final view = s.view;
            if (view.canAdvance) {
              s.advance();
            } else {
              final open = view.choices.where((c) => c.enabled).toList();
              s.choose(open[(seed + step) % open.length].index);
            }
          }
          final again = StorySession.restore(pack, s.toSave());
          expect(again.view.ending!.title, s.view.ending!.title);
        }
      });
    });
  }

  test('the command exits with 0, 1 and 2', () async {
    Future<int> run(String path) async => (await Process.run(
      Platform.resolvedExecutable,
      ['bin/validate.dart', path],
    )).exitCode;
    final temp = Directory.systemTemp.createTempSync('dse');
    addTearDown(() => temp.deleteSync(recursive: true));
    expect(await run('../../apps/prototype/assets/packs/sample_tea'), 0);
    expect(await run(temp.path), 1);
    expect(await run('${temp.path}/none'), 2);
  });
}
