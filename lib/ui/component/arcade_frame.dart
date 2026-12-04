import 'package:flutter/material.dart';

/// A shallow molded shell around a recessed panel.
class ArcadeFrame extends StatelessWidget {
  const ArcadeFrame({
    required this.color,
    required this.child,
    this.rim = 4,
    this.onTap,
    super.key,
  });

  final Color color;
  final Widget child;
  final double rim;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final contrast = MediaQuery.highContrastOf(context);
    const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(16)),
    );
    final inner = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(
        color: contrast ? theme.colorScheme.outline : const Color(0x55342A20),
      ),
    );
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape.copyWith(
          side: BorderSide(
            color:
                contrast ? theme.colorScheme.outline : const Color(0xAA3A3022),
          ),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFFE5D7B5), Color(0xFF746B58), Color(0xFFB5A687)]
              : const [Color(0xFFFFF7E1), Color(0xFFC8B791), Color(0xFFD8C9A4)],
          stops: const [0, 0.66, 1],
        ),
        shadows: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.32 : 0.18),
            offset: const Offset(0, 3),
            blurRadius: 8,
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.all(rim),
        child: Material(
          color: color,
          shape: inner,
          clipBehavior: Clip.antiAlias,
          child: onTap == null ? child : InkWell(onTap: onTap, child: child),
        ),
      ),
    );
  }
}
