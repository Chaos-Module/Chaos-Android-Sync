import 'package:flutter/material.dart';

import '../theme/arcade_palette.dart';
import '../theme/studio_palette.dart';
import '../theme/motion.dart';
import '../theme/paper_palette.dart';
import '../theme/tone.dart';
import 'arcade_frame.dart';

/// The labels determine the height when accessibility text needs to wrap.
class Segmented<T extends Object> extends StatelessWidget {
  const Segmented({
    required this.value,
    required this.items,
    required this.onChanged,
    this.height = 44,
    this.padding = 4,
    super.key,
  });

  final T value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;
  final double height;
  final double padding;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final tone = ToneScope.of(context);
    final motion = animationsEnabled(context);
    final studio = StudioPalette.isActive(context);
    final arcade = ArcadePalette.isActive(context);
    final keys = items.keys.toList();
    final index = keys.indexOf(value);
    final offset = keys.length == 1 ? 0.0 : 2 * index / (keys.length - 1) - 1;
    final thumb = arcade
        ? ArcadePalette.yellow
        : studio && theme.brightness == Brightness.dark
            ? Color.lerp(tone.capsule, tone.onField, 0.15)!
            : tone.card;
    final inset = studio ? 3.0 : padding;
    final minCellHeight =
        studio ? 40.0 : (height - inset * 2).clamp(36.0, double.infinity);
    final shape = arcade
        ? ArcadePalette.selectionShape.copyWith(
            side: BorderSide(
                color: theme.brightness == Brightness.dark
                    ? theme.colorScheme.outline
                    : theme.colorScheme.outlineVariant),
          )
        : studio
            ? const StadiumBorder()
            : const RoundedRectangleBorder(
                borderRadius:
                    BorderRadius.all(Radius.circular(PaperPalette.shapeSm)),
              );
    final innerShape = arcade
        ? ArcadePalette.selectionShape
        : studio
            ? StadiumBorder(
                side: BorderSide(
                  color: Colors.white.withValues(
                    alpha: theme.brightness == Brightness.dark ? 0.14 : 0.94,
                  ),
                  width: 0.7,
                ),
              )
            : const RoundedRectangleBorder(
                borderRadius:
                    BorderRadius.all(Radius.circular(PaperPalette.shapeXs)),
              );
    return Material(
      color: arcade
          ? ArcadePalette.rail(theme.colorScheme)
          : (studio ? tone.capsule : tone.field),
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.all(inset),
        child: Stack(
          children: [
            if (arcade)
              Positioned.fill(
                child: CustomPaint(
                    painter: ArcadeHalftone(
                        color: ArcadePalette.dots(theme.colorScheme))),
              ),
            if (index >= 0)
              Positioned.fill(
                child: AnimatedAlign(
                  alignment: AlignmentDirectional(offset, 0),
                  duration: motion
                      ? const Duration(milliseconds: 250)
                      : Duration.zero,
                  curve: Curves.easeOutCubic,
                  child: FractionallySizedBox(
                    widthFactor: 1 / keys.length,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        color: thumb,
                        shape: innerShape,
                        shadows: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.10),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            Row(
              children: [
                for (final item in items.entries)
                  Expanded(
                    child: Semantics(
                      selected: item.key == value,
                      button: true,
                      child: InkWell(
                        customBorder: innerShape,
                        onTap: () => onChanged(item.key),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: minCellHeight),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 8),
                            child: Center(
                              child: AnimatedDefaultTextStyle(
                                duration: motion
                                    ? const Duration(milliseconds: 190)
                                    : Duration.zero,
                                curve: Curves.easeOut,
                                style: theme.textTheme.labelLarge?.copyWith(
                                      color: item.key == value
                                          ? (arcade
                                              ? theme.colorScheme.onPrimary
                                              : tone.onField)
                                          : (arcade
                                              ? theme.colorScheme.onSurface
                                              : tone.muted),
                                      fontWeight: item.key == value
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ) ??
                                    const TextStyle(),
                                child: Text(item.value,
                                    textAlign: TextAlign.center),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
