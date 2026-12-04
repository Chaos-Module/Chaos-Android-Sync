import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../theme/apple_palette.dart';
import '../theme/motion.dart';
import '../theme/tone.dart';

/// 一个目的地(给导航胶囊用)。用 record 而不是 import 上层枚举, 避免循环依赖。
typedef NavItem = ({String label, IconData icon, IconData activeIcon});

/// Compact floating glass dock with a neutral lens that follows a drag.
class NavCapsule extends StatefulWidget {
  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onSelect;
  final PageTone tone;
  final bool labels;

  final int glassTint;
  final int glassBlur;

  const NavCapsule({
    required this.items,
    required this.index,
    required this.onSelect,
    required this.tone,
    this.labels = true,
    this.glassTint = 50,
    this.glassBlur = 55,
    super.key,
  });

  static const double height = 62;
  static const double _pad = 5;

  @override
  State<NavCapsule> createState() => _NavCapsuleState();
}

class _NavCapsuleState extends State<NavCapsule> with TickerProviderStateMixin {
  static const _spring =
      SpringDescription(mass: 1, stiffness: 360, damping: 34);
  static const _tolerance = Tolerance(distance: 0.003, velocity: 0.02);
  static const _restHeight = NavCapsule.height - 2 * NavCapsule._pad;
  static const _restWidth = 78.0;

  late final _position = AnimationController.unbounded(
    vsync: this,
    value: widget.index.toDouble(),
  );
  late final _lift = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 100),
    reverseDuration: const Duration(milliseconds: 180),
  );
  late int _target = widget.index;
  bool _dragging = false;
  bool _motion = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion = animationsEnabled(context);
    if (!_motion) {
      _dragging = false;
      _lift.value = 0;
      _settle(widget.index);
    }
  }

  @override
  void didUpdateWidget(covariant NavCapsule oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index &&
        _target != widget.index &&
        !_dragging) {
      _settle(widget.index);
    }
  }

  @override
  void dispose() {
    _position.dispose();
    _lift.dispose();
    super.dispose();
  }

  void _settle(int index, {double velocity = 0}) {
    _target = index;
    final target = index.toDouble();
    if (!_motion) {
      _position.value = target;
    } else {
      _position.animateWith(SpringSimulation(
        _spring,
        _position.value,
        target,
        velocity,
        tolerance: _tolerance,
      ));
    }
  }

  void _select(int index) {
    if (index == widget.index) return;
    HapticFeedback.selectionClick();
    widget.onSelect(index);
  }

  void _tap(int index) {
    _settle(index);
    if (_motion) {
      // Keep the feedback visible even when a quick tap ends before the lift.
      _lift.forward().then((_) {
        if (mounted && !_dragging) _lift.reverse();
      });
    }
    _select(index);
  }

  void _press(int index) {
    if (!_motion || _dragging) return;
    _settle(index);
    _lift.forward();
  }

  void _cancelPress() {
    if (!_motion || _dragging) return;
    _lift.reverse();
    _settle(widget.index);
  }

  void _cancelDrag() {
    if (!_dragging) return;
    _dragging = false;
    _lift.reverse();
    _settle(widget.index);
  }

  double _slot(double x, double cell, bool rtl) {
    final offset = (x - NavCapsule._pad) / cell - 0.5;
    return rtl ? widget.items.length - 1 - offset : offset;
  }

  void _follow(double x, double cell, bool rtl) {
    final slot = _slot(x, cell, rtl);
    // Keep the lens under the finger across the dock and ease it at the edges.
    final edge = slot.clamp(0.0, widget.items.length - 1.0);
    _position.value = edge + (slot - edge).clamp(-1.0, 1.0) * 0.12;
  }

  LiquidGlassSettings _material(bool dark) {
    final base =
        dark ? LiquidGlassSettings.ios27Dark : LiquidGlassSettings.ios27Light;
    return base.copyWith(
      glassColor: (dark ? const Color(0xFF242426) : const Color(0xFFF9F9FB))
          .withValues(alpha: 0.40 + widget.glassTint * 0.0034),
      blur: 0.8 + widget.glassBlur * 0.06,
      thickness: 22,
      rimLight: dark ? 0.88 : 0.72,
      rimShade: 0.45,
      shadow: const [],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final contrast = MediaQuery.highContrastOf(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    const radius = BorderRadius.all(Radius.circular(NavCapsule.height / 2));
    final body = contrast
        ? DecoratedBox(
            decoration: BoxDecoration(
            color: widget.tone.card,
            borderRadius: radius,
            border: Border.all(color: theme.colorScheme.outline),
          ))
        : DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: dark ? 0.28 : 0.12),
                  blurRadius: 15,
                  offset: const Offset(0, 4),
                  spreadRadius: -3,
                )
              ],
            ),
            child: AdaptiveGlass(
              shape: const LiquidRoundedRectangle(
                  borderRadius: NavCapsule.height / 2),
              settings: _material(dark),
              allowElevation: false,
              child: const SizedBox.expand(),
            ),
          );
    return RepaintBoundary(
      child: SizedBox(
        width: widget.items.length * _restWidth + 2 * NavCapsule._pad,
        height: NavCapsule.height,
        child: LayoutBuilder(builder: (context, constraints) {
          final cell = (constraints.maxWidth - 2 * NavCapsule._pad) /
              widget.items.length;
          return Listener(
            // Flutter reports a canceled pointer as drag-end after horizontal
            // recognition. Restore the confirmed selection before that callback.
            onPointerCancel: (_) => _cancelDrag(),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onHorizontalDragStart: !_motion
                  ? null
                  : (details) {
                      _dragging = true;
                      _lift.forward();
                      _follow(details.localPosition.dx, cell, rtl);
                    },
              onHorizontalDragUpdate: !_motion
                  ? null
                  : (details) => _follow(details.localPosition.dx, cell, rtl),
              onHorizontalDragEnd: !_motion
                  ? null
                  : (details) {
                      if (!_dragging) return;
                      _dragging = false;
                      final velocity = (details.primaryVelocity ?? 0) /
                          cell *
                          (rtl ? -1 : 1);
                      final destination =
                          (_position.value + velocity.clamp(-8, 8) * 0.075)
                              .round()
                              .clamp(0, widget.items.length - 1);
                      _lift.reverse();
                      _settle(destination, velocity: velocity.clamp(-8.0, 8.0));
                      _select(destination);
                    },
              onHorizontalDragCancel: !_motion ? null : _cancelDrag,
              child: Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  body,
                  AnimatedBuilder(
                    animation: Listenable.merge([_position, _lift]),
                    builder: (context, _) {
                      final lift = Curves.easeOutCubic.transform(_lift.value);
                      final slot =
                          _motion ? _position.value : widget.index.toDouble();
                      final width = (cell - 2) * (1 + lift * 0.10);
                      final height = _restHeight + lift * 9;
                      final resting = dark
                          ? const Color(0x22FFFFFF)
                          : const Color(0x13000000);
                      final fill = contrast
                          ? theme.colorScheme.surfaceContainerHigh
                          : Color.lerp(
                              resting,
                              dark
                                  ? const Color(0x33FFFFFF)
                                  : const Color(0x75FFFFFF),
                              lift)!;
                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          PositionedDirectional(
                            start: NavCapsule._pad +
                                (slot + 0.5) * cell -
                                width / 2,
                            top: (NavCapsule.height - height) / 2 - lift * 4,
                            width: width,
                            height: height,
                            child: IgnorePointer(
                              child: _GlassLens(
                                key: const ValueKey('dock-selection-lens'),
                                height: height,
                                color: fill,
                                lift: contrast ? 0 : lift,
                              ),
                            ),
                          ),
                          Positioned.fill(
                            left: NavCapsule._pad,
                            right: NavCapsule._pad,
                            child: Material(
                              type: MaterialType.transparency,
                              child: Row(children: [
                                for (var i = 0; i < widget.items.length; i++)
                                  Expanded(
                                      child: _GlassNavCell(
                                    item: widget.items[i],
                                    selected: i == widget.index,
                                    emphasis:
                                        (1 - (slot - i).abs()).clamp(0.0, 1.0),
                                    onTap: () => _tap(i),
                                    onPress: () => _press(i),
                                    onCancel: _cancelPress,
                                    tone: widget.tone,
                                    labels: widget.labels,
                                  )),
                              ]),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _GlassLens extends StatelessWidget {
  const _GlassLens(
      {required this.height,
      required this.color,
      required this.lift,
      super.key});

  final double height;
  final Color color;
  final double lift;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(height / 2);
    final overlay = DecoratedBox(
        decoration: BoxDecoration(
      borderRadius: radius,
      color: color,
      border: lift == 0
          ? null
          : Border.all(color: Colors.white.withValues(alpha: 0.58 * lift)),
      boxShadow: lift == 0
          ? null
          : [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.14 * lift),
                offset: Offset(0, lift * 4),
                blurRadius: lift * 12,
                spreadRadius: -3,
              )
            ],
    ));
    if (lift == 0) return overlay;
    return AdaptiveGlass(
      shape: LiquidRoundedRectangle(borderRadius: height / 2),
      settings: LiquidGlassSettings.ios27Indicator.copyWith(
        thickness: lerpDouble(9, 21, lift),
        rimLight: 0.75 * lift,
        rimShade: 0.52 * lift,
      ),
      allowElevation: false,
      isInteractive: true,
      clipBehavior: Clip.none,
      child: overlay,
    );
  }
}

class _GlassNavCell extends StatelessWidget {
  const _GlassNavCell(
      {required this.item,
      required this.selected,
      required this.emphasis,
      required this.onTap,
      required this.onPress,
      required this.onCancel,
      required this.tone,
      required this.labels});

  final NavItem item;
  final bool selected;
  final double emphasis;
  final VoidCallback onTap;
  final VoidCallback onPress;
  final VoidCallback onCancel;
  final PageTone tone;
  final bool labels;

  @override
  Widget build(BuildContext context) {
    final fg = Color.lerp(tone.muted, tone.accent, emphasis)!;
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
          color: fg,
          fontSize: 11,
          height: 1.1,
          letterSpacing: 0,
          fontWeight: FontWeight.w600,
        );
    return Semantics(
      label: item.label,
      selected: selected,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        onTapDown: (_) => onPress(),
        onTapCancel: onCancel,
        onTap: onTap,
        child: ExcludeSemantics(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(emphasis >= 0.5 ? item.activeIcon : item.icon,
                  size: labels ? 23 : 25, color: fg),
              if (labels) ...[
                const SizedBox(height: 3),
                Text(item.label,
                    style: style,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textScaler: MediaQuery.textScalerOf(context)
                        .clamp(maxScaleFactor: 1.5)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 原来的纸片胶囊: 一条卡片色的圆角长条, 选中格被一块深色圆角盖住, 图标反白。
///
/// 保留它不只是为了兼容 —— 玻璃版在无 GPU 加速的远程桌面、老安卓上会退化成
/// 一块灰, 那时这个版本反而是对的。
class PaperNavCapsule extends StatelessWidget {
  const PaperNavCapsule({
    required this.items,
    required this.index,
    required this.onSelect,
    required this.tone,
    this.labels = true,
    super.key,
  });

  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onSelect;
  final PageTone tone;
  final bool labels;

  static const double height = NavCapsule.height;
  static const double _pad = NavCapsule._pad;

  @override
  Widget build(BuildContext context) {
    final bool motion = animationsEnabled(context);
    final apple = ApplePalette.isActive(context);
    final highContrast = MediaQuery.highContrastOf(context);
    final scheme = Theme.of(context).colorScheme;
    final surface = apple ? tone.card : tone.capsule;
    final radius = BorderRadius.circular(height / 2);
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: radius,
        border: apple
            ? Border.all(
                color: highContrast ? scheme.outline : scheme.outlineVariant)
            : null,
        boxShadow: apple ? null : _shadow,
      ),
      padding: const EdgeInsets.all(_pad),
      child: LayoutBuilder(
        builder: (context, box) {
          final double cellW = box.maxWidth / items.length;
          return Stack(
            children: <Widget>[
              AnimatedAlign(
                alignment: Alignment(
                  items.length == 1 ? 0 : -1 + 2 * (index / (items.length - 1)),
                  0,
                ),
                duration: motion
                    ? Duration(milliseconds: apple ? 250 : 320)
                    : Duration.zero,
                curve: apple ? Curves.easeInOutCubic : Curves.easeOutCubic,
                child: Container(
                  width: cellW,
                  height: height - _pad * 2,
                  decoration: BoxDecoration(
                    color: apple ? scheme.primaryContainer : tone.deep,
                    borderRadius:
                        BorderRadius.circular((height - _pad * 2) / 2),
                  ),
                ),
              ),
              Row(
                children: <Widget>[
                  for (int i = 0; i < items.length; i++)
                    Expanded(
                      child: _PaperNavCell(
                        item: items[i],
                        active: i == index,
                        onTap: () => onSelect(i),
                        tone: tone,
                        labels: labels,
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  static const _shadow = [
    BoxShadow(color: Color(0x1A000000), blurRadius: 24, offset: Offset(0, 8))
  ];
}

class _PaperNavCell extends StatelessWidget {
  const _PaperNavCell({
    required this.item,
    required this.active,
    required this.onTap,
    required this.tone,
    required this.labels,
  });

  final NavItem item;
  final bool active;
  final VoidCallback onTap;
  final PageTone tone;
  final bool labels;

  @override
  Widget build(BuildContext context) {
    final apple = ApplePalette.isActive(context);
    final font = Theme.of(context).textTheme.labelSmall;
    final motion = animationsEnabled(context);
    final scale = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5);
    final Color fg = active ? (apple ? tone.accent : tone.onDeep) : tone.muted;
    return Semantics(
      button: true,
      selected: active,
      label: item.label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            AnimatedScale(
              scale: active && !apple && motion ? 1.06 : 1,
              duration:
                  motion ? const Duration(milliseconds: 260) : Duration.zero,
              curve: Curves.easeOutCubic,
              child: Icon(active ? item.activeIcon : item.icon,
                  size: labels ? 21 : 24, color: fg),
            ),
            AnimatedSize(
              duration:
                  motion ? const Duration(milliseconds: 240) : Duration.zero,
              curve: Curves.easeOutCubic,
              child: labels
                  ? Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: AnimatedDefaultTextStyle(
                        duration: motion
                            ? const Duration(milliseconds: 160)
                            : Duration.zero,
                        style: (font ?? const TextStyle()).copyWith(
                          fontSize: 11,
                          height: 1.1,
                          fontWeight:
                              active ? FontWeight.w700 : FontWeight.w500,
                          color: fg,
                        ),
                        child: ExcludeSemantics(
                          child: Text(item.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textScaler: apple ? scale : null),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}
