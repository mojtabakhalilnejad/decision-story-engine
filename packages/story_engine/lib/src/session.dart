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
  StorySession._(this.pack, this.seed, [this._turn = 0])
    : _runtime = StoryRuntime(pack.story),
      _rng = SeededRng(seed) {
    _state = _runtime.start(seededPicker(_rng));
    _noteChapter();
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

  /// Scenes entered since the start, by a choice or without one.
  int _transitions = 0;

  /// Goes up with every change and is never reused, not even by [restart].
  int _turn;
  int _line = 0;

  /// Where each chapter began, as the steps and hops that lead there.
  final List<({String id, int steps, int hops})> _chapters = [];
  bool _opensChapter = false;

  int get decisionCount => _steps.length;

  /// True when the game has entered as many scenes as a save can replay. It
  /// then stays in this scene; the player has to start again.
  bool get isFull => _transitions >= Limits.transitions;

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
    final topics = story.topics.keys.toList();
    final known = [
      // A clue without a topic comes last.
      for (final topic in [...topics, null])
        for (final clue in story.clues.values)
          if (clue.topic == topic && clues.contains(clue.id)) clue,
    ];
    final notes = {for (final clue in known) clue: _noteView(clue)};
    final dated = [
      for (final (i, clue) in known.indexed)
        if (clue.time case final time?) (time.order, i, clue),
    ]..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
    return PlayerView(
      turn: _turn,
      backgroundId: _state.scene.background,
      line: shown.last,
      history: List.unmodifiable(shown.take(_line)),
      canAdvance: !atLastLine || (exit is RouteExit && !isFull),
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
      notes: List.unmodifiable(notes.values),
      timeline: List.unmodifiable([for (final d in dated) notes[d.$3]!]),
      chapters: List.unmodifiable([
        for (final (:id, steps: _, hops: _) in _chapters)
          ChapterView(
            number: story.chapters.keys.toList().indexOf(id) + 1,
            title: story.chapters[id]!.title,
          ),
      ]),
      opensChapter: _opensChapter && _line == 0,
      look: _lookView(),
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
  ///
  /// [turn] is the [PlayerView.turn] the player was looking at. Returns false,
  /// changing nothing, when the game has moved on since, or when the scene is
  /// waiting for a choice, has ended or [isFull].
  bool advance({required int turn}) {
    if (turn != _turn) return false;
    if (_line < _state.lines.length - 1) {
      _line++;
    } else {
      final exit = _state.scene.exit;
      if (exit is! RouteExit || isFull) return false;
      _proceed(exit);
    }
    _turn++;
    return true;
  }

  /// Takes the choice at [index] of the view whose [PlayerView.turn] is [turn].
  /// Returns false, changing nothing, when the game has moved on since (for
  /// example a double tap) or that choice cannot be taken.
  bool choose(int index, {required int turn}) {
    if (turn != _turn) return false;
    final exit = _state.scene.exit;
    if (exit is! ChoiceExit || _line != _state.lines.length - 1 || isFull) {
      return false;
    }
    final offered = _offered(exit);
    if (index < 0 || index >= offered.length) return false;
    final choice = offered[index];
    if (!_runtime.available(_state, choice)) return false;
    _take(choice);
    _turn++;
    return true;
  }

  void _take(ChoiceDef choice) {
    _state = _runtime.choose(_state, choice, seededPicker(_rng));
    _steps.add(choice.id);
    _transitions++;
    _hops = 0;
    _line = 0;
    _noteChapter();
  }

  void _proceed(RouteExit exit) {
    _state = _runtime.proceed(_state, exit, seededPicker(_rng));
    _transitions++;
    _hops++;
    _line = 0;
    _noteChapter();
  }

  void _noteChapter() {
    final chapter = _state.scene.chapter;
    _opensChapter = chapter != null && _chapters.lastOrNull?.id != chapter;
    if (_opensChapter) {
      _chapters.add((id: chapter!, steps: _steps.length, hops: _hops));
    }
  }

  /// This game as it was at the start of the chapter at [index] of
  /// [PlayerView.chapters], with the same hidden facts and earlier choices.
  /// Returns null when the game has moved on since [turn] or has not reached
  /// that chapter.
  StorySession? returnToChapter(int index, {required int turn}) {
    if (turn != _turn || index < 0 || index >= _chapters.length) return null;
    final (id: _, :steps, :hops) = _chapters[index];
    final session = StorySession._(pack, seed, _turn + 1);
    for (final step in _steps.take(steps)) {
      session._replayChoice(step);
    }
    for (var i = 0; i < hops; i++) {
      session._replayHop();
    }
    return session;
  }

  /// A fresh game; the same seed gives the same hidden facts and draws.
  /// Returns null when the game has moved on since [turn]. The new game goes on
  /// counting turns, so nothing meant for this one can act on it.
  StorySession? restart({required int turn, int? seed}) => turn != _turn
      ? null
      : StorySession._(pack, (seed ?? this.seed) & 0xFFFFFFFF, _turn + 1);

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
        steps.length > Limits.transitions ||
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
    while (_state.scene.exit is RouteExit) {
      _replayHop();
    }
    if (isFull) throw const SaveException(SaveProblem.corrupt);
    final exit = _state.scene.exit;
    final choice = exit is ChoiceExit
        ? exit.choices.where((c) => c.id == step).firstOrNull
        : null;
    if (choice == null || !_runtime.available(_state, choice)) {
      throw const SaveException(SaveProblem.corrupt);
    }
    _take(choice);
  }

  /// Stops at the same limit as live play, so a decision-free loop cannot hang.
  void _replayHop() {
    final exit = _state.scene.exit;
    if (exit is! RouteExit || isFull) {
      throw const SaveException(SaveProblem.corrupt);
    }
    _proceed(exit);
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

  NoteView _noteView(ClueDef clue) => NoteView(
    text: clue.note,
    topic: pack.story.topics[clue.topic]?.title,
    sourceName: pack.story.characters[clue.source]?.name,
    timeLabel: clue.time?.label,
    isNew: !_state.cluesBefore.contains(clue.id),
  );

  LookView? _lookView() {
    final story = pack.story;
    final scene = _state.scene;
    final look = story.looks[scene.look ?? story.chapters[scene.chapter]?.look];
    return look == null
        ? null
        : LookView(
            background: look.background,
            surface: look.surface,
            onSurface: look.onSurface,
            muted: look.muted,
            accent: look.accent,
            onAccent: look.onAccent,
            outline: look.outline,
            vignette: look.vignette,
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
