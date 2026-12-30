import 'dart:async';

import 'package:dse_prototype/src/app.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:story_engine/story_engine.dart';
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

  group('opening a story', () {
    late _SlowStore store;

    Future<void> start(WidgetTester tester) async {
      store = _SlowStore();
      await tester.pumpWidget(
        PrototypeApp(loadPacks: () async => {'tiny': _pack}, store: store),
      );
      await tester.pumpAndSettle();
    }

    final title = find.text('داستان کوچک');
    final home = find.textContaining('ظاهر:');
    final player = find.byType(StoryPlayerScreen, skipOffstage: false);

    testWidgets('a double tap opens it once', (tester) async {
      await start(tester);
      store.holdReads = true;
      final at = tester.getCenter(title);
      await tester.tapAt(at);
      await tester.tapAt(at);
      await tester.pump();
      await tester.tapAt(at);
      expect(store.reads, 1);
      store.release();
      await tester.pumpAndSettle();
      expect(player, findsOneWidget);
      await tester.tap(find.byTooltip('بازگشت'));
      await tester.pumpAndSettle();
      expect(home, findsOneWidget);
      expect(player, findsNothing);
    });

    testWidgets('reopening after Back waits for the last save', (tester) async {
      await start(tester);
      await tester.tap(title);
      await tester.pumpAndSettle();
      store.holdWrites = true;
      await tester.tap(find.text('ادامه'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('بازگشت'));
      await tester.pumpAndSettle();

      await tester.tap(title);
      await tester.tap(title);
      await tester.pumpAndSettle();
      expect(store.reads, 1, reason: 'the save is still being written');
      expect(player, findsNothing);

      store.release();
      await tester.pumpAndSettle();
      expect(store.reads, 2);
      expect(player, findsOneWidget);
      expect(find.text('خط دو'), findsOneWidget);
    });

    testWidgets('a failed save does not block reopening', (tester) async {
      await start(tester);
      await tester.tap(title);
      await tester.pumpAndSettle();
      store.failWrites = true;
      await tester.tap(find.text('ادامه'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('بازگشت'));
      await tester.pumpAndSettle();
      await tester.tap(title);
      await tester.pumpAndSettle();
      expect(player, findsOneWidget);
    });
  });
}

/// Independent of the bundled packs, so it also runs in a game made with
/// `tool/new_game.py`.
final _pack = StoryPack(
  manifest: const PackManifest(
    packId: 'tiny',
    packVersion: '0.1.0',
    title: 'داستان کوچک',
    classification: 'synthetic',
    storyBytes: 0,
    storySha256: '',
    media: {
      'bg': MediaEntry(
        id: 'bg',
        kind: MediaKind.background,
        path: 'media/bg.png',
        alt: 'زمینه',
        bytes: 0,
        sha256: '',
        width: 1,
        height: 1,
      ),
    },
  ),
  mediaBytes: {'bg': Uint8List(0)},
  story: const StoryDef(
    packId: 'tiny',
    start: 'room',
    variables: {},
    truths: {},
    clues: {},
    characters: {},
    scenes: {
      'room': SceneDef(
        id: 'room',
        background: 'bg',
        onEnter: [],
        lines: [
          LineDef(id: 'one', text: 'خط یک'),
          LineDef(id: 'two', text: 'خط دو'),
        ],
        exit: EndingExit('end'),
      ),
    },
    endings: {'end': EndingDef(id: 'end', title: 'تمام', text: 'پایان')},
  ),
);

final class _SlowStore implements SaveStore {
  final _disk = MemorySaveStore();
  final _waiting = <Completer<void>>[];
  bool holdReads = false;
  bool holdWrites = false;
  bool failWrites = false;
  int reads = 0;

  Future<void> _gate(bool hold) {
    if (!hold) return Future.value();
    _waiting.add(Completer());
    return _waiting.last.future;
  }

  void release() {
    holdReads = holdWrites = false;
    for (final gate in _waiting) {
      gate.complete();
    }
    _waiting.clear();
  }

  @override
  Future<String?> read(String packId) async {
    reads++;
    await _gate(holdReads);
    return _disk.read(packId);
  }

  @override
  Future<void> write(String packId, String save) async {
    await _gate(holdWrites);
    if (failWrites) throw StateError('disk');
    await _disk.write(packId, save);
  }
}
