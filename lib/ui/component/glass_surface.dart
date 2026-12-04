import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../prefs.dart';
import '../theme/apple_palette.dart';

LiquidGlassSettings appGlassSettings(BuildContext context,
    {bool panel = false}) {
  final colors = Theme.of(context).colorScheme;
  final prefs = UiPrefsScope.of(context);
  final base = colors.brightness == Brightness.dark
      ? LiquidGlassSettings.ios27Dark
      : LiquidGlassSettings.ios27Light;
  final strength = prefs.glassTint / 100;
  return base.copyWith(
    glassColor: colors.surfaceContainer.withValues(
      alpha: panel ? 0.88 + 0.12 * strength : 0.74 + 0.26 * strength,
    ),
    blur: 1.0 + prefs.glassBlur * 0.105,
  );
}

/// Uses the package's glass surface with the app's spacing and color preferences.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    required this.shape,
    required this.child,
    this.panel = false,
    super.key,
  });

  final OutlinedBorder shape;
  final Widget child;
  final bool panel;

  @override
  Widget build(BuildContext context) {
    final solid = MediaQuery.highContrastOf(context);
    return GlassContainer.card(
      surfaceStyle: solid ? GlassSurfaceStyle.solid : GlassSurfaceStyle.glass,
      shape: switch (shape) {
        CircleBorder() => const LiquidOval(),
        StadiumBorder() => const LiquidRoundedSuperellipse(borderRadius: 99),
        _ => const LiquidRoundedSuperellipse(
            borderRadius: ApplePalette.sheetRadius),
      },
      useOwnLayer: true,
      padding: EdgeInsets.zero,
      settings: solid ? null : appGlassSettings(context, panel: panel),
      color: solid ? Theme.of(context).colorScheme.surfaceContainer : null,
      clipBehavior: Clip.antiAlias,
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}
