import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'limits.dart';
import 'model.dart';
import 'pack.dart';
import 'rng.dart';
import 'runtime.dart';
import 'view.dart';

enum SaveProblem {
  /// Not a save file, damaged, or edited.
  corrupt,

  /// Written by another pack or another version of this pack.
  otherPack,

  /// Written by a newer save format.
  unsupportedVersion,
}

final class SaveException implements Exception {
  const SaveException(this.problem);
  final SaveProblem problem;

  @override
  String toString() => 'SaveException: ${problem.name}';
}

/// One playthrough.
///
/// A save holds the seed and the ids of the choices made, never variables or
/// truths. Restoring replays those choices, so a loaded game cannot drift from
/// the one that was saved, and trying a choice again gives the same result.
final class StorySession {
  StorySession._(this.pack, this.seed)
    : _runtime = StoryRuntime(pack.story),
      _rng = SeededRng(seed) {
    _state = _runtime.start(seededPicker(_rng));
  }

  /// Starts a new game. [seed] is reduced to 32 bits.
  factory StorySession.start(StoryPack pack, {required int seed}) =>
      StorySession._(pack, seed & 0xFFFFFFFF);

  static const saveVersion = 1;

  final StoryPack pack;
  final int seed;
  final StoryRuntime _runtime;
  final SeededRng _rng;
  final List<String> _steps = [];
  late SceneState _state;

  /// Scenes entered without a choice since the last choice.
  int _hops = 0;
  int _line = 0;

  int get decisionCount => _steps.length;

  /// True when the game has as many decisions as a save can hold. [choose]
  /// then does nothing; the player has to start again.
  bool get isFull => _steps.length >= Limits.saveSteps;

  bool get isFinished =>
      _state.scene.exit is EndingExit && _line == _state.lines.length - 1;

  PlayerView get view {
    final story = pack.story;
    final exit = _state.scene.exit;
    final atLastLine = _line == _state.lines.length - 1;
    final shown = _state.lines.take(_line + 1).map(_lineView).toList();
    final clues = {
      ..._state.cluesBefore,
      for (final line in _state.lines.take(_line + 1)) ?line.reveal,
    };
    return PlayerView(
      backgroundId: _state.scene.background,
      line: shown.last,
      history: List.unmodifiable(shown.take(_line)),
      canAdvance: !atLastLine || exit is RouteExit,
      choices: List.unmodifiable([
        if (atLastLine && exit is ChoiceExit)
          for (final (i, choice) in _offered(exit).indexed)
            ChoiceView(
              index: i,
              text: choice.text,
              lockedReason: _runtime.available(_state, choice)
                  ? null
                  : choice.locked,
            ),
      ]),
      status: List.unmodifiable(
        story.variables.values.where((v) => v.playerVisible).map(_statusView),
      ),
      notes: List.unmodifiable(
        story.clues.values
            .where((c) => clues.contains(c.id))
            .map((c) => c.note),
      ),
      ending: switch (exit) {
        EndingExit(:final ending) when atLastLine => EndingView(
          title: story.endings[ending]!.title,
          text: story.endings[ending]!.text,
        ),
        _ => null,
      },
    );
  }

  /// Shows the next line, or the next scene when this one has no decision.
  /// Does nothing when the scene is waiting for a choice or has ended.
  void advance() {
    if (_line < _state.lines.length - 1) {
      _line++;
      return;
    }
    final exit = _state.scene.exit;
    if (exit is RouteExit) {
      _state = _runtime.proceed(_state, exit, seededPicker(_rng));
      _hops++;
      _line = 0;
    }
  }

  /// Takes the choice at [index] of the current view. Returns false, changing
  /// nothing, when that choice cannot be taken now (for example a double tap).
  bool choose(int index) {
    final exit = _state.scene.exit;
    if (exit is! ChoiceExit || _line != _state.lines.length - 1 || isFull) {
      return false;
    }
    final offered = _offered(exit);
    if (index < 0 || index >= offered.length) return false;
    final choice = offered[index];
    if (!_runtime.available(_state, choice)) return false;
    _take(choice);
    return true;
  }

  void _take(ChoiceDef choice) {
    _state = _runtime.choose(_state, choice, seededPicker(_rng));
    _steps.add(choice.id);
    _hops = 0;
    _line = 0;
  }

  /// A fresh game; the same seed gives the same hidden facts and draws.
  StorySession restart({int? seed}) =>
      StorySession.start(pack, seed: seed ?? this.seed);

  String toSave() {
    final body = <String, Object>{
      'format': 'dse.save',
      'saveVersion': saveVersion,
      'packId': pack.manifest.packId,
      'packVersion': pack.manifest.packVersion,
      'storySha256': pack.manifest.storySha256,
      'seed': seed,
      'steps': _steps,
      'hops': _hops,
      'line': _line,
    };
    return jsonEncode({...body, 'checksum': _checksum(body)});
  }

  /// Rebuilds a game from [toSave]. Throws [SaveException] and nothing else.
  ///
  /// The checksum finds damage. It is not a signature: a player who edits
  /// their own offline save harms nobody.
  factory StorySession.restore(StoryPack pack, String save) {
    if (save.length > Limits.saveBytes) {
      throw const SaveException(SaveProblem.corrupt);
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(save);
    } on FormatException {
      throw const SaveException(SaveProblem.corrupt);
    }
    if (decoded is! Map<String, Object?> || decoded['format'] != 'dse.save') {
      throw const SaveException(SaveProblem.corrupt);
    }
    final version = decoded['saveVersion'];
    if (version is int && version > saveVersion) {
      throw const SaveException(SaveProblem.unsupportedVersion);
    }
    final body = {...decoded}..remove('checksum');
    if (version != saveVersion || decoded['checksum'] != _checksum(body)) {
      throw const SaveException(SaveProblem.corrupt);
    }
    if (decoded['packId'] != pack.manifest.packId ||
        decoded['storySha256'] != pack.manifest.storySha256) {
      throw const SaveException(SaveProblem.otherPack);
    }
    final seed = decoded['seed'];
    final steps = decoded['steps'];
    final hops = decoded['hops'];
    final line = decoded['line'];
    if (seed is! int ||
        seed < 0 ||
        seed > 0xFFFFFFFF ||
        steps is! List<Object?> ||
        steps.length > Limits.saveSteps ||
        hops is! int ||
        hops < 0 ||
        line is! int ||
        line < 0) {
      throw const SaveException(SaveProblem.corrupt);
    }

    final session = StorySession._(pack, seed);
    for (final step in steps) {
      session._replayChoice(step);
    }
    for (var i = 0; i < hops; i++) {
      session._replayHop();
    }
    if (line >= session._state.lines.length) {
      throw const SaveException(SaveProblem.corrupt);
    }
    session._line = line;
    return session;
  }

  void _replayChoice(Object? step) {
    // Validated packs always reach a decision or an ending from any state,
    // but a loop of decision-free scenes in an unvalidated pack must not hang.
    for (var i = 0; _state.scene.exit is RouteExit; i++) {
      if (i > Limits.scenes) throw const SaveException(SaveProblem.corrupt);
      _replayHop();
    }
    final exit = _state.scene.exit;
    final choice = exit is ChoiceExit
        ? exit.choices.where((c) => c.id == step).firstOrNull
        : null;
    if (choice == null || !_runtime.available(_state, choice)) {
      throw const SaveException(SaveProblem.corrupt);
    }
    _take(choice);
  }

  void _replayHop() {
    final exit = _state.scene.exit;
    if (exit is! RouteExit || _hops > Limits.scenes) {
      throw const SaveException(SaveProblem.corrupt);
    }
    _state = _runtime.proceed(_state, exit, seededPicker(_rng));
    _hops++;
  }

  static String _checksum(Map<String, Object?> body) =>
      sha256.convert(utf8.encode(jsonEncode(body))).toString();

  List<ChoiceDef> _offered(ChoiceExit exit) => exit.choices
      .where((c) => c.locked != null || _runtime.available(_state, c))
      .toList();

  LineView _lineView(LineDef line) {
    final speaker = pack.story.characters[line.speaker];
    return LineView(
      text: line.text,
      speakerName: speaker?.name,
      portraitId: speaker?.portraits[line.mood],
    );
  }

  StatusView _statusView(VariableDef variable) {
    final value = _state.vars[variable.id]!;
    final spec = variable.spec;
    final counted = spec.type == ValueType.integer && spec.min == 0;
    return StatusView(
      label: variable.label!,
      characterName: pack.story.characters[variable.character]?.name,
      number: counted ? value as int : null,
      max: counted ? spec.max : null,
      value: switch (value) {
        bool() => value ? 'بله' : 'خیر',
        int() when counted =>
          '${persianDigits(value)} از ${persianDigits(spec.max)}',
        int() => persianDigits(value),
        _ => variable.valueLabels[value]!,
      },
    );
  }
}

String persianDigits(int number) => number.toString().replaceAllMapped(
  RegExp('[0-9]'),
  (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)],
);
