import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../theme/arcade_palette.dart';
import '../theme/motion.dart';
import 'app_icons.dart';
import 'arcade_frame.dart';
import 'layout.dart';

typedef NavItem = ({String label, IconData icon, IconData activeIcon});

class SyncNavigation extends StatelessWidget {
  const SyncNavigation({
    required this.items,
    required this.index,
    required this.onSelect,
    this.labels = true,
    this.floating = true,
    super.key,
  });

  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onSelect;
  final bool labels;
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final arcade = ArcadePalette.isActive(context);
    final surface = arcade && colors.brightness == Brightness.dark
        ? ArcadePalette.cabinet
        : colors.surfaceContainer;
    final duration = animationsEnabled(context)
        ? const Duration(milliseconds: 320)
        : Duration.zero;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: floating ? 1.0 : 0.0),
      duration: duration,
      curve: Curves.easeInOutCubic,
      builder: (context, lift, child) {
        final edge = BorderSide(
          color: arcade && colors.brightness == Brightness.dark
              ? const Color(0xFF464954)
              : colors.outlineVariant,
          width: (arcade ? 1.4 : 0.7) * lift,
          style: lift == 0 ? BorderStyle.none : BorderStyle.solid,
        );
        final OutlinedBorder shell = arcade
            ? BeveledRectangleBorder(
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(5 * lift),
                  topRight: Radius.circular(17 * lift),
                  bottomLeft: Radius.circular(12 * lift),
                  bottomRight: Radius.circular(5 * lift),
                ),
                side: edge,
              )
            : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(26 * lift),
                side: edge,
              );
        return ColoredBox(
          color: Color.lerp(surface, colors.surface, lift)!,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(14 * lift, 0, 14 * lift, 10 * lift),
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: lerpDouble(width, Layout.maxNav, lift)!,
                  ),
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: shell,
                      shadows: [
                        if (lift > 0)
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: (colors.brightness == Brightness.dark
                                      ? 0.32
                                      : 0.14) *
                                  lift,
                            ),
                            blurRadius: arcade ? 5 * lift : 22 * lift,
                            spreadRadius: arcade ? 0 : -4 * lift,
                            offset: Offset(0, 5 * lift),
                          ),
                      ],
                    ),
                    child: Material(
                      key: const ValueKey('sync-navigation-surface'),
                      color: surface,
                      clipBehavior: Clip.antiAlias,
                      shape: shell,
                      child: arcade
                          ? CustomPaint(
                              painter: ArcadeHalftone(
                                  color: ArcadePalette.dots(colors)),
                              child: child,
                            )
                          : child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      child: Padding(
        padding: EdgeInsets.symmetric(
            horizontal: arcade ? 5 : 8, vertical: arcade ? 5 : 6),
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: labels ? 1.0 : 0.0),
          duration: duration,
          curve: Curves.easeInOutCubic,
          builder: (context, labelVisibility, _) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, item) in items.indexed)
                  Expanded(
                    child: _NavTab(
                      item: item,
                      selected: i == index,
                      labelVisibility: labelVisibility,
                      duration: duration,
                      onTap: () => onSelect(i),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  const _NavTab({
    required this.item,
    required this.selected,
    required this.labelVisibility,
    required this.duration,
    required this.onTap,
  });

  final NavItem item;
  final bool selected;
  final double labelVisibility;
  final Duration duration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final arcade = ArcadePalette.isActive(context);
    final idle = arcade ? colors.onSurface : colors.onSurfaceVariant;
    final activeLabel = arcade ? ArcadePalette.ink : colors.onSurface;
    final keyShape = arcade
        ? ArcadePalette.selectionShape
        : RoundedRectangleBorder(borderRadius: BorderRadius.circular(13));
    return Semantics(
      label: item.label,
      selected: selected,
      button: true,
      onTap: onTap,
      child: ExcludeSemantics(
        child: Tooltip(
          message: item.label,
          child: InkWell(
            onTap: onTap,
            customBorder: keyShape,
            child: Container(
              decoration: arcade
                  ? ShapeDecoration(
                      color: selected ? colors.primary : Colors.transparent,
                      shape: keyShape,
                    )
                  : null,
              constraints: const BoxConstraints(minHeight: 48),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedContainer(
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    width: selected ? 52 : 42,
                    height: 33,
                    decoration: arcade
                        ? null
                        : ShapeDecoration(
                            color:
                                selected ? colors.primary : Colors.transparent,
                            shape: keyShape,
                          ),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: selected ? 1.0 : 0.0),
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      builder: (context, selection, child) => Transform.scale(
                        scale: 1 +
                            (selected
                                ? 0.07 * math.sin(math.pi * selection)
                                : 0),
                        child: AppIcon(
                          selected ? item.activeIcon : item.icon,
                          color: arcade
                              ? (selected ? ArcadePalette.ink : idle)
                              : Color.lerp(idle, colors.onPrimary, selection),
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                  if (labelVisibility > 0)
                    ClipRect(
                      child: Align(
                        heightFactor: labelVisibility,
                        alignment: Alignment.bottomCenter,
                        child: Opacity(
                          opacity: labelVisibility,
                          child: Transform.translate(
                            offset: Offset(0, 5 * (1 - labelVisibility)),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(2, 4, 2, 1),
                              child: Text(
                                item.label,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: selected ? activeLabel : idle,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
