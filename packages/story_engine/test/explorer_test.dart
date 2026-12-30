import 'dart:math';

import 'package:story_engine/src/explorer.dart';
import 'package:story_engine/story_engine.dart';
import 'package:test/test.dart';

import 'fixture.dart';

String aboutOf(String clue) => clue == 'clue_a' ? 'flag_a' : 'truth_b';

/// A small story with random conditions, effects, clues, rolls and loops.
/// Most are broken in some way, which is the point: every verdict must match.
StoryDef randomStory(Random random) {
  final scenes = 5 + random.nextInt(4);
  T of<T>(List<T> items) => items[random.nextInt(items.length)];
  bool chance(double p) => random.nextDouble() < p;
  const flags = ['flag_a', 'flag_b'];
  // One shares its id with a variable, which the contract allows.
  const truths = ['flag_a', 'truth_b'];
  const clues = ['clue_a', 'clue_b', 'clue_c'];

  Condition condition([int depth = 0]) =>
      switch (random.nextInt(depth < 2 ? 6 : 4)) {
        0 => VarTest(of(flags), CompareOp.eq, chance(0.5)),
        1 => VarTest('count', of(CompareOp.values), random.nextInt(3)),
        2 => TruthTest(of(truths), CompareOp.eq, chance(0.5)),
        3 => ClueTest(of(clues)),
        4 => Not(condition(depth + 1)),
        _ =>
          chance(0.5)
              ? AllOf([condition(depth + 1), condition(depth + 1)])
              : AnyOf([condition(depth + 1), condition(depth + 1)]),
      };
  Condition? maybe(double p) => chance(p) ? condition() : null;

  /// Mostly shown according to the truth it is about, so that it counts.
  LineDef evidence(String id, String clue) => LineDef(
    id: id,
    text: 'x',
    when: clue == 'clue_c' && chance(0.5)
        ? null
        : chance(0.05)
        ? condition()
        : TruthTest(aboutOf(clue), CompareOp.eq, chance(0.5)),
    reveal: clue,
  );
  List<Effect> effects() => [
    for (var i = random.nextInt(3); i > 0; i--)
      switch (random.nextInt(3)) {
        0 => SetVar(of(flags), chance(0.5), when: maybe(0.5)),
        1 => AddVar('count', random.nextInt(3) - 1, when: maybe(0.4)),
        _ => RollVar(of(flags), const [
          Outcome(true, 1),
          Outcome(false, 1),
        ], when: maybe(0.3)),
      },
  ];
  List<RouteDef> routes() => [
    for (var i = random.nextInt(3); i > 0; i--)
      RouteDef('scene_${random.nextInt(scenes)}', condition()),
    RouteDef('scene_${random.nextInt(scenes)}'),
  ];

  return StoryDef(
    packId: 'random',
    start: 'scene_0',
    variables: {
      for (final f in flags)
        f: VariableDef(id: f, spec: const ValueSpec.boolean(), initial: false),
      'count': const VariableDef(
        id: 'count',
        spec: ValueSpec.integer(0, 2),
        initial: 0,
      ),
    },
    truths: {
      for (final t in truths)
        t: TruthDef(
          id: t,
          spec: const ValueSpec.boolean(),
          draw: const [Outcome(true, 1), Outcome(false, 1)],
        ),
    },
    clues: {
      for (final c in clues) c: ClueDef(id: c, about: aboutOf(c), note: c),
    },
    characters: const {},
    scenes: {
      for (var i = 0; i < scenes; i++)
        'scene_$i': SceneDef(
          id: 'scene_$i',
          background: 'bg',
          onEnter: effects(),
          lines: [
            LineDef(
              id: 'first',
              text: 'x',
              reveal: chance(0.02) ? of(clues) : null,
            ),
            for (var l = random.nextInt(3); l > 0; l--)
              chance(0.5)
                  ? LineDef(id: 'line_$l', text: 'x', when: maybe(0.8))
                  : evidence('line_$l', of(clues)),
          ],
          exit: i >= scenes - 2
              ? EndingExit('end_$i')
              : chance(0.3)
              ? RouteExit(routes())
              : ChoiceExit([
                  for (var c = 1 + random.nextInt(3); c > 0; c--)
                    ChoiceDef(
                      id: 'choice_$c',
                      text: 'x',
                      when: maybe(0.3),
                      effects: effects(),
                      next: routes(),
                    ),
                ]),
        ),
    },
    endings: {
      for (var i = scenes - 2; i < scenes; i++)
        'end_$i': EndingDef(id: 'end_$i', title: 'x', text: 'x'),
    },
  );
}

void main() {
  test('merging states never changes a verdict', () {
    var plainStates = 0;
    var mergedStates = 0;
    final seen = <String>{};
    for (var seed = 0; seed < 6000; seed++) {
      final story = randomStory(Random(seed));
      final plain = explore(story, merge: false);
      final merged = explore(story);
      Set<String> verdicts(List<Issue> issues) => {
        for (final i in issues) '${i.code} ${i.path} ${i.message}',
      };
      expect(verdicts(merged.issues), verdicts(plain.issues), reason: '$seed');
      expect(
        merged.report.reachedEndings,
        plain.report.reachedEndings,
        reason: '$seed',
      );
      plainStates += plain.report.states;
      mergedStates += merged.report.states;
      seen.addAll([for (final i in plain.issues) i.code]);
    }
    expect(mergedStates, lessThan(plainStates * 0.7));
    // Otherwise the comparison would prove little.
    expect(
      seen,
      containsAll([
        'E_UNREACHABLE',
        'E_UNFAIR_DECISION',
        'E_DEAD_END',
        'E_NO_AGENCY',
        'E_NO_AVAILABLE_CHOICE',
      ]),
    );
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('a clue that a later scene may or may not give stays live', () {
    SceneDef scene(String id, List<LineDef> lines, SceneExit exit) => SceneDef(
      id: id,
      background: 'bg',
      onEnter: const [],
      lines: [
        const LineDef(id: 'first', text: 'x'),
        ...lines,
      ],
      exit: exit,
    );
    const known = ClueTest('clue_a');
    final scenes = [
      scene(
        'start',
        const [],
        const ChoiceExit([
          ChoiceDef(id: 'look', text: 'x', next: [RouteDef('look')]),
          ChoiceDef(id: 'leave', text: 'x', next: [RouteDef('hall')]),
        ]),
      ),
      scene('look', const [
        LineDef(id: 'see', text: 'x', reveal: 'clue_a'),
      ], const RouteExit([RouteDef('hall')])),
      scene('hall', const [], const RouteExit([RouteDef('maybe')])),
      scene('maybe', const [
        LineDef(
          id: 'see',
          text: 'x',
          when: TruthTest('truth_a', CompareOp.eq, true),
          reveal: 'clue_a',
        ),
      ], const RouteExit([RouteDef('good', known), RouteDef('bad')])),
      scene('good', const [], const EndingExit('good')),
      scene('bad', const [], const EndingExit('bad')),
    ];
    final story = StoryDef(
      packId: 'small',
      start: 'start',
      variables: const {},
      truths: const {
        'truth_a': TruthDef(
          id: 'truth_a',
          spec: ValueSpec.boolean(),
          draw: [Outcome(true, 1), Outcome(false, 1)],
        ),
      },
      clues: const {
        'clue_a': ClueDef(id: 'clue_a', about: 'truth_a', note: 'x'),
      },
      characters: const {},
      scenes: {for (final s in scenes) s.id: s},
      endings: const {
        'good': EndingDef(id: 'good', title: 'x', text: 'x'),
        'bad': EndingDef(id: 'bad', title: 'x', text: 'x'),
      },
    );
    expect(explore(story).report.reachedEndings.keys, {'good', 'bad'});
    // Two starting draws, and the clue known or not in the hall.
    expect(explore(story).report.states, 2 * 6);
  });

  group('the budget for the whole walk', () {
    /// The fixture, rolling [rolls] variables nothing reads whenever "pause"
    /// is entered. All outcomes end in the same state.
    ValidationResult rolling(int rolls) => validatePack(
      packFiles(
        editStory: (s) {
          (s['variables']! as List<Object?>).addAll([
            for (var i = 0; i < rolls; i++)
              {
                'id': 'dice_$i', 'type': 'int', 'min': 0, 'max': 7, //
                'initial': 0,
              },
          ]);
          byId(s['scenes'], 'pause')['onEnter'] = [
            for (var i = 0; i < rolls; i++)
              {
                'roll': 'dice_$i', //
                'outcomes': [
                  for (var v = 0; v < 8; v++) {'value': v, 'weight': 1},
                ],
              },
          ];
        },
      ),
    );

    test('counts every outcome but keeps each link once', () {
      final plain = rolling(0).report!;
      final result = rolling(4);
      expect(result.isValid, isTrue);
      final report = result.report!;
      expect(report.states, plain.states);
      expect(report.links, plain.links);
      // "pause" is entered once for each value of the truth.
      expect(report.transitions, plain.transitions + 2 * (8 * 8 * 8 * 8 - 1));
    });

    test('refuses endless outcomes although they merge into few states', () {
      final result = rolling(Limits.effectsPerList);
      expect(result.issues.map((i) => i.code), contains('E_STATE_SPACE'));
      expect(result.isValid, isFalse);
      expect(result.report!.transitions, Limits.exploredTransitions);
      expect(result.report!.states, lessThan(20));
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('is exact: one step short is a refusal, not a partial pass', () {
      for (var seed = 0; seed < 50; seed++) {
        final story = randomStory(Random(seed));
        final full = explore(story);
        bool complete(({List<Issue> issues, ExplorationReport report}) r) =>
            r.issues.every((i) => i.code != 'E_STATE_SPACE');
        final needed = full.report.transitions;
        expect(complete(explore(story, maxTransitions: needed)), isTrue);
        expect(complete(explore(story, maxTransitions: needed - 1)), isFalse);
        final states = full.report.states;
        expect(complete(explore(story, maxStates: states)), isTrue);
        expect(complete(explore(story, maxStates: states - 1)), isFalse);
      }
    });
  });

  test('a remark is unreachable only if no game can show it', () {
    // "room" is entered again after "pause", and only then is "asked" set.
    Set<String> unreachable(Object when) => {
      for (final i in validatePack(
        packFiles(
          editStory: (s) =>
              (byId(s['scenes'], 'room')['lines']! as List<Object?>).add({
                'id': 'remark', 'text': 'متن', 'when': when, //
              }),
        ),
      ).issues)
        if (i.code == 'E_UNREACHABLE') i.path,
    };
    const asked = {'var': 'asked', 'op': 'eq', 'value': true};
    const lucky = {'var': 'luck', 'op': 'eq', 'value': true};
    expect(unreachable(asked), isEmpty);
    expect(unreachable({'clue': 'clue_two'}), isEmpty);
    expect(unreachable(lucky), {'scenes/room/lines/remark'});
    expect(
      unreachable({
        'all': [
          {'clue': 'clue_one'},
          {'clue': 'clue_two'},
        ],
      }),
      {'scenes/room/lines/remark'},
    );
  });
}
