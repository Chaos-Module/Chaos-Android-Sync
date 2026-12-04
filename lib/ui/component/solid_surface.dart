import 'package:flutter/material.dart';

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
      shape: MediaQuery.highContrastOf(context)
          ? shape.copyWith(side: BorderSide(color: colors.outline))
          : shape,
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}
