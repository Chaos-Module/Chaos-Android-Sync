import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'feedback_banner.dart';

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

class _ResizablePluginDrawerState extends State<ResizablePluginDrawer> {
  double _heightFraction = 0.6;

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final handleColor = Theme.of(context).colorScheme.onSurfaceVariant;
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
          final height =
              (_heightFraction * screenHeight).clamp(minHeight, maxHeight);
          final step = screenHeight * 0.1;

          String heightLabel(double pixels) =>
              '${(pixels / screenHeight * 100).round()}%';

          void resize(double delta) {
            final current =
                (_heightFraction * screenHeight).clamp(minHeight, maxHeight);
            final next = (current + delta).clamp(minHeight, maxHeight);
            if (next == current) return;
            setState(() => _heightFraction = next / screenHeight);
          }

          return SizedBox(
            height: height,
            child: widget.builder(
              context,
              Semantics(
                container: true,
                label: '调整抽屉高度',
                value: heightLabel(height),
                increasedValue: heightLabel(math.min(height + step, maxHeight)),
                decreasedValue: heightLabel(math.max(height - step, minHeight)),
                onIncrease: height < maxHeight ? () => resize(step) : null,
                onDecrease: height > minHeight ? () => resize(-step) : null,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onVerticalDragUpdate: (details) => resize(-details.delta.dy),
                  child: SizedBox(
                    width: double.infinity,
                    height: 32,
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
            ),
          );
        },
      ),
    );
  }
}
