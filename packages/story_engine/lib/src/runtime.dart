/// Transition rules shared by the game session and the path explorer, so the
/// validator checks exactly what the player will run. Not exported.
library;

import 'model.dart';
import 'rng.dart';

/// Chooses an index into [outcomes]. The session draws from the seeded
/// generator; the explorer tries every index.
typedef Picker = int Function(List<Outcome> outcomes);

Picker seededPicker(SeededRng rng) => (outcomes) {
  if (outcomes.length == 1) return 0;
  final total = outcomes.fold(0, (sum, o) => sum + o.weight);
  var ticket = rng.below(total);
  for (var i = 0; i < outcomes.length; i++) {
    ticket -= outcomes[i].weight;
    if (ticket < 0) return i;
  }
  throw StateError('unreachable');
};

/// State on entry to a scene, after its effects and all its visible lines.
final class SceneState {
  const SceneState({
    required this.scene,
    required this.vars,
    required this.truths,
    required this.cluesBefore,
    required this.clues,
    required this.lines,
  });

  final SceneDef scene;
  final Map<String, Object> vars;
  final Map<String, Object> truths;

  /// Clues known before this scene's lines were read.
  final Set<String> cluesBefore;

  /// Clues known once every line has been read.
  final Set<String> clues;
  final List<LineDef> lines;
}

final class StoryRuntime {
  const StoryRuntime(this.story);
  final StoryDef story;

  SceneState start(Picker pick) {
    final truths = {
      for (final t in story.truths.values) t.id: t.draw[pick(t.draw)].value,
    };
    final vars = {for (final v in story.variables.values) v.id: v.initial};
    return _enter(story.start, vars, truths, const {}, pick);
  }

  bool available(SceneState state, ChoiceDef choice) =>
      choice.when == null ||
      test(choice.when!, state.vars, state.truths, state.clues);

  SceneState choose(SceneState state, ChoiceDef choice, Picker pick) {
    final vars = _apply(
      choice.effects,
      state.vars,
      state.truths,
      state.clues,
      pick,
    );
    return _follow(choice.next, vars, state, pick);
  }

  /// Leaves a scene whose exit is a [RouteExit].
  SceneState proceed(SceneState state, RouteExit exit, Picker pick) =>
      _follow(exit.next, state.vars, state, pick);

  SceneState _follow(
    List<RouteDef> next,
    Map<String, Object> vars,
    SceneState state,
    Picker pick,
  ) {
    final route = next.firstWhere(
      (r) => r.when == null || test(r.when!, vars, state.truths, state.clues),
    );
    return _enter(route.to, vars, state.truths, state.clues, pick);
  }

  SceneState _enter(
    String sceneId,
    Map<String, Object> vars,
    Map<String, Object> truths,
    Set<String> cluesBefore,
    Picker pick,
  ) {
    final scene = story.scenes[sceneId]!;
    final entered = _apply(scene.onEnter, vars, truths, cluesBefore, pick);
    final clues = {...cluesBefore};
    final lines = <LineDef>[];
    for (final line in scene.lines) {
      if (line.when != null && !test(line.when!, entered, truths, clues)) {
        continue;
      }
      lines.add(line);
      if (line.reveal != null) clues.add(line.reveal!);
    }
    return SceneState(
      scene: scene,
      vars: entered,
      truths: truths,
      cluesBefore: cluesBefore,
      clues: clues,
      lines: lines,
    );
  }

  Map<String, Object> _apply(
    List<Effect> effects,
    Map<String, Object> vars,
    Map<String, Object> truths,
    Set<String> clues,
    Picker pick,
  ) {
    if (effects.isEmpty) return vars;
    final out = {...vars};
    for (final effect in effects) {
      if (effect.when != null && !test(effect.when!, out, truths, clues)) {
        continue;
      }
      switch (effect) {
        case SetVar(:final variable, :final value):
          out[variable] = value;
        case AddVar(:final variable, :final by):
          final spec = story.variables[variable]!.spec;
          out[variable] = ((out[variable]! as int) + by).clamp(
            spec.min,
            spec.max,
          );
        case RollVar(:final variable, :final outcomes):
          out[variable] = outcomes[pick(outcomes)].value;
      }
    }
    return out;
  }

  static bool test(
    Condition condition,
    Map<String, Object> vars,
    Map<String, Object> truths,
    Set<String> clues,
  ) => switch (condition) {
    AllOf(:final items) => items.every((c) => test(c, vars, truths, clues)),
    AnyOf(:final items) => items.any((c) => test(c, vars, truths, clues)),
    Not(:final item) => !test(item, vars, truths, clues),
    VarTest(:final variable, :final op, :final value) => _compare(
      vars[variable]!,
      op,
      value,
    ),
    TruthTest(:final truth, :final op, :final value) => _compare(
      truths[truth]!,
      op,
      value,
    ),
    ClueTest(:final clue) => clues.contains(clue),
  };

  static bool _compare(Object left, CompareOp op, Object right) => switch (op) {
    CompareOp.eq => left == right,
    CompareOp.ne => left != right,
    CompareOp.lt => (left as int) < (right as int),
    CompareOp.lte => (left as int) <= (right as int),
    CompareOp.gt => (left as int) > (right as int),
    CompareOp.gte => (left as int) >= (right as int),
  };
}
