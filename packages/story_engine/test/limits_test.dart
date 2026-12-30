import 'dart:typed_data';

import 'package:story_engine/story_engine.dart';
import 'package:test/test.dart';

import 'fixture.dart';

/// A corridor of [Limits.scenes] scenes: the longest story the contract
/// allows, with a decision in every room.
Json corridor() {
  const rooms = Limits.scenes - 2;
  Json room(int i) => {
    'id': 'room_$i', 'background': 'bg', //
    'lines': [
      for (var l = 0; l < 4; l++) {'id': 'line_$l', 'text': 'متن ' * 50},
    ],
    'choices': [
      {
        'id': 'go_on', 'text': 'جلو', //
        'next': [
          {'to': i + 1 < rooms ? 'room_${i + 1}' : 'far'},
        ],
      },
      {
        'id': 'give_up', 'text': 'برگشت', //
        'next': [
          {'to': 'near'},
        ],
      },
    ],
  };
  Json end(String id) => {
    'id': id, 'background': 'bg', //
    'lines': [
      {'id': 'last', 'text': 'تمام'},
    ],
    'ending': 'end_$id',
  };
  return {
    'start': 'room_0',
    'variables': <Json>[],
    'truths': <Json>[],
    'clues': <Json>[],
    'characters': <Json>[],
    'scenes': [
      for (var i = 0; i < rooms; i++) room(i),
      end('far'),
      end('near'),
    ],
    'endings': [
      for (final id in ['far', 'near'])
        {'id': 'end_$id', 'title': 'پایان', 'text': 'متن'},
    ],
  };
}

void main() {
  test('a story with the most scenes validates, plays and restores', () {
    final files = packFiles(editStory: (s) => s.addAll(corridor()));
    final result = validatePack(files);
    expect(result.issues.where((i) => i.isError), isEmpty);
    expect(result.report!.reachedEndings, {
      'end_near': 1,
      'end_far': Limits.scenes - 2,
    });

    final pack = loadPack(files);
    final game = StorySession.start(pack, seed: 1);
    while (!game.isFinished) {
      game.view.canAdvance ? game.next() : game.pick(0);
    }
    expect(game.decisionCount, Limits.scenes - 2);
    final restored = StorySession.restore(pack, game.toSave());
    expect(restored.isFinished, isTrue);
  });

  test('the order of the scenes does not matter', () {
    final story = corridor();
    story['scenes'] = (story['scenes']! as List<Object?>).reversed.toList();
    final result = validatePack(packFiles(editStory: (s) => s.addAll(story)));
    expect(result.isValid, isTrue);
    expect(result.report!.reachedEndings['end_far'], Limits.scenes - 2);
  });

  /// Twenty independent flags give a million states, if routes read them.
  ValidationResult flags({
    required bool route,
    bool line = false,
  }) => validatePack(
    packFiles(
      editStory: (s) {
        final flags = [for (var i = 0; i < 20; i++) 'flag_$i'];
        (s['variables']! as List<Object?>).addAll([
          for (final f in flags) {'id': f, 'type': 'bool', 'initial': false},
        ]);
        if (route) {
          final choices = byId(s['scenes'], 'room')['choices'];
          for (final (choice, half) in [
            ('go_left', flags.take(10)),
            ('gamble', flags.skip(10)),
          ]) {
            (byId(choices, choice)['next']! as List<Object?>).insert(0, {
              'to': 'odd',
              'when': {
                'all': [
                  for (final f in half) {'var': f, 'op': 'eq', 'value': true},
                ],
              },
            });
          }
        }
        if (line) {
          (byId(s['scenes'], 'room')['lines']! as List<Object?>).addAll([
            for (final f in flags)
              {
                'id': 'on_$f', 'text': 'متن', //
                'when': {'var': f, 'op': 'eq', 'value': true},
              },
          ]);
        }
        byId(s['scenes'], 'pause')['onEnter'] = [
          for (final f in flags.take(10))
            {
              'roll': f, //
              'outcomes': [
                {'value': true, 'weight': 1},
                {'value': false, 'weight': 1},
              ],
            },
        ];
        (s['scenes']! as List<Object?>).add({
          ...byId(s['scenes'], 'pause'),
          'id': 'pause_two',
          'onEnter': [
            for (final f in flags.skip(10))
              {
                'roll': f, //
                'outcomes': [
                  {'value': true, 'weight': 1},
                  {'value': false, 'weight': 1},
                ],
              },
          ],
        });
        byId(s['scenes'], 'pause')['next'] = [
          {'to': 'pause_two'},
        ];
      },
    ),
  );

  test('a story whose states cannot all be visited is refused', () {
    expect(
      flags(route: true).issues.map((i) => i.code),
      contains('E_STATE_SPACE'),
    );
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('facts read by nothing, or only by plain lines, cost no states', () {
    for (final line in [false, true]) {
      final result = flags(route: false, line: line);
      expect(result.isValid, isTrue);
      expect(result.report!.states, lessThan(100));
    }
  });

  group('a story that can loop for ever', () {
    /// "pause" loops back to itself until a roll lets the player out, without
    /// any decision on the way.
    StoryPack looping({required bool decisions}) => loadPack(
      packFiles(
        editStory: (s) {
          if (decisions) {
            byId(byId(s['scenes'], 'room')['choices'], 'ask')
              ..remove('when')
              ..remove('locked')
              ..['next'] = [
                {'to': 'room'},
              ];
          } else {
            byId(s['scenes'], 'pause')['next'] = [
              {
                'when': {'var': 'luck', 'op': 'eq', 'value': true},
                'to': 'good',
              },
              {'to': 'pause'},
            ];
          }
        },
      ),
    );

    for (final decisions in [true, false]) {
      test('stops where its save can still be restored '
          '(decisions: $decisions)', () {
        final pack = looping(decisions: decisions);
        final game = StorySession.start(pack, seed: 1);
        while (game.view.canAdvance) {
          game.next();
        }
        expect(game.pick(0), isTrue);
        void step() {
          while (game.view.canAdvance) {
            if (game.isFull) break;
            game.next();
          }
        }

        while (!game.isFull) {
          step();
          if (decisions && !game.isFull) expect(game.pick(0), isTrue);
        }
        while (game.next()) {}
        expect(game.view.canAdvance, isFalse);
        expect(game.pick(0), isFalse);
        expect(game.view.ending, isNull);

        final save = game.toSave();
        expect(save.length, lessThan(Limits.saveBytes));
        final again = StorySession.restore(pack, save);
        expect(again.isFull, isTrue);
        expect(again.toSave(), save);
        expect(again.view.line.text, game.view.line.text);
        expect(again.restart(turn: again.view.turn)!.isFull, isFalse);
      });
    }

    test('the longest ids still fit in a save', () {
      const perStep = 48 + 3; // An id, its quotes and a comma.
      expect(Limits.transitions * perStep + 1024, lessThan(Limits.saveBytes));
    });
  });

  test('a pack over the file count or total size is refused unread', () {
    Set<String> codes(Map<String, Uint8List> files) => {
      for (final i in validatePack(files).issues) i.code,
    };
    expect(
      codes(
        packFiles(
          editFiles: (f) {
            for (var i = 0; i < Limits.packFiles; i++) {
              f['media/extra_$i.png'] = Uint8List(0);
            }
          },
        ),
      ),
      {'E_LIMIT'},
    );
    expect(
      codes(
        packFiles(
          editFiles: (f) =>
              f['media/big.png'] = Uint8List(Limits.packTotalBytes),
        ),
      ),
      {'E_LIMIT'},
    );
  });
}
