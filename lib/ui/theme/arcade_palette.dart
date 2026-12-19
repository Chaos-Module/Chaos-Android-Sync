import 'package:flutter/material.dart';

import 'paper_palette.dart';
import 'studio_palette.dart';

/// Color and shape of the optional retro arcade appearance.
abstract final class ArcadePalette {
  static const cabinet = Color(0xFF17181C);
  static const ivory = Color(0xFFF4F3F7);
  static const yellow = Color(0xFFF6E646);
  static const orange = Color(0xFFFF764D);
  static const mint = Color(0xFFB5EF76);
  static const amber = Color(0xFFFFBB66);
  static const coral = Color(0xFFFF91AC);
  static const blue = Color(0xFF9BB9FF);
  static const ink = Color(0xFF121318);

  static Color rail(ColorScheme colors) => colors.brightness == Brightness.dark
      ? cabinet
      : colors.surfaceContainerHigh;
  static Color dots(ColorScheme colors) => colors.brightness == Brightness.dark
      ? const Color(0x20FFFFFF)
      : const Color(0x100D141F);

  static const panelShape = BeveledRectangleBorder(
    borderRadius: BorderRadius.only(
      topLeft: Radius.circular(4),
      topRight: Radius.circular(14),
      bottomRight: Radius.circular(4),
      bottomLeft: Radius.circular(14),
    ),
  );
  static const keyShape = BeveledRectangleBorder(
    borderRadius: BorderRadius.only(
      topLeft: Radius.circular(3),
      topRight: Radius.circular(9),
      bottomRight: Radius.circular(3),
      bottomLeft: Radius.circular(9),
    ),
  );

  static const selectionShape = BeveledRectangleBorder(
    borderRadius: BorderRadius.only(
      topLeft: Radius.circular(2),
      topRight: Radius.circular(14),
      bottomLeft: Radius.circular(17),
      bottomRight: Radius.circular(2),
    ),
  );

  static bool isActive(BuildContext context) =>
      Theme.of(context).extension<_ArcadeAppearance>() != null;

  static ThemeData theme(Brightness brightness, {bool highContrast = false}) {
    final dark = brightness == Brightness.dark;
    final text = dark ? ivory : ink;
    final field = dark ? const Color(0xFF101115) : const Color(0xFFF3F2ED);
    final plate = dark ? const Color(0xFF1D1F26) : const Color(0xFFFFFEFB);
    final frame = dark ? const Color(0xFF666A77) : const Color(0xFF6A6E7B);
    final muted = highContrast
        ? text
        : dark
            ? const Color(0xFFB9BBC7)
            : const Color(0xFF4D504E);
    final groove = dark ? const Color(0xFF30323D) : const Color(0xFFEDEDE7);
    final scheme = ColorScheme(
      brightness: brightness,
      primary: yellow,
      onPrimary: ink,
      primaryContainer:
          dark ? const Color(0xFF45401C) : const Color(0xFFF5E9A6),
      onPrimaryContainer: text,
      secondary: dark ? mint : const Color(0xFF385716),
      onSecondary: dark ? ink : ivory,
      secondaryContainer:
          dark ? const Color(0xFF2B421E) : const Color(0xFFD7EBBC),
      onSecondaryContainer: text,
      tertiary: dark ? blue : const Color(0xFF2D4A8C),
      onTertiary: dark ? ink : ivory,
      tertiaryContainer:
          dark ? const Color(0xFF2B385D) : const Color(0xFFDCE6FF),
      onTertiaryContainer: text,
      error: dark ? const Color(0xFFFFA59B) : const Color(0xFF9F281D),
      onError: dark ? ink : Colors.white,
      errorContainer: dark ? const Color(0xFF4B2429) : const Color(0xFFFFDDE5),
      onErrorContainer: text,
      surface: field,
      onSurface: text,
      onSurfaceVariant: muted,
      surfaceContainerLowest: plate,
      surfaceContainerLow: plate,
      surfaceContainer: plate,
      surfaceContainerHigh: groove,
      surfaceContainerHighest: groove,
      outline: highContrast ? text : frame,
      outlineVariant: dark ? const Color(0xFF41434E) : const Color(0xFFC9CAC2),
      inverseSurface: text,
      onInverseSurface: field,
    );
    final base = PaperPalette.theme(
      brightness,
      colors: scheme,
      typeface: 'SmileySans',
      fontFamilyFallback: const [PaperPalette.fontFamily],
    );
    final fonts = base.textTheme;
    final border = BorderSide(color: scheme.outline);
    final filled = FilledButton.styleFrom(
      shape: keyShape,
      minimumSize: const Size(44, 48),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      textStyle: fonts.labelLarge?.copyWith(fontWeight: FontWeight.w800),
    );
    const inputRadius = BorderRadius.all(Radius.circular(6));
    return base.copyWith(
      extensions: [
        ...StudioPalette.theme(brightness).extensions.values,
        const _ArcadeAppearance(),
      ],
      splashFactory: InkRipple.splashFactory,
      textTheme: fonts.copyWith(
        headlineLarge: fonts.headlineLarge?.copyWith(
          fontSize: 36,
          letterSpacing: -0.7,
          fontWeight: FontWeight.w900,
        ),
        headlineSmall:
            fonts.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        titleLarge: fonts.titleLarge
            ?.copyWith(fontSize: 20, fontWeight: FontWeight.w800),
        labelLarge: fonts.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
      cardTheme: base.cardTheme.copyWith(
        color: plate,
        shape: panelShape.copyWith(side: border),
      ),
      filledButtonTheme: FilledButtonThemeData(style: filled),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          shape: keyShape,
          side: border,
          minimumSize: const Size(44, 46),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: dark ? yellow : const Color(0xFF645400),
          shape: keyShape,
          minimumSize: const Size(44, 44),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: text,
          minimumSize: const Size.square(44),
          shape: keyShape,
        ),
      ),
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        fillColor: groove,
        border: OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: border,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: BorderSide(
              color: dark ? yellow : const Color(0xFF796400), width: 2),
        ),
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return groove;
          return states.contains(WidgetState.selected) ? yellow : frame;
        }),
        thumbColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected) ? ink : ivory),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.secondary,
        linearTrackColor: groove,
        linearMinHeight: 5,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: plate,
        surfaceTintColor: Colors.transparent,
        shape: panelShape.copyWith(side: border),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: Color(0x88000000),
      ),
    );
  }
}

class _ArcadeAppearance extends ThemeExtension<_ArcadeAppearance> {
  const _ArcadeAppearance();

  @override
  _ArcadeAppearance copyWith() => this;

  @override
  _ArcadeAppearance lerp(_ArcadeAppearance? other, double t) => this;
}
