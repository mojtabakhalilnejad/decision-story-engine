import 'package:story_engine/story_engine.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  final map = storyMap(tinyPack().story);

  test('shows scenes, gated choices, routes and endings', () {
    expect(map, startsWith('flowchart TD\n'));
    expect(map, contains('start(["start"]) --> s_room'));
    expect(map, contains('s_room -->|"ask [asked = false]"| s_pause'));
    expect(map, contains('s_room -->|"gamble / luck = true"| s_good'));
    expect(map, contains('s_good --> e_good_end(["good_end"])'));
  });

  test('marks truth conditions without naming the truth', () {
    expect(map, contains('s_room -->|"go_left / hidden"| s_good'));
    expect(map, isNot(contains('secret')));
  });
}
