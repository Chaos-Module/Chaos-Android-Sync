import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../prefs.dart';
import '../theme/apple_palette.dart';
import '../theme/motion.dart';
import '../theme/tone.dart';

/// 一个目的地(给导航胶囊用)。用 record 而不是 import 上层枚举, 避免循环依赖。
typedef NavItem = ({String label, IconData icon, IconData activeIcon});

/// 浮动导航胶囊。
///
/// 两种外观共用同一套交互与布局: [UiPrefs.navGlass] 关着时是原来的纸片胶囊,
/// 打开后换成 liquid_glass_widgets 的液态玻璃条。默认关闭 —— 玻璃在低端安卓
/// 机上是有代价的, 不该替用户默认打开。
class NavCapsule extends StatelessWidget {
  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onSelect;
  final PageTone tone;
  final bool labels;

  /// 玻璃外观的参数。为 null 时用 [UiPrefs] 里的当前值。
  final NavGlassStyle glassStyle;
  final int glassTint;
  final int glassBlur;
  final bool glassGlow;

  const NavCapsule({
    required this.items,
    required this.index,
    required this.onSelect,
    required this.tone,
    this.labels = true,
    this.glassStyle = NavGlassStyle.ios27,
    this.glassTint = 50,
    this.glassBlur = 55,
    this.glassGlow = true,
    super.key,
  });

  static const double height = 62;
  static const double _pad = 5;

  @override
  Widget build(BuildContext context) {
    final bool motion = animationsEnabled(context);
    final theme = Theme.of(context);
    final bool dark = theme.brightness == Brightness.dark;
    final apple = ApplePalette.isActive(context);
    final selection = apple
        ? Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.85)
        : tone.deep.withValues(alpha: dark ? 0.55 : 0.92);
    return SizedBox(
      height: height,
      child: GlassTabBar.bottom(
        tabs: <GlassTab>[
          for (final NavItem item in items)
            GlassTab(
              icon: Icon(item.icon, size: labels ? 21 : 24),
              activeIcon: Icon(item.activeIcon, size: labels ? 21 : 24),
              label: labels ? item.label : null,
              semanticLabel: item.label,
            ),
        ],
        selectedIndex: index,
        onTabSelected: onSelect,
        barHeight: height,
        barBorderRadius: height / 2,
        horizontalPadding: 6,
        verticalPadding: 6,
        spacing: 0,
        labelFontSize: 11,
        iconSize: labels ? 21 : 24,
        indicatorColor: selection,
        selectedIconColor: apple ? tone.accent : tone.onDeep,
        selectedLabelColor: apple ? tone.accent : tone.onDeep,
        unselectedIconColor: tone.muted,
        unselectedLabelColor: tone.muted,
        selectedLabelStyle: theme.textTheme.labelSmall
            ?.copyWith(fontSize: 11, height: 1.1, fontWeight: FontWeight.w700),
        unselectedLabelStyle: theme.textTheme.labelSmall
            ?.copyWith(fontSize: 11, height: 1.1, fontWeight: FontWeight.w500),
        settings: _settings(dark),
        indicatorSettings: _indicator(selection),
        showIndicator: true,
        glowOpacity: glassGlow ? 0.6 : 0.0,
        pressScale: motion ? (apple ? 1.02 : 1.04) : 1.0,
      ),
    );
  }

  LiquidGlassSettings _settings(bool dark) {
    final LiquidGlassSettings base = switch (glassStyle) {
      NavGlassStyle.ios26 =>
        dark ? LiquidGlassSettings.ios26Dark : LiquidGlassSettings.ios26Light,
      NavGlassStyle.ios27 =>
        dark ? LiquidGlassSettings.ios27Dark : LiquidGlassSettings.ios27Light,
    };
    // 用户只调两个量: 染色浓度和模糊强度。其余保持库里的光学参数,
    // 免得调出一块谁都不认识的塑料。
    return base.copyWith(
      glassColor: base.glassColor.withValues(alpha: glassTint / 100),
      blur: 4 + glassBlur * 0.28,
    );
  }

  LiquidGlassSettings _indicator(Color selection) {
    final LiquidGlassSettings base = switch (glassStyle) {
      NavGlassStyle.ios26 => LiquidGlassSettings.ios26Indicator,
      NavGlassStyle.ios27 => LiquidGlassSettings.ios27Indicator,
    };
    return base.copyWith(glassColor: selection);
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
    final surface = apple
        ? tone.card.withValues(alpha: highContrast ? 1 : 0.86)
        : tone.capsule;
    final radius = BorderRadius.circular(height / 2);
    final tabs = Container(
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
    if (!apple || highContrast) return tabs;
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: radius, boxShadow: _shadow),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: tabs,
        ),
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
