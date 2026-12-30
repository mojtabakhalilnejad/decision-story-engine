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

/// A clue in the player's notebook.
final class NoteView {
  const NoteView({
    required this.text,
    this.topic,
    this.sourceName,
    this.timeLabel,
    this.isNew = false,
  });

  final String text;

  /// Title of its notebook section.
  final String? topic;

  /// Whose claim it is. Null when the player saw it themselves.
  final String? sourceName;

  /// When it happened, for example `سه‌شنبه، ۲۱:۴۰`.
  final String? timeLabel;

  /// Learned in the current scene.
  final bool isNew;
}

final class ChapterView {
  const ChapterView({required this.number, required this.title});

  /// Counts from 1.
  final int number;
  final String title;
}

/// Colors as 0xRRGGBB, already checked for contrast.
final class LookView {
  const LookView({
    required this.background,
    required this.surface,
    required this.onSurface,
    required this.muted,
    required this.accent,
    required this.onAccent,
    required this.outline,
    required this.vignette,
  });

  final int background;
  final int surface;
  final int onSurface;
  final int muted;
  final int accent;
  final int onAccent;
  final int outline;

  /// Darkness at the edges of the picture, 0 to 100.
  final int vignette;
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
    this.timeline = const [],
    this.chapters = const [],
    this.opensChapter = false,
    this.look,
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

  /// Notebook entries for the clues found so far, by topic and in story order.
  final List<NoteView> notes;

  /// Those of [notes] that have a time, earliest first.
  final List<NoteView> timeline;

  /// Chapters entered so far; the last one is running. Empty for a story
  /// without chapters.
  final List<ChapterView> chapters;

  /// True on the first line of a chapter.
  final bool opensChapter;

  /// Colors the story asks for here, if any.
  final LookView? look;
  final EndingView? ending;
}
