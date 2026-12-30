import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:story_engine/story_engine.dart';

typedef Json = Map<String, Object?>;

/// A 1x1 PNG.
final Uint8List pixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwAD'
  'hgGAWjR9awAAAABJRU5ErkJggg==',
);

Json whenTruth(String value) => {'truth': 'secret', 'op': 'eq', 'value': value};

/// The smallest story using every feature: a drawn truth with clues for both
/// values, a relationship, a locked choice, a roll and three endings.
Json storyJson() => {
  'format': 'dse.story',
  'contractVersion': 1,
  'packId': 'tiny',
  'start': 'room',
  'variables': [
    {
      'id': 'trust', 'type': 'int', 'min': 0, 'max': 2, 'initial': 1, //
      'label': 'اعتماد', 'character': 'friend',
    },
    {'id': 'asked', 'type': 'bool', 'initial': false},
    {'id': 'luck', 'type': 'bool', 'initial': false},
  ],
  'truths': [
    {
      'id': 'secret', 'type': 'enum', 'values': ['left', 'right'], //
      'draw': [
        {'value': 'left', 'weight': 1},
        {'value': 'right', 'weight': 1},
      ],
    },
  ],
  'clues': [
    {'id': 'clue_one', 'about': 'secret', 'note': 'یادداشت یک'},
    {'id': 'clue_two', 'about': 'secret', 'note': 'یادداشت دو'},
  ],
  'characters': [
    {
      'id': 'friend', 'name': 'دوست', //
      'portraits': {'calm': 'face'},
    },
  ],
  'scenes': [
    {
      'id': 'room', 'background': 'bg', //
      'lines': [
        {'id': 'intro', 'text': 'شروع'},
        {
          'id': 'sign_one', 'speaker': 'friend', 'mood': 'calm', //
          'text': 'نشانهٔ یک', 'when': whenTruth('left'), 'reveal': 'clue_one',
        },
        {
          'id': 'sign_two', 'text': 'نشانهٔ دو', //
          'when': whenTruth('right'), 'reveal': 'clue_two',
        },
      ],
      'choices': [
        {
          'id': 'ask', 'text': 'می‌پرسم', //
          'when': {'var': 'asked', 'op': 'eq', 'value': false},
          'locked': 'قبلاً پرسیده‌ای',
          'effects': [
            {'set': 'asked', 'value': true},
            {'add': 'trust', 'by': 5},
          ],
          'next': [
            {'to': 'pause'},
          ],
        },
        {
          'id': 'go_left', 'text': 'چپ', //
          'next': [
            {'when': whenTruth('left'), 'to': 'good'},
            {'to': 'bad'},
          ],
        },
        {
          'id': 'gamble', 'text': 'شانسی', //
          'effects': [
            {
              'roll': 'luck', //
              'outcomes': [
                {'value': true, 'weight': 1},
                {'value': false, 'weight': 1},
              ],
            },
          ],
          'next': [
            {
              'when': {'var': 'luck', 'op': 'eq', 'value': true},
              'to': 'good',
            },
            {'to': 'odd'},
          ],
        },
      ],
    },
    {
      'id': 'pause', 'background': 'bg', //
      'lines': [
        {'id': 'wait', 'text': 'مکث'},
        {'id': 'back', 'text': 'برگشت'},
      ],
      'next': [
        {'to': 'room'},
      ],
    },
    for (final (id, ending) in [
      ('good', 'good_end'),
      ('bad', 'bad_end'),
      ('odd', 'odd_end'),
    ])
      {
        'id': id, 'background': 'bg', //
        'lines': [
          {'id': 'last', 'text': 'تمام'},
        ],
        'ending': ending,
      },
  ],
  'endings': [
    {'id': 'good_end', 'title': 'خوب', 'text': 'پایان خوب'},
    {'id': 'bad_end', 'title': 'بد', 'text': 'پایان بد'},
    {'id': 'odd_end', 'title': 'عجیب', 'text': 'پایان عجیب'},
  ],
};

Json mediaJson(String id, String kind, {Uint8List? bytes}) => {
  'id': id,
  'kind': kind,
  'path': 'media/$id.png',
  'alt': 'توضیح',
  'bytes': (bytes ?? pixel).length,
  'sha256': sha256.convert(bytes ?? pixel).toString(),
  'width': 1,
  'height': 1,
};

/// Builds a sealed pack. [editStory] runs before hashing; [editManifest] and
/// [editFiles] run after, so they can break the seal.
Map<String, Uint8List> packFiles({
  void Function(Json story)? editStory,
  void Function(Json manifest)? editManifest,
  void Function(Map<String, Uint8List> files)? editFiles,
  Uint8List? rawStory,
}) {
  // A decoded copy, so that edits are not limited by the literals' types.
  final story = jsonDecode(jsonEncode(storyJson())) as Json;
  editStory?.call(story);
  final storyBytes = rawStory ?? utf8.encode(jsonEncode(story));
  final manifest = <String, Object?>{
    'format': 'dse.manifest',
    'contractVersion': 1,
    'packId': 'tiny',
    'packVersion': '0.1.0',
    'title': 'نمونه',
    'locale': 'fa',
    'classification': 'synthetic',
    'story': {
      'bytes': storyBytes.length,
      'sha256': sha256.convert(storyBytes).toString(),
    },
    'media': [mediaJson('bg', 'background'), mediaJson('face', 'portrait')],
  };
  editManifest?.call(manifest);
  final files = {
    'manifest.json': utf8.encode(jsonEncode(manifest)),
    'story.json': storyBytes,
    'media/bg.png': pixel,
    'media/face.png': pixel,
  };
  editFiles?.call(files);
  return files;
}

StoryPack tinyPack() => loadPack(packFiles());

/// Finds the element with [id] in one of the story's lists.
Json byId(Object? list, String id) =>
    (list! as List<Object?>).cast<Json>().firstWhere((e) => e['id'] == id);

/// Acts on the view that is current now, as a player who does not double tap.
extension CurrentTurn on StorySession {
  bool next() => advance(turn: view.turn);
  bool pick(int index) => choose(index, turn: view.turn);
}
