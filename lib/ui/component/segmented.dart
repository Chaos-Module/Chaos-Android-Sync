import 'package:flutter/material.dart';

import '../theme/apple_palette.dart';
import '../theme/motion.dart';
import '../theme/paper_palette.dart';
import '../theme/tone.dart';

/// 分段选择器: 一块底槽 + 一个会滑动的滑块。
///
/// 为什么不是「每格各自变色」: 机型(10 Pro / 9 Pro)、字集档、主题这些选择互斥
/// 且后果都很重, 只有看见滑块从左边滑到右边, 才觉得是同一个开关被拨过去了。
/// 每格独立淡入淡出在 42dp 高度上几乎看不出变化 —— 手感上像没生效。
///
/// 滑块宽度取整格(而不是内容宽度), 这样滑到底时正好贴合底槽内侧, 不会差一点。
class Segmented<T extends Object> extends StatelessWidget {
  const Segmented({
    required this.value,
    required this.items,
    required this.onChanged,
    this.height = 42,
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
    final ThemeData theme = Theme.of(context);
    final PageTone tone = ToneScope.of(context);
    final bool motion = animationsEnabled(context);
    final apple = ApplePalette.isActive(context);
    final List<T> keys = items.keys.toList();
    final thumb = apple && theme.brightness == Brightness.dark
        ? Color.lerp(tone.capsule, tone.onField, 0.15)!
        : tone.card;
    final int raw = keys.indexOf(value);
    final int index = raw < 0 ? 0 : raw;
    if (apple && keys.isNotEmpty) {
      final position =
          keys.length == 1 ? 0.0 : 2 * index / (keys.length - 1) - 1;
      return Material(
        color: tone.capsule,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Stack(
            children: [
              if (raw >= 0)
                Positioned.fill(
                  child: AnimatedAlign(
                    alignment: AlignmentDirectional(position, 0),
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
                          shape: StadiumBorder(
                            side: BorderSide(
                              color: Colors.white.withValues(
                                  alpha: theme.brightness == Brightness.dark
                                      ? 0.14
                                      : 0.94),
                              width: 0.7,
                            ),
                          ),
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
                          customBorder: const StadiumBorder(),
                          onTap: () => onChanged(item.key),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 40),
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
    return Container(
      height: height,
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: tone.field,
        borderRadius: BorderRadius.circular(PaperPalette.shapeSm),
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          final double cell =
              keys.isEmpty ? box.maxWidth : box.maxWidth / keys.length;
          // 对齐值 -1 左端, +1 右端; 只有一格时居中。
          final double align = keys.length <= 1
              ? 0
              : -1 + 2 * (index / (keys.length - 1)).clamp(0.0, 1.0);
          return Stack(
            children: <Widget>[
              AnimatedAlign(
                alignment: Alignment(align, 0),
                duration:
                    motion ? const Duration(milliseconds: 300) : Duration.zero,
                curve: Curves.easeOutCubic,
                child: Container(
                  width: cell,
                  height: box.maxHeight,
                  decoration: BoxDecoration(
                    color: thumb,
                    borderRadius: BorderRadius.circular(PaperPalette.shapeXs),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.07),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: <Widget>[
                  for (final T key in keys)
                    Expanded(
                      child: Semantics(
                        selected: key == value,
                        button: true,
                        child: InkWell(
                          borderRadius:
                              BorderRadius.circular(PaperPalette.shapeXs),
                          onTap: () => onChanged(key),
                          child: Center(
                            child: AnimatedDefaultTextStyle(
                              duration: motion
                                  ? const Duration(milliseconds: 200)
                                  : Duration.zero,
                              style: (key == value
                                          ? theme.textTheme.labelLarge
                                          : theme.textTheme.labelMedium)
                                      ?.copyWith(
                                    color: key == value
                                        ? tone.onField
                                        : tone.muted,
                                    fontWeight: key == value
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ) ??
                                  const TextStyle(),
                              child: Text(items[key] ?? ''),
                            ),
                          ),
                        ),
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
}
