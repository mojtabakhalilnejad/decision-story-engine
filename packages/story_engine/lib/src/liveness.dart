/// What can still matter after each scene. The path explorer merges states that
/// no later condition can tell apart, which is what keeps a long story small
/// enough to check completely. Not exported.
library;

import 'dart:collection';
import 'dart:typed_data';

import 'model.dart';
import 'references.dart';
import 'runtime.dart';

/// What later scenes read and write.
final class Live {
  Live(int conditions) : conditions = Uint32List((conditions + 31) >> 5);

  /// Facts something may read before they are surely overwritten.
  final vars = <String>{};
  final clues = <String>{};
  final truths = <String>{};

  /// Bit set of the conditions something may read.
  final Uint32List conditions;

  /// Facts that may still change.
  final written = <String>{};
  final added = <String>{};
  final revealed = <String>{};

  /// Truths a route may read.
  final routed = <String>{};

  /// Those of [routed] that may be read before the player surely gets another
  /// decision, so that what they knew at the last one still matters.
  final undecided = <String>{};

  bool addAll(Live other) {
    var grew = false;
    for (final (mine, theirs) in [
      (vars, other.vars),
      (clues, other.clues),
      (truths, other.truths),
      (written, other.written),
      (added, other.added),
      (revealed, other.revealed),
      (routed, other.routed),
      (undecided, other.undecided),
    ]) {
      final before = mine.length;
      mine.addAll(theirs);
      grew = grew || mine.length > before;
    }
    for (var i = 0; i < conditions.length; i++) {
      final both = conditions[i] | other.conditions[i];
      grew = grew || both != conditions[i];
      conditions[i] = both;
    }
    return grew;
  }
}

final class Liveness {
  /// Lines that change nothing later are left out: they cannot influence the
  /// course of the game, only be seen or not. Those in [proving] are kept, to
  /// find out whether they can be seen.
  Liveness(this.story, this.evidence, {this.proving = const {}}) {
    _numberConditions();
    final leadHere = <String, Set<String>>{};
    for (final scene in story.scenes.values) {
      final routes = switch (scene.exit) {
        ChoiceExit(:final choices) => choices.expand((c) => c.next),
        RouteExit(:final next) => next,
        EndingExit() => const <RouteDef>[],
      };
      for (final route in routes) {
        (leadHere[route.to] ??= {}).add(scene.id);
      }
    }
    // A scene is done again only when one it leads to has changed, so the order
    // the author wrote them in does not matter.
    final waiting = LinkedHashSet.of(story.scenes.keys.toList().reversed);
    while (waiting.isNotEmpty) {
      final id = waiting.first;
      waiting.remove(id);
      if (_update(story.scenes[id]!)) waiting.addAll(leadHere[id] ?? const {});
    }
  }

  final StoryDef story;

  /// Clues that are evidence about their truth.
  final Set<String> evidence;
  final Set<LineDef> proving;

  late final Map<String, Set<String>> _behind = truthsBehindVars(story);

  /// Equal conditions share a number.
  final _numbers = LinkedHashMap<Condition, int>.identity();
  final _conditions = <Condition>[];

  /// After a scene's lines, and before anything of the scene.
  late final after = {for (final id in story.scenes.keys) id: _none()};
  late final _before = {for (final id in story.scenes.keys) id: _none()};

  Live _none() => Live(_conditions.length);

  void _numberConditions() {
    final byText = <String, int>{};
    void number(Condition? condition) {
      if (condition == null) return;
      _numbers[condition] = byText.putIfAbsent(_text(condition), () {
        _conditions.add(condition);
        return _conditions.length - 1;
      });
    }

    for (final scene in story.scenes.values) {
      for (final effect in scene.onEnter) {
        number(effect.when);
      }
      for (final line in scene.lines) {
        number(line.when);
      }
      switch (scene.exit) {
        case ChoiceExit(:final choices):
          for (final choice in choices) {
            number(choice.when);
            for (final effect in choice.effects) {
              number(effect.when);
            }
            for (final route in choice.next) {
              number(route.when);
            }
          }
        case RouteExit(:final next):
          for (final route in next) {
            number(route.when);
          }
        case EndingExit():
          break;
      }
    }
  }

  /// The same for two conditions only if they are the same.
  static String _text(Condition condition) => switch (condition) {
    AllOf(:final items) => 'all(${items.map(_text).join(' ')})',
    AnyOf(:final items) => 'any(${items.map(_text).join(' ')})',
    Not(:final item) => 'not(${_text(item)})',
    ClueTest(:final clue) => 'clue $clue',
    VarTest(:final variable, :final op, :final value) =>
      'var $variable ${op.name} $value',
    TruthTest(:final truth, :final op, :final value) =>
      'truth $truth ${op.name} $value',
  };

  void _read(Condition? condition, Live live) {
    if (condition == null) return;
    final number = _numbers[condition]!;
    live.conditions[number >> 5] |= 1 << (number & 31);
    live.vars.addAll(varsIn(condition));
    live.clues.addAll(cluesIn(condition));
    live.truths.addAll(truthsIn(condition));
  }

  /// Truths the choice between [routes] depends on, directly or through a
  /// variable that was set according to a truth.
  Set<String> _truthsOf(List<RouteDef> routes) => {
    for (final route in routes) ...{
      ...truthsIn(route.when),
      for (final v in varsIn(route.when)) ...?_behind[v],
    },
  };

  bool _update(SceneDef scene) {
    final out = _none();
    void follow(List<RouteDef> routes, Live into) {
      final truths = _truthsOf(routes);
      into.routed.addAll(truths);
      into.undecided.addAll(truths);
      for (final route in routes) {
        into.addAll(_before[route.to]!);
      }
      for (final route in routes) {
        _read(route.when, into);
      }
    }

    switch (scene.exit) {
      case ChoiceExit(:final choices):
        for (final choice in choices) {
          final live = _none();
          follow(choice.next, live);
          _undo(choice.effects, live);
          _read(choice.when, live);
          out.addAll(live);
        }
        if (choices.where((c) => c.when == null).length > 1) {
          out.undecided.clear();
        }
      case RouteExit(:final next):
        follow(next, out);
      case EndingExit():
        break;
    }

    final entry = _none()..addAll(out);
    for (final line in scene.lines.reversed) {
      final clue = line.reveal;
      final matters =
          clue != null &&
          (entry.clues.contains(clue) ||
              (evidence.contains(clue) &&
                  out.routed.contains(story.clues[clue]!.about)));
      if (clue != null) {
        entry.revealed.add(clue);
        if (line.when == null) entry.clues.remove(clue);
      }
      if (matters || proving.contains(line)) _read(line.when, entry);
    }
    _undo(scene.onEnter, entry);

    final grew = after[scene.id]!.addAll(out);
    return _before[scene.id]!.addAll(entry) || grew;
  }

  /// Turns what is live after [effects] into what is live before them.
  void _undo(List<Effect> effects, Live live) {
    for (final effect in effects.reversed) {
      final id = effect.variable;
      live.written.add(id);
      if (effect is AddVar) live.added.add(id);
      if (!live.vars.contains(id)) continue;
      if (effect.when != null) {
        _read(effect.when, live);
      } else if (effect is! AddVar) {
        live.vars.remove(id);
      }
    }
  }

  late final _views = {for (final id in story.scenes.keys) id: _view(id)};

  _SceneView _view(String id) {
    final live = after[id]!;
    final conditions = [
      for (var i = 0; i < _conditions.length; i++)
        if (live.conditions[i >> 5] & (1 << (i & 31)) != 0) _conditions[i],
    ];
    final tests = <String, VarTest>{};
    void collect(Condition condition) {
      switch (condition) {
        case AllOf(:final items) || AnyOf(:final items):
          items.forEach(collect);
        case Not(:final item):
          collect(item);
        case VarTest(:final variable):
          if (live.vars.contains(variable) &&
              live.written.contains(variable) &&
              !live.added.contains(variable)) {
            tests[_text(condition)] = condition;
          }
        case TruthTest() || ClueTest():
          break;
      }
    }

    conditions.forEach(collect);
    return _SceneView(live, conditions, [
      for (final v in live.vars)
        if (live.added.contains(v)) v,
    ], tests.values.toList());
  }

  /// Equal for two states of the same scene only if every later condition will
  /// turn out the same in both, whatever the player does.
  ///
  /// A condition over facts that can no longer change is settled, so only its
  /// result is kept. A fact that may still change is kept by itself.
  String keyOf(SceneState state) {
    final view = _views[state.scene.id]!;
    final out = StringBuffer();
    for (final v in view.exact) {
      out
        ..write(state.vars[v])
        ..write(',');
    }
    for (final test in view.tests) {
      out.write(_holds(test, state) ? '1' : '0');
    }
    out.write('|');
    for (final condition in view.conditions) {
      final part = _settle(condition, state, view.live);
      out.write(part);
      if (part.length > 1) out.write(';');
    }
    return out.toString();
  }

  static bool _holds(Condition condition, SceneState state) =>
      StoryRuntime.test(condition, state.vars, state.truths, state.clues);

  /// `1` or `0` when the result is settled, else what is still open.
  String _settle(Condition condition, SceneState state, Live live) {
    String join(List<Condition> items, String decides, String neutral) {
      final open = <String>{};
      for (final item in items) {
        final part = _settle(item, state, live);
        if (part == decides) return decides;
        if (part != neutral) open.add(part);
      }
      if (open.isEmpty) return neutral;
      return '$neutral(${open.join(' ')})';
    }

    switch (condition) {
      case AllOf(:final items):
        return join(items, '0', '1');
      case AnyOf(:final items):
        return join(items, '1', '0');
      case Not(:final item):
        return switch (_settle(item, state, live)) {
          '0' => '1',
          '1' => '0',
          final open => '!$open',
        };
      case ClueTest(:final clue):
        // Not live means that it is surely known by the time it is read.
        if (state.clues.contains(clue) || !live.clues.contains(clue)) {
          return '1';
        }
        return live.revealed.contains(clue) ? '?$clue' : '0';
      case VarTest(:final variable, :final op, :final value):
        return live.written.contains(variable)
            ? '?$variable ${op.index} $value'
            : _holds(condition, state)
            ? '1'
            : '0';
      case TruthTest():
        return _holds(condition, state) ? '1' : '0';
    }
  }
}

final class _SceneView {
  const _SceneView(this.live, this.conditions, this.exact, this.tests);
  final Live live;
  final List<Condition> conditions;

  /// Variables that may still be added to, so their value itself matters.
  final List<String> exact;

  /// Tests of variables that may still be set, but not added to.
  final List<VarTest> tests;
}
