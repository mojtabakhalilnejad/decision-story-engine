import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:story_engine/story_engine.dart';
import 'package:story_player/story_player.dart';

/// Never allowed to reach the screen.
const secretWords = ['hidden_owner', 'north_side', 'south_side', 'mystery'];

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

MediaEntry _image(String id, MediaKind kind, String alt) => MediaEntry(
  id: id,
  kind: kind,
  path: 'media/$id.png',
  alt: alt,
  bytes: _png.length,
  sha256: '',
  width: 1,
  height: 1,
);

const _northSide = TruthTest('hidden_owner', CompareOp.eq, 'north_side');

/// Two decisions, a relationship, a clue, a locked choice and two endings.
StoryPack fixturePack({String storySha256 = 'one'}) => StoryPack(
  manifest: PackManifest(
    packId: 'fixture',
    packVersion: '0.1.0',
    title: 'داستان آزمون',
    classification: 'synthetic',
    storyBytes: 0,
    storySha256: storySha256,
    media: {
      'bg': _image('bg', MediaKind.background, 'حیاط خالی'),
      'face': _image('face', MediaKind.portrait, 'چهرهٔ سارا'),
    },
  ),
  mediaBytes: {
    'bg': Uint8List.fromList(_png),
    'face': Uint8List.fromList(_png),
  },
  story: const StoryDef(
    packId: 'fixture',
    start: 'yard',
    variables: {
      'trust': VariableDef(
        id: 'trust',
        spec: ValueSpec.integer(0, 4),
        initial: 2,
        label: 'اعتماد',
        character: 'sara',
      ),
      'mystery': VariableDef(
        id: 'mystery',
        spec: ValueSpec.boolean(),
        initial: false,
      ),
    },
    truths: {
      'hidden_owner': TruthDef(
        id: 'hidden_owner',
        spec: ValueSpec.enumeration(['north_side', 'south_side']),
        draw: [Outcome('north_side', 1), Outcome('south_side', 1)],
      ),
    },
    clues: {
      'dust': ClueDef(
        id: 'dust',
        about: 'hidden_owner',
        note: 'روی پله گرد گچ بود.',
      ),
    },
    characters: {
      'sara': CharacterDef(
        id: 'sara',
        name: 'سارا',
        portraits: {'calm': 'face'},
      ),
    },
    scenes: {
      'yard': SceneDef(
        id: 'yard',
        background: 'bg',
        onEnter: [],
        lines: [
          LineDef(id: 'l1', text: 'حیاط ساکت است و یک توپ وسط آن مانده.'),
          LineDef(
            id: 'l2',
            speaker: 'sara',
            mood: 'calm',
            text: 'این توپ از صبح همین‌جا بوده است. من دیدم که کسی دنبالش نیامد، ولی مطمئن نیستم مال کدام طرف حیاط باشد.',
            reveal: 'dust',
          ),
        ],
        exit: ChoiceExit([
          ChoiceDef(
            id: 'ask',
            text: 'از سارا بیشتر می‌پرسم و به حرفش با دقت گوش می‌دهم',
            effects: [AddVar('trust', 1)],
            next: [RouteDef('gate')],
          ),
          ChoiceDef(
            id: 'climb',
            text: 'از دیوار بالا می‌روم',
            when: VarTest('trust', CompareOp.gte, 4),
            locked: 'سارا هنوز به شما اعتماد کافی ندارد',
            next: [RouteDef('gate')],
          ),
          ChoiceDef(
            id: 'leave',
            text: 'توپ را رها می‌کنم',
            next: [RouteDef('quiet')],
          ),
        ]),
      ),
      'gate': SceneDef(
        id: 'gate',
        background: 'bg',
        onEnter: [],
        lines: [LineDef(id: 'l1', text: 'به در می‌رسید.')],
        exit: RouteExit([RouteDef('done_north', _northSide), RouteDef('done')]),
      ),
      'done_north': SceneDef(
        id: 'done_north',
        background: 'bg',
        onEnter: [],
        lines: [LineDef(id: 'l1', text: 'در باز می‌شود.')],
        exit: EndingExit('open'),
      ),
      'done': SceneDef(
        id: 'done',
        background: 'bg',
        onEnter: [],
        lines: [LineDef(id: 'l1', text: 'در باز می‌شود.')],
        exit: EndingExit('open'),
      ),
      'quiet': SceneDef(
        id: 'quiet',
        background: 'bg',
        onEnter: [],
        lines: [LineDef(id: 'l1', text: 'حیاط دوباره ساکت است.')],
        exit: EndingExit('quiet'),
      ),
    },
    endings: {
      'open': EndingDef(
        id: 'open',
        title: 'درِ باز',
        text: 'توپ به صاحبش رسید.',
      ),
      'quiet': EndingDef(id: 'quiet', title: 'سکوت', text: 'کسی چیزی نفهمید.'),
    },
  ),
);

final class BrokenStore implements SaveStore {
  @override
  Future<String?> read(String packId) => Future.error(StateError('disk'));

  @override
  Future<void> write(String packId, String save) =>
      Future.error(StateError('disk'));
}

/// Holds every write until [release] is called.
final class SlowStore implements SaveStore {
  final MemorySaveStore disk = MemorySaveStore();
  final List<Completer<void>> _waiting = [];

  @override
  Future<String?> read(String packId) => disk.read(packId);

  @override
  Future<void> write(String packId, String save) async {
    final gate = Completer<void>();
    _waiting.add(gate);
    await gate.future;
    await disk.write(packId, save);
  }

  void release() {
    for (final gate in _waiting) {
      gate.complete();
    }
    _waiting.clear();
  }
}

/// Two scenes in a row whose buttons sit at the same place.
StoryPack twoQuickScenes({int lines = 1}) {
  final base = fixturePack();
  SceneDef scene(String id, String text, String next) => SceneDef(
    id: id,
    background: 'bg',
    onEnter: const [],
    lines: [
      for (var i = 1; i <= lines; i++) LineDef(id: 'l$i', text: '$text $i'),
    ],
    exit: ChoiceExit([
      ChoiceDef(id: 'go', text: 'می‌روم', next: [RouteDef(next)]),
      const ChoiceDef(id: 'stay', text: 'می‌مانم', next: [RouteDef('quiet')]),
    ]),
  );
  return StoryPack(
    manifest: base.manifest,
    mediaBytes: base.mediaBytes,
    story: StoryDef(
      packId: 'fixture',
      start: 'one',
      variables: const {},
      truths: const {},
      clues: const {},
      characters: const {},
      scenes: {
        'one': scene('one', 'صحنهٔ یک', 'two'),
        'two': scene('two', 'صحنهٔ دو', 'done'),
        'done': base.story.scenes['done']!,
        'quiet': base.story.scenes['quiet']!,
      },
      endings: base.story.endings,
    ),
  );
}

const rainLook = LookDef(
  id: 'rain',
  background: 0x0b1014,
  surface: 0x141c22,
  onSurface: 0xf2efe8,
  muted: 0xa9b4b8,
  accent: 0xe0574f,
  onAccent: 0x120505,
  outline: 0x4a5a63,
  vignette: 60,
);

/// Two chapters with a look for the first only, a claim and a dated clue.
StoryPack chapterPack() {
  final base = fixturePack();
  SceneDef scene(
    String id,
    String chapter,
    List<LineDef> lines,
    SceneExit exit,
  ) => SceneDef(
    id: id,
    background: 'bg',
    onEnter: const [],
    lines: lines,
    exit: exit,
    chapter: chapter,
  );
  final scenes = [
    scene('one', 'first', const [
      LineDef(id: 'l1', text: 'باران می‌بارد.'),
      LineDef(id: 'l2', text: 'سارا حرف می‌زند.', reveal: 'claim'),
      LineDef(id: 'l3', text: 'ردی روی زمین است.', reveal: 'trace'),
    ], const RouteExit([RouteDef('two')])),
    scene(
      'two',
      'second',
      const [LineDef(id: 'l1', text: 'صبح شده است.')],
      const ChoiceExit([
        ChoiceDef(id: 'go', text: 'می‌روم', next: [RouteDef('done')]),
        ChoiceDef(id: 'stay', text: 'می‌مانم', next: [RouteDef('done')]),
      ]),
    ),
    scene('done', 'second', const [
      LineDef(id: 'l1', text: 'تمام شد.'),
    ], const EndingExit('open')),
  ];
  return StoryPack(
    manifest: base.manifest,
    mediaBytes: base.mediaBytes,
    story: StoryDef(
      packId: 'fixture',
      start: 'one',
      variables: const {},
      truths: base.story.truths,
      clues: const {
        'trace': ClueDef(
          id: 'trace',
          about: 'hidden_owner',
          note: 'رد کفش روی گل بود.',
        ),
        'claim': ClueDef(
          id: 'claim',
          about: 'hidden_owner',
          note: 'کسی از در پشتی بیرون رفت.',
          topic: 'night',
          source: 'sara',
          time: ClueTime(1, 'سه‌شنبه، ۲۱:۴۰'),
        ),
      },
      characters: base.story.characters,
      scenes: {for (final s in scenes) s.id: s},
      endings: base.story.endings,
      chapters: const {
        'first': ChapterDef(id: 'first', title: 'باران', look: 'rain'),
        'second': ChapterDef(id: 'second', title: 'صبح'),
      },
      looks: const {'rain': rainLook},
      topics: const {'night': TopicDef(id: 'night', title: 'آن شب')},
    ),
  );
}

/// Real font files, so that overflow tests measure real text.
Future<void> loadFonts() async {
  final loader = FontLoader('packages/story_player/Vazirmatn');
  for (final weight in ['Regular', 'Bold']) {
    final bytes = File('assets/fonts/Vazirmatn-$weight.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}

Future<StoryController> openGame({SaveStore? store, StoryPack? pack}) =>
    StoryController.open(
      pack: pack ?? fixturePack(),
      store: store ?? MemorySaveStore(),
      newSeed: () => 7,
    );

Future<void> pumpGame(
  WidgetTester tester,
  StoryController game, {
  StorySkin skin = const NightCorridorSkin(),
  Size size = const Size(320, 568),
  double textScale = 1.3,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    MaterialApp(
      home: StoryPlayerScreen(controller: game, skin: skin),
    ),
  );
  await tester.pumpAndSettle();
}

/// Scrolls to [finder] if needed, then taps it.
Future<void> tapOn(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
