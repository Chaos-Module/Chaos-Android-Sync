import 'package:flutter/material.dart';

import '../theme/arcade_palette.dart';

/// Opaque surface for floating panels.
class SolidSurface extends StatelessWidget {
  const SolidSurface({required this.shape, required this.child, super.key});

  final OutlinedBorder shape;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainer,
      shape: ArcadePalette.isActive(context)
          ? ArcadePalette.panelShape.copyWith(
              side: BorderSide(color: colors.outline, width: 1.4),
            )
          : MediaQuery.highContrastOf(context)
              ? shape.copyWith(side: BorderSide(color: colors.outline))
              : shape,
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}
