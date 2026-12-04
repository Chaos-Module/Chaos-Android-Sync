import 'dart:math' as math;

import 'package:flutter/cupertino.dart'
    show CupertinoTextThemeData, CupertinoThemeData;
import 'package:flutter/material.dart';

import 'paper_palette.dart';

/// Appearance for the former 色场 option. Content surfaces and controls use
/// separate color roles so navigation can float above opaque, legible groups.
abstract final class ApplePalette {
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
      Theme.of(context).extension<_AppleAppearance>() != null;

  static ThemeData theme(Brightness brightness, {bool highContrast = false}) {
    final dark = brightness == Brightness.dark;
    final accent = dark ? const Color(0xFF76B6FF) : const Color(0xFF005BC4);
    final text = dark ? const Color(0xFFF5F5FA) : const Color(0xFF18181C);
    final secondary = highContrast
        ? text
        : dark
            ? const Color(0xFFAEAEBA)
            : const Color(0xFF60606B);
    final field = dark ? const Color(0xFF101014) : const Color(0xFFF2F2F7);
    final group = dark ? const Color(0xFF202026) : Colors.white;
    final fill = dark ? const Color(0xFF313139) : const Color(0xFFE9E9F0);
    final separator = dark ? const Color(0xFF42424B) : const Color(0xFFDEDEE7);
    final onAccent = dark ? const Color(0xFF101820) : Colors.white;
    final selection = dark ? const Color(0xFF233A55) : const Color(0xFFDEECFF);
    final scheme = ColorScheme(
      brightness: brightness,
      primary: accent,
      onPrimary: onAccent,
      primaryContainer: selection,
      onPrimaryContainer: accent,
      secondary: dark ? const Color(0xFF94D8D1) : const Color(0xFF006F69),
      onSecondary: onAccent,
      secondaryContainer:
          dark ? const Color(0xFF243D3D) : const Color(0xFFDEF1EE),
      onSecondaryContainer: text,
      tertiary: dark ? const Color(0xFFD2B7FF) : const Color(0xFF6548A5),
      onTertiary: onAccent,
      tertiaryContainer:
          dark ? const Color(0xFF3B2F4F) : const Color(0xFFEFE7FF),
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
      extensions: const [_AppleAppearance()],
      splashFactory: NoSplash.splashFactory,
      highlightColor: accent.withValues(alpha: 0.10),
      cupertinoOverrideTheme: CupertinoThemeData(
        brightness: brightness,
        primaryColor: accent,
        textTheme: CupertinoTextThemeData(
          textStyle: typography.bodyLarge
              ?.copyWith(fontFamily: PaperPalette.fontFamily),
          actionTextStyle: typography.labelLarge?.copyWith(
            fontFamily: PaperPalette.fontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textTheme: typography.copyWith(
        headlineLarge: typography.headlineMedium
            ?.copyWith(fontSize: 34, height: 1.16, letterSpacing: -0.7),
        headlineMedium: typography.headlineMedium
            ?.copyWith(fontSize: 34, height: 1.16, letterSpacing: -0.7),
        headlineSmall: typography.headlineSmall
            ?.copyWith(fontSize: 28, fontWeight: FontWeight.w700),
        titleLarge: typography.titleLarge?.copyWith(fontSize: 20),
        titleMedium: typography.titleMedium?.copyWith(fontSize: 17),
        bodyLarge: typography.bodyLarge?.copyWith(fontSize: 17, height: 1.35),
        bodyMedium: typography.bodyMedium?.copyWith(fontSize: 15, height: 1.35),
        bodySmall: typography.bodySmall?.copyWith(fontSize: 13, height: 1.35),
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
          shape: const StadiumBorder(),
          textStyle: typography.labelLarge
              ?.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          side: BorderSide(color: separator),
          shape: const StadiumBorder(),
        ),
      ),
      iconButtonTheme: const IconButtonThemeData(
        style:
            ButtonStyle(minimumSize: WidgetStatePropertyAll(Size.square(44))),
      ),
    );
  }
}

class _AppleAppearance extends ThemeExtension<_AppleAppearance> {
  const _AppleAppearance();

  @override
  _AppleAppearance copyWith() => this;

  @override
  _AppleAppearance lerp(covariant _AppleAppearance? other, double t) => this;
}

class AppleScrollBehavior extends MaterialScrollBehavior {
  const AppleScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  Widget buildOverscrollIndicator(
          BuildContext context, Widget child, ScrollableDetails details) =>
      child;
}
