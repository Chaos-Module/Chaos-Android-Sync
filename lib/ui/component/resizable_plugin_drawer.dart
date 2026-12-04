import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../theme/apple_palette.dart';
import '../theme/motion.dart';
import 'feedback_banner.dart';
import 'glass_surface.dart';

class ResizablePluginDrawer extends StatefulWidget {
  const ResizablePluginDrawer({
    super.key,
    required this.canClose,
    required this.builder,
  });

  final bool canClose;
  final Widget Function(BuildContext context, Widget handle) builder;

  @override
  State<ResizablePluginDrawer> createState() => _ResizablePluginDrawerState();
}

class _ResizablePluginDrawerState extends State<ResizablePluginDrawer>
    with SingleTickerProviderStateMixin {
  static const _spring =
      SpringDescription(mass: 1, stiffness: 360, damping: 38);
  late final _heightFraction = AnimationController(vsync: this, value: 0.6);

  @override
  void dispose() {
    _heightFraction.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final handleColor = Theme.of(context).colorScheme.onSurfaceVariant;
    final apple = ApplePalette.isActive(context);
    final motion = animationsEnabled(context);
    if (apple && motion) {
      return PopScope<ActionFeedback>(
        canPop: widget.canClose,
        child: Stack(
          fit: StackFit.expand,
          children: [
            GlassModalSheet(
              halfSize: 0.60,
              peekSize: screenHeight * 0.4,
              bottomBorderRadius: ApplePalette.sheetRadius,
              mode: GlassSheetMode.persistent,
              detents: const {
                GlassSheetDetent.small,
                GlassSheetDetent.medium,
                GlassSheetDetent.large
              },
              dismissible: false,
              settings: appGlassSettings(context, panel: true),
              padding: EdgeInsets.zero,
              child: widget.builder(context, const SizedBox.shrink()),
            ),
          ],
        ),
      );
    }
    return PopScope<ActionFeedback>(
      canPop: widget.canClose,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxHeight = math.min(screenHeight, constraints.maxHeight);
          if (maxHeight == 0) return const SizedBox.shrink();
          final minHeight = math.min(
            maxHeight,
            math.max(screenHeight * 0.4, math.min(232.0, screenHeight * 0.55)),
          );
          return AnimatedBuilder(
            animation: _heightFraction,
            builder: (context, _) {
              final height = (_heightFraction.value * screenHeight)
                  .clamp(minHeight, maxHeight);
              final step = screenHeight * 0.1;
              final detents = {
                minHeight,
                (screenHeight * 0.6).clamp(minHeight, maxHeight),
                maxHeight,
              }.toList();
              final higher = apple
                  ? detents.where((value) => value - height > 1).firstOrNull ??
                      maxHeight
                  : math.min(height + step, maxHeight);
              final lower = apple
                  ? detents.reversed
                          .where((value) => height - value > 1)
                          .firstOrNull ??
                      minHeight
                  : math.max(height - step, minHeight);

              String heightLabel(double pixels) =>
                  '${(pixels / screenHeight * 100).round()}%';

              void settle(double pixels, [double velocity = 0]) {
                final target = pixels / screenHeight;
                if (!apple || !motion) {
                  _heightFraction.value = target;
                  return;
                }
                _heightFraction.animateWith(SpringSimulation(
                  _spring,
                  _heightFraction.value.clamp(
                      minHeight / screenHeight, maxHeight / screenHeight),
                  target,
                  velocity / screenHeight,
                  tolerance: const Tolerance(distance: 0.001, velocity: 0.01),
                ));
              }

              return SizedBox(
                height: height,
                child: _surface(
                    context,
                    apple,
                    widget.builder(
                      context,
                      Semantics(
                        container: true,
                        label: '调整抽屉高度',
                        value: heightLabel(height),
                        increasedValue: heightLabel(higher),
                        decreasedValue: heightLabel(lower),
                        onIncrease:
                            higher > height ? () => settle(higher) : null,
                        onDecrease: lower < height ? () => settle(lower) : null,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          excludeFromSemantics: true,
                          onVerticalDragStart: (_) => _heightFraction.stop(),
                          onVerticalDragUpdate: (details) {
                            final current =
                                (_heightFraction.value * screenHeight)
                                    .clamp(minHeight, maxHeight);
                            _heightFraction.value = (current - details.delta.dy)
                                    .clamp(minHeight, maxHeight) /
                                screenHeight;
                          },
                          onVerticalDragEnd: apple
                              ? (details) {
                                  final velocity =
                                      -(details.primaryVelocity ?? 0);
                                  final projected =
                                      _heightFraction.value * screenHeight +
                                          velocity * 0.12;
                                  final target = detents.reduce((best, next) =>
                                      (best - projected).abs() <=
                                              (next - projected).abs()
                                          ? best
                                          : next);
                                  settle(target, velocity);
                                }
                              : null,
                          child: SizedBox(
                            width: double.infinity,
                            height: apple ? 44 : 32,
                            child: Center(
                              child: Container(
                                width: 36,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: handleColor.withAlpha(130),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    )),
              );
            },
          );
        },
      ),
    );
  }

  Widget _surface(BuildContext context, bool apple, Widget child) {
    if (!apple) return child;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      child: GlassSurface(
        shape: ApplePalette.sheetShape,
        panel: true,
        child: child,
      ),
    );
  }
}
