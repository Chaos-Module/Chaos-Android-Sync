import 'package:flutter/material.dart';

import 'paper_palette.dart';
import 'studio_palette.dart';

/// Color and shape of the optional retro arcade appearance.
abstract final class ArcadePalette {
  static const cabinet = Color(0xFF23251F);
  static const ivory = Color(0xFFF3EAD4);
  static const orange = Color(0xFFFF763D);
  static const mint = Color(0xFF6DE0C6);
  static const amber = Color(0xFFF1C26E);
  static const coral = Color(0xFFF6A098);
  static const ink = Color(0xFF231B14);

  static const keyFinish = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFFFA168), orange, Color(0xFFD95824)],
    stops: [0, 0.44, 1],
  );

  static LinearGradient keyFinishFor(Color color) {
    if (color == orange) return keyFinish;
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color.lerp(color, ivory, 0.40)!,
        color,
        Color.lerp(color, ink, 0.18)!,
      ],
      stops: keyFinish.stops,
    );
  }

  static const panelShape = BeveledRectangleBorder(
    borderRadius: BorderRadius.only(
      topLeft: Radius.circular(5),
      topRight: Radius.circular(17),
      bottomRight: Radius.circular(5),
      bottomLeft: Radius.circular(12),
    ),
  );
  static const keyShape = BeveledRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(5)),
  );

  static bool isActive(BuildContext context) =>
      Theme.of(context).extension<_ArcadeAppearance>() != null;

  static ThemeData theme(Brightness brightness, {bool highContrast = false}) {
    final dark = brightness == Brightness.dark;
    final text = dark ? ivory : ink;
    final field = dark ? const Color(0xFF1A201E) : const Color(0xFFEAE3D3);
    final plate = dark ? const Color(0xFF292A24) : const Color(0xFFFAF4E6);
    final frame = dark ? const Color(0xFF776F5C) : const Color(0xFF827361);
    final muted = highContrast
        ? text
        : dark
            ? const Color(0xFFC0B7A3)
            : const Color(0xFF5E5144);
    final groove = dark ? const Color(0xFF393B31) : const Color(0xFFE0D5BD);
    final scheme = ColorScheme(
      brightness: brightness,
      primary: orange,
      onPrimary: ink,
      primaryContainer:
          dark ? const Color(0xFF553123) : const Color(0xFFFFC395),
      onPrimaryContainer: text,
      secondary: dark ? mint : const Color(0xFF12594D),
      onSecondary: dark ? ink : ivory,
      secondaryContainer:
          dark ? const Color(0xFF21423A) : const Color(0xFFC4DECD),
      onSecondaryContainer: text,
      tertiary: dark ? const Color(0xFFF6CC79) : const Color(0xFF784015),
      onTertiary: dark ? ink : ivory,
      tertiaryContainer:
          dark ? const Color(0xFF493927) : const Color(0xFFF0D49E),
      onTertiaryContainer: text,
      error: dark ? const Color(0xFFFFA59B) : const Color(0xFF9F281D),
      onError: dark ? ink : Colors.white,
      errorContainer: dark ? const Color(0xFF522C22) : const Color(0xFFFBDCCF),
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
      outlineVariant: dark ? const Color(0xFF565245) : const Color(0xFFBDAD90),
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
          foregroundColor: dark ? orange : const Color(0xFF913711),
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
        focusedBorder: const OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: BorderSide(color: orange, width: 2),
        ),
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return groove;
          return states.contains(WidgetState.selected) ? mint : frame;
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
