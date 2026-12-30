/// Which facts can still matter after each scene. The path explorer merges
/// states that differ only in facts nothing will read again, which is what
/// keeps a long story small enough to check completely. Not exported.
library;

import 'dart:collection';

import 'model.dart';
import 'references.dart';

/// Facts something may still read.
final class Live {
  final vars = <String>{};
  final clues = <String>{};
  final truths = <String>{};

  bool addAll(Live other) {
    final before = _size;
    vars.addAll(other.vars);
    clues.addAll(other.clues);
    truths.addAll(other.truths);
    return _size > before;
  }

  int get _size => vars.length + clues.length + truths.length;

  void read(Condition? condition) {
    vars.addAll(varsIn(condition));
    clues.addAll(cluesIn(condition));
    truths.addAll(truthsIn(condition));
  }
}

/// All sets are supersets of what is needed, so merging is always sound.
final class Liveness {
  Liveness(this.story) {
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

  late final Map<String, Set<String>> behind = truthsBehindVars(story);

  /// Facts read after a scene's lines, by its exit or by a later scene.
  late final after = {for (final id in story.scenes.keys) id: Live()};
  late final _before = {for (final id in story.scenes.keys) id: Live()};

  /// Truths a route may read from this scene on.
  late final routed = {for (final id in story.scenes.keys) id: <String>{}};

  /// Those of [routed] that may be read before the player surely gets another
  /// decision, so that what they knew at the last one still matters.
  late final undecided = {for (final id in story.scenes.keys) id: <String>{}};

  /// Truths the choice between [routes] depends on, directly or through a
  /// variable that was set according to a truth.
  Set<String> truthsOf(List<RouteDef> routes) => {
    for (final route in routes) ...{
      ...truthsIn(route.when),
      for (final v in varsIn(route.when)) ...?behind[v],
    },
  };

  bool _update(SceneDef scene) {
    final out = Live();
    final routed = <String>{};
    final undecided = <String>{};
    void follow(List<RouteDef> routes, Live into) {
      final truths = truthsOf(routes);
      routed.addAll(truths);
      undecided.addAll(truths);
      for (final route in routes) {
        into.read(route.when);
        into.addAll(_before[route.to]!);
        routed.addAll(this.routed[route.to]!);
        undecided.addAll(this.undecided[route.to]!);
      }
    }

    switch (scene.exit) {
      case ChoiceExit(:final choices):
        for (final choice in choices) {
          final live = Live();
          follow(choice.next, live);
          _undo(choice.effects, live);
          live.read(choice.when);
          out.addAll(live);
        }
        if (choices.where((c) => c.when == null).length > 1) undecided.clear();
      case RouteExit(:final next):
        follow(next, out);
      case EndingExit():
        break;
    }

    final entry = Live()..addAll(out);
    for (final line in scene.lines) {
      if (line.when == null) entry.clues.remove(line.reveal);
    }
    for (final line in scene.lines) {
      entry.read(line.when);
    }
    _undo(scene.onEnter, entry);

    final id = scene.id;
    final sizes = this.routed[id]!.length + this.undecided[id]!.length;
    this.routed[id]!.addAll(routed);
    this.undecided[id]!.addAll(undecided);
    final grew = after[id]!.addAll(out);
    return _before[id]!.addAll(entry) ||
        grew ||
        this.routed[id]!.length + this.undecided[id]!.length > sizes;
  }

  /// Turns what is live after [effects] into what is live before them.
  static void _undo(List<Effect> effects, Live live) {
    for (final effect in effects.reversed) {
      if (!live.vars.contains(effect.variable)) continue;
      if (effect.when != null) {
        live.read(effect.when);
      } else if (effect is! AddVar) {
        live.vars.remove(effect.variable);
      }
    }
  }
}
