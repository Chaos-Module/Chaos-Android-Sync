import 'package:flutter/material.dart';

import '../theme/arcade_palette.dart';
import '../theme/studio_palette.dart';
import '../theme/motion.dart';
import '../theme/tone.dart';
import 'layout.dart';
import 'paper_card.dart';

/// 内页统一骨架: 大标题 + 副标题 + 可滚动内容 + 可选操作栏。
///
/// 相邻内容块之间统一留 [gap]。间隔属于骨架的职责: 以前靠每个页面自己在 children
/// 里插 SizedBox, 漏一处两张卡片就贴在一起, 一页一页看过去很难发现。
///
/// 内容限宽到 [Layout.maxContent] 后居中。手机上本来就窄, 看不出差别; 平板横过来
/// 一千多逻辑像素时, 不限宽的话输入框会拉成一米长, 一行标题要转头去读。
///
/// 整页入场靠 [MakerScaffold] 自己驱动: 从下方 24dp 淡入上浮, 与首页的逐块错峰
/// 叠在一起就是「先进页面、再进内容」的两层节奏。
class MakerScaffold extends StatefulWidget {
  const MakerScaffold({
    required this.title,
    required this.children,
    this.subtitle,
    this.actions = const <Widget>[],
    this.leading,
    this.bottomBar,
    this.navReserve = true,
    super.key,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;
  final List<Widget> actions;
  final Widget? leading;
  final Widget? bottomBar;

  /// 一级页的底部系统间距由应用外壳处理。
  final bool navReserve;

  /// 相邻内容块之间的留白。卡片贴卡片会显得挤, 也给不出分组的界限。
  static const double gap = 14;

  @override
  State<MakerScaffold> createState() => _MakerScaffoldState();
}

class _MakerScaffoldState extends State<MakerScaffold>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );

  @override
  void initState() {
    super.initState();
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final PageTone tone = ToneScope.of(context);
    final ThemeData theme = Theme.of(context);
    final bool bar = widget.bottomBar != null;
    final studio = StudioPalette.isActive(context);
    final arcade = ArcadePalette.isActive(context);
    final double keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final double bottomInset = widget.navReserve || keyboardInset > 0
        ? 0
        : MediaQuery.paddingOf(context).bottom;
    final footer = bar ? _footer(tone, 16 + bottomInset) : null;

    final Widget content = AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        if (studio || !animationsEnabled(context)) return child!;
        final double t = Curves.easeOutCubic.transform(_c.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
              offset: Offset(0, (1 - t) * 24), child: child),
        );
      },
      child: Column(
        children: <Widget>[
          _center(
            Padding(
              padding: EdgeInsets.fromLTRB(Layout.gutter, studio ? 26 : 18,
                  Layout.gutter, studio ? 12 : 6),
              child: Container(
                decoration: arcade
                    ? BoxDecoration(
                        border: Border(
                            bottom:
                                BorderSide(color: theme.colorScheme.outline)),
                      )
                    : null,
                padding: EdgeInsets.only(bottom: arcade ? 10 : 0),
                child: Row(
                  children: <Widget>[
                    if (arcade && widget.leading == null) ...[
                      SizedBox(
                        width: 7,
                        height: 31,
                        child: DecoratedBox(
                          decoration: ShapeDecoration(
                            color: theme.brightness == Brightness.dark
                                ? ArcadePalette.yellow
                                : ArcadePalette.orange,
                            shape: const BeveledRectangleBorder(
                              borderRadius:
                                  BorderRadius.all(Radius.circular(3)),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    if (widget.leading != null) ...<Widget>[
                      widget.leading!,
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Semantics(
                            header: true,
                            child: Text(
                              widget.title,
                              style: (studio && widget.leading == null
                                      ? theme.textTheme.headlineLarge
                                      : theme.textTheme.headlineSmall)
                                  ?.copyWith(color: tone.onField),
                            ),
                          ),
                          if (widget.subtitle != null) ...<Widget>[
                            const SizedBox(height: 4),
                            Text(
                              widget.subtitle!,
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(color: tone.muted),
                            ),
                          ],
                        ],
                      ),
                    ),
                    ...widget.actions,
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: _center(
              ListView(
                padding: EdgeInsets.fromLTRB(Layout.gutter, 8, Layout.gutter,
                    24 + (bar ? 0 : bottomInset)),
                children: _spaced(widget.children),
              ),
            ),
          ),
          if (footer != null) footer,
        ],
      ),
    );
    // 外壳不是 Material Scaffold，不会替这里避让键盘。缩短 ListView 的视口后，
    // TextField 自己会把光标滚到可见区域，不必给每个输入框挂焦点监听。
    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: content,
    );
  }

  Widget _footer(PageTone tone, double barPad) => Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [tone.field.withValues(alpha: 0), tone.field],
            stops: const [0, 0.34],
          ),
        ),
        padding: const EdgeInsets.only(top: 26),
        child: _center(
          Padding(
            padding:
                EdgeInsets.fromLTRB(Layout.gutter, 0, Layout.gutter, barPad),
            child: widget.bottomBar!,
          ),
        ),
      );

  Widget _center(Widget child) => Center(
        child: ConstrainedBox(
          // 宽屏且无底栏时用更宽的版心: 720 是给手机阅读的宽度, 桌面上会显得
          // 两边空一大片, 尤其表单和文件列表。
          constraints: BoxConstraints(
            maxWidth: Layout.isRail(context) && !widget.navReserve
                ? Layout.wideContent
                : Layout.maxContent,
          ),
          child: child,
        ),
      );
}

/// 给内容块之间补留白。[SectionLabel] 自带上下留白, 挨着它就不再叠。
List<Widget> _spaced(List<Widget> children) {
  final List<Widget> out = <Widget>[];
  for (final Widget child in children) {
    if (out.isNotEmpty && out.last is! SectionLabel && child is! SectionLabel) {
      out.add(const SizedBox(height: MakerScaffold.gap));
    }
    out.add(child);
  }
  return out;
}
