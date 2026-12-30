import 'dart:math';

import 'pack.dart';
import 'session.dart';

/// What many random players met. An estimate of length, not of difficulty or
/// fun: a random player neither thinks nor rereads.
final class PlaytestReport {
  const PlaytestReport({
    required this.games,
    required this.minutes,
    required this.decisions,
    required this.notes,
    required this.chapterMinutes,
    required this.endings,
    required this.unfinished,
  });

  final int games;
  final Spread minutes;
  final Spread decisions;
  final Spread notes;

  /// Chapter title to the minutes spent there, in the games that entered it.
  final Map<String, Spread> chapterMinutes;

  /// Ending title to the number of games that reached it.
  final Map<String, int> endings;

  /// Games that ran into the length limit instead of an ending.
  final int unfinished;
}

final class Spread {
  const Spread(this.low, this.median, this.high);

  factory Spread.of(List<num> values) {
    final sorted = [...values]..sort();
    return Spread(sorted.first, sorted[sorted.length ~/ 2], sorted.last);
  }

  final num low;
  final num median;
  final num high;
}

/// Plays [games] games with random choices. Time is reading time at
/// [wordsPerMinute] plus [secondsPerDecision] for each decision.
PlaytestReport playtest(
  StoryPack pack, {
  int games = 200,
  int wordsPerMinute = 180,
  int secondsPerDecision = 8,
}) {
  final minutes = <double>[];
  final decisions = <int>[];
  final notes = <int>[];
  final chapters = <String, List<double>>{};
  final endings = <String, int>{};
  var unfinished = 0;
  for (var seed = 0; seed < games; seed++) {
    final random = Random(seed);
    final game = StorySession.start(pack, seed: seed);
    final spent = <String, double>{};
    var total = 0.0;
    while (true) {
      final view = game.view;
      final texts = [
        view.line.text,
        for (final choice in view.choices) choice.text,
        ?view.ending?.text,
      ];
      final words = texts.fold(
        0,
        (sum, text) => sum + text.trim().split(RegExp(r'\s+')).length,
      );
      final time =
          words / wordsPerMinute +
          (view.choices.isEmpty ? 0 : secondsPerDecision / 60);
      total += time;
      if (view.chapters.lastOrNull case final chapter?) {
        final name = '${chapter.number}. ${chapter.title}';
        spent[name] = (spent[name] ?? 0) + time;
      }
      if (view.ending case final ending?) {
        endings[ending.title] = (endings[ending.title] ?? 0) + 1;
        break;
      }
      final open = [
        for (final c in view.choices)
          if (c.enabled) c.index,
      ];
      final moved = view.canAdvance
          ? game.advance(turn: view.turn)
          : open.isNotEmpty &&
                game.choose(open[random.nextInt(open.length)], turn: view.turn);
      if (!moved) {
        unfinished++;
        break;
      }
    }
    minutes.add(total);
    decisions.add(game.decisionCount);
    notes.add(game.view.notes.length);
    spent.forEach((name, time) => (chapters[name] ??= []).add(time));
  }
  return PlaytestReport(
    games: games,
    minutes: Spread.of(minutes),
    decisions: Spread.of(decisions),
    notes: Spread.of(notes),
    chapterMinutes: {
      for (final MapEntry(:key, :value) in chapters.entries)
        key: Spread.of(value),
    },
    endings: endings,
    unfinished: unfinished,
  );
}
