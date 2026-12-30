import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:story_engine/src/rng.dart';
import 'package:story_engine/story_engine.dart';
import 'package:test/test.dart';

import 'fixture.dart';

/// Everything the player can see, as text, to compare two sessions.
String seen(StorySession s) {
  final v = s.view;
  return [
    v.backgroundId, v.line.text, v.line.speakerName, v.line.portraitId, //
    v.history.map((l) => l.text), v.canAdvance,
    v.choices.map((c) => '${c.index}${c.text}${c.lockedReason}'),
    v.status.map((s) => '${s.characterName}${s.label}${s.value}'),
    v.notes, v.ending?.title,
  ].join('/');
}

void toChoice(StorySession s) {
  while (s.view.canAdvance) {
    s.next();
  }
}

void main() {
  final pack = tinyPack();

  test('the generator matches its fixed sequence', () {
    // Changing these numbers breaks every existing save.
    final rng = SeededRng(42);
    expect(
      [for (var i = 0; i < 4; i++) rng.nextUint32()],
      [551831576, 144025891, 322543647, 3034809370],
    );
  });

  test('the same seed and choices give the same game', () {
    for (var seed = 0; seed < 50; seed++) {
      final runs = [
        for (var i = 0; i < 2; i++) StorySession.start(pack, seed: seed),
      ];
      for (final s in runs) {
        toChoice(s);
        expect(s.pick(2), isTrue);
      }
      expect(seen(runs[0]), seen(runs[1]));
    }
  });

  test('different seeds draw different truths and rolls', () {
    final notes = <String>{};
    final endings = <String>{};
    for (var seed = 0; seed < 50; seed++) {
      final s = StorySession.start(pack, seed: seed);
      toChoice(s);
      notes.addAll(s.view.notes.map((n) => n.text));
      s.pick(2);
      endings.add(s.view.ending!.title);
    }
    expect(notes, hasLength(2));
    expect(endings, {'خوب', 'عجیب'});
  });

  test('choices, relationship and locking follow the story', () {
    final s = StorySession.start(pack, seed: 1);
    expect(s.view.choices, isEmpty, reason: 'lines come first');
    expect(s.view.notes, isEmpty, reason: 'the clue is not read yet');
    expect(s.pick(0), isFalse);
    toChoice(s);
    expect(s.view.notes, hasLength(1));
    expect(s.view.status.single.value, '۱ از ۲');
    expect(s.view.status.single.characterName, 'دوست');

    expect(s.pick(0), isTrue);
    expect(s.view.status.single.value, '۲ از ۲', reason: 'clamped');
    toChoice(s);
    expect(s.view.choices.first.lockedReason, 'قبلاً پرسیده‌ای');
    expect(s.pick(0), isFalse);
    expect(s.pick(-1), isFalse);
    expect(s.pick(3), isFalse);
    expect(s.decisionCount, 1);
  });

  test('saving and restoring at every step changes nothing', () {
    for (var seed = 0; seed < 20; seed++) {
      var live = StorySession.start(pack, seed: seed);
      final reference = StorySession.start(pack, seed: seed);
      void both(void Function(StorySession) act) {
        act(live);
        act(reference);
        final restored = StorySession.restore(pack, live.toSave());
        expect(seen(restored), seen(reference));
        expect(restored.toSave(), live.toSave());
        live = restored;
      }

      for (final pick in [0, 2]) {
        while (reference.view.canAdvance) {
          both((s) => s.next());
        }
        both((s) => s.pick(pick));
      }
      expect(live.isFinished, isTrue);
    }
  });

  test('retrying a choice from a save cannot change its roll', () {
    final s = StorySession.start(pack, seed: 7);
    toChoice(s);
    final save = s.toSave();
    final results = {
      for (var i = 0; i < 10; i++)
        (StorySession.restore(pack, save)..pick(2)).view.ending!.title,
    };
    expect(results, hasLength(1));
  });

  test('restart returns to the first line', () {
    final s = StorySession.start(pack, seed: 3);
    final first = seen(s);
    toChoice(s);
    s.pick(0);
    expect(seen(s.restart(turn: s.view.turn)!), first);
    expect(s.restart(turn: s.view.turn, seed: 9)!.seed, 9);
  });

  group('an action from an earlier turn is ignored', () {
    late StorySession game;
    late int old;
    setUp(() {
      game = StorySession.start(pack, seed: 1);
      toChoice(game);
      old = game.view.turn;
    });

    test('a second tap on the same choice', () {
      expect(game.choose(0, turn: old), isTrue);
      final before = seen(game);
      expect(game.choose(0, turn: old), isFalse);
      expect(game.advance(turn: old), isFalse);
      expect(game.restart(turn: old), isNull);
      expect(seen(game), before);
      expect(game.decisionCount, 1);
    });

    test('a second tap on continue', () {
      game.pick(0);
      final turn = game.view.turn;
      expect(game.advance(turn: turn), isTrue);
      expect(game.advance(turn: turn), isFalse);
      expect(game.view.line.text, 'برگشت');
    });

    test('any tap from before a restart', () {
      final fresh = game.restart(turn: old)!;
      for (var turn = 0; turn <= old; turn++) {
        expect(fresh.advance(turn: turn), isFalse);
        expect(fresh.choose(0, turn: turn), isFalse);
      }
      expect(fresh.next(), isTrue);
    });

    test('a refused action does not use up the turn', () {
      expect(game.choose(9, turn: old), isFalse);
      expect(game.choose(0, turn: old), isTrue);
    });
  });

  test('a save holds no truth, variable or text', () {
    final s = StorySession.start(pack, seed: 3);
    toChoice(s);
    s.pick(0);
    final save = s.toSave();
    expect((jsonDecode(save) as Json).keys, {
      'format', 'saveVersion', 'packId', 'packVersion', 'storySha256', //
      'seed', 'steps', 'hops', 'line', 'checksum',
    });
    for (final word in ['secret', 'left', 'right', 'trust', 'clue']) {
      expect(save, isNot(contains(word)));
    }
  });

  group('restore refuses', () {
    final session = StorySession.start(pack, seed: 3);
    toChoice(session);
    session.pick(0);
    final save = session.toSave();

    String resealed(void Function(Json) edit) {
      final json = jsonDecode(save) as Json..remove('checksum');
      edit(json);
      final sum = sha256.convert(utf8.encode(jsonEncode(json)));
      return jsonEncode({...json, 'checksum': '$sum'});
    }

    void refuses(String name, SaveProblem problem, String Function() text) =>
        test(name, () {
          expect(
            () => StorySession.restore(pack, text()),
            throwsA(
              isA<SaveException>().having((e) => e.problem, 'problem', problem),
            ),
          );
        });

    const corrupt = SaveProblem.corrupt;
    refuses('empty text', corrupt, () => '');
    refuses('a list', corrupt, () => '[]');
    refuses('deep nesting', corrupt, () => '[' * 500000);
    refuses('a truncated save', corrupt, () => save.substring(0, 90));
    refuses(
      'an edited save',
      corrupt,
      () => save.replaceFirst('"seed":3', '"seed":4'),
    );
    refuses(
      'an unknown choice',
      corrupt,
      () => resealed((j) => j['steps'] = ['fly']),
    );
    refuses(
      'a locked choice',
      corrupt,
      () => resealed((j) => j['steps'] = ['ask', 'ask']),
    );
    refuses(
      'a step of another type',
      corrupt,
      () => resealed((j) => j['steps'] = [1]),
    );
    refuses(
      'a line past the end',
      corrupt,
      () => resealed((j) => j['line'] = 99),
    );
    refuses(
      'hops past a choice',
      corrupt,
      () => resealed((j) => j['hops'] = 1000000000),
    );
    refuses(
      'a newer save format',
      SaveProblem.unsupportedVersion,
      () => resealed((j) => j['saveVersion'] = 2),
    );
    refuses(
      'a save of another story',
      SaveProblem.otherPack,
      () => resealed((j) => j['storySha256'] = '0' * 64),
    );
  });
}
