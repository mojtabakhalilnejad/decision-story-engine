import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:story_engine/story_engine.dart';

import 'save_store.dart';

/// Owns the running [StorySession] and saves it after every step.
final class StoryController extends ChangeNotifier {
  StoryController._(this.pack, this._store, this._session, this._notice);

  /// Continues the stored game, or starts a new one when there is none or it
  /// cannot be read. [newSeed] is replaceable for tests.
  static Future<StoryController> open({
    required StoryPack pack,
    required SaveStore store,
    int Function()? newSeed,
  }) async {
    final seed = newSeed ?? _randomSeed;
    StorySession? session;
    String? notice;
    try {
      final save = await store.read(pack.manifest.packId);
      if (save != null) session = StorySession.restore(pack, save);
    } on SaveException catch (e) {
      notice = switch (e.problem) {
        SaveProblem.otherPack => 'این داستان تغییر کرده است و بازی قبلی با آن باز نمی‌شود. بازی از اول شروع شد.',
        SaveProblem.unsupportedVersion => 'بازی ذخیره‌شده مال نسخهٔ تازه‌تری از برنامه است. بازی از اول شروع شد.',
        SaveProblem.corrupt =>
          'بازی ذخیره‌شده خراب است و باز نمی‌شود. بازی از اول شروع شد.',
      };
    } catch (_) {
      notice = 'بازی ذخیره‌شده خوانده نشد. بازی از اول شروع شد.';
    }
    return StoryController._(
      pack,
      store,
      session ?? StorySession.start(pack, seed: seed()),
      notice,
    ).._newSeed = seed;
  }

  static int _randomSeed() => Random.secure().nextInt(1 << 32);

  final StoryPack pack;
  final SaveStore _store;
  int Function() _newSeed = _randomSeed;
  StorySession _session;
  String? _notice;
  bool _closed = false;
  bool _disposed = false;

  /// Latest save waiting for the disk; older ones are skipped.
  String? _pending;
  Future<void>? _writing;

  PlayerView get view => _session.view;

  /// The game is as long as a save can replay; see [StorySession.isFull].
  bool get isFull => _session.isFull;

  /// Problem to tell the player about, if any.
  String? get notice => _notice;

  void dismissNotice() {
    _notice = null;
    notifyListeners();
  }

  /// Each action takes the [PlayerView.turn] it was offered in and is ignored
  /// once the game has moved on, so a second tap never reaches the next scene.
  void advance({required int turn}) {
    if (!_closed && _session.advance(turn: turn)) _changed();
  }

  void choose(int index, {required int turn}) {
    if (!_closed && _session.choose(index, turn: turn)) _changed();
  }

  /// Starts again, with the same hidden facts when [sameSeed] is true.
  void restart({required int turn, required bool sameSeed}) {
    if (_closed) return;
    final next = _session.restart(
      turn: turn,
      seed: sameSeed ? null : _newSeed(),
    );
    if (next == null) return;
    _session = next;
    _notice = null;
    _changed();
  }

  /// Goes back to the start of the chapter at [index] of
  /// [PlayerView.chapters]. The hidden facts and earlier choices stay.
  void returnToChapter(int index, {required int turn}) {
    if (_closed) return;
    final next = _session.returnToChapter(index, turn: turn);
    if (next == null) return;
    _session = next;
    _notice = null;
    _changed();
  }

  void _changed() {
    _pending = _session.toSave();
    _writing ??= _drain();
    notifyListeners();
  }

  /// Completes when everything so far has been written or has failed.
  Future<void> flush() => _writing ?? Future.value();

  /// Ignores further input, waits for the last save, then disposes. Open the
  /// story again only after this completes, or it may read an older save.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await flush();
    dispose();
  }

  Future<void> _drain() async {
    while (_pending != null) {
      final save = _pending!;
      _pending = null;
      try {
        await _store.write(pack.manifest.packId, save);
      } catch (_) {
        if (!_disposed) {
          _notice = 'بازی ذخیره نشد. شاید حافظهٔ گوشی پر باشد.';
          notifyListeners();
        }
      }
    }
    _writing = null;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
