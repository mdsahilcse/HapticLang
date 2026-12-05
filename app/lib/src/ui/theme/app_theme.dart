/// Light and dark themes. Platform typography, semibold titles, regular body.
library;

import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

ThemeData buildTheme(Brightness brightness, {TargetPlatform? platform}) {
  final c = brightness == Brightness.dark ? HlColors.dark : HlColors.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.accent,
    onPrimary: c.onAccent,
    secondary: c.accent,
    onSecondary: c.onAccent,
    error: c.danger,
    onError: c.background,
    surface: c.background,
    onSurface: c.text,
    onSurfaceVariant: c.muted,
    surfaceContainerLowest: c.background,
    surfaceContainerLow: c.background,
    surfaceContainer: c.background,
    surfaceContainerHigh: c.background,
    surfaceContainerHighest: c.divider,
    outline: c.divider,
    outlineVariant: c.divider,
    secondaryContainer: c.accent.withValues(alpha: 0.16),
    onSecondaryContainer: c.text,
  );

  final base = ThemeData(
    useMaterial3: true,
    // Roobert (Displaay Type Foundry) is the app typeface. It is a licensed
    // font, so the files are not in the repository: add them under
    // assets/fonts/ and uncomment the `fonts:` block in pubspec.yaml (see
    // assets/fonts/README.md). Until then Flutter falls back to the
    // platform font, so builds never break.
    fontFamily: hlFontFamily,
    fontFamilyFallback: hlFontFallback,
    brightness: brightness,
    colorScheme: scheme,
    platform: platform,
    scaffoldBackgroundColor: c.background,
    extensions: [c],
  );

  final t = base.textTheme.apply(bodyColor: c.text, displayColor: c.text);
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(HlSize.controlRadius),
  );
  // Unmistakable keyboard / switch-access focus ring on every control.
  final focusRing = WidgetStateProperty.resolveWith<BorderSide?>(
    (states) => states.contains(WidgetState.focused)
        ? BorderSide(color: c.text, width: 3)
        : null,
  );

  return base.copyWith(
    textTheme: t.copyWith(
      headlineSmall: t.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
      titleLarge: t.titleLarge?.copyWith(fontWeight: FontWeight.w600),
      titleMedium: t.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      titleSmall: t.titleSmall?.copyWith(fontWeight: FontWeight.w600),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.background,
      foregroundColor: c.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: t.titleLarge?.copyWith(fontWeight: FontWeight.w600),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        backgroundColor: c.accent,
        foregroundColor: c.onAccent,
        shape: shape,
        textStyle: t.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      ).copyWith(side: focusRing),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style:
          OutlinedButton.styleFrom(
            minimumSize: const Size(HlSize.tapTarget, HlSize.tapTarget),
            foregroundColor: c.text,
            side: BorderSide(color: c.divider),
            shape: shape,
            textStyle: t.titleMedium?.copyWith(fontWeight: FontWeight.w500),
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? BorderSide(color: c.text, width: 3)
                  : BorderSide(color: c.divider),
            ),
          ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(HlSize.tapTarget, HlSize.tapTarget),
        foregroundColor: c.accent,
        shape: shape,
      ).copyWith(side: focusRing),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        minimumSize: const Size(HlSize.tapTarget, HlSize.tapTarget),
        foregroundColor: c.text,
        selectedForegroundColor: c.onAccent,
        selectedBackgroundColor: c.accent,
        side: BorderSide(color: c.divider),
        shape: shape,
      ).copyWith(side: focusRing),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.background,
      indicatorColor: c.accent.withValues(alpha: 0.18),
      surfaceTintColor: Colors.transparent,
    ),
    dividerTheme: DividerThemeData(color: c.divider, space: 1, thickness: 1),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: HlSpace.page),
      iconColor: c.muted,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.text,
      contentTextStyle: t.bodyMedium?.copyWith(color: c.background),
      behavior: SnackBarBehavior.floating,
    ),
    dialogTheme: DialogThemeData(backgroundColor: c.background),
  );
}
