import 'dart:convert';
import 'dart:typed_data';

import 'package:story_engine/story_engine.dart';
import 'package:test/test.dart';

import 'fixture.dart';

Json scene(Json s, String id) => byId(s['scenes'], id);
Json choice(Json s, String id) => byId(scene(s, 'room')['choices'], id);
Json line(Json s, String id) => byId(scene(s, 'room')['lines'], id);
List<Object?> list(Object? value) => value! as List<Object?>;

Set<String> errorsOf(Map<String, Uint8List> files) => {
  for (final i in validatePack(files).issues)
    if (i.isError) i.code,
};

void main() {
  test('the fixture is valid and reaches every ending', () {
    final result = validatePack(packFiles());
    expect(result.issues, isEmpty);
    expect(result.report!.reachedEndings, {
      'good_end': 1,
      'bad_end': 1,
      'odd_end': 1,
    });
  });

  // Every case breaks one thing in an otherwise valid story.
  final storyCases = <String, (String, void Function(Json))>{
    'unknown key': ('E_UNKNOWN_KEY', (s) => scene(s, 'room')['script'] = 'x'),
    'missing key': ('E_MISSING_KEY', (s) => line(s, 'intro').remove('text')),
    'newer contract': ('E_CONTRACT_VERSION', (s) => s['contractVersion'] = 2),
    'wrong format': ('E_FORMAT', (s) => s['format'] = 'other'),
    'bad id': ('E_ID', (s) => scene(s, 'room')['id'] = '../Room'),
    'duplicate id': ('E_DUPLICATE', (s) => scene(s, 'pause')['id'] = 'room'),
    'fractional number': (
      'E_TYPE',
      (s) => byId(s['variables'], 'trust')['max'] = 2.5,
    ),
    'initial value out of range': (
      'E_TYPE',
      (s) => byId(s['variables'], 'trust')['initial'] = 9,
    ),
    'effect value of the wrong type': (
      'E_TYPE',
      (s) => choice(s, 'ask')['effects'] = [
        {'set': 'asked', 'value': 3},
      ],
    ),
    'adding to a bool': (
      'E_TYPE',
      (s) => choice(s, 'ask')['effects'] = [
        {'add': 'asked', 'by': 1},
      ],
    ),
    'ordering an enum': (
      'E_TYPE',
      (s) => line(s, 'sign_one')['when'] = {
        'truth': 'secret', 'op': 'lt', 'value': 'left', //
      },
    ),
    'zero weight': (
      'E_LIMIT',
      (s) =>
          (list(byId(s['truths'], 'secret')['draw']).first! as Json)['weight'] =
              0,
    ),
    'bidi override in text': (
      'E_TEXT',
      (s) => line(s, 'intro')['text'] = 'سلام\u202e',
    ),
    'long choice': ('E_LIMIT', (s) => choice(s, 'ask')['text'] = 'ا' * 91),
    'too many choices': (
      'E_LIMIT',
      (s) => scene(s, 'room')['choices'] = List.filled(7, choice(s, 'ask')),
    ),
    'condition too deep': (
      'E_LIMIT',
      (s) {
        Json c = {'clue': 'clue_one'};
        for (var i = 0; i < 4; i++) {
          c = {'not': c};
        }
        line(s, 'sign_one')['when'] = c;
      },
    ),
    'two exits': (
      'E_SCENE_EXIT',
      (s) => scene(s, 'room')['ending'] = 'bad_end',
    ),
    'no fallback route': (
      'E_ROUTE_FALLBACK',
      (s) => list(choice(s, 'go_left')['next']).removeLast(),
    ),
    'conditional first line': (
      'E_FIRST_LINE',
      (s) => list(scene(s, 'room')['lines']).removeAt(0),
    ),
    'unknown scene': ('E_REFERENCE', (s) => s['start'] = 'nowhere'),
    'unknown variable': (
      'E_REFERENCE',
      (s) => choice(s, 'ask')['when'] = {
        'var': 'ghost', 'op': 'eq', 'value': true, //
      },
    ),
    'unknown mood': ('E_REFERENCE', (s) => line(s, 'sign_one')['mood'] = 'sad'),
    'portrait as background': (
      'E_REFERENCE',
      (s) => scene(s, 'room')['background'] = 'face',
    ),
    'other pack id': ('E_REFERENCE', (s) => s['packId'] = 'other'),
    'choice depends on a truth': (
      'E_CHOICE_READS_HIDDEN',
      (s) => choice(s, 'ask')
        ..['when'] = whenTruth('left')
        ..remove('locked'),
    ),
    'choice depends on a hidden roll': (
      'E_CHOICE_READS_HIDDEN',
      (s) => choice(s, 'ask')['when'] = {
        'var': 'luck', 'op': 'eq', 'value': false, //
      },
    ),
    'telling choice id': (
      'E_CHOICE_LEAK',
      (s) => choice(s, 'go_left')['id'] = 'correct_way',
    ),
    'truth id in a choice id': (
      'E_CHOICE_LEAK',
      (s) => choice(s, 'go_left')['id'] = 'secret_way',
    ),
    'unreachable scene': (
      'E_UNREACHABLE',
      (s) => list(s['scenes']).add({...scene(s, 'pause'), 'id': 'island'}),
    ),
    'unreachable ending': (
      'E_UNREACHABLE',
      (s) =>
          list(s['endings'])
              .add({'id': 'ghost_end', 'title': 'ا', 'text': 'ب'}),
    ),
    'choice never available': (
      'E_UNREACHABLE',
      (s) => choice(s, 'gamble')['when'] = {
        'var': 'trust', 'op': 'lt', 'value': 0, //
      },
    ),
    'clue nobody reveals': (
      'E_UNREACHABLE',
      (s) =>
          list(s['clues'])
              .add({'id': 'clue_lost', 'about': 'secret', 'note': 'ا'}),
    ),
    'no choice left': (
      'E_NO_AVAILABLE_CHOICE',
      (s) => scene(s, 'room')['choices'] = [choice(s, 'ask')],
    ),
    'loop without exit': (
      'E_DEAD_END',
      (s) => scene(s, 'pause')['next'] = [
        {'to': 'pause'},
      ],
    ),
    'one ending for a truth': (
      'E_NO_AGENCY',
      (s) => scene(s, 'room')['choices'] = [
        {
          ...choice(s, 'go_left'),
          'next': [
            {'when': whenTruth('left'), 'to': 'good'},
            {'to': 'bad'},
          ],
        },
        choice(s, 'ask'),
      ],
    ),
    'endings that differ only by luck': (
      'E_NO_AGENCY',
      (s) => scene(s, 'room')['choices'] = [
        choice(s, 'gamble'),
        {...choice(s, 'gamble'), 'id': 'gamble_again'},
      ],
    ),
    'no clue for one truth value': (
      'E_UNFAIR_DECISION',
      (s) => line(s, 'sign_two').remove('reveal'),
    ),
    'clue that says the same for every truth': (
      'E_UNFAIR_DECISION',
      (s) => scene(s, 'room')['lines'] = [
        {'id': 'intro', 'text': 'ا', 'reveal': 'clue_one'},
        {'id': 'more', 'text': 'ب', 'reveal': 'clue_two'},
      ],
    ),
    'too many starting draws': (
      'E_STATE_SPACE',
      (s) => list(s['truths']).addAll([
        for (var i = 0; i < 8; i++)
          {
            'id': 'extra_$i', 'type': 'bool', //
            'draw': [
              {'value': true, 'weight': 1},
              {'value': false, 'weight': 1},
            ],
          },
      ]),
    ),
  };
  group('rejects a story with', () {
    for (final MapEntry(:key, value: (code, edit)) in storyCases.entries) {
      test(key, () {
        expect(errorsOf(packFiles(editStory: edit)), contains(code));
      });
    }
  });

  final fileCases = <String, (String, Map<String, Uint8List> Function())>{
    'a changed story': (
      'E_HASH',
      () => packFiles(
        editFiles: (f) =>
            f['story.json'] = Uint8List.fromList([...f['story.json']!, 0x20]),
      ),
    ),
    'a changed image': (
      'E_HASH',
      () => packFiles(
        editFiles: (f) =>
            f['media/bg.png'] = Uint8List.fromList(pixel)..[50] ^= 1,
      ),
    ),
    'a missing image': (
      'E_MISSING_FILE',
      () => packFiles(editFiles: (f) => f.remove('media/bg.png')),
    ),
    'an unlisted file': (
      'E_EXTRA_FILE',
      () => packFiles(editFiles: (f) => f['media/run.sh'] = Uint8List(1)),
    ),
    'a path that escapes the pack': (
      'E_MEDIA_PATH',
      () => packFiles(
        editManifest: (m) =>
            byId(m['media'], 'bg')['path'] = 'media/../../x.png',
      ),
    ),
    'an image that is not one': (
      'E_MEDIA_FORMAT',
      () {
        final fake = utf8.encode('#!/bin/sh');
        return packFiles(
          editManifest: (m) => list(m['media'])
            ..removeAt(0)
            ..add(mediaJson('bg', 'background', bytes: fake)),
          editFiles: (f) => f['media/bg.png'] = fake,
        );
      },
    ),
    'an image of another size': (
      'E_MEDIA_SIZE',
      () => packFiles(editManifest: (m) => byId(m['media'], 'bg')['width'] = 2),
    ),
    'an unknown classification': (
      'E_VALUE',
      () => packFiles(editManifest: (m) => m['classification'] = 'public'),
    ),
    'a duplicate JSON key': (
      'E_JSON',
      () {
        final text = jsonEncode(storyJson());
        return packFiles(
          rawStory: utf8.encode(
            text.replaceFirst('{', r'{"st\u0061rt":"room",'),
          ),
        );
      },
    ),
    'deeply nested JSON': (
      'E_JSON',
      () => packFiles(rawStory: utf8.encode('[' * 100000)),
    ),
    'truncated JSON': (
      'E_JSON',
      () => packFiles(rawStory: utf8.encode('{"format": "dse.st')),
    ),
    'an oversized story': (
      'E_LIMIT',
      () => packFiles(rawStory: Uint8List(Limits.storyBytes + 1)),
    ),
  };
  group('rejects a pack with', () {
    for (final MapEntry(:key, value: (code, build)) in fileCases.entries) {
      test(key, () => expect(errorsOf(build()), contains(code)));
    }
  });

  test('allows a hidden flag that only choices change', () {
    // The fixture's "asked" flag has no label and gates a choice.
    expect(errorsOf(packFiles()), isEmpty);
  });

  test('loadPack throws the issues instead of returning a broken pack', () {
    expect(
      () => loadPack(packFiles(editStory: (s) => s['start'] = 'nowhere')),
      throwsA(isA<PackFormatException>()),
    );
  });

  test('messages never state the value of a truth', () {
    for (final (_, edit) in storyCases.values) {
      final issues = validatePack(packFiles(editStory: edit)).issues;
      for (final issue in issues) {
        expect('$issue', isNot(matches(RegExp(r'"(left|right)"'))));
      }
    }
  });

  test('damaged bytes never crash the loader', () {
    final good = packFiles();
    for (final name in ['manifest.json', 'story.json']) {
      final bytes = good[name]!;
      for (var i = 0; i < bytes.length; i += 7) {
        final bad = Uint8List.fromList(bytes)..[i] ^= 0x15;
        // Must report, not throw. A changed letter in a title may stay valid.
        validatePack({...good, name: bad});
        validatePack({...good, name: Uint8List.sublistView(bytes, 0, i)});
      }
    }
  });
}
