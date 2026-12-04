import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../theme/apple_palette.dart';
import '../theme/motion.dart';
import '../theme/paper_palette.dart';
import '../theme/tone.dart';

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
    final apple = ApplePalette.isActive(context);
    final keys = items.keys.toList();
    final index = keys.indexOf(value);
    final labelStyle = theme.textTheme.labelLarge;
    final labelSize = labelStyle?.fontSize ?? 15;
    final scaled = MediaQuery.textScalerOf(context).scale(labelSize);
    if (apple &&
        keys.length >= 2 &&
        keys.length <= 6 &&
        index >= 0 &&
        scaled <= labelSize * 1.45 &&
        motion) {
      return GlassSegmentedControl(
        segments: [
          for (final item in items.entries)
            GlassSegment(id: item.key, label: item.value),
        ],
        selectedIndex: index,
        onSegmentSelected: (index) => onChanged(keys[index]),
        height: scaled > labelSize ? 48 : 44,
        backgroundColor: tone.capsule,
        indicatorColor: tone.card,
        selectedTextStyle: labelStyle?.copyWith(
            color: tone.onField, fontWeight: FontWeight.w700),
        unselectedTextStyle: labelStyle?.copyWith(
            color: tone.muted, fontWeight: FontWeight.w500),
      );
    }
    final offset = keys.length == 1 ? 0.0 : 2 * index / (keys.length - 1) - 1;
    final thumb = apple && theme.brightness == Brightness.dark
        ? Color.lerp(tone.capsule, tone.onField, 0.15)!
        : tone.card;
    final inset = apple ? 3.0 : padding;
    final minCellHeight =
        apple ? 40.0 : (height - inset * 2).clamp(36.0, double.infinity);
    final shape = apple
        ? const StadiumBorder()
        : const RoundedRectangleBorder(
            borderRadius:
                BorderRadius.all(Radius.circular(PaperPalette.shapeSm)),
          );
    final innerShape = apple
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
      color: apple ? tone.capsule : tone.field,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.all(inset),
        child: Stack(
          children: [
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
                                          ? tone.onField
                                          : tone.muted,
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
