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
  bool _disposed = false;

  /// Latest save waiting for the disk; older ones are skipped.
  String? _pending;
  Future<void>? _writing;

  PlayerView get view => _session.view;

  /// The game has as many decisions as a save can hold.
  bool get isFull => _session.isFull;

  /// Problem to tell the player about, if any.
  String? get notice => _notice;

  void dismissNotice() {
    _notice = null;
    notifyListeners();
  }

  void advance() {
    _session.advance();
    _changed();
  }

  void choose(int index) {
    if (_session.choose(index)) _changed();
  }

  /// Starts again, with the same hidden facts when [sameSeed] is true.
  void restart({required bool sameSeed}) {
    _session = _session.restart(seed: sameSeed ? null : _newSeed());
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
