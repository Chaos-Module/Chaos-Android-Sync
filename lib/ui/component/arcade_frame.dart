import 'package:flutter/material.dart';

import '../theme/arcade_palette.dart';
import '../theme/tone.dart';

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
    const shape = ArcadePalette.panelShape;
    final inner = BeveledRectangleBorder(
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(3),
        topRight: Radius.circular(11),
        bottomRight: Radius.circular(3),
        bottomLeft: Radius.circular(7),
      ),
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
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFFFFF6DF),
            const Color(0xFFD6C5A3),
            dark ? const Color(0xFF97866A) : const Color(0xFFAC9A7C),
            const Color(0xFF716450),
          ],
          stops: const [0, 0.09, 0.94, 1],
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

/// Caption and recessed controls mounted into an arcade case.
class ArcadeInstrument extends StatelessWidget {
  const ArcadeInstrument({
    required this.title,
    required this.accent,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(12, 10, 12, 8),
    super.key,
  });

  final String title;
  final Color accent;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final display = ArcadePalette.theme(
      Brightness.dark,
      highContrast: MediaQuery.highContrastOf(context),
    );
    return ArcadeFrame(
      color: ArcadePalette.ivory,
      rim: 5,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Theme(
          data: display,
          child: Builder(
            builder: (context) => ToneScope(
              tone: TonePalette.of(context),
              child: Material(
                color: const Color(0xFF20211E),
                shape: ArcadePalette.keyShape.copyWith(
                  side: const BorderSide(color: Color(0xFF584F3E)),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ColoredBox(
                      color: Color.lerp(const Color(0xFF292C27), accent, 0.16)!,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Semantics(
                                header: true,
                                child: Text(
                                  title,
                                  style: display.textTheme.labelLarge?.copyWith(
                                    color: accent,
                                  ),
                                ),
                              ),
                            ),
                            const ArcadeMarkings(),
                          ],
                        ),
                      ),
                    ),
                    Padding(padding: padding, child: child),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ArcadeMarkings extends StatelessWidget {
  const ArcadeMarkings({super.key});

  @override
  Widget build(BuildContext context) => const ExcludeSemantics(
        child: SizedBox(
          width: 29,
          height: 8,
          child: CustomPaint(painter: _MarkingsPainter()),
        ),
      );
}

class _MarkingsPainter extends CustomPainter {
  const _MarkingsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..strokeWidth = 3;
    const colors = [
      ArcadePalette.mint,
      Color(0xFF56A690),
      ArcadePalette.orange,
    ];
    for (final (index, color) in colors.indexed) {
      final x = 2.0 + 8 * index;
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + 5, 0),
        paint..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_MarkingsPainter oldDelegate) => false;
}
