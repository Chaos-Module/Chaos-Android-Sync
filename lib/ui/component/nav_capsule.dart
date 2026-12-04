import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../theme/apple_palette.dart';
import '../theme/motion.dart';
import '../theme/tone.dart';
import 'app_icons.dart';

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
  static const double edge = 22;

  static double bottomInset(BuildContext context) =>
      math.max(18, MediaQuery.viewPaddingOf(context).bottom + 5);

  static double heightOf(BuildContext context, bool labels) =>
      height +
      (labels
          ? (MediaQuery.textScalerOf(context).scale(11) - 11).clamp(0.0, 11.0)
          : 0);

  @override
  State<NavCapsule> createState() => _NavCapsuleState();
}

class _NavCapsuleState extends State<NavCapsule> with TickerProviderStateMixin {
  static const _travel =
      SpringDescription(mass: 1, stiffness: 290, damping: 27);
  static const _followSpring =
      SpringDescription(mass: 1, stiffness: 1050, damping: 55);
  static const _verticalSpring =
      SpringDescription(mass: 1, stiffness: 420, damping: 32);
  static const _tolerance = Tolerance(distance: 0.003, velocity: 0.02);
  static const _itemWidth = 86.0;

  late final _position = AnimationController.unbounded(
    vsync: this,
    value: widget.index.toDouble(),
  );
  late final _lift = AnimationController.unbounded(vsync: this, value: 0);
  late int _target = widget.index;
  int? _fingerSlot;
  bool _dragging = false;
  bool _releasing = false;
  bool _motion = true;

  @override
  void initState() {
    super.initState();
    _position.addListener(_finishLift);
    _lift.addListener(_finishLift);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion = animationsEnabled(context);
    if (!_motion) {
      _dragging = false;
      _releasing = false;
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
      _position.animateWith(ScrollSpringSimulation(
        _travel,
        _position.value,
        target,
        velocity,
        tolerance: _tolerance,
      ));
    }
  }

  void _select(int index) {
    if (index == widget.index) return;
    widget.onSelect(index);
  }

  void _tap(int index) {
    if (_motion) {
      HapticFeedback.selectionClick();
      _rise();
      _releasing = true;
    }
    _settle(index);
    _finishLift();
    _select(index);
  }

  void _press(int index) {
    if (!_motion || _dragging) return;
    _releasing = false;
    _fingerSlot = index;
    _settle(index);
    _rise();
  }

  void _rise() => _animateLift(1);

  void _animateLift(double target) {
    _lift.animateWith(ScrollSpringSimulation(
      _verticalSpring,
      _lift.value,
      target,
      _lift.velocity,
      tolerance: _tolerance,
    ));
  }

  void _finishLift() {
    if (_releasing &&
        _lift.value >= 0.94 &&
        (_position.value - _target).abs() < 0.06) {
      _releasing = false;
      _animateLift(0);
    }
  }

  void _cancelPress() {
    if (!_motion || _dragging) return;
    _releasing = false;
    _fingerSlot = null;
    _animateLift(0);
    _settle(widget.index);
  }

  void _cancelDrag() {
    if (!_dragging) return;
    _dragging = false;
    _cancelPress();
  }

  double _slot(double x, double cell, double inset, bool rtl) {
    final offset = (x - inset) / cell - 0.5;
    return rtl ? widget.items.length - 1 - offset : offset;
  }

  void _follow(double x, double cell, double inset, bool rtl) {
    final slot = _slot(x, cell, inset, rtl);
    final edge = slot.clamp(0.0, widget.items.length - 1.0);
    final extra = slot - edge;
    final target = edge + 0.2 * extra / (1 + extra.abs());
    final next = edge.round();
    if (next != _fingerSlot) {
      _fingerSlot = next;
      HapticFeedback.selectionClick();
    }
    _position.animateWith(ScrollSpringSimulation(
      _followSpring,
      _position.value,
      target,
      _position.velocity,
      tolerance: _tolerance,
    ));
  }

  LiquidGlassSettings _material(bool dark) {
    final base =
        dark ? LiquidGlassSettings.ios27Dark : LiquidGlassSettings.ios27Light;
    return base.copyWith(
      glassColor: (dark ? const Color(0xFF232637) : const Color(0xFFF7F9FF))
          .withValues(alpha: 0.76 + widget.glassTint * 0.0024),
      blur: 0.6 + widget.glassBlur * 0.068,
      thickness: 24,
      rimLight: dark ? 0.93 : 0.84,
      rimShade: dark ? 0.49 : 0.37,
      shadow: const [],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final contrast = MediaQuery.highContrastOf(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final barHeight = NavCapsule.heightOf(context, widget.labels);
    final radius = BorderRadius.circular(barHeight / 2);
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
              shape: LiquidRoundedRectangle(borderRadius: barHeight / 2),
              settings: _material(dark),
              allowElevation: false,
              child: const SizedBox.expand(),
            ),
          );
    return RepaintBoundary(
      child: SizedBox(
        width: widget.items.length * _itemWidth + 2 * NavCapsule._pad,
        height: barHeight,
        child: LayoutBuilder(builder: (context, constraints) {
          final overlap = ((constraints.maxWidth - 230) / 10).clamp(0.0, 11.0);
          final inset = NavCapsule._pad + overlap / 2;
          final cell = (constraints.maxWidth - 2 * inset) / widget.items.length;
          return Listener(
            // Flutter reports a canceled pointer as drag-end after horizontal
            // recognition. Restore the confirmed selection before that callback.
            onPointerDown: (event) {
              final x = event.localPosition.dx;
              if (event.buttons != kPrimaryButton ||
                  x < inset ||
                  x > constraints.maxWidth - inset) return;
              _press(_slot(event.localPosition.dx, cell, inset, rtl)
                  .round()
                  .clamp(0, widget.items.length - 1));
            },
            onPointerCancel: (_) {
              _dragging = false;
              _cancelPress();
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onHorizontalDragStart: !_motion
                  ? null
                  : (details) {
                      _dragging = true;
                      _releasing = false;
                      _rise();
                      _follow(details.localPosition.dx, cell, inset, rtl);
                    },
              onHorizontalDragUpdate: !_motion
                  ? null
                  : (details) =>
                      _follow(details.localPosition.dx, cell, inset, rtl),
              onHorizontalDragEnd: !_motion
                  ? null
                  : (details) {
                      if (!_dragging) return;
                      _dragging = false;
                      final velocity = (details.primaryVelocity ?? 0) /
                          cell *
                          (rtl ? -1 : 1);
                      final underFinger = _fingerSlot ?? widget.index;
                      final target =
                          _slot(details.localPosition.dx, cell, inset, rtl);
                      final destination =
                          (target + velocity.clamp(-12, 12) * 0.09)
                              .round()
                              .clamp(underFinger - 1, underFinger + 1)
                              .clamp(0, widget.items.length - 1);
                      _fingerSlot = null;
                      _releasing = true;
                      _settle(destination, velocity: velocity.clamp(-8.0, 8.0));
                      _finishLift();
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
                      final lift = _lift.value.clamp(0.0, 1.0);
                      final slot =
                          _motion ? _position.value : widget.index.toDouble();
                      final stretch =
                          (_position.velocity.abs() * 0.011).clamp(0.0, 0.16) *
                              lift;
                      final width =
                          (cell + overlap + 14 * lift) * (1 + stretch);
                      final height =
                          (barHeight - 2 * NavCapsule._pad + lift * 13) *
                              (1 - stretch * 0.52);
                      final resting = dark
                          ? const Color(0xA5171F34)
                          : const Color(0xC7DCE9FD);
                      final fill = contrast
                          ? theme.colorScheme.surfaceContainerHigh
                          : resting.withValues(
                              alpha: lerpDouble(
                                  resting.a, dark ? 0.08 : 0.14, lift));
                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          PositionedDirectional(
                            start: inset + (slot + 0.5) * cell - width / 2,
                            top: (barHeight - height) / 2 - lift * 3,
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
                            left: inset,
                            right: inset,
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
                                    lift: lift,
                                    onTap: () => _tap(i),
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
        color: lift == 0 ? color : null,
        gradient: lift == 0
            ? null
            : LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color.alphaBlend(
                      Colors.white.withValues(alpha: 0.20 * lift), color),
                  color,
                  Color.alphaBlend(
                      Colors.white.withValues(alpha: 0.10 * lift), color),
                ],
                stops: const [0, 0.42, 1],
              ),
        border: lift == 0
            ? null
            : Border.all(color: Colors.white.withValues(alpha: 0.34 * lift)),
        boxShadow: lift == 0
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.16 * lift),
                  offset: Offset(0, lift * 3),
                  blurRadius: lift * 8,
                  spreadRadius: -2,
                )
              ],
      ),
    );
    if (lift == 0) return overlay;
    return AdaptiveGlass(
      shape: LiquidRoundedRectangle(borderRadius: height / 2),
      settings: LiquidGlassSettings.ios27Indicator.copyWith(
        thickness: lerpDouble(6, 19, lift),
        rimLight: 0.92 * lift,
        rimShade: 0.56 * lift,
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
      required this.lift,
      required this.onTap,
      required this.onCancel,
      required this.tone,
      required this.labels});

  final NavItem item;
  final bool selected;
  final double emphasis;
  final double lift;
  final VoidCallback onTap;
  final VoidCallback onCancel;
  final PageTone tone;
  final bool labels;

  @override
  Widget build(BuildContext context) {
    final fg = Color.lerp(tone.onField, tone.accent, emphasis)!;
    final lensScale = 1 + 0.14 * lift * emphasis;
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
          color: fg,
          fontSize: 11,
          height: 1.1,
          letterSpacing: 0.08,
          fontWeight: FontWeight.w600,
        );
    return Semantics(
      label: item.label,
      selected: selected,
      button: true,
      child: InkWell(
        customBorder: const StadiumBorder(),
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        onTapCancel: onCancel,
        onTap: onTap,
        child: ExcludeSemantics(
          child: Transform.scale(
            scale: lensScale,
            transformHitTests: false,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox.square(
                  dimension: labels ? 25 : 27,
                  child: Stack(
                    children: [
                      if (emphasis < 1)
                        Opacity(
                            opacity: 1 - emphasis,
                            child: AppIcon(item.icon,
                                size: labels ? 25 : 27, color: fg)),
                      if (emphasis > 0)
                        Opacity(
                            opacity: emphasis,
                            child: AppIcon(item.activeIcon,
                                size: labels ? 25 : 27, color: fg)),
                    ],
                  ),
                ),
                if (labels) ...[
                  const SizedBox(height: 2),
                  Text(item.label,
                      style: style,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textScaler: MediaQuery.textScalerOf(context)
                          .clamp(maxScaleFactor: 2)),
                ],
              ],
            ),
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
    final baseLabelSize = apple ? 11.0 : 12.0;
    final scale =
        MediaQuery.textScalerOf(context).clamp(maxScaleFactor: apple ? 1.5 : 2);
    final barHeight = height +
        (labels
            ? (scale.scale(baseLabelSize) - baseLabelSize)
                .clamp(0.0, double.infinity)
            : 0);
    final radius = BorderRadius.circular(barHeight / 2);
    return Container(
      height: barHeight,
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
                  height: barHeight - _pad * 2,
                  decoration: BoxDecoration(
                    color: apple ? scheme.primaryContainer : tone.deep,
                    borderRadius:
                        BorderRadius.circular((barHeight - _pad * 2) / 2),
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
    final scale =
        MediaQuery.textScalerOf(context).clamp(maxScaleFactor: apple ? 1.5 : 2);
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
              child: AppIcon(active ? item.activeIcon : item.icon,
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
                          fontSize: apple ? 11 : font?.fontSize ?? 12,
                          height: 1.1,
                          fontWeight:
                              active ? FontWeight.w700 : FontWeight.w500,
                          color: fg,
                        ),
                        child: ExcludeSemantics(
                          child: Text(item.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textScaler: scale),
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
