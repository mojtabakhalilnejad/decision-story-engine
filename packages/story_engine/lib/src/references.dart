/// Static checks that need the whole story: references, value types and the
/// rules that keep an answer out of the choices.
library;

import 'dart:math';

import 'issues.dart';
import 'model.dart';

const _tellingWords = {
  'correct', 'incorrect', 'wrong', 'answer', 'solution', 'trap', 'truth', //
};

/// Truths a condition reads.
Set<String> truthsIn(Condition? condition) => switch (condition) {
  null || VarTest() || ClueTest() => const {},
  TruthTest(:final truth) => {truth},
  Not(:final item) => truthsIn(item),
  AllOf(:final items) ||
  AnyOf(:final items) => {for (final item in items) ...truthsIn(item)},
};

Set<String> cluesIn(Condition? condition) => switch (condition) {
  null || TruthTest() || VarTest() => const {},
  ClueTest(:final clue) => {clue},
  Not(:final item) => cluesIn(item),
  AllOf(:final items) ||
  AnyOf(:final items) => {for (final item in items) ...cluesIn(item)},
};

/// Every effect of the story, and whether a choice causes it.
Iterable<(Effect, {bool byChoice})> _allEffects(StoryDef story) sync* {
  for (final scene in story.scenes.values) {
    for (final effect in scene.onEnter) {
      yield (effect, byChoice: false);
    }
    if (scene.exit case ChoiceExit(:final choices)) {
      for (final choice in choices) {
        for (final effect in choice.effects) {
          yield (effect, byChoice: true);
        }
      }
    }
  }
}

/// Variable to the truths that conditions on its effects read, also through
/// other variables.
Map<String, Set<String>> truthsBehindVars(StoryDef story) {
  final conditional = [
    for (final (effect, byChoice: _) in _allEffects(story))
      if (effect.when != null) effect,
  ];
  final behind = <String, Set<String>>{};
  var changed = true;
  while (changed) {
    changed = false;
    for (final effect in conditional) {
      final found = {
        ...truthsIn(effect.when),
        for (final v in varsIn(effect.when)) ...?behind[v],
      };
      final known = behind[effect.variable] ??= {};
      final before = known.length;
      known.addAll(found);
      changed = changed || known.length > before;
    }
  }
  return behind;
}

Set<String> varsIn(Condition? condition) => switch (condition) {
  null || TruthTest() || ClueTest() => const {},
  VarTest(:final variable) => {variable},
  Not(:final item) => varsIn(item),
  AllOf(:final items) ||
  AnyOf(:final items) => {for (final item in items) ...varsIn(item)},
};

/// WCAG contrast of two 0xRRGGBB colors, 1 to 21.
double contrast(int a, int b) {
  double light(int color) {
    double part(int shift) {
      final c = (color >> shift & 0xFF) / 255;
      return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) as double;
    }

    return 0.2126 * part(16) + 0.7152 * part(8) + 0.0722 * part(0);
  }

  final (x, y) = (light(a), light(b));
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

List<Issue> checkReferences(PackManifest manifest, StoryDef story) =>
    _References(manifest, story).run();

final class _References {
  _References(this.manifest, this.story);

  final PackManifest manifest;
  final StoryDef story;
  final List<Issue> issues = [];

  final _usedMedia = <String>{};
  final _usedVars = <String>{};
  final _usedTruths = <String>{};

  /// Unlabelled variables whose value the player cannot work out: they are
  /// rolled, change on entering a scene, which may depend on a truth, or change
  /// under a condition on a truth or on another such variable. Variables
  /// changed only by choices follow from the player's own actions.
  late final Set<String> _secretVars = _findSecretVars();

  Set<String> _findSecretVars() {
    bool shown(String id) => story.variables[id]?.playerVisible ?? false;
    final secret = <String>{};
    var before = -1;
    while (secret.length > before) {
      before = secret.length;
      for (final (effect, :byChoice) in _allEffects(story)) {
        final known =
            byChoice &&
            effect is! RollVar &&
            truthsIn(effect.when).isEmpty &&
            !varsIn(effect.when).any(secret.contains);
        if (!known && !shown(effect.variable)) secret.add(effect.variable);
      }
    }
    return secret;
  }

  void _error(String code, String at, String message) =>
      issues.add(Issue(code, at, message));

  void _warn(String code, String at, String message) =>
      issues.add(Issue(code, at, message, severity: Severity.warning));

  List<Issue> run() {
    if (manifest.packId != story.packId) {
      _error('E_REFERENCE', 'story.json/packId', 'differs from the manifest');
    }
    _scene('start', story.start);
    if (story.endings.length < 2) {
      _error('E_ENDINGS', 'endings', 'a story needs at least two endings');
    }
    for (final v in story.variables.values) {
      final character = v.character;
      if (character != null && !story.characters.containsKey(character)) {
        _missing('variables/${v.id}/character', 'character', character);
      }
    }
    for (final t in story.truths.values) {
      _outcomes(t.draw, t.spec, 'truths/${t.id}/draw');
    }
    for (final c in story.clues.values) {
      if (!story.truths.containsKey(c.about)) {
        _missing('clues/${c.id}/about', 'truth', c.about);
      }
    }
    for (final c in story.characters.values) {
      for (final MapEntry(:key, :value) in c.portraits.entries) {
        _media(value, MediaKind.portrait, 'characters/${c.id}/portraits/$key');
      }
    }
    for (final scene in story.scenes.values) {
      _checkScene(scene);
    }
    _checkChapters();
    _checkLooks();
    for (final clue in story.clues.values) {
      if (clue.topic case final topic?) {
        if (!story.topics.containsKey(topic)) {
          _missing('clues/${clue.id}/topic', 'topic', topic);
        }
      }
      if (clue.source case final source?) {
        if (!story.characters.containsKey(source)) {
          _missing('clues/${clue.id}/source', 'character', source);
        }
      }
    }
    _unused(story.topics.keys, {
      for (final clue in story.clues.values) ?clue.topic,
    }, 'topics');
    _unused(manifest.media.keys, _usedMedia, 'media');
    _unused(story.variables.keys, _usedVars, 'variables');
    _unused(story.truths.keys, _usedTruths, 'truths');
    return issues;
  }

  void _checkScene(SceneDef scene) {
    final at = 'scenes/${scene.id}';
    _media(scene.background, MediaKind.background, '$at/background');
    _effects(scene.onEnter, '$at/onEnter');
    for (final line in scene.lines) {
      final lineAt = '$at/lines/${line.id}';
      _condition(line.when, '$lineAt/when');
      final speaker = line.speaker;
      if (speaker != null) {
        final character = story.characters[speaker];
        if (character == null) {
          _missing('$lineAt/speaker', 'character', speaker);
        } else if (line.mood != null &&
            !character.portraits.containsKey(line.mood)) {
          _missing('$lineAt/mood', 'portrait', line.mood!);
        }
      }
      final clue = line.reveal;
      if (clue != null && !story.clues.containsKey(clue)) {
        _missing('$lineAt/reveal', 'clue', clue);
      }
    }
    if (scene.look case final look?) _look(look, '$at/look');
    switch (scene.exit) {
      case ChoiceExit(:final choices):
        for (final choice in choices) {
          _choice(choice, '$at/choices/${choice.id}');
        }
      case RouteExit(:final next):
        _routes(next, '$at/next');
      case EndingExit(:final ending):
        if (!story.endings.containsKey(ending)) {
          _missing('$at/ending', 'ending', ending);
        }
    }
  }

  void _choice(ChoiceDef choice, String at) {
    _condition(choice.when, '$at/when');
    _effects(choice.effects, '$at/effects');
    _routes(choice.next, '$at/next');
    if (truthsIn(choice.when).isNotEmpty ||
        varsIn(choice.when).any(_secretVars.contains)) {
      _error(
        'E_CHOICE_READS_HIDDEN',
        '$at/when',
        'whether a choice is offered must not depend on a hidden fact',
      );
    }
    final spoilers = {...story.truths.keys, ...story.clues.keys};
    final text = '${choice.text} ${choice.locked ?? ''}'.toLowerCase();
    if (choice.id.split('_').any(_tellingWords.contains) ||
        spoilers.any((s) => choice.id.contains(s) || text.contains(s))) {
      _error(
        'E_CHOICE_LEAK',
        at,
        'the id or text of a choice must not hint at the answer',
      );
    }
  }

  void _routes(List<RouteDef> routes, String at) {
    for (final (i, route) in routes.indexed) {
      _scene('$at/$i/to', route.to);
      _condition(route.when, '$at/$i/when');
    }
  }

  void _effects(List<Effect> effects, String at) {
    for (final (i, effect) in effects.indexed) {
      final id = effect.variable;
      _condition(effect.when, '$at/$i/when');
      final variable = story.variables[id];
      if (variable == null) {
        _missing('$at/$i', 'variable', id);
        continue;
      }
      switch (effect) {
        case SetVar(:final value):
          if (!variable.spec.accepts(value)) _type('$at/$i/value');
        case AddVar():
          if (variable.spec.type != ValueType.integer) _type('$at/$i/add');
        case RollVar(:final outcomes):
          _outcomes(outcomes, variable.spec, '$at/$i/outcomes');
      }
    }
  }

  void _outcomes(List<Outcome> outcomes, ValueSpec spec, String at) {
    for (final (i, outcome) in outcomes.indexed) {
      if (!spec.accepts(outcome.value)) _type('$at/$i/value');
    }
  }

  void _condition(Condition? condition, String at) {
    switch (condition) {
      case null:
        return;
      case AllOf(:final items) || AnyOf(:final items):
        for (final item in items) {
          _condition(item, at);
        }
      case Not(:final item):
        _condition(item, at);
      case ClueTest(:final clue):
        if (!story.clues.containsKey(clue)) _missing(at, 'clue', clue);
      case VarTest(:final variable, :final op, :final value):
        _usedVars.add(variable);
        final spec = story.variables[variable]?.spec;
        spec == null
            ? _missing(at, 'variable', variable)
            : _operand(spec, op, value, at);
      case TruthTest(:final truth, :final op, :final value):
        _usedTruths.add(truth);
        final spec = story.truths[truth]?.spec;
        spec == null
            ? _missing(at, 'truth', truth)
            : _operand(spec, op, value, at);
    }
  }

  void _operand(ValueSpec spec, CompareOp op, Object value, String at) {
    final ordered = op != CompareOp.eq && op != CompareOp.ne;
    if (!spec.accepts(value) || (ordered && spec.type != ValueType.integer)) {
      _type(at);
    }
  }

  void _scene(String at, String id) {
    if (!story.scenes.containsKey(id)) _missing(at, 'scene', id);
  }

  void _media(String id, MediaKind kind, String at) {
    _usedMedia.add(id);
    final entry = manifest.media[id];
    if (entry == null) {
      _missing(at, 'media', id);
    } else if (entry.kind != kind) {
      _error('E_REFERENCE', at, '"$id" is not a ${kind.name}');
    }
  }

  final _usedLooks = <String>{};

  void _look(String id, String at) {
    _usedLooks.add(id);
    if (!story.looks.containsKey(id)) _missing(at, 'look', id);
  }

  void _checkChapters() {
    final order = {for (final (i, id) in story.chapters.keys.indexed) id: i};
    for (final chapter in story.chapters.values) {
      if (chapter.look case final look?) {
        _look(look, 'chapters/${chapter.id}/look');
      }
    }
    for (final scene in story.scenes.values) {
      final at = 'scenes/${scene.id}/chapter';
      final chapter = scene.chapter;
      if (chapter == null) {
        if (order.isNotEmpty) {
          _error('E_MISSING_KEY', at, 'every scene needs one, or none may');
        }
        continue;
      }
      final from = order[chapter];
      if (from == null) {
        _missing(at, 'chapter', chapter);
        continue;
      }
      final routes = switch (scene.exit) {
        ChoiceExit(:final choices) => choices.expand((c) => c.next),
        RouteExit(:final next) => next,
        EndingExit() => const <RouteDef>[],
      };
      for (final route in routes) {
        final to = order[story.scenes[route.to]?.chapter];
        if (to != null && to < from) {
          _error(
            'E_CHAPTER_ORDER',
            at,
            'a route to "${route.to}" leads to an earlier chapter',
          );
        }
      }
    }
    final first = order[story.scenes[story.start]?.chapter];
    if (first != null && first != 0) {
      _error('E_CHAPTER_ORDER', 'start', 'must be in the first chapter');
    }
    _unused(order.keys, {
      for (final scene in story.scenes.values) ?scene.chapter,
    }, 'chapters');
    _unused(story.looks.keys, _usedLooks, 'looks');
  }

  void _checkLooks() {
    for (final look in story.looks.values) {
      final readable = [
        for (final back in [look.background, look.surface])
          for (final front in [look.onSurface, look.muted, look.accent])
            contrast(front, back),
        contrast(look.onAccent, look.accent),
      ];
      if (readable.any((c) => c < 4.5)) {
        _error(
          'E_CONTRAST',
          'looks/${look.id}',
          'text needs a contrast of 4.5:1: onSurface, muted and accent on '
              'background and surface, and onAccent on accent',
        );
      }
    }
  }

  void _missing(String at, String kind, String id) =>
      _error('E_REFERENCE', at, 'unknown $kind "$id"');

  void _type(String at) =>
      _error('E_TYPE', at, 'does not fit the declared type or range');

  void _unused(Iterable<String> all, Set<String> used, String kind) {
    for (final id in all) {
      final labelled =
          kind == 'variables' && story.variables[id]!.playerVisible;
      if (!used.contains(id) && !labelled) {
        _warn('W_UNUSED', '$kind/$id', 'declared but never read');
      }
    }
  }
}
