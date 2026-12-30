/// Immutable model of contract version 1. See `docs/data-contract.md`.
library;

const contractVersion = 1;

enum MediaKind { background, portrait }

final class MediaEntry {
  const MediaEntry({
    required this.id,
    required this.kind,
    required this.path,
    required this.alt,
    required this.bytes,
    required this.sha256,
    required this.width,
    required this.height,
  });

  final String id;
  final MediaKind kind;
  final String path;

  /// Persian description read by the screen reader.
  final String alt;
  final int bytes;
  final String sha256;
  final int width;
  final int height;
}

final class PackManifest {
  const PackManifest({
    required this.packId,
    required this.packVersion,
    required this.title,
    required this.classification,
    required this.storyBytes,
    required this.storySha256,
    required this.media,
  });

  final String packId;
  final String packVersion;
  final String title;

  /// `synthetic` or `private`. Only synthetic packs may enter the public repo.
  final String classification;
  final int storyBytes;
  final String storySha256;
  final Map<String, MediaEntry> media;
}

enum ValueType { boolean, integer, enumeration }

/// Type of a variable or truth.
final class ValueSpec {
  const ValueSpec.boolean()
    : type = ValueType.boolean,
      min = 0,
      max = 0,
      values = const [];
  const ValueSpec.integer(this.min, this.max)
    : type = ValueType.integer,
      values = const [];
  const ValueSpec.enumeration(this.values)
    : type = ValueType.enumeration,
      min = 0,
      max = 0;

  final ValueType type;
  final int min;
  final int max;
  final List<String> values;

  bool accepts(Object? value) => switch (type) {
    ValueType.boolean => value is bool,
    ValueType.integer => value is int && value >= min && value <= max,
    ValueType.enumeration => value is String && values.contains(value),
  };
}

/// Mutable story state. Only variables with a [label] are shown to the player.
final class VariableDef {
  const VariableDef({
    required this.id,
    required this.spec,
    required this.initial,
    this.label,
    this.character,
    this.valueLabels = const {},
  });

  final String id;
  final ValueSpec spec;
  final Object initial;
  final String? label;

  /// When set, the variable is that character's relationship to the player.
  final String? character;
  final Map<String, String> valueLabels;

  bool get playerVisible => label != null;
}

final class Outcome {
  const Outcome(this.value, this.weight);
  final Object value;
  final int weight;
}

/// Hidden fact, fixed when a game starts and never shown to the player.
/// A single outcome means the truth is the same in every game.
final class TruthDef {
  const TruthDef({required this.id, required this.spec, required this.draw});
  final String id;
  final ValueSpec spec;
  final List<Outcome> draw;
}

/// Something the player can learn about a truth.
final class ClueDef {
  const ClueDef({
    required this.id,
    required this.about,
    required this.note,
    this.topic,
    this.source,
    this.time,
  });
  final String id;
  final String about;

  /// Text shown in the player's notebook.
  final String note;

  /// Notebook section.
  final String? topic;

  /// Character whose claim this is. Null when the player saw it themselves.
  final String? source;

  /// Place on the timeline, for a clue about when something happened.
  final ClueTime? time;
}

final class ClueTime {
  const ClueTime(this.order, this.label);

  /// Sorts the timeline; never shown.
  final int order;
  final String label;
}

/// A section of the player's notebook.
final class TopicDef {
  const TopicDef({required this.id, required this.title});
  final String id;
  final String title;
}

/// Part of the story, in play order. Routes never lead to an earlier chapter.
final class ChapterDef {
  const ChapterDef({required this.id, required this.title, this.look});
  final String id;
  final String title;

  /// Look of its scenes, unless a scene names its own.
  final String? look;
}

/// Colors as 0xRRGGBB. The validator keeps the text readable.
final class LookDef {
  const LookDef({
    required this.id,
    required this.background,
    required this.surface,
    required this.onSurface,
    required this.muted,
    required this.accent,
    required this.onAccent,
    required this.outline,
    required this.vignette,
  });
  final String id;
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

final class CharacterDef {
  const CharacterDef({
    required this.id,
    required this.name,
    required this.portraits,
  });
  final String id;
  final String name;

  /// Mood id to media id.
  final Map<String, String> portraits;
}

sealed class Condition {
  const Condition();
}

final class AllOf extends Condition {
  const AllOf(this.items);
  final List<Condition> items;
}

final class AnyOf extends Condition {
  const AnyOf(this.items);
  final List<Condition> items;
}

final class Not extends Condition {
  const Not(this.item);
  final Condition item;
}

enum CompareOp { eq, ne, lt, lte, gt, gte }

final class VarTest extends Condition {
  const VarTest(this.variable, this.op, this.value);
  final String variable;
  final CompareOp op;
  final Object value;
}

final class TruthTest extends Condition {
  const TruthTest(this.truth, this.op, this.value);
  final String truth;
  final CompareOp op;
  final Object value;
}

final class ClueTest extends Condition {
  const ClueTest(this.clue);
  final String clue;
}

sealed class Effect {
  const Effect(this.variable, {this.when});
  final String variable;

  /// Skips the effect when it fails. Sees the effects before it.
  final Condition? when;
}

final class SetVar extends Effect {
  const SetVar(super.variable, this.value, {super.when});
  final Object value;
}

/// Adds to an integer variable and clamps to its range.
final class AddVar extends Effect {
  const AddVar(super.variable, this.by, {super.when});
  final int by;
}

/// Draws a value from the seeded generator.
final class RollVar extends Effect {
  const RollVar(super.variable, this.outcomes, {super.when});
  final List<Outcome> outcomes;
}

final class LineDef {
  const LineDef({
    required this.id,
    required this.text,
    this.speaker,
    this.mood,
    this.when,
    this.reveal,
  });
  final String id;
  final String text;

  /// Character id; null is the narrator.
  final String? speaker;
  final String? mood;
  final Condition? when;

  /// Clue the player learns by reading this line.
  final String? reveal;
}

final class RouteDef {
  const RouteDef(this.to, [this.when]);
  final String to;

  /// Null only on the last route, which is the fallback.
  final Condition? when;
}

final class ChoiceDef {
  const ChoiceDef({
    required this.id,
    required this.text,
    required this.next,
    this.when,
    this.locked,
    this.effects = const [],
  });
  final String id;
  final String text;
  final Condition? when;

  /// Shown next to the disabled choice when [when] fails. Without it an
  /// unavailable choice is not shown at all.
  final String? locked;
  final List<Effect> effects;
  final List<RouteDef> next;
}

sealed class SceneExit {
  const SceneExit();
}

final class ChoiceExit extends SceneExit {
  const ChoiceExit(this.choices);
  final List<ChoiceDef> choices;
}

final class RouteExit extends SceneExit {
  const RouteExit(this.next);
  final List<RouteDef> next;
}

final class EndingExit extends SceneExit {
  const EndingExit(this.ending);
  final String ending;
}

final class SceneDef {
  const SceneDef({
    required this.id,
    required this.background,
    required this.onEnter,
    required this.lines,
    required this.exit,
    this.chapter,
    this.look,
  });
  final String id;
  final String background;

  /// Set on every scene of a story with chapters.
  final String? chapter;
  final String? look;
  final List<Effect> onEnter;
  final List<LineDef> lines;
  final SceneExit exit;
}

final class EndingDef {
  const EndingDef({required this.id, required this.title, required this.text});
  final String id;
  final String title;
  final String text;
}

final class StoryDef {
  const StoryDef({
    required this.packId,
    required this.start,
    required this.variables,
    required this.truths,
    required this.clues,
    required this.characters,
    required this.scenes,
    required this.endings,
    this.chapters = const {},
    this.looks = const {},
    this.topics = const {},
  });
  final String packId;
  final String start;
  final Map<String, VariableDef> variables;
  final Map<String, TruthDef> truths;
  final Map<String, ClueDef> clues;
  final Map<String, CharacterDef> characters;
  final Map<String, SceneDef> scenes;
  final Map<String, EndingDef> endings;

  /// In play order; empty for a story without chapters.
  final Map<String, ChapterDef> chapters;
  final Map<String, LookDef> looks;

  /// In notebook order.
  final Map<String, TopicDef> topics;
}
