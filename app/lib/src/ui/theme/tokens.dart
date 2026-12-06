/// Shared design tokens: palette, spacing, radii.
///
/// One neutral page background, thin dividers and a single accent for the
/// current action. Typography uses Roobert when its licensed font files are
/// bundled (see assets/fonts/README.md), otherwise the platform font.
library;

import 'package:material_ui/material_ui.dart';

@immutable
class HlColors extends ThemeExtension<HlColors> {
  const HlColors({
    required this.background,
    required this.text,
    required this.muted,
    required this.divider,
    required this.accent,
    required this.onAccent,
    required this.pulse,
    required this.danger,
    this.surface = const Color(0xFFFFFFFF),
  });

  static const light = HlColors(
    background: Color(0xFFF8F8F5),
    text: Color(0xFF171A16),
    muted: Color(0xFF575F53),
    divider: Color(0xFFDADDD5),
    accent: Color(0xFF3A5C0F),
    onAccent: Color(0xFFFFFFFF),
    pulse: Color(0xFF4E7A17),
    danger: Color(0xFFA1301C),
  );

  static const dark = HlColors(
    background: Color(0xFF111311),
    text: Color(0xFFEEF1EA),
    muted: Color(0xFFA6AFA1),
    divider: Color(0xFF2F342D),
    accent: Color(0xFFC6F06C),
    onAccent: Color(0xFF18200B),
    pulse: Color(0xFFC6F06C),
    danger: Color(0xFFFFB4A6),
    surface: Color(0xFF191C18),
  );

  final Color background;
  final Color text;
  final Color muted;
  final Color divider;
  final Color accent;
  final Color onAccent;

  /// Pulse colour in rhythm drawings.
  final Color pulse;
  final Color danger;

  /// Slightly raised fill for stages and inputs (white in light mode).
  final Color surface;

  static HlColors of(BuildContext context) =>
      Theme.of(context).extension<HlColors>() ?? light;

  @override
  HlColors copyWith() => this;

  @override
  HlColors lerp(HlColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return HlColors(
      background: l(background, other.background),
      text: l(text, other.text),
      muted: l(muted, other.muted),
      divider: l(divider, other.divider),
      accent: l(accent, other.accent),
      onAccent: l(onAccent, other.onAccent),
      pulse: l(pulse, other.pulse),
      danger: l(danger, other.danger),
      surface: l(surface, other.surface),
    );
  }
}

abstract final class HlSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  /// Horizontal page margin on phones.
  static const double page = 20;
}

abstract final class HlSize {
  static const double tapTarget = 48;
  static const double controlRadius = 12;

  /// Content width cap for tablets and landscape.
  static const double contentMaxWidth = 600;
}

/// Monospaced numerals for durations and scores.
const List<FontFeature> tabularFigures = [FontFeature.tabularFigures()];

/// App typeface family name, as declared in pubspec.yaml.
const String hlFontFamily = 'Roobert';

/// Used for any glyph Roobert lacks, or when it is not bundled.
const List<String> hlFontFallback = ['Roboto', '.SF Pro Text', 'sans-serif'];
