import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../theme/apple_palette.dart';
import '../theme/motion.dart';
import '../theme/tone.dart';
import 'app_icons.dart';

typedef NavItem = ({String label, IconData icon, IconData activeIcon});

/// Bridges app destinations and preferences into the library's tab bar.
class NavCapsule extends StatefulWidget {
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

  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onSelect;
  final PageTone tone;
  final bool labels;
  final int glassTint;
  final int glassBlur;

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

class _NavCapsuleState extends State<NavCapsule> {
  int? _pointer;
  int? _candidate;
  bool _queued = false;

  // Commit previews on release, so the OS can cancel without switching pages.
  void _requestCommit() {
    if (_queued) return;
    _queued = true;
    scheduleMicrotask(() {
      _queued = false;
      if (!mounted || _pointer != null) return;
      final candidate = _candidate;
      _candidate = null;
      if (candidate != null && candidate != widget.index)
        widget.onSelect(candidate);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.highContrastOf(context) || !animationsEnabled(context)) {
      return PaperNavCapsule(
        items: widget.items,
        index: widget.index,
        onSelect: widget.onSelect,
        tone: widget.tone,
        labels: widget.labels,
      );
    }

    final theme = Theme.of(context);
    final tone = widget.tone;
    final dark = theme.brightness == Brightness.dark;
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      fontSize: 11,
      letterSpacing: 0,
      fontWeight: FontWeight.w600,
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 352),
      child: Listener(
        onPointerDown: (event) {
          if (event.buttons == kPrimaryButton) _pointer ??= event.pointer;
        },
        onPointerUp: (event) {
          if (_pointer != event.pointer) return;
          _pointer = null;
          _requestCommit();
        },
        onPointerCancel: (event) {
          if (_pointer != event.pointer) return;
          _candidate = null;
          // A descendant recognizer can report another candidate during cancel.
          scheduleMicrotask(() {
            if (_pointer == event.pointer) {
              _candidate = null;
              _pointer = null;
            }
          });
        },
        child: GlassTabBar.bottom(
          tabs: [
            for (final item in widget.items)
              GlassTab(
                icon: AppIcon(item.icon),
                activeIcon: AppIcon(item.activeIcon),
                label: widget.labels ? item.label : null,
                semanticLabel: item.label,
              ),
          ],
          selectedIndex: widget.index,
          onTabSelected: (target) {
            _candidate = target;
            _requestCommit();
          },
          horizontalPadding: 0,
          verticalPadding: 0,
          barHeight: NavCapsule.heightOf(context, widget.labels),
          barBorderRadius: NavCapsule.heightOf(context, widget.labels) / 2,
          selectedLabelStyle: labelStyle,
          unselectedLabelStyle: labelStyle,
          selectedIconColor: tone.accent,
          unselectedIconColor: tone.onField,
          selectedLabelColor: tone.accent,
          unselectedLabelColor: tone.onField,
          iconSize: 25,
          iconLabelSpacing: 2,
          indicatorColor:
              theme.colorScheme.primaryContainer.withValues(alpha: 0.78),
          settings: (dark
                  ? LiquidGlassSettings.ios27Dark
                  : LiquidGlassSettings.ios27Light)
              .copyWith(
            glassColor:
                tone.card.withValues(alpha: 0.70 + widget.glassTint * 0.0028),
            blur: 1.0 + widget.glassBlur * 0.08,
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
