import 'dart:math';

import 'package:story_engine/story_engine.dart';
import 'package:test/test.dart';

import 'fixture.dart';

const _look = {
  'id': 'rain', 'background': '#0b1014', 'surface': '#141c22', //
  'onSurface': '#f2efe8', 'muted': '#a9b4b8', 'accent': '#e0574f',
  'onAccent': '#120505', 'outline': '#4a5a63', 'vignette': 60,
};

List<Object?> _list(Object? value) => value! as List<Object?>;

/// The fixture in two chapters: "room" and "pause", then the endings. The two
/// clues share a topic, one is a claim and both have a time.
void _chapters(Json s) {
  s['chapters'] = <Json>[
    {'id': 'first', 'title': 'یک', 'look': 'rain'},
    {'id': 'second', 'title': 'دو'},
  ];
  s['looks'] = <Json>[
    {..._look},
    {..._look, 'id': 'dawn', 'accent': '#e8c15a'},
  ];
  s['topics'] = <Json>[
    {'id': 'night', 'title': 'آن شب'},
  ];
  for (final scene in _list(s['scenes']).cast<Json>()) {
    scene['chapter'] = ['room', 'pause'].contains(scene['id'])
        ? 'first'
        : 'second';
  }
  byId(s['scenes'], 'pause')['look'] = 'dawn';
  byId(s['clues'], 'clue_one')
    ..['topic'] = 'night'
    ..['source'] = 'friend'
    ..['time'] = {'order': 20, 'label': 'ساعت ۲۰'};
  byId(s['clues'], 'clue_two')['topic'] = 'night';
}

StoryPack _pack([void Function(Json)? edit]) => loadPack(
  packFiles(
    editStory: (s) {
      _chapters(s);
      edit?.call(s);
    },
  ),
);

StorySession _start(StoryPack pack, {required bool left}) {
  for (var seed = 0; ; seed++) {
    final game = StorySession.start(pack, seed: seed)..next();
    if ((game.view.line.speakerName != null) == left) return game;
  }
}

/// A made-up long story: chapters that each end by folding what was found
/// into one number. Text is filler; only the size and shape matter.
///
/// Later chapters also remark on every clue of the earlier ones, in lines that
/// change nothing.
Json longStory({required int chapters, required int rooms, int clueEvery = 8}) {
  final scenes = <Json>[];
  final clues = <Json>[];
  final variables = <Json>[
    {'id': 'visits', 'type': 'int', 'min': 0, 'max': 3, 'initial': 0},
  ];
  final truths = <Json>[];
  final text = 'متن ساختگی ' * 14;
  List<Json> lines(int count) => [
    for (var l = 0; l < count; l++) {'id': 'line_$l', 'text': text},
  ];
  for (var c = 0; c < chapters; c++) {
    truths.add({
      'id': 'fact_$c', 'type': 'bool', //
      'draw': [
        for (final v in [true, if (c < 3) false]) {'value': v, 'weight': 1},
      ],
    });
    variables.add({'id': 'grade_$c', 'type': 'bool', 'initial': false});
    for (var r = 0; r < rooms; r++) {
      final id = 'room_${c}_$r';
      final next = r + 1 < rooms ? 'room_${c}_${r + 1}' : 'fold_$c';
      final hasClue = r % clueEvery == 0;
      if (hasClue) {
        clues.add({
          'id': 'sign_${c}_$r', 'about': 'fact_$c', 'note': 'یادداشت', //
          'topic': 'topic_${r % 3}', 'time': {'order': r, 'label': 'ساعت $r'},
        });
      }
      scenes.add({
        'id': id, 'chapter': 'chapter_$c', 'background': 'bg', //
        'lines': [
          ...lines(8),
          for (var past = 0; past < c; past++)
            if (r % clueEvery == 0)
              {
                'id': 'remark_$past', 'text': text, //
                'when': {'clue': 'sign_${past}_$r'},
              },
        ],
        'choices': [
          {
            'id': 'search', 'text': 'می‌گردم', //
            'next': [
              {'to': 'near_${c}_$r'},
            ],
          },
          {
            'id': 'go_on', 'text': 'می‌روم', //
            'next': [
              {'to': 'far_${c}_$r'},
            ],
          },
        ],
      });
      for (final side in ['near', 'far']) {
        scenes.add({
          'id': '${side}_${c}_$r', 'chapter': 'chapter_$c', //
          'background': 'bg',
          'lines': [
            ...lines(7),
            if (hasClue && (side == 'near' || r == 0))
              for (final v in [true, if (c < 3) false])
                {
                  'id': 'sign_$v', 'text': text, 'reveal': 'sign_${c}_$r', //
                  'when': {'truth': 'fact_$c', 'op': 'eq', 'value': v},
                },
          ],
          'next': [
            {'to': next},
          ],
        });
      }
    }
    scenes.add({
      'id': 'fold_$c', 'chapter': 'chapter_$c', 'background': 'bg', //
      'onEnter': [
        for (var r = 0; r < rooms; r += clueEvery)
          {
            'add': 'visits', 'by': 1, //
            'when': {'clue': 'sign_${c}_$r'},
          },
        {
          'set': 'grade_$c', 'value': true, //
          'when': {'var': 'visits', 'op': 'gte', 'value': 2},
        },
        {'set': 'visits', 'value': 0},
      ],
      'lines': lines(3),
      'next': [
        {'to': c + 1 < chapters ? 'room_${c + 1}_0' : 'last'},
      ],
    });
  }
  scenes.add({
    'id': 'last', 'chapter': 'chapter_${chapters - 1}', 'background': 'bg', //
    'lines': lines(4),
    'next': [
      {
        'to': 'good',
        'when': {
          'all': [
            for (var c = 0; c < chapters; c++)
              {'var': 'grade_$c', 'op': 'eq', 'value': true},
          ],
        },
      },
      {'to': 'bad'},
    ],
  });
  for (final id in ['good', 'bad']) {
    scenes.add({
      'id': id, 'chapter': 'chapter_${chapters - 1}', 'background': 'bg', //
      'lines': lines(2), 'ending': 'end_$id',
    });
  }
  return {
    'start': 'room_0_0',
    'variables': variables, 'truths': truths, 'clues': clues, //
    'characters': <Json>[], 'scenes': scenes,
    'chapters': [
      for (var c = 0; c < chapters; c++)
        {'id': 'chapter_$c', 'title': 'فصل ساختگی'},
    ],
    'topics': [
      for (var t = 0; t < 3; t++) {'id': 'topic_$t', 'title': 'دسته'},
    ],
    'endings': [
      for (final id in ['good', 'bad'])
        {'id': 'end_$id', 'title': 'پایان', 'text': 'متن'},
    ],
  };
}

void main() {
  test('a story with chapters, looks and topics is valid', () {
    final result = validatePack(packFiles(editStory: _chapters));
    expect(result.issues, isEmpty);
  });

  group('refused:', () {
    final cases = <String, (String, void Function(Json))>{
      'a scene without a chapter': (
        'E_MISSING_KEY',
        (s) => byId(s['scenes'], 'good').remove('chapter'),
      ),
      'an unknown chapter': (
        'E_REFERENCE',
        (s) => byId(s['scenes'], 'good')['chapter'] = 'third',
      ),
      'a chapter when none are declared': (
        'E_REFERENCE',
        (s) => s.remove('chapters'),
      ),
      'a route back to an earlier chapter': (
        'E_CHAPTER_ORDER',
        (s) => byId(s['scenes'], 'pause')['chapter'] = 'second',
      ),
      'a start in a later chapter': (
        'E_CHAPTER_ORDER',
        (s) => s['chapters'] = _list(s['chapters']).reversed.toList(),
      ),
      'an unknown look': (
        'E_REFERENCE',
        (s) => byId(s['scenes'], 'good')['look'] = 'fog',
      ),
      'an unknown chapter look': (
        'E_REFERENCE',
        (s) => byId(s['chapters'], 'second')['look'] = 'fog',
      ),
      'an unknown topic': (
        'E_REFERENCE',
        (s) => byId(s['clues'], 'clue_one')['topic'] = 'day',
      ),
      'an unknown source': (
        'E_REFERENCE',
        (s) => byId(s['clues'], 'clue_one')['source'] = 'nobody',
      ),
      for (final (key, color) in [
        ('onSurface', '#404040'),
        ('muted', '#50585c'),
        ('accent', '#5a1010'),
        ('onAccent', '#e0a09f'),
      ])
        'unreadable $key': (
          'E_CONTRAST',
          (s) => byId(s['looks'], 'rain')[key] = color,
        ),
      'a color by name': (
        'E_VALUE',
        (s) => byId(s['looks'], 'rain')['accent'] = 'red',
      ),
      'too dark an edge': (
        'E_LIMIT',
        (s) => byId(s['looks'], 'rain')['vignette'] = 101,
      ),
      'a time without a label': (
        'E_MISSING_KEY',
        (s) => byId(s['clues'], 'clue_one')['time'] = {'order': 1},
      ),
      'an effect condition on something unknown': (
        'E_REFERENCE',
        (s) => byId(s['scenes'], 'pause')['onEnter'] = [
          {
            'set': 'asked', 'value': true, //
            'when': {'clue': 'nothing'},
          },
        ],
      ),
    };
    cases.forEach((name, value) {
      final (code, edit) = value;
      test(name, () {
        final issues = validatePack(
          packFiles(
            editStory: (s) {
              _chapters(s);
              edit(s);
            },
          ),
        ).issues;
        expect(
          issues.where((i) => i.isError).map((i) => i.code),
          contains(code),
        );
      });
    });
  });

  group('a conditional effect cannot smuggle a truth', () {
    void remember(Json s) {
      byId(byId(s['scenes'], 'room')['choices'], 'ask')['effects'] = [
        {'set': 'asked', 'value': true},
        {'set': 'luck', 'value': true, 'when': whenTruth('left')},
      ];
    }

    Set<String> errors(void Function(Json) edit) => {
      for (final i in validatePack(packFiles(editStory: edit)).issues)
        if (i.isError) i.code,
    };

    test('into whether a choice is offered', () {
      expect(errors(remember), isEmpty);
      expect(
        errors((s) {
          remember(s);
          byId(byId(s['scenes'], 'room')['choices'], 'gamble')['when'] = {
            'var': 'luck', 'op': 'eq', 'value': false, //
          };
        }),
        contains('E_CHOICE_READS_HIDDEN'),
      );
    });

    test('into a result the player had no clue about', () {
      expect(
        errors((s) {
          remember(s);
          // The signs no longer depend on the truth, so they are no evidence.
          for (final id in ['sign_one', 'sign_two']) {
            byId(byId(s['scenes'], 'room')['lines'], id).remove('when');
          }
          final left = byId(byId(s['scenes'], 'room')['choices'], 'go_left');
          left['next'] = [
            {
              'to': 'good', //
              'when': {'var': 'luck', 'op': 'eq', 'value': true},
            },
            {'to': 'bad'},
          ];
        }),
        contains('E_UNFAIR_DECISION'),
      );
    });
  });

  test('effects with a condition run in order and only when it holds', () {
    final pack = _pack((s) {
      byId(byId(s['scenes'], 'room')['choices'], 'ask')['effects'] = [
        {'set': 'asked', 'value': true},
        {
          'add': 'trust', 'by': 1, //
          'when': {'var': 'asked', 'op': 'eq', 'value': true},
        },
        {
          'add': 'trust', 'by': -2, //
          'when': {'var': 'trust', 'op': 'lt', 'value': 2},
        },
      ];
    });
    final game = _start(pack, left: true)..pick(0);
    expect(game.view.status.single.number, 2);
  });

  group('the view', () {
    test('shows the chapter, once as an opening', () {
      final game = StorySession.start(_pack(), seed: 1);
      expect(game.view.opensChapter, isTrue);
      expect(game.view.chapters.map((c) => (c.number, c.title)), [(1, 'یک')]);
      game.next();
      expect(game.view.opensChapter, isFalse);
      game.pick(0); // still the first chapter
      expect(game.view.opensChapter, isFalse);
      expect(game.view.chapters, hasLength(1));
      game
        ..next()
        ..next()
        ..next()
        ..pick(1);
      expect(game.view.opensChapter, isTrue);
      expect(game.view.chapters.last.number, 2);
    });

    test('takes the look of the scene, else of the chapter', () {
      final game = _start(_pack(), left: true);
      expect(game.view.look!.accent, 0xe0574f);
      expect(game.view.look!.vignette, 60);
      game.pick(0);
      expect(game.view.look!.accent, 0xe8c15a);
      game
        ..next()
        ..next()
        ..next()
        ..pick(1);
      expect(game.view.look, isNull);
    });

    test('describes clues without naming what they are about', () {
      final game = _start(_pack(), left: true);
      final note = game.view.notes.single;
      expect(note.text, 'یادداشت یک');
      expect(note.topic, 'آن شب');
      expect(note.sourceName, 'دوست');
      expect(note.timeLabel, 'ساعت ۲۰');
      expect(note.isNew, isTrue);
      expect(game.view.timeline.single.text, note.text);
      game.pick(0);
      expect(game.view.notes.single.isNew, isFalse);

      final other = _start(_pack(), left: false);
      expect(other.view.notes.single.sourceName, isNull);
      expect(other.view.timeline, isEmpty);
    });

    test('sorts notes by topic and the timeline by time', () {
      final pack = _pack((s) {
        final lines = byId(s['scenes'], 'room')['lines'];
        byId(lines, 'sign_one').remove('when');
        byId(lines, 'sign_two').remove('when');
        byId(s['clues'], 'clue_one').remove('topic');
        byId(s['clues'], 'clue_two')['time'] = {'order': 5, 'label': 'زودتر'};
        byId(s['clues'], 'clue_one')['time'] = {'order': 9, 'label': 'دیرتر'};
      });
      final view =
          (StorySession.start(pack, seed: 1)
                ..next()
                ..next())
              .view;
      expect(view.notes.map((n) => n.topic), ['آن شب', null]);
      expect(view.timeline.map((n) => n.timeLabel), ['زودتر', 'دیرتر']);
    });
  });

  group('returning to a chapter', () {
    test('restores the start of it and keeps the hidden facts', () {
      final game = StorySession.start(_pack(), seed: 3)
        ..next()
        ..pick(0)
        ..next()
        ..next()
        ..next()
        ..pick(1);
      final second = game.view;
      expect(second.chapters, hasLength(2));

      final again = game.returnToChapter(1, turn: second.turn)!;
      expect(again.view.opensChapter, isTrue);
      expect(again.decisionCount, 2);
      expect(again.view.status.single.number, second.status.single.number);
      expect(again.view.turn, greaterThan(second.turn));

      final first = game.returnToChapter(0, turn: second.turn)!;
      expect(first.decisionCount, 0);
      expect(first.view.chapters, hasLength(1));
      expect(first.view.status.single.number, 1);
      expect((first..next()).view.notes.single.text, second.notes.single.text);
      expect(
        StorySession.restore(game.pack, first.toSave()).view.line.text,
        first.view.line.text,
      );
    });

    test('refuses a stale turn and a chapter not reached', () {
      final game = StorySession.start(_pack(), seed: 3);
      expect(game.returnToChapter(1, turn: game.view.turn), isNull);
      expect(game.returnToChapter(-1, turn: game.view.turn), isNull);
      final turn = game.view.turn;
      game.next();
      expect(game.returnToChapter(0, turn: turn), isNull);
    });
  });

  test('a story of several hours can be proved, played and restored', () {
    final files = packFiles(
      editStory: (s) =>
          s.addAll(longStory(chapters: 6, rooms: 40, clueEvery: 5)),
    );
    final result = validatePack(files);
    expect(result.issues.where((i) => i.isError), isEmpty);
    final report = result.report!;
    expect(report.reachedEndings, hasLength(2));
    // 48 clues that later lines remark on, in well under the limit.
    expect(report.states, lessThan(100000));
    expect(report.chapters, hasLength(6));
    expect(report.chapters.fold(0, (sum, c) => sum + c.states), report.states);
    // The third chapter starts with what the first two came to, as one result
    // (so "grade_0" makes no difference of its own),
    // and with its own undecided fact.
    expect(report.chapters[2].entries, 4);
    expect(report.chapters[2].carried, ['fact_2', 'grade_1']);

    final pack = loadPack(files);
    final random = Random(1);
    final game = StorySession.start(pack, seed: 1);
    var words = 0;
    while (!game.isFinished) {
      words += game.view.line.text.split(' ').length;
      game.view.canAdvance ? game.next() : game.pick(random.nextInt(2));
    }
    expect(words / 180 / 60, greaterThan(3), reason: 'hours at 180 words/min');
    expect(game.view.chapters, hasLength(6));
    final save = game.toSave();
    expect(save.length, lessThan(16 * 1024));
    expect(StorySession.restore(pack, save).isFinished, isTrue);
    expect(
      game.returnToChapter(4, turn: game.view.turn)!.view.chapters,
      hasLength(5),
    );
  });

  test('a playtest reports length, chapters and endings', () {
    final report = playtest(_pack(), games: 50);
    expect(report.games, 50);
    expect(report.endings.values.reduce((a, b) => a + b), 50);
    expect(report.unfinished, 0);
    expect(report.chapterMinutes.keys, ['1. یک', '2. دو']);
    expect(report.minutes.low, greaterThan(0));
    expect(report.minutes.median, lessThanOrEqualTo(report.minutes.high));
    expect(report.decisions.low, 1);
  });

  test('the preview shows chapters, claims and times', () {
    final html = storyPreview(_pack());
    for (final text in ['<h2 class="chapter">یک', 'به گفتهٔ دوست', 'ساعت ۲۰']) {
      expect(html, contains(text));
    }
  });
}
