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
      for (var l = 0; l < 4; l++) {'id': 'line_$l', 'text': 'متن ' * 60},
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
      game.view.canAdvance ? game.advance() : game.choose(0);
    }
    expect(game.decisionCount, Limits.scenes - 2);
    final restored = StorySession.restore(pack, game.toSave());
    expect(restored.isFinished, isTrue);
  });

  test('a story whose states cannot all be visited is refused', () {
    // Sixteen independent flags give 65,536 states.
    final files = packFiles(
      editStory: (s) {
        final flags = [for (var i = 0; i < 16; i++) 'flag_$i'];
        (s['variables']! as List<Object?>).addAll([
          for (final f in flags) {'id': f, 'type': 'bool', 'initial': false},
        ]);
        byId(s['scenes'], 'pause')['onEnter'] = [
          for (final f in flags.take(8))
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
            for (final f in flags.skip(8))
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
    );
    expect(
      validatePack(files).issues.map((i) => i.code),
      contains('E_STATE_SPACE'),
    );
  }, timeout: const Timeout(Duration(seconds: 60)));
}
