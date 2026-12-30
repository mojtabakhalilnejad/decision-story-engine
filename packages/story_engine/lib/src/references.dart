/// Static checks that need the whole story: references, value types and the
/// rules that keep an answer out of the choices.
library;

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

Set<String> _varsIn(Condition? condition) => switch (condition) {
  null || TruthTest() || ClueTest() => const {},
  VarTest(:final variable) => {variable},
  Not(:final item) => _varsIn(item),
  AllOf(:final items) ||
  AnyOf(:final items) => {for (final item in items) ..._varsIn(item)},
};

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
  /// rolled, or change on entering a scene, which may depend on a truth.
  /// Variables changed only by choices follow from the player's own actions.
  late final Set<String> _secretVars = {
    for (final scene in story.scenes.values) ...[
      for (final effect in scene.onEnter) _target(effect),
      if (scene.exit case ChoiceExit(:final choices))
        for (final choice in choices)
          for (final effect in choice.effects)
            if (effect is RollVar) effect.variable,
    ],
  }.where((id) => !(story.variables[id]?.playerVisible ?? false)).toSet();

  static String _target(Effect effect) => switch (effect) {
    SetVar(:final variable) ||
    AddVar(:final variable) ||
    RollVar(:final variable) => variable,
  };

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
        _varsIn(choice.when).any(_secretVars.contains)) {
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
      final id = _target(effect);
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
