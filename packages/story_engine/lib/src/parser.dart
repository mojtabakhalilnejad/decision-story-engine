import 'dart:typed_data';

import 'issues.dart';
import 'limits.dart';
import 'model.dart';
import 'strict_json.dart';

final _id = RegExp(r'^[a-z][a-z0-9_]{1,47}$');
final _version = RegExp(r'^\d{1,4}\.\d{1,4}\.\d{1,4}$');
final _color = RegExp(r'^#[0-9a-f]{6}$');
final _hash = RegExp(r'^[0-9a-f]{64}$');
final _mediaPath = RegExp(r'^media/[a-z0-9_]{1,64}\.(png|webp)$');

/// C0/C1 controls, explicit bidi overrides and isolates, and BOM. ZWNJ stays
/// legal because Persian needs it.
final _badText = RegExp(
  '[\u0000-\u001f\u007f-\u009f\u200e\u200f\u202a-\u202e\u2066-\u2069\ufeff]',
);

/// Thrown inside one element to give up on it; the issue is already recorded.
final class _Skip implements Exception {
  const _Skip();
}

typedef _Json = Map<String, Object?>;

/// Turns JSON into the model, recording every problem instead of stopping at
/// the first. A result is only usable when no error was recorded.
final class PackParser {
  final List<Issue> issues = [];

  void error(String code, String path, String message) =>
      issues.add(Issue(code, path, message));

  Never _fail(String code, String path, String message) {
    error(code, path, message);
    throw const _Skip();
  }

  PackManifest? manifest(Uint8List bytes) => _document(
    bytes,
    'manifest.json',
    Limits.manifestBytes,
    'dse.manifest',
    (json) {
      const at = 'manifest.json';
      _keys(json, at, const {
        'format', 'contractVersion', 'packId', 'packVersion', 'title', //
        'locale', 'classification', 'story', 'media',
      });
      if (json['locale'] != 'fa') {
        error('E_VALUE', '$at/locale', 'only "fa" is supported');
      }
      final version = json['packVersion'];
      if (version is! String || !_version.hasMatch(version)) {
        _fail('E_VALUE', '$at/packVersion', 'expected major.minor.patch');
      }
      final classification = json['classification'];
      if (classification != 'synthetic' && classification != 'private') {
        _fail(
          'E_VALUE',
          '$at/classification',
          'expected "synthetic" or "private"',
        );
      }
      final story = _object(json['story'], '$at/story');
      _keys(story, '$at/story', const {'bytes', 'sha256'});
      return PackManifest(
        packId: _identifier(json['packId'], '$at/packId'),
        packVersion: version,
        title: _text(json['title'], '$at/title', Limits.titleChars),
        classification: classification! as String,
        storyBytes: _int(
          story['bytes'],
          '$at/story/bytes',
          min: 1,
          max: Limits.storyBytes,
        ),
        storySha256: _sha(story['sha256'], '$at/story/sha256'),
        media: _map(
          json['media'],
          '$at/media',
          Limits.mediaFiles,
          _media,
          (m) => m.id,
        ),
      );
    },
  );

  StoryDef? story(
    Uint8List bytes,
  ) => _document(bytes, 'story.json', Limits.storyBytes, 'dse.story', (json) {
    const at = 'story.json';
    _keys(
      json,
      at,
      const {
        'format', 'contractVersion', 'packId', 'start', 'variables', //
        'truths', 'clues', 'characters', 'scenes', 'endings',
      },
      optional: const {'chapters', 'looks', 'topics'},
    );
    Map<String, T> optional<T>(
      String key,
      int max,
      T Function(_Json, String) read,
      String Function(T) idOf,
    ) => json.containsKey(key)
        ? _map(json[key], '$at/$key', max, read, idOf)
        : const {};
    return StoryDef(
      packId: _identifier(json['packId'], '$at/packId'),
      start: _identifier(json['start'], '$at/start'),
      variables: _map(
        json['variables'],
        '$at/variables',
        Limits.variables,
        _variable,
        (v) => v.id,
      ),
      truths: _map(
        json['truths'],
        '$at/truths',
        Limits.truths,
        _truth,
        (t) => t.id,
      ),
      clues: _map(json['clues'], '$at/clues', Limits.clues, _clue, (c) => c.id),
      characters: _map(
        json['characters'],
        '$at/characters',
        Limits.characters,
        _character,
        (c) => c.id,
      ),
      scenes: _map(
        json['scenes'],
        '$at/scenes',
        Limits.scenes,
        _scene,
        (s) => s.id,
      ),
      endings: _map(
        json['endings'],
        '$at/endings',
        Limits.endings,
        _ending,
        (e) => e.id,
      ),
      chapters: optional('chapters', Limits.chapters, _chapter, (c) => c.id),
      looks: optional('looks', Limits.looks, _look, (l) => l.id),
      topics: optional('topics', Limits.topics, _topic, (t) => t.id),
    );
  });

  T? _document<T>(
    Uint8List bytes,
    String at,
    int maxBytes,
    String format,
    T Function(_Json) read,
  ) {
    try {
      if (bytes.length > maxBytes) {
        _fail('E_LIMIT', at, 'larger than $maxBytes bytes');
      }
      final Object? decoded;
      try {
        decoded = decodeStrictJson(bytes);
      } on FormatException catch (e) {
        _fail('E_JSON', at, e.message);
      }
      final json = _object(decoded, at);
      if (json['format'] != format) {
        _fail('E_FORMAT', '$at/format', 'expected "$format"');
      }
      if (json['contractVersion'] != contractVersion) {
        _fail(
          'E_CONTRACT_VERSION',
          '$at/contractVersion',
          'this engine reads version $contractVersion',
        );
      }
      return read(json);
    } on _Skip {
      return null;
    }
  }

  // Elements ---------------------------------------------------------------

  MediaEntry _media(_Json json, String at) {
    _keys(json, at, const {
      'id', 'kind', 'path', 'alt', 'bytes', 'sha256', 'width', 'height', //
    });
    final kind = switch (json['kind']) {
      'background' => MediaKind.background,
      'portrait' => MediaKind.portrait,
      _ => _fail('E_VALUE', '$at/kind', 'expected "background" or "portrait"'),
    };
    final path = json['path'];
    if (path is! String || !_mediaPath.hasMatch(path)) {
      _fail(
        'E_MEDIA_PATH',
        '$at/path',
        'expected media/<name>.png or media/<name>.webp',
      );
    }
    return MediaEntry(
      id: _identifier(json['id'], '$at/id'),
      kind: kind,
      path: path,
      alt: _text(json['alt'], '$at/alt', Limits.altChars),
      bytes: _int(
        json['bytes'],
        '$at/bytes',
        min: 1,
        max: Limits.mediaFileBytes,
      ),
      sha256: _sha(json['sha256'], '$at/sha256'),
      width: _int(
        json['width'],
        '$at/width',
        min: 1,
        max: Limits.mediaMaxWidth,
      ),
      height: _int(
        json['height'],
        '$at/height',
        min: 1,
        max: Limits.mediaMaxHeight,
      ),
    );
  }

  static const _specKeys = {'type', 'min', 'max', 'values'};

  ValueSpec _spec(_Json json, String at) {
    final type = json['type'];
    void forbid(List<String> keys) {
      for (final key in keys.where(json.containsKey)) {
        error('E_UNKNOWN_KEY', '$at/$key', 'not used by this type');
      }
    }

    switch (type) {
      case 'bool':
        forbid(const ['min', 'max', 'values']);
        return const ValueSpec.boolean();
      case 'int':
        forbid(const ['values']);
        final min = _int(json['min'], '$at/min');
        final max = _int(json['max'], '$at/max');
        if (min >= max) _fail('E_VALUE', '$at/max', 'must be above min');
        return ValueSpec.integer(min, max);
      case 'enum':
        forbid(const ['min', 'max']);
        final raw = _list(json['values'], '$at/values', Limits.enumValues);
        final values = [
          for (final (i, v) in raw.indexed) _identifier(v, '$at/values/$i'),
        ];
        if (values.length < 2 || values.toSet().length != values.length) {
          _fail('E_VALUE', '$at/values', 'expected two or more unique values');
        }
        return ValueSpec.enumeration(values);
      default:
        _fail('E_VALUE', '$at/type', 'expected "bool", "int" or "enum"');
    }
  }

  VariableDef _variable(_Json json, String at) {
    _keys(
      json,
      at,
      const {'id', 'type', 'initial'},
      optional: const {..._specKeys, 'label', 'character', 'valueLabels'},
    );
    final spec = _spec(json, at);
    final initial = json['initial'];
    if (!spec.accepts(initial)) {
      _fail('E_TYPE', '$at/initial', 'outside the declared type or range');
    }
    final label = json.containsKey('label')
        ? _text(json['label'], '$at/label', Limits.nameChars)
        : null;
    final character = json.containsKey('character')
        ? _identifier(json['character'], '$at/character')
        : null;
    if (character != null && label == null) {
      error('E_VALUE', '$at/character', 'a relationship needs a label');
    }
    final labels = <String, String>{};
    final needsLabels = label != null && spec.type == ValueType.enumeration;
    if (needsLabels) {
      final raw = _object(json['valueLabels'], '$at/valueLabels');
      _keys(raw, '$at/valueLabels', spec.values.toSet());
      for (final value in spec.values) {
        labels[value] = _text(
          raw[value],
          '$at/valueLabels/$value',
          Limits.nameChars,
        );
      }
    } else if (json.containsKey('valueLabels')) {
      error(
        'E_UNKNOWN_KEY',
        '$at/valueLabels',
        'only for an enum variable with a label',
      );
    }
    return VariableDef(
      id: _identifier(json['id'], '$at/id'),
      spec: spec,
      initial: initial!,
      label: label,
      character: character,
      valueLabels: labels,
    );
  }

  TruthDef _truth(_Json json, String at) {
    _keys(json, at, const {'id', 'type', 'draw'}, optional: _specKeys);
    return TruthDef(
      id: _identifier(json['id'], '$at/id'),
      spec: _spec(json, at),
      draw: _outcomes(json['draw'], '$at/draw'),
    );
  }

  List<Outcome> _outcomes(Object? json, String at) {
    final raw = _list(json, at, Limits.outcomesPerDraw);
    if (raw.isEmpty) _fail('E_VALUE', at, 'expected at least one outcome');
    final out = <Outcome>[];
    for (final (i, item) in raw.indexed) {
      final o = _object(item, '$at/$i');
      _keys(o, '$at/$i', const {'value', 'weight'});
      out.add(
        Outcome(
          _scalar(o['value'], '$at/$i/value'),
          _int(o['weight'], '$at/$i/weight', min: 1, max: 1000),
        ),
      );
    }
    if (out.map((o) => o.value).toSet().length != out.length) {
      _fail('E_DUPLICATE', at, 'the same value appears twice');
    }
    return out;
  }

  ClueDef _clue(_Json json, String at) {
    _keys(
      json,
      at,
      const {'id', 'about', 'note'},
      optional: const {'topic', 'source', 'time'},
    );
    return ClueDef(
      id: _identifier(json['id'], '$at/id'),
      about: _identifier(json['about'], '$at/about'),
      note: _text(json['note'], '$at/note', Limits.lineChars),
      topic: _optionalId(json, 'topic', at),
      source: _optionalId(json, 'source', at),
      time: json.containsKey('time') ? _time(json['time'], '$at/time') : null,
    );
  }

  ClueTime _time(Object? value, String at) {
    final json = _object(value, at);
    _keys(json, at, const {'order', 'label'});
    return ClueTime(
      _int(json['order'], '$at/order'),
      _text(json['label'], '$at/label', Limits.nameChars),
    );
  }

  TopicDef _topic(_Json json, String at) {
    _keys(json, at, const {'id', 'title'});
    return TopicDef(
      id: _identifier(json['id'], '$at/id'),
      title: _text(json['title'], '$at/title', Limits.nameChars),
    );
  }

  ChapterDef _chapter(_Json json, String at) {
    _keys(json, at, const {'id', 'title'}, optional: const {'look'});
    return ChapterDef(
      id: _identifier(json['id'], '$at/id'),
      title: _text(json['title'], '$at/title', Limits.titleChars),
      look: _optionalId(json, 'look', at),
    );
  }

  LookDef _look(_Json json, String at) {
    _keys(json, at, const {
      'id', 'background', 'surface', 'onSurface', 'muted', 'accent', //
      'onAccent', 'outline', 'vignette',
    });
    int color(String key) {
      final value = json[key];
      return value is String && _color.hasMatch(value)
          ? int.parse(value.substring(1), radix: 16)
          : _fail('E_VALUE', '$at/$key', 'expected a color like "#1a2b3c"');
    }

    return LookDef(
      id: _identifier(json['id'], '$at/id'),
      background: color('background'),
      surface: color('surface'),
      onSurface: color('onSurface'),
      muted: color('muted'),
      accent: color('accent'),
      onAccent: color('onAccent'),
      outline: color('outline'),
      vignette: _int(json['vignette'], '$at/vignette', min: 0, max: 100),
    );
  }

  CharacterDef _character(_Json json, String at) {
    _keys(json, at, const {'id', 'name', 'portraits'});
    final raw = _object(json['portraits'], '$at/portraits');
    if (raw.length > Limits.enumValues) {
      _fail('E_LIMIT', '$at/portraits', 'more than ${Limits.enumValues}');
    }
    return CharacterDef(
      id: _identifier(json['id'], '$at/id'),
      name: _text(json['name'], '$at/name', Limits.nameChars),
      portraits: {
        for (final MapEntry(:key, :value) in raw.entries)
          _identifier(key, '$at/portraits'): _identifier(
            value,
            '$at/portraits/$key',
          ),
      },
    );
  }

  EndingDef _ending(_Json json, String at) {
    _keys(json, at, const {'id', 'title', 'text'});
    return EndingDef(
      id: _identifier(json['id'], '$at/id'),
      title: _text(json['title'], '$at/title', Limits.titleChars),
      text: _text(json['text'], '$at/text', Limits.endingChars),
    );
  }

  SceneDef _scene(_Json json, String at) {
    _keys(
      json,
      at,
      const {'id', 'background', 'lines'},
      optional: const {
        'onEnter', 'choices', 'next', 'ending', 'chapter', 'look', //
      },
    );
    final exits = const [
      'choices',
      'next',
      'ending',
    ].where(json.containsKey).toList();
    if (exits.length != 1) {
      _fail(
        'E_SCENE_EXIT',
        at,
        'needs exactly one of "choices", "next" and "ending"',
      );
    }
    final lines = _map(
      json['lines'],
      '$at/lines',
      Limits.linesPerScene,
      _line,
      (l) => l.id,
    ).values.toList();
    if (lines.isEmpty || lines.first.when != null) {
      error(
        'E_FIRST_LINE',
        '$at/lines',
        'the first line must exist and have no "when"',
      );
    }
    return SceneDef(
      id: _identifier(json['id'], '$at/id'),
      background: _identifier(json['background'], '$at/background'),
      chapter: _optionalId(json, 'chapter', at),
      look: _optionalId(json, 'look', at),
      onEnter: json.containsKey('onEnter')
          ? _effects(json['onEnter'], '$at/onEnter')
          : const [],
      lines: lines,
      exit: switch (exits.single) {
        'choices' => ChoiceExit(_choices(json['choices'], '$at/choices')),
        'next' => RouteExit(_routes(json['next'], '$at/next')),
        _ => EndingExit(_identifier(json['ending'], '$at/ending')),
      },
    );
  }

  List<ChoiceDef> _choices(Object? json, String at) {
    final choices = _map(
      json,
      at,
      Limits.choicesPerScene,
      _choice,
      (c) => c.id,
    );
    if (choices.isEmpty) error('E_VALUE', at, 'expected at least one choice');
    return choices.values.toList();
  }

  LineDef _line(_Json json, String at) {
    _keys(
      json,
      at,
      const {'id', 'text'},
      optional: const {'speaker', 'mood', 'when', 'reveal'},
    );
    if (json.containsKey('mood') && !json.containsKey('speaker')) {
      error('E_VALUE', '$at/mood', 'needs a speaker');
    }
    return LineDef(
      id: _identifier(json['id'], '$at/id'),
      text: _text(json['text'], '$at/text', Limits.lineChars),
      speaker: _optionalId(json, 'speaker', at),
      mood: _optionalId(json, 'mood', at),
      reveal: _optionalId(json, 'reveal', at),
      when: _when(json, at),
    );
  }

  ChoiceDef _choice(_Json json, String at) {
    _keys(
      json,
      at,
      const {'id', 'text', 'next'},
      optional: const {'when', 'locked', 'effects'},
    );
    if (json.containsKey('locked') && !json.containsKey('when')) {
      error('E_VALUE', '$at/locked', 'needs "when"');
    }
    return ChoiceDef(
      id: _identifier(json['id'], '$at/id'),
      text: _text(json['text'], '$at/text', Limits.choiceChars),
      when: _when(json, at),
      locked: json.containsKey('locked')
          ? _text(json['locked'], '$at/locked', Limits.choiceChars)
          : null,
      effects: json.containsKey('effects')
          ? _effects(json['effects'], '$at/effects')
          : const [],
      next: _routes(json['next'], '$at/next'),
    );
  }

  List<RouteDef> _routes(Object? json, String at) {
    final raw = _list(json, at, Limits.routesPerExit);
    final routes = <RouteDef>[];
    for (final (i, item) in raw.indexed) {
      final route = _object(item, '$at/$i');
      _keys(route, '$at/$i', const {'to'}, optional: const {'when'});
      routes.add(
        RouteDef(_identifier(route['to'], '$at/$i/to'), _when(route, '$at/$i')),
      );
    }
    if (routes.isEmpty ||
        routes.last.when != null ||
        routes.take(routes.length - 1).any((r) => r.when == null)) {
      _fail(
        'E_ROUTE_FALLBACK',
        at,
        'the last route, and only the last, must have no "when"',
      );
    }
    return routes;
  }

  List<Effect> _effects(Object? json, String at) {
    final raw = _list(json, at, Limits.effectsPerList);
    return [
      for (final (i, item) in raw.indexed)
        _effect(_object(item, '$at/$i'), '$at/$i'),
    ];
  }

  Effect _effect(_Json json, String at) {
    if (json.containsKey('set')) {
      _keys(json, at, const {'set', 'value'}, optional: const {'when'});
      return SetVar(
        _identifier(json['set'], '$at/set'),
        _scalar(json['value'], '$at/value'),
        when: _when(json, at),
      );
    }
    if (json.containsKey('add')) {
      _keys(json, at, const {'add', 'by'}, optional: const {'when'});
      return AddVar(
        _identifier(json['add'], '$at/add'),
        _int(json['by'], '$at/by'),
        when: _when(json, at),
      );
    }
    if (json.containsKey('roll')) {
      _keys(json, at, const {'roll', 'outcomes'}, optional: const {'when'});
      return RollVar(
        _identifier(json['roll'], '$at/roll'),
        _outcomes(json['outcomes'], '$at/outcomes'),
        when: _when(json, at),
      );
    }
    _fail('E_UNKNOWN_KEY', at, 'expected "set", "add" or "roll"');
  }

  Condition? _when(_Json json, String at) {
    if (!json.containsKey('when')) return null;
    _conditionNodes = 0;
    return _condition(json['when'], '$at/when', 1);
  }

  int _conditionNodes = 0;

  Condition _condition(Object? value, String at, int depth) {
    if (depth > Limits.conditionDepth ||
        ++_conditionNodes > Limits.conditionNodes) {
      _fail('E_LIMIT', at, 'condition too complex');
    }
    final json = _object(value, at);
    List<Condition> items(String key) {
      _keys(json, at, {key});
      final raw = _list(json[key], '$at/$key', Limits.conditionNodes);
      if (raw.isEmpty) _fail('E_VALUE', '$at/$key', 'must not be empty');
      return [
        for (final (i, c) in raw.indexed)
          _condition(c, '$at/$key/$i', depth + 1),
      ];
    }

    if (json.containsKey('all')) return AllOf(items('all'));
    if (json.containsKey('any')) return AnyOf(items('any'));
    if (json.containsKey('not')) {
      _keys(json, at, const {'not'});
      return Not(_condition(json['not'], '$at/not', depth + 1));
    }
    if (json.containsKey('clue')) {
      _keys(json, at, const {'clue'});
      return ClueTest(_identifier(json['clue'], '$at/clue'));
    }
    final kind = json.containsKey('var') ? 'var' : 'truth';
    _keys(json, at, {kind, 'op', 'value'});
    final op = CompareOp.values.where((o) => o.name == json['op']).firstOrNull;
    if (op == null) _fail('E_VALUE', '$at/op', 'unknown operator');
    final id = _identifier(json[kind], '$at/$kind');
    final operand = _scalar(json['value'], '$at/value');
    return kind == 'var'
        ? VarTest(id, op, operand)
        : TruthTest(id, op, operand);
  }

  // Primitives -------------------------------------------------------------

  void _keys(
    _Json json,
    String at,
    Set<String> required, {
    Set<String> optional = const {},
  }) {
    for (final key in json.keys) {
      if (!required.contains(key) && !optional.contains(key)) {
        // Unknown keys are not echoed at full length: they are untrusted text.
        final shown = _id.hasMatch(key) || key.length < 24 ? key : '…';
        error('E_UNKNOWN_KEY', at, 'unknown key "$shown"');
      }
    }
    final missing = required.where((k) => !json.containsKey(k)).toList();
    if (missing.isNotEmpty) {
      _fail('E_MISSING_KEY', at, 'missing ${missing.join(', ')}');
    }
  }

  Map<String, T> _map<T>(
    Object? json,
    String at,
    int max,
    T Function(_Json, String) read,
    String Function(T) idOf,
  ) {
    final out = <String, T>{};
    for (final (i, item) in _list(json, at, max).indexed) {
      try {
        final element = read(_object(item, '$at/$i'), '$at/$i');
        final id = idOf(element);
        if (out.containsKey(id)) {
          error('E_DUPLICATE', '$at/$i/id', '"$id" is already used');
        }
        out[id] = element;
      } on _Skip {
        continue;
      }
    }
    return out;
  }

  _Json _object(Object? value, String at) =>
      value is _Json ? value : _fail('E_TYPE', at, 'expected an object');

  List<Object?> _list(Object? value, String at, int max) {
    if (value is! List<Object?>) _fail('E_TYPE', at, 'expected a list');
    if (value.length > max) _fail('E_LIMIT', at, 'more than $max items');
    return value;
  }

  String? _optionalId(_Json json, String key, String at) =>
      json.containsKey(key) ? _identifier(json[key], '$at/$key') : null;

  String _identifier(Object? value, String at) =>
      value is String && _id.hasMatch(value)
      ? value
      : _fail('E_ID', at, 'expected an id like "front_door"');

  String _sha(Object? value, String at) =>
      value is String && _hash.hasMatch(value)
      ? value
      : _fail('E_VALUE', at, 'expected a lowercase SHA-256');

  int _int(
    Object? value,
    String at, {
    int min = -Limits.intMagnitude,
    int max = Limits.intMagnitude,
  }) {
    if (value is! int) _fail('E_TYPE', at, 'expected an integer');
    if (value < min || value > max) {
      _fail('E_LIMIT', at, 'outside $min..$max');
    }
    return value;
  }

  Object _scalar(Object? value, String at) => switch (value) {
    bool() => value,
    int() => _int(value, at),
    String() => _identifier(value, at),
    _ => _fail('E_TYPE', at, 'expected true/false, an integer or an id'),
  };

  String _text(Object? value, String at, int max) {
    if (value is! String) _fail('E_TYPE', at, 'expected text');
    if (value.trim().isEmpty) _fail('E_TEXT', at, 'must not be empty');
    if (value.length > max) _fail('E_LIMIT', at, 'longer than $max characters');
    if (_badText.hasMatch(value)) {
      _fail('E_TEXT', at, 'contains a control or direction character');
    }
    return value;
  }
}
