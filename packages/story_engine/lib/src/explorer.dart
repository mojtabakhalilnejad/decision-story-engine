import 'dart:collection';
import 'dart:math';

import 'issues.dart';
import 'limits.dart';
import 'liveness.dart';
import 'model.dart';
import 'references.dart';
import 'runtime.dart';

final class ExplorationReport {
  const ExplorationReport({
    required this.states,
    required this.transitions,
    required this.links,
    required this.reachedEndings,
    required this.chapters,
  });

  /// Situations checked. Those that differ only in facts nothing reads again
  /// count once.
  final int states;

  /// Steps tried, once for each random outcome.
  final int transitions;

  /// Different pairs of a state and one that follows it.
  final int links;

  /// Ending id to the fewest decisions that reach it.
  final Map<String, int> reachedEndings;

  /// Where the states are, in play order. Empty for a story without chapters.
  final List<ChapterReport> chapters;
}

final class ChapterReport {
  const ChapterReport({
    required this.id,
    required this.states,
    required this.entries,
    required this.carried,
  });

  final String id;
  final int states;

  /// States the chapter can start in.
  final int entries;

  /// Variables, clues and truths that games bring along with different values
  /// and that are read in this chapter or later. Not always all of them: games
  /// that no later condition can tell apart are followed as one.
  final List<String> carried;
}

/// Visits every state the player can reach, trying every random outcome.
/// [story] must have passed the reference checks. Tests turn [merge] off to
/// compare with the plain walk.
({List<Issue> issues, ExplorationReport report}) explore(
  StoryDef story, {
  int maxStates = Limits.exploredStates,
  int maxTransitions = Limits.exploredTransitions,
  bool merge = true,
}) => _Explorer(story, maxStates, maxTransitions, merge).run();

final class _Node {
  _Node(this.state, this.informedAtDecision, this.decisions);

  final SceneState state;

  /// Truths the player had evidence about at their last real decision; null
  /// before the first.
  final Set<String>? informedAtDecision;
  int decisions;
  final Set<_Node> parents = {};

  /// Open choice id to the states it can lead to.
  final Map<String, Set<_Node>> byChoice = {};
  bool visited = false;
}

final class _Found implements Exception {
  const _Found();
}

final class _TooManyStates implements Exception {
  const _TooManyStates();
}

final class _Explorer {
  _Explorer(this.story, this.maxStates, this.maxTransitions, this.merge)
    : _runtime = StoryRuntime(story) {
    if (merge) _live = Liveness(story, _evidence);
  }

  final StoryDef story;
  final int maxStates;
  final int maxTransitions;
  final StoryRuntime _runtime;
  final bool merge;

  /// Null when states are not merged.
  Liveness? _live;
  late final _behind = truthsBehindVars(story);

  int _transitions = 0;
  final _issues = <String, Issue>{};
  var _nodes = <String, _Node>{};
  final _queue = Queue<_Node>();
  final _choices = <String>{};
  final _lines = <String>{};

  /// Set while looking for one line only.
  String? _wanted;
  final _clues = <String>{};
  final _endings = <String, int>{};

  /// Clues that are evidence: every line revealing one depends on its truth.
  late final Set<String> _evidence = _findEvidence();

  void _error(String code, String at, String message) =>
      _issues.putIfAbsent('$code $at', () => Issue(code, at, message));

  ({List<Issue> issues, ExplorationReport report}) run() {
    var complete = true;
    try {
      final roots = _walk();
      _checkDeadEnds();
      _checkAgency(roots);
      if (merge) _findLines();
    } on _TooManyStates {
      complete = false;
      _error(
        'E_STATE_SPACE',
        'story.json',
        'too many states or random outcomes to verify; reduce lasting facts, '
            'rolls or loops',
      );
    }
    if (complete) _checkReached();
    return (
      issues: _issues.values.toList(),
      report: ExplorationReport(
        states: _nodes.length,
        transitions: _transitions,
        links: _nodes.values.fold(0, (sum, n) => sum + n.parents.length),
        reachedEndings: Map.unmodifiable(_endings),
        chapters: _reportChapters(),
      ),
    );
  }

  /// Visits every state and returns the ones the game can start in.
  Set<_Node> _walk() {
    var draws = 0;
    final roots = <_Node>{};
    for (final start in _every(_runtime.start)) {
      if (++draws > Limits.initialStates) throw const _TooManyStates();
      roots.add(_visit(start, null, null, 0));
    }
    while (_queue.isNotEmpty) {
      final node = _queue.removeFirst();
      if (node.visited) continue;
      node.visited = true;
      _expand(node);
    }
    return roots;
  }

  /// The main walk ignores conditions of lines that change nothing later, so
  /// it may miss such a line. Each one it missed is looked for by random play
  /// and then, if need be, by a walk of its own that heeds its condition. Only
  /// a finished walk may call a line unreachable.
  void _findLines() {
    final scenes = {for (final n in _nodes.values) n.state.scene};
    final missing = {
      for (final scene in scenes)
        for (final line in scene.lines)
          'scenes/${scene.id}/lines/${line.id}': line,
    }..removeWhere((at, _) => _lines.contains(at));
    if (missing.isEmpty) return;

    final random = Random(1);
    int pick(List<Outcome> outcomes) => random.nextInt(outcomes.length);
    var idle = 0;
    while (idle < 100 && missing.isNotEmpty) {
      idle++;
      _spend();
      var state = _runtime.start(pick);
      for (var steps = 0; steps < 2 * story.scenes.length; steps++) {
        _see(state);
        final before = missing.length;
        missing.removeWhere((at, _) => _lines.contains(at));
        if (missing.length < before) idle = 0;
        final exit = state.scene.exit;
        if (exit is EndingExit) break;
        if (exit is RouteExit) {
          _spend();
          state = _runtime.proceed(state, exit, pick);
          continue;
        }
        final open = [
          for (final c in (exit as ChoiceExit).choices)
            if (_runtime.available(state, c)) c,
        ];
        if (open.isEmpty) break;
        _spend();
        state = _runtime.choose(state, open[random.nextInt(open.length)], pick);
      }
    }

    final (main, live) = (_nodes, _live);
    for (final MapEntry(key: at, value: line) in missing.entries) {
      if (_lines.contains(at)) continue;
      _live = Liveness(story, _evidence, proving: {line});
      _nodes = {};
      _queue.clear();
      _wanted = at;
      try {
        _walk();
      } on _Found {
        continue;
      } finally {
        _nodes = main;
        _live = live;
        _wanted = null;
      }
    }
  }

  void _see(SceneState state) {
    final at = 'scenes/${state.scene.id}/lines/';
    for (final line in state.lines) {
      _lines.add('$at${line.id}');
      if (line.reveal != null) _clues.add(line.reveal!);
    }
  }

  /// Chapter to the facts read from there on, and the values they came with.
  final _handedOver = <String, Map<String, Set<Object>>>{};

  void _noteHandover(SceneState state, _Node? parent) {
    final SceneState(:scene, :vars, :truths, :clues) = state;
    final chapter = scene.chapter;
    if (chapter == null || parent?.state.scene.chapter == chapter) return;
    final read = _live?.after[scene.id];
    if (read == null) return;
    final values = _handedOver[chapter] ??= {};
    for (final v in read.vars) {
      (values[v] ??= {}).add(vars[v]!);
    }
    for (final c in read.clues) {
      (values[c] ??= {}).add(clues.contains(c));
    }
    for (final t in read.truths) {
      (values[t] ??= {}).add(truths[t]!);
    }
  }

  List<ChapterReport> _reportChapters() {
    final states = <String, int>{};
    final entries = <String, int>{};
    for (final node in _nodes.values) {
      final id = node.state.scene.chapter;
      if (id == null) continue;
      states[id] = (states[id] ?? 0) + 1;
      if (node.parents.isEmpty ||
          node.parents.any((p) => p.state.scene.chapter != id)) {
        entries[id] = (entries[id] ?? 0) + 1;
      }
    }
    return [
      for (final id in story.chapters.keys)
        ChapterReport(
          id: id,
          states: states[id] ?? 0,
          entries: entries[id] ?? 0,
          carried: [
            for (final MapEntry(:key, :value)
                in (_handedOver[id] ?? const <String, Set<Object>>{}).entries)
              if (value.length > 1) key,
          ]..sort(),
        ),
    ];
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

  /// Runs [transition] once for each combination of random outcomes. Every run
  /// counts towards [maxTransitions], whatever comes of it.
  Iterable<SceneState> _every(SceneState Function(Picker) transition) sync* {
    // A mixed-radix counter: script[i] is the outcome taken at the i-th draw.
    var script = <int>[];
    while (true) {
      _spend();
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

  void _spend() {
    if (_transitions == maxTransitions) throw const _TooManyStates();
    _transitions++;
  }

  _Node _visit(
    SceneState state,
    _Node? parent,
    Set<String>? informedAtDecision,
    int decisions,
  ) {
    // Here and not when expanding: a merged state may show other lines.
    _see(state);
    if (_wanted == null) {
      _noteHandover(state, parent);
    } else if (_lines.contains(_wanted)) {
      throw const _Found();
    }
    final key = _key(state, informedAtDecision);
    final known = _nodes[key];
    final node = known ?? _Node(state, informedAtDecision, decisions);
    _nodes[key] = node;
    if (_nodes.length > maxStates) throw const _TooManyStates();
    if (parent != null) node.parents.add(parent);
    if (known == null || (!node.visited && decisions < node.decisions)) {
      node.decisions = decisions;
      // Scenes entered without a decision go first, so the first visit to any
      // node is by the fewest decisions.
      parent?.decisions == decisions
          ? _queue.addFirst(node)
          : _queue.addLast(node);
    }
    return node;
  }

  /// Equal for states that behave the same from here on.
  String _key(SceneState state, Set<String>? informedAtDecision) {
    String all(Iterable<Object> items) =>
        (items.map((i) => '$i').toList()..sort()).join(',');
    final id = state.scene.id;
    final live = _live;
    if (live == null) {
      return [
        id,
        state.vars.values.join(','),
        state.truths.values.join(','),
        all(state.cluesBefore),
        informedAtDecision == null ? '-' : all(informedAtDecision),
      ].join('|');
    }
    final Live(:routed, :undecided) = live.after[id]!;
    return [
      id,
      live.keyOf(state),
      if (routed.isNotEmpty) all(_informed(state.clues).where(routed.contains)),
      if (undecided.isNotEmpty)
        informedAtDecision == null
            ? '-'
            : all(informedAtDecision.where(undecided.contains)),
    ].join('|');
  }

  /// Truths that [clues] hold evidence about.
  Set<String> _informed(Set<String> clues) => {
    for (final c in clues)
      if (_evidence.contains(c)) story.clues[c]!.about,
  };

  void _expand(_Node node) {
    final state = node.state;
    final at = 'scenes/${state.scene.id}';
    switch (state.scene.exit) {
      case EndingExit(:final ending):
        _endings.putIfAbsent(ending, () => node.decisions);
      case RouteExit(:final next) && final exit:
        _checkFair(next, node.informedAtDecision, '$at/next');
        for (final to in _every(
          (pick) => _runtime.proceed(state, exit, pick),
        )) {
          _visit(to, node, node.informedAtDecision, node.decisions);
        }
      case ChoiceExit(:final choices):
        final open = choices
            .where((c) => _runtime.available(state, c))
            .toList();
        if (open.isEmpty) {
          _error('E_NO_AVAILABLE_CHOICE', at, 'can leave the player stuck');
        }
        final known = open.length > 1
            ? _informed(state.clues)
            : node.informedAtDecision;
        for (final choice in open) {
          _choices.add('$at/choices/${choice.id}');
          _checkFair(choice.next, known, '$at/choices/${choice.id}/next');
          for (final to in _every(
            (pick) => _runtime.choose(state, choice, pick),
          )) {
            (node.byChoice[choice.id] ??= {}).add(
              _visit(to, node, known, node.decisions + 1),
            );
          }
        }
    }
  }

  void _checkFair(List<RouteDef> routes, Set<String>? informed, String at) {
    if (informed == null) return;
    for (final truth in {
      for (final r in routes) ...{
        ...truthsIn(r.when),
        for (final v in varsIn(r.when)) ...?_behind[v],
      },
    }) {
      if (!informed.contains(truth)) {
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
  void _checkAgency(Set<_Node> roots) {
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
