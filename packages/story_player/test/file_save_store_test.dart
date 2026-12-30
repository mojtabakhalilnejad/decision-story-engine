import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:story_engine/story_engine.dart';
import 'package:story_player/story_player.dart';

void main() {
  late Directory root;
  late FileSaveStore store;
  File save(String name) => File('${root.path}/saves/$name');

  setUp(() async {
    root = await Directory.systemTemp.createTemp('dse_store');
    store = FileSaveStore(() async => root);
  });
  tearDown(() => root.delete(recursive: true));

  test('replaces saves and leaves no temporary file', () async {
    expect(await store.read('a_pack'), isNull);
    await store.write('a_pack', 'one');
    await store.write('a_pack', 'two');
    expect(await store.read('a_pack'), 'two');
    expect(Directory('${root.path}/saves').listSync(), hasLength(1));
  });

  test('refuses an id that is not a plain pack id', () async {
    for (final id in ['../x', 'a/b', '', 'A', '.', 'a' * 49, 'a\n', '/etc/x']) {
      await expectLater(store.read(id), throwsArgumentError);
      await expectLater(store.write(id, 'x'), throwsArgumentError);
    }
    expect(root.listSync(recursive: true), isEmpty);
  });

  test('refuses a relative save folder', () async {
    final relative = FileSaveStore(() async => Directory('somewhere'));
    await expectLater(relative.read('a_pack'), throwsArgumentError);
  });

  test('refuses a link in place of the root', () async {
    final real = await Directory.systemTemp.createTemp('dse_real');
    addTearDown(() => real.delete(recursive: true));
    final link = Link('${root.path}/link')..createSync(real.path);
    for (final path in [link.path, '${link.path}/', '${link.path}/.']) {
      final linked = FileSaveStore(() async => Directory(path));
      await expectLater(
        linked.write('a_pack', 'x'),
        throwsA(isA<FileSystemException>()),
      );
      await expectLater(
        linked.read('a_pack'),
        throwsA(isA<FileSystemException>()),
      );
    }
    expect(real.listSync(), isEmpty);
    final slash = FileSaveStore(() async => Directory('${real.path}/'));
    await slash.write('a_pack', 'x');
    expect(await slash.read('a_pack'), 'x');
  });

  test(
    'refuses links in place of the folder, save or temporary file',
    () async {
      final outside = await Directory.systemTemp.createTemp('dse_outside');
      addTearDown(() => outside.delete(recursive: true));
      final target = File('${outside.path}/target')..writeAsStringSync('keep');

      final folder = Link('${root.path}/saves')..createSync(outside.path);
      await expectLater(
        store.write('a_pack', 'x'),
        throwsA(isA<FileSystemException>()),
      );
      folder.deleteSync();

      await store.write('b_pack', 'x');
      Link(save('a_pack.dsesave').path).createSync(target.path);
      await expectLater(
        store.read('a_pack'),
        throwsA(isA<FileSystemException>()),
      );
      Link(save('b_pack.dsesave.tmp').path).createSync(target.path);
      await expectLater(
        store.write('b_pack', 'y'),
        throwsA(isA<FileSystemException>()),
      );
      expect(target.readAsStringSync(), 'keep');
    },
  );

  test('reports a save that is too large or not text as damaged', () async {
    final corrupt = throwsA(
      isA<SaveException>().having(
        (e) => e.problem,
        'problem',
        SaveProblem.corrupt,
      ),
    );
    await store.write('a_pack', 'x' * Limits.saveBytes);
    expect(await store.read('a_pack'), hasLength(Limits.saveBytes));
    save('a_pack.dsesave').openSync(mode: FileMode.write)
      ..truncateSync(1 << 32)
      ..closeSync();
    await expectLater(store.read('a_pack'), corrupt);
    save('a_pack.dsesave').writeAsBytesSync([0xff, 0xfe, ...utf8.encode('x')]);
    await expectLater(store.read('a_pack'), corrupt);
    await expectLater(
      store.write('a_pack', 'x' * (Limits.saveBytes + 1)),
      throwsArgumentError,
    );
  });
}
