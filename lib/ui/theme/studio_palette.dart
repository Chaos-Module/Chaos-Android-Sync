import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'paper_palette.dart';

/// Warm neutrals, solid surfaces and two accent colors for creation tools.
abstract final class StudioPalette {
  static const groupRadius = 28.0;
  static const sheetRadius = 36.0;
  static const surfaceShape = RoundedSuperellipseBorder(
    borderRadius: BorderRadius.all(Radius.circular(groupRadius)),
  );
  static const sheetShape = RoundedSuperellipseBorder(
    borderRadius: BorderRadius.all(Radius.circular(sheetRadius)),
  );

  // Adjacent corners share a center as spacing increases inside a surface.
  static RoundedSuperellipseBorder insetShape(
    double outerRadius,
    double inset, {
    double minimum = 0,
  }) =>
      RoundedSuperellipseBorder(
        borderRadius:
            BorderRadius.circular(math.max(minimum, outerRadius - inset)),
      );

  static bool isActive(BuildContext context) =>
      Theme.of(context).extension<_StudioAppearance>() != null;

  static ThemeData theme(Brightness brightness, {bool highContrast = false}) {
    final dark = brightness == Brightness.dark;
    final accent = dark ? const Color(0xFFF5F2ED) : const Color(0xFF232220);
    final text = dark ? const Color(0xFFF5F2ED) : const Color(0xFF232220);
    final secondary = highContrast
        ? text
        : dark
            ? const Color(0xFFBDBAB5)
            : const Color(0xFF625E59);
    final field = dark ? const Color(0xFF191816) : const Color(0xFFF3F2EF);
    final group = dark ? const Color(0xFF242321) : const Color(0xFFFFFEFC);
    final fill = dark ? const Color(0xFF363431) : const Color(0xFFEAE8E3);
    final separator = dark ? const Color(0xFF4A4741) : const Color(0xFFE1DED8);
    final onAccent = dark ? const Color(0xFF232220) : Colors.white;
    final selection = dark ? const Color(0xFF3C3935) : const Color(0xFFECE8E1);
    final scheme = ColorScheme(
      brightness: brightness,
      primary: accent,
      onPrimary: onAccent,
      primaryContainer: selection,
      onPrimaryContainer: text,
      secondary: dark ? const Color(0xFFFFB28F) : const Color(0xFF9C4428),
      onSecondary: dark ? onAccent : Colors.white,
      secondaryContainer:
          dark ? const Color(0xFF473127) : const Color(0xFFFBE8DA),
      onSecondaryContainer: text,
      tertiary: dark ? const Color(0xFFCCBFFF) : const Color(0xFF66499A),
      onTertiary: dark ? onAccent : Colors.white,
      tertiaryContainer:
          dark ? const Color(0xFF393048) : const Color(0xFFEFE8FC),
      onTertiaryContainer: text,
      error: dark ? const Color(0xFFFF938F) : const Color(0xFFB42528),
      onError: onAccent,
      errorContainer: dark ? const Color(0xFF532725) : const Color(0xFFFCE5E4),
      onErrorContainer: text,
      surface: field,
      onSurface: text,
      onSurfaceVariant: secondary,
      surfaceContainerLowest: group,
      surfaceContainerLow: group,
      surfaceContainer: group,
      surfaceContainerHigh: fill,
      surfaceContainerHighest: fill,
      outline: highContrast ? secondary : separator,
      outlineVariant: separator,
      inverseSurface: text,
      onInverseSurface: field,
    );
    final base = PaperPalette.theme(brightness, colors: scheme);
    final typography = base.textTheme;
    return base.copyWith(
      extensions: const [_StudioAppearance()],
      splashFactory: InkRipple.splashFactory,
      highlightColor: accent.withValues(alpha: 0.10),
      textTheme: typography.copyWith(
        headlineLarge: typography.headlineMedium
            ?.copyWith(fontSize: 38, height: 1.12, letterSpacing: -0.8),
        headlineMedium: typography.headlineMedium
            ?.copyWith(fontSize: 38, height: 1.12, letterSpacing: -0.8),
        headlineSmall: typography.headlineSmall
            ?.copyWith(fontSize: 28, fontWeight: FontWeight.w700),
        titleLarge: typography.titleLarge?.copyWith(fontSize: 20),
        titleMedium: typography.titleMedium?.copyWith(fontSize: 17),
        bodyLarge: typography.bodyLarge?.copyWith(fontSize: 17, height: 1.35),
        bodyMedium: typography.bodyMedium?.copyWith(fontSize: 15, height: 1.35),
        bodySmall: typography.bodySmall?.copyWith(fontSize: 13, height: 1.35),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        isDense: true,
        filled: true,
        fillColor: fill,
        contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        labelStyle: typography.bodyMedium?.copyWith(color: secondary),
        floatingLabelStyle: typography.labelLarge?.copyWith(color: text),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide(color: accent),
        ),
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return fill;
          return states.contains(WidgetState.selected) ? accent : separator;
        }),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return secondary;
          return states.contains(WidgetState.selected) ? onAccent : text;
        }),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      cardTheme: base.cardTheme.copyWith(color: group, shape: surfaceShape),
      dividerTheme:
          DividerThemeData(color: separator, thickness: 0.75, space: 0.75),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: fill,
        linearMinHeight: 5,
        borderRadius: const BorderRadius.all(Radius.circular(3)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: Colors.black.withValues(alpha: dark ? 0.55 : 0.30),
        clipBehavior: Clip.none,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: group,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: surfaceShape,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(44, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: typography.labelLarge
              ?.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          side: BorderSide(color: separator),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      iconButtonTheme: const IconButtonThemeData(
        style:
            ButtonStyle(minimumSize: WidgetStatePropertyAll(Size.square(44))),
      ),
    );
  }
}

class _StudioAppearance extends ThemeExtension<_StudioAppearance> {
  const _StudioAppearance();

  @override
  _StudioAppearance copyWith() => this;

  @override
  _StudioAppearance lerp(covariant _StudioAppearance? other, double t) => this;
}
