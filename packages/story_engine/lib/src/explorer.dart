import 'dart:collection';

import 'issues.dart';
import 'limits.dart';
import 'model.dart';
import 'references.dart';
import 'runtime.dart';

final class ExplorationReport {
  const ExplorationReport({required this.states, required this.reachedEndings});

  final int states;

  /// Ending id to the fewest decisions that reach it.
  final Map<String, int> reachedEndings;
}

/// Visits every state the player can reach, trying every random outcome.
/// [story] must have passed the reference checks.
({List<Issue> issues, ExplorationReport report}) explore(
  StoryDef story, {
  int maxStates = Limits.exploredStates,
}) => _Explorer(story, maxStates).run();

final class _Node {
  _Node(this.state, this.cluesAtDecision, this.decisions);

  final SceneState state;

  /// What the player knew at their last real decision; null before the first.
  final Set<String>? cluesAtDecision;
  int decisions;
  final List<_Node> parents = [];

  /// Open choice id to the states it can lead to.
  final Map<String, List<_Node>> byChoice = {};
  bool visited = false;
}

final class _TooManyStates implements Exception {
  const _TooManyStates();
}

final class _Explorer {
  _Explorer(this.story, this.maxStates) : _runtime = StoryRuntime(story);

  final StoryDef story;
  final int maxStates;
  final StoryRuntime _runtime;

  final _issues = <String, Issue>{};
  final _nodes = <String, _Node>{};
  final _queue = Queue<_Node>();
  final _choices = <String>{};
  final _lines = <String>{};
  final _clues = <String>{};
  final _endings = <String, int>{};

  /// Clues that are evidence: every line revealing one depends on its truth.
  late final Set<String> _evidence = _findEvidence();

  void _error(String code, String at, String message) =>
      _issues.putIfAbsent('$code $at', () => Issue(code, at, message));

  ({List<Issue> issues, ExplorationReport report}) run() {
    var complete = true;
    try {
      final starts = _every(_runtime.start, Limits.initialStates).toList();
      final roots = [for (final s in starts) _visit(s, null, null, 0)];
      while (_queue.isNotEmpty) {
        final node = _queue.removeFirst();
        if (node.visited) continue;
        node.visited = true;
        _expand(node);
      }
      _checkDeadEnds();
      _checkAgency(roots);
    } on _TooManyStates {
      complete = false;
      _error(
        'E_STATE_SPACE',
        'story.json',
        'too many reachable states to verify; reduce variables or loops',
      );
    }
    if (complete) _checkReached();
    return (
      issues: _issues.values.toList(),
      report: ExplorationReport(
        states: _nodes.length,
        reachedEndings: Map.unmodifiable(_endings),
      ),
    );
  }

  Set<String> _findEvidence() {
    final revealing = <String, List<LineDef>>{};
    for (final scene in story.scenes.values) {
      for (final line in scene.lines) {
        if (line.reveal != null) (revealing[line.reveal!] ??= []).add(line);
      }
    }
    return {
      for (final MapEntry(:key, :value) in revealing.entries)
        if (value.every(
          (l) => truthsIn(l.when).contains(story.clues[key]!.about),
        ))
          key,
    };
  }

  /// Runs [transition] once for each combination of random outcomes.
  Iterable<SceneState> _every(
    SceneState Function(Picker) transition,
    int max,
  ) sync* {
    // A mixed-radix counter: script[i] is the outcome taken at the i-th draw.
    var script = <int>[];
    for (var runs = 1; ; runs++) {
      if (runs > max) throw const _TooManyStates();
      final sizes = <int>[];
      yield transition((outcomes) {
        final at = sizes.length;
        sizes.add(outcomes.length);
        if (at == script.length) script.add(0);
        return script[at];
      });
      var last = script.length - 1;
      while (last >= 0 && script[last] + 1 == sizes[last]) {
        last--;
      }
      if (last < 0) return;
      script = [...script.take(last), script[last] + 1];
    }
  }

  _Node _visit(
    SceneState state,
    _Node? parent,
    Set<String>? cluesAtDecision,
    int decisions,
  ) {
    String set(Set<String>? s) =>
        s == null ? '-' : (s.toList()..sort()).join(',');
    final key = [
      state.scene.id,
      state.vars.values.join(','),
      state.truths.values.join(','),
      set(state.cluesBefore),
      set(cluesAtDecision),
    ].join('|');
    final node = _nodes[key] ??= _Node(state, cluesAtDecision, decisions);
    if (_nodes.length > maxStates) throw const _TooManyStates();
    if (parent != null) node.parents.add(parent);
    if (!node.visited && decisions <= node.decisions) {
      node.decisions = decisions;
      // Scenes entered without a decision go first, so the first visit to any
      // node is by the fewest decisions.
      parent?.decisions == decisions
          ? _queue.addFirst(node)
          : _queue.addLast(node);
    }
    return node;
  }

  void _expand(_Node node) {
    final state = node.state;
    final at = 'scenes/${state.scene.id}';
    for (final line in state.lines) {
      _lines.add('$at/lines/${line.id}');
      if (line.reveal != null) _clues.add(line.reveal!);
    }
    switch (state.scene.exit) {
      case EndingExit(:final ending):
        _endings.putIfAbsent(ending, () => node.decisions);
      case RouteExit(:final next) && final exit:
        _checkFair(next, node.cluesAtDecision, '$at/next');
        for (final to in _every(
          (pick) => _runtime.proceed(state, exit, pick),
          maxStates,
        )) {
          _visit(to, node, node.cluesAtDecision, node.decisions);
        }
      case ChoiceExit(:final choices):
        final open = choices
            .where((c) => _runtime.available(state, c))
            .toList();
        if (open.isEmpty) {
          _error('E_NO_AVAILABLE_CHOICE', at, 'can leave the player stuck');
        }
        final known = open.length > 1 ? state.clues : node.cluesAtDecision;
        for (final choice in open) {
          _choices.add('$at/choices/${choice.id}');
          _checkFair(choice.next, known, '$at/choices/${choice.id}/next');
          for (final to in _every(
            (pick) => _runtime.choose(state, choice, pick),
            maxStates,
          )) {
            (node.byChoice[choice.id] ??= []).add(
              _visit(to, node, known, node.decisions + 1),
            );
          }
        }
    }
  }

  void _checkFair(List<RouteDef> routes, Set<String>? known, String at) {
    if (known == null) return;
    for (final truth in {for (final r in routes) ...truthsIn(r.when)}) {
      final informed = known.any(
        (c) => _evidence.contains(c) && story.clues[c]!.about == truth,
      );
      if (!informed) {
        _error(
          'E_UNFAIR_DECISION',
          at,
          'depends on "$truth", but the player can get here without a clue '
              'about it',
        );
      }
    }
  }

  void _checkDeadEnds() {
    final alive = <_Node>{};
    final stack = [
      for (final n in _nodes.values)
        if (n.state.scene.exit is EndingExit) n,
    ];
    while (stack.isNotEmpty) {
      final node = stack.removeLast();
      if (alive.add(node)) stack.addAll(node.parents);
    }
    for (final node in _nodes.values) {
      if (!alive.contains(node)) {
        _error(
          'E_DEAD_END',
          'scenes/${node.state.scene.id}',
          'no ending can be reached from here in some state',
        );
      }
    }
  }

  /// From every starting draw the player must be able to meet a decision that
  /// matters: two open choices that do not lead to the same set of endings.
  /// Endings that differ only by a roll do not count.
  void _checkAgency(List<_Node> roots) {
    final reachable = <_Node, Set<String>>{
      for (final node in _nodes.values) node: {},
    };
    for (final ending in _endings.keys) {
      final stack = [
        for (final node in _nodes.values)
          if (node.state.scene.exit case EndingExit(ending: final id)
              when id == ending)
            node,
      ];
      while (stack.isNotEmpty) {
        final node = stack.removeLast();
        if (reachable[node]!.add(ending)) stack.addAll(node.parents);
      }
    }

    final canMatter = <_Node>{};
    final stack = [
      for (final node in _nodes.values)
        if (node.byChoice.values
                .map(
                  (targets) => ({
                    for (final t in targets) ...reachable[t]!,
                  }.toList()..sort()).join(','),
                )
                .toSet()
                .length >
            1)
          node,
    ];
    while (stack.isNotEmpty) {
      final node = stack.removeLast();
      if (canMatter.add(node)) stack.addAll(node.parents);
    }
    if (!roots.every(canMatter.contains)) {
      _error(
        'E_NO_AGENCY',
        'story.json',
        'after some starting draw no decision changes which endings are '
            'possible',
      );
    }
  }

  void _checkReached() {
    void check(String at, bool reached) {
      if (!reached) _error('E_UNREACHABLE', at, 'can never be seen');
    }

    final scenes = {for (final n in _nodes.values) n.state.scene.id};
    for (final scene in story.scenes.values) {
      final at = 'scenes/${scene.id}';
      check(at, scenes.contains(scene.id));
      if (!scenes.contains(scene.id)) continue;
      for (final line in scene.lines) {
        check('$at/lines/${line.id}', _lines.contains('$at/lines/${line.id}'));
      }
      if (scene.exit case ChoiceExit(:final choices)) {
        for (final c in choices) {
          check(
            '$at/choices/${c.id}',
            _choices.contains('$at/choices/${c.id}'),
          );
        }
      }
    }
    for (final id in story.clues.keys) {
      check('clues/$id', _clues.contains(id));
    }
    for (final id in story.endings.keys) {
      check('endings/$id', _endings.containsKey(id));
    }
  }
}
