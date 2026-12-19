import 'package:flutter/material.dart';

import '../theme/arcade_palette.dart';

/// Thin, opaque surround used by arcade cards and floating panels.
class ArcadeFrame extends StatelessWidget {
  const ArcadeFrame({
    required this.color,
    required this.child,
    this.onTap,
    super.key,
  });

  final Color color;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: color,
      shape: ArcadePalette.panelShape.copyWith(
        side: BorderSide(
          color: MediaQuery.highContrastOf(context)
              ? colors.outline
              : colors.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? child : InkWell(onTap: onTap, child: child),
    );
  }
}

class ArcadeInstrument extends StatelessWidget {
  const ArcadeInstrument({
    required this.title,
    required this.accent,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(14, 12, 14, 8),
    super.key,
  });

  final String title;
  final Color accent;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ArcadeFrame(
      color: theme.colorScheme.surfaceContainer,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: theme.brightness == Brightness.dark
                ? ArcadePalette.cabinet
                : Color.alphaBlend(accent.withValues(alpha: 0.24),
                    theme.colorScheme.surfaceContainer),
            child: CustomPaint(
              painter:
                  ArcadeHalftone(color: ArcadePalette.dots(theme.colorScheme)),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 12, 6),
                child: Row(
                  children: [
                    Container(width: 4, height: 13, color: accent),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          title,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

/// Staggered ink dots for navigation and narrow section headers.
class ArcadeHalftone extends CustomPainter {
  const ArcadeHalftone({this.color = const Color(0x20FFFFFF)});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var row = 0; row * 5 + 2 < size.height; row++) {
      for (var x = row.isEven ? 2.0 : 4.5; x < size.width; x += 5) {
        canvas.drawCircle(Offset(x, row * 5 + 2), 0.72, paint);
      }
    }
  }

  @override
  bool shouldRepaint(ArcadeHalftone oldDelegate) => color != oldDelegate.color;
}
