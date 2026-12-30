import 'dart:io';
import 'dart:typed_data';

import 'package:story_engine/story_engine.dart';
import 'package:test/test.dart';

import '../bin/src/pack_directory.dart';
import 'fixture.dart';

void main() {
  for (final (id, endings) in [('sample_package', 4), ('sample_tea', 2)]) {
    group(id, () {
      late final Map<String, Uint8List> files;
      setUpAll(() async {
        files = await readPackDirectory(
          '../../apps/prototype/assets/packs/$id',
        );
      });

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
              s.next();
            } else {
              final open = view.choices.where((c) => c.enabled).toList();
              s.pick(open[(seed + step) % open.length].index);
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

  group('reading a folder refuses', () {
    late Directory folder;
    setUp(() {
      folder = Directory.systemTemp.createTempSync('dse');
      packFiles().forEach(
        (name, bytes) => File('${folder.path}/$name')
          ..createSync(recursive: true)
          ..writeAsBytesSync(bytes),
      );
    });
    tearDown(() => folder.deleteSync(recursive: true));

    void refuses(String what, void Function() breakIt) => test(what, () async {
      expect(await readPackDirectory(folder.path), hasLength(4));
      breakIt();
      await expectLater(
        readPackDirectory(folder.path),
        throwsA(isA<FileSystemException>()),
      );
    });

    refuses('a linked file', () {
      Link('${folder.path}/media/link.png').createSync('/etc/hostname');
    });
    refuses('a linked folder', () {
      Link('${folder.path}/more').createSync('/etc');
    });
    refuses('too many files', () {
      for (var i = 0; i < Limits.packFiles; i++) {
        File('${folder.path}/media/x$i.png').createSync();
      }
    });
    test('a link in place of the folder itself', () async {
      final parent = Directory.systemTemp.createTempSync('dse');
      addTearDown(() => parent.deleteSync(recursive: true));
      final link = Link('${parent.path}/link')..createSync(folder.path);
      for (final path in [link.path, '${link.path}/', '${link.path}/.']) {
        await expectLater(
          readPackDirectory(path),
          throwsA(isA<FileSystemException>()),
        );
      }
      expect(await readPackDirectory('${folder.path}/'), hasLength(4));
    });
    test('files that grew after they were listed', () {
      final files = {
        for (final name in ['media/bg.png', 'media/face.png'])
          name: File('${folder.path}/$name'),
      };
      final size = pixel.length;
      expect(readBounded(files, maxTotal: 2 * size), hasLength(2));
      files['media/face.png']!.writeAsBytesSync([...pixel, 0]);
      expect(
        () => readBounded(files, maxTotal: 2 * size),
        throwsA(
          isA<FileSystemException>().having(
            (e) => e.path,
            'path',
            'media/face.png',
          ),
        ),
      );
    });
    refuses('a large image', () {
      File('${folder.path}/media/x.png').openSync(mode: FileMode.write)
        ..truncateSync(Limits.mediaFileBytes + 1)
        ..closeSync();
    });
    refuses('a large total', () {
      const each = Limits.mediaFileBytes;
      for (var i = 0; i <= Limits.packTotalBytes ~/ each; i++) {
        File('${folder.path}/media/x$i.png').openSync(mode: FileMode.write)
          ..truncateSync(each)
          ..closeSync();
      }
    });
  });
}
