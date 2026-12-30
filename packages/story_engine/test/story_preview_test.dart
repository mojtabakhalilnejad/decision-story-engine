import 'package:story_engine/story_engine.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  test('shows every scene, line, choice and ending, and links resolve', () {
    final pack = tinyPack();
    final html = storyPreview(pack);
    for (final scene in pack.story.scenes.values) {
      expect(html, contains('id="s-${scene.id}"'));
      for (final line in scene.lines) {
        expect(html, contains(line.text));
      }
      if (scene.exit case ChoiceExit(:final choices)) {
        for (final choice in choices) {
          expect(html, contains(choice.text));
        }
      }
    }
    for (final ending in pack.story.endings.values) {
      expect(html, contains(ending.text));
    }
    final ids = RegExp('id="([^"]+)"').allMatches(html).map((m) => m[1]);
    final links = RegExp('href="#([^"]+)"').allMatches(html).map((m) => m[1]);
    expect(links, isNotEmpty);
    expect(ids.toSet(), containsAll(links.toSet()));
  });

  test('pack text cannot become markup or load anything', () {
    const attack = '<script>alert(1)</script>"\' onerror="x" &amp;';
    final html = storyPreview(
      loadPack(
        packFiles(
          editStory: (s) {
            byId(byId(s['scenes'], 'room')['lines'], 'intro')['text'] = attack;
            byId(byId(s['scenes'], 'room')['choices'], 'ask')
              ..['text'] = attack
              ..['locked'] = attack;
            byId(s['characters'], 'friend')['name'] = '<img src=x>';
            byId(s['clues'], 'clue_one')['note'] = attack;
            byId(s['variables'], 'trust')['label'] = '<b>x</b>';
            byId(s['endings'], 'good_end')
              ..['title'] = '<i>x</i>'
              ..['text'] = attack;
          },
          editManifest: (m) {
            m['title'] = '</title><script>';
            byId(m['media'], 'bg')['alt'] = '"><script>';
          },
        ),
      ),
    );
    expect(html, isNot(contains('<script')));
    expect(html, isNot(contains('<i>x')));
    expect(html, isNot(contains('<b>x')));
    expect(html, isNot(contains('<img src=x')));
    expect(html, isNot(contains('onerror="')));
    expect(html, isNot(contains('http://')));
    expect(html, isNot(contains('https://')));
    expect(html, contains("default-src 'none'"));
  });
}
