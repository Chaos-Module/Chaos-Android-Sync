import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../prefs.dart';

/// Translucent material for controls and surfaces that float over content.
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
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final solid = MediaQuery.highContrastOf(context);
    final prefs = UiPrefsScope.of(context);
    final strength = prefs.glassTint / 100;
    final tint = panel
        ? colors.surfaceContainer
        : Color.lerp(colors.surface, colors.surfaceContainer, 0.70)!;
    final alpha = solid
        ? 1.0
        : panel
            ? 0.88 + 0.12 * strength
            : 0.76 + 0.24 * strength;
    final base = tint.withValues(alpha: alpha);
    final outline = shape.copyWith(
      side: BorderSide(
        color: solid
            ? colors.outline
            : Colors.white.withValues(alpha: dark ? 0.15 : 0.67),
        width: 0.8,
      ),
    );
    final material = DecoratedBox(
      decoration: ShapeDecoration(shape: outline),
      position: DecorationPosition.foreground,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: solid ? base : null,
          gradient: solid
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.alphaBlend(
                        Colors.white.withValues(alpha: dark ? 0.05 : 0.13),
                        base),
                    base,
                    Color.alphaBlend(
                        colors.primary.withValues(alpha: dark ? 0.04 : 0.025),
                        base),
                  ],
                  stops: const [0, 0.5, 1],
                ),
        ),
        child: Material(type: MaterialType.transparency, child: child),
      ),
    );
    final blur = 9.0 + prefs.glassBlur * (panel ? 0.22 : 0.13);
    return ClipPath(
      clipper: ShapeBorderClipper(shape: shape),
      child: solid
          ? material
          : BackdropFilter(
              filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
              child: material,
            ),
    );
  }
}
