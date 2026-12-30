import 'dart:io';

import 'package:dse_prototype/src/app.dart';
import 'package:dse_prototype/src/file_save_store.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:story_player/story_player.dart';

void main() {
  testWidgets('home explains a pack that failed its checks', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      PrototypeApp(
        loadPacks: () async => {'bad_pack': null},
        store: MemorySaveStore(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('سالم نیست'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('ظاهر:'), 80);
    await tester.tap(find.textContaining('ظاهر:'));
    await tester.pumpAndSettle();
    expect(find.textContaining('دفتر کاغذی'), findsOneWidget);
  });

  test('file store replaces saves and leaves no temporary file', () async {
    final root = await Directory.systemTemp.createTemp('dse_store');
    addTearDown(() => root.delete(recursive: true));
    final store = FileSaveStore(() async => root);
    expect(await store.read('a_pack'), isNull);
    await store.write('a_pack', 'one');
    await store.write('a_pack', 'two');
    expect(await store.read('a_pack'), 'two');
    expect(await Directory('${root.path}/saves').list().length, 1);
  });
}
