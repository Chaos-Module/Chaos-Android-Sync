import 'package:flutter/material.dart';

import 'studio_palette.dart';

enum ThemeStyle { paper, studio, arcade }

/// 每个页面的色相。制作台有一件事很讲究: 切页时**底色要跟着变**,
/// 用户不看标题也知道自己在哪一页。
@immutable
class PageTone {
  const PageTone({
    required this.field,
    required this.card,
    required this.capsule,
    required this.deep,
    required this.onDeep,
    required this.onField,
    required this.muted,
    required this.accent,
    required this.onAccent,
  });

  final Color field;
  final Color card;
  final Color capsule;
  final Color deep;
  final Color onDeep;
  final Color onField;
  final Color muted;
  final Color accent;
  final Color onAccent;
}

abstract final class TonePalette {
  static PageTone of(BuildContext context) => home(context);

  static PageTone _make(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    // 深色下底栏与分段器底槽要比卡片暗, 滑块(=card)才像浮在上面;
    // 浅色下正好相反, 底槽本来就该比纸片暗一档。surfaceContainerHigh
    // 在深色语义里比 surface 亮, 直接拿来当底槽会把层次翻过来。
    final Color capsule = StudioPalette.isActive(context)
        ? s.surfaceContainerHigh
        : s.brightness == Brightness.dark
            ? Color.alphaBlend(const Color(0x4D000000), s.surface)
            : s.surfaceContainerHigh;
    return PageTone(
      field: s.surface,
      card: s.surfaceContainerLowest,
      capsule: capsule,
      deep: s.primary,
      onDeep: s.onPrimary,
      onField: s.onSurface,
      muted: s.onSurfaceVariant,
      accent: s.primary,
      onAccent: s.onPrimary,
    );
  }

  static PageTone home(BuildContext c) => _make(c);
  static PageTone font(BuildContext c) => _make(c);
  static PageTone icon(BuildContext c) => _make(c);
  static PageTone device(BuildContext c) => _make(c);
  static PageTone settings(BuildContext c) => _make(c);
  static PageTone store(BuildContext c) => _make(c);
}

/// 按页面切换的色相, 由外层页面注入。
class ToneScope extends InheritedWidget {
  const ToneScope({required this.tone, required super.child, super.key});

  final PageTone tone;

  static PageTone of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ToneScope>()?.tone ??
      TonePalette.of(context);

  @override
  bool updateShouldNotify(ToneScope oldWidget) => oldWidget.tone != tone;
}
