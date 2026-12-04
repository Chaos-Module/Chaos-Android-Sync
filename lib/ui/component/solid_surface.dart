import 'package:flutter/material.dart';

import '../theme/arcade_palette.dart';
import 'arcade_frame.dart';

/// Opaque surface for floating panels.
class SolidSurface extends StatelessWidget {
  const SolidSurface({required this.shape, required this.child, super.key});

  final OutlinedBorder shape;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (ArcadePalette.isActive(context) && shape is! BeveledRectangleBorder) {
      return ArcadeFrame(
        color: colors.surfaceContainer,
        rim: 5,
        child: child,
      );
    }
    return Material(
      color: colors.surfaceContainer,
      shape: MediaQuery.highContrastOf(context)
          ? shape.copyWith(side: BorderSide(color: colors.outline))
          : shape,
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}
