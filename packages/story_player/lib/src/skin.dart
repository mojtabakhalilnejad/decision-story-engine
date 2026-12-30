import 'package:material_ui/material_ui.dart';
import 'package:story_engine/story_engine.dart';

/// Look of the player. Subclass it to change colors, or override
/// [buildDialogue] and [buildChoice] to change shapes.
///
/// The player wraps both in its own semantics and tap handling, so a skin
/// cannot remove a screen reader label or a tap target.
abstract class StorySkin {
  const StorySkin();

  String get name;
  Brightness get brightness;

  /// Behind the whole screen.
  Color get background;

  /// Behind dialogue, choices and sheets.
  Color get surface;
  Color get onSurface;

  /// Secondary text; must keep 4.5:1 on [surface] and [background].
  Color get muted;
  Color get accent;
  Color get onAccent;
  Color get outline;
  double get radius;
  String get fontFamily => 'packages/story_player/Vazirmatn';

  ThemeData get theme {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: accent,
          brightness: brightness,
        ).copyWith(
          primary: accent,
          onPrimary: onAccent,
          surface: surface,
          onSurface: onSurface,
          onSurfaceVariant: muted,
          outline: outline,
          surfaceContainerLow: surface,
          surfaceContainer: surface,
          surfaceContainerHigh: surface,
        );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );
    return ThemeData(
      colorScheme: scheme,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: background,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: shape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: onSurface,
          side: BorderSide(color: outline),
          shape: shape,
        ),
      ),
    );
  }

  Widget buildDialogue(BuildContext context, LineView line) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: surface,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: outline),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (line.speakerName case final name?)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              name,
              style: TextStyle(
                color: accent,
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
          ),
        Text(
          line.text,
          style: TextStyle(
            color: onSurface,
            fontSize: 17,
            height: 1.7,
            fontStyle: line.speakerName == null ? FontStyle.italic : null,
          ),
        ),
      ],
    ),
  );

  Widget buildChoice(BuildContext context, ChoiceView choice) => Container(
    constraints: const BoxConstraints(minHeight: 52),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: choice.enabled ? surface : background,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: choice.enabled ? accent : outline,
        width: choice.enabled ? 2 : 1,
      ),
    ),
    child: Row(
      children: [
        Icon(
          choice.enabled ? Icons.radio_button_unchecked : Icons.lock_outline,
          size: 22,
          color: choice.enabled ? accent : muted,
        ),
        const SizedBox(width: 12),
        Expanded(child: choiceText(choice)),
      ],
    ),
  );

  /// Choice text, with the reason under it when the choice is locked.
  @protected
  Widget choiceText(ChoiceView choice) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        choice.text,
        style: TextStyle(
          color: choice.enabled ? onSurface : muted,
          fontSize: 16,
          height: 1.5,
        ),
      ),
      if (choice.lockedReason case final reason?)
        Text(
          reason,
          style: TextStyle(
            color: muted,
            fontSize: 14,
            height: 1.5,
            fontWeight: FontWeight.bold,
          ),
        ),
    ],
  );
}

/// Dark petrol walls and one warm lamp.
final class NightCorridorSkin extends StorySkin {
  const NightCorridorSkin();

  @override
  String get name => 'شبِ راهرو';
  @override
  Brightness get brightness => Brightness.dark;
  @override
  Color get background => const Color(0xFF0E1C22);
  @override
  Color get surface => const Color(0xFF182B33);
  @override
  Color get onSurface => const Color(0xFFF3EEE3);
  @override
  Color get muted => const Color(0xFFB2C0C2);
  @override
  Color get accent => const Color(0xFFF0B65A);
  @override
  Color get onAccent => const Color(0xFF23180A);
  @override
  Color get outline => const Color(0xFF6B8890);
  @override
  double get radius => 16;
}

/// A ruled school notebook: light paper, square corners, numbered choices.
final class PaperNotebookSkin extends StorySkin {
  const PaperNotebookSkin();

  @override
  String get name => 'دفتر کاغذی';
  @override
  Brightness get brightness => Brightness.light;
  @override
  Color get background => const Color(0xFFEFE8D8);
  @override
  Color get surface => const Color(0xFFFBF7EC);
  @override
  Color get onSurface => const Color(0xFF23262E);
  @override
  Color get muted => const Color(0xFF55585F);
  @override
  Color get accent => const Color(0xFF8C2F39);
  @override
  Color get onAccent => const Color(0xFFFFFFFF);
  @override
  Color get outline => const Color(0xFF7D7767);
  @override
  double get radius => 2;

  @override
  Widget buildDialogue(BuildContext context, LineView line) => Container(
    width: double.infinity,
    padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 4, 6),
    decoration: BoxDecoration(
      border: BorderDirectional(start: BorderSide(color: accent, width: 3)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (line.speakerName case final name?)
          Text(
            '$name:',
            style: TextStyle(
              color: accent,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        Text(
          line.text,
          style: TextStyle(color: onSurface, fontSize: 17, height: 1.8),
        ),
      ],
    ),
  );

  @override
  Widget buildChoice(BuildContext context, ChoiceView choice) => Container(
    constraints: const BoxConstraints(minHeight: 52),
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: outline)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 34,
          child: choice.enabled
              ? Text(
                  '${persianDigits(choice.index + 1)})',
                  style: TextStyle(
                    color: accent,
                    fontSize: 16,
                    height: 1.5,
                    fontWeight: FontWeight.bold,
                  ),
                )
              : Icon(Icons.lock_outline, size: 22, color: muted),
        ),
        Expanded(child: choiceText(choice)),
      ],
    ),
  );
}
