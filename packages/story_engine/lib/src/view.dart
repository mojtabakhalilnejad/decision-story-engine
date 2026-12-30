/// The only story data a user interface receives. Nothing here carries a
/// truth, a hidden variable, an unmet condition or an internal choice id.
library;

final class LineView {
  const LineView({required this.text, this.speakerName, this.portraitId});

  final String text;

  /// Null for the narrator.
  final String? speakerName;

  /// Media id of the portrait, if the line has one.
  final String? portraitId;
}

final class ChoiceView {
  const ChoiceView({
    required this.index,
    required this.text,
    this.lockedReason,
  });

  /// Pass to `StorySession.choose`.
  final int index;
  final String text;

  /// Non-null when the choice is visible but cannot be taken.
  final String? lockedReason;

  bool get enabled => lockedReason == null;
}

final class StatusView {
  const StatusView({
    required this.label,
    required this.value,
    this.characterName,
    this.number,
    this.max,
  });

  final String label;

  /// Persian text of the value, for example `۲ از ۵`.
  final String value;

  /// Set when the status is a relationship.
  final String? characterName;

  /// Set together for integer variables whose minimum is zero.
  final int? number;
  final int? max;
}

final class EndingView {
  const EndingView({required this.title, required this.text});
  final String title;
  final String text;
}

/// Snapshot of what the player may see right now.
///
/// While [canAdvance] is true the UI shows [line] and a continue button. When
/// it is false the scene is waiting for one of [choices] or has reached
/// [ending].
final class PlayerView {
  const PlayerView({
    required this.turn,
    required this.backgroundId,
    required this.line,
    required this.history,
    required this.canAdvance,
    required this.choices,
    required this.status,
    required this.notes,
    required this.ending,
  });

  /// Names this exact moment of the game. Actions take it back, so a tap meant
  /// for an earlier view cannot act on a later one.
  final int turn;
  final String backgroundId;
  final LineView line;

  /// Earlier lines of the current scene, oldest first.
  final List<LineView> history;
  final bool canAdvance;
  final List<ChoiceView> choices;
  final List<StatusView> status;

  /// Notebook entries for the clues found so far, in story order.
  final List<String> notes;
  final EndingView? ending;
}
