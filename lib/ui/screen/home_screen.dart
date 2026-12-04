import 'package:flutter/material.dart';

import '../../chaos/beauty_sync.dart';
import '../../chaos/session_scope.dart';
import '../../project/chaos_project.dart';
import '../../project/project_actions.dart';
import '../../project/project_store.dart';
import '../chaos_app.dart';
import '../component/app_icons.dart';
import '../component/arcade_frame.dart';
import '../component/feedback_banner.dart';
import '../component/layout.dart';
import '../component/maker_route.dart';
import '../component/paper_card.dart';
import '../theme/arcade_palette.dart';
import '../theme/studio_palette.dart';
import '../theme/motion.dart';
import '../theme/tone.dart';
import 'beauty_pack_screen.dart';
import 'font_screen.dart';
import 'icon_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({required this.onOpen, super.key});

  final ValueChanged<Dest> onOpen;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  bool _openingPack = false;
  ActionFeedback? _notice;

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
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

  /// 字体页与图标页不进底栏 —— 四格留给每天都要看的入口, 这两件是一次性的活。
  /// 从卡片推进来, 页头给返回箭头。
  void _push(BuildContext context, String label, Widget page,
      PageTone Function(BuildContext) tone) {
    final NavigatorState nav = Navigator.of(context);
    nav.push(
      makerRoute(
        context,
        label: label,
        page: page,
        tone: tone,
        session: SessionScope.read(context),
        project: ProjectScope.read(context),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final studio = StudioPalette.isActive(context);
    final arcade = ArcadePalette.isActive(context);
    final rail = Layout.isRail(context);
    final gutter = rail ? Layout.railGutter : Layout.gutter;

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxWidth: rail ? Layout.wideContent : Layout.maxContent),
        child: ListView(
          key: const PageStorageKey('home'),
          padding: EdgeInsets.fromLTRB(gutter, 28, gutter, 24),
          children: [
            if (arcade)
              _ArcadeMasthead(onOpenDevice: () => widget.onOpen(Dest.device))
            else
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Chaos 同步器',
                        style: theme.textTheme.headlineLarge,
                      ),
                    ),
                  ),
                  if (studio) ...[
                    const SizedBox(width: 12),
                    Image.asset(
                      'assets/brand/app_icon.png',
                      width: 51,
                      height: 51,
                      fit: BoxFit.contain,
                      excludeFromSemantics: true,
                    ),
                  ],
                ],
              ),
            SizedBox(height: arcade ? 20 : 30),
            _enter(
              context,
              0,
              LayoutBuilder(
                builder: (context, constraints) {
                  final font = _ToolTile(
                    title: '字体制作',
                    icon: AppIcons.font,
                    tint: arcade ? ArcadePalette.ink : colors.secondary,
                    fill: arcade
                        ? ArcadePalette.amber
                        : colors.secondaryContainer,
                    onTap: () => _push(
                      context,
                      '字体制作',
                      FontScreen(onClose: () => Navigator.of(context).pop()),
                      TonePalette.font,
                    ),
                  );
                  final icons = _ToolTile(
                    title: '图标制作',
                    icon: AppIcons.iconPackActive,
                    tint: arcade ? ArcadePalette.ink : colors.tertiary,
                    fill:
                        arcade ? ArcadePalette.mint : colors.tertiaryContainer,
                    onTap: () => _push(
                      context,
                      '图标制作',
                      IconScreen(onClose: () => Navigator.of(context).pop()),
                      TonePalette.icon,
                    ),
                  );
                  final sideBySide = studio
                      ? constraints.maxWidth >=
                          MediaQuery.textScalerOf(context).scale(200)
                      : Layout.isTwoColumn(context);
                  return sideBySide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: font),
                            const SizedBox(width: 12),
                            Expanded(child: icons),
                          ],
                        )
                      : Column(
                          children: [font, const SizedBox(height: 12), icons]);
                },
              ),
            ),
            const SizedBox(height: 16),
            _enter(
              context,
              1,
              PaperCard(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Column(
                  children: [
                    _ActionRow(
                      title: '打开工程',
                      icon: AppIcons.openProject,
                      accent: ArcadePalette.amber,
                      onTap: () => _open(context),
                    ),
                    const Divider(indent: 32),
                    _ActionRow(
                      title: '保存工程',
                      icon: AppIcons.saveProject,
                      accent: ArcadePalette.mint,
                      onTap: () => _save(context),
                    ),
                    const Divider(indent: 32),
                    _ActionRow(
                      title: '打开美化包',
                      icon: AppIcons.build,
                      accent: ArcadePalette.coral,
                      onTap: () => _openBeautyPack(context),
                    ),
                  ],
                ),
              ),
            ),
            if (_notice case final notice?) ...[
              const SizedBox(height: 12),
              FeedbackBanner(notice),
            ],
            if (!arcade) ...[
              const SizedBox(height: 16),
              _enter(
                context,
                2,
                _DeviceButton(onTap: () => widget.onOpen(Dest.device)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _enter(BuildContext context, int index, Widget child) {
    if (!animationsEnabled(context)) return child;
    return EnterLayer(
      t: EnterStep(_c, count: 3, stepMs: 46).of(index),
      dy: 12,
      child: child,
    );
  }

  Future<void> _openBeautyPack(BuildContext context) async {
    if (_openingPack) return;
    _openingPack = true;
    try {
      final selected = await BeautySync.pick();
      if (!context.mounted || selected == null) return;
      _push(
          context,
          '美化包',
          BeautyPackScreen(pack: selected.pack, fileName: selected.name),
          TonePalette.home);
    } catch (error) {
      _showFeedback(ActionFeedback.error(BeautySync.readableError(error)));
    } finally {
      _openingPack = false;
    }
  }

  /// 打开工程: 认 .chaosproj 和旧版 .bin 投递表盘。
  Future<void> _open(BuildContext context) async {
    final ProjectStore store = ProjectScope.read(context);
    try {
      final (ChaosProject, bool, String)? picked = await ProjectActions.pick();
      if (picked == null || !mounted) return;
      final (ChaosProject project, bool isProject, String name) = picked;
      store.apply(project, file: name);
      _showFeedback(ActionFeedback.success(
          '${isProject ? '已打开工程' : '已从投递包导入工程'}「$name」'));
    } catch (e) {
      _showFeedback(ActionFeedback.error('导入失败。$e'));
    }
  }

  /// 保存工程: 至少要有一个包才有意义。
  Future<void> _save(BuildContext context) async {
    final ProjectStore store = ProjectScope.read(context);
    final ChaosProject? project = store.snapshot();
    if (project == null) {
      _showFeedback(const ActionFeedback.info('请先选择图标或字体'));
      return;
    }
    try {
      final String? path = await ProjectActions.save(project);
      if (path == null) return;
      _showFeedback(ActionFeedback.success('已保存到 $path'));
    } catch (e) {
      _showFeedback(ActionFeedback.error('保存失败。$e'));
    }
  }

  void _showFeedback(ActionFeedback feedback) {
    if (mounted) setState(() => _notice = feedback);
  }
}

class _ArcadeMasthead extends StatelessWidget {
  const _ArcadeMasthead({required this.onOpenDevice});

  final VoidCallback onOpenDevice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = SessionScope.of(context);
    final status = session.isReady
        ? session.connected?.name ?? '已连接'
        : session.isConnecting
            ? '正在连接'
            : '未连接';
    final motion = animationsEnabled(context);
    final signal = session.isReady ? ArcadePalette.mint : ArcadePalette.amber;
    return ArcadeFrame(
      key: const ValueKey('arcade-home-masthead'),
      color: ArcadePalette.ivory,
      rim: 8,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 7, 11, 8),
            child: Row(
              children: [
                Image.asset(
                  'assets/brand/app_icon.png',
                  width: 31,
                  height: 31,
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Chaos 同步器',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: ArcadePalette.ink,
                      ),
                    ),
                  ),
                ),
                const _VentSlots(),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF171612),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF594A38), width: 1.5),
              ),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: AspectRatio(
                    aspectRatio: 1.65,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        TweenAnimationBuilder<double>(
                          tween: Tween(begin: motion ? 0.3 : 1.0, end: 1.0),
                          duration: motion
                              ? const Duration(milliseconds: 440)
                              : Duration.zero,
                          curve: Curves.easeOutCubic,
                          builder: (context, value, child) => Transform.scale(
                            scaleY: value,
                            child: Opacity(opacity: value, child: child),
                          ),
                          child: Image.asset(
                            'assets/arcade/repair-workbench.webp',
                            fit: BoxFit.cover,
                            alignment: const Alignment(0, 0.14),
                            excludeFromSemantics: true,
                          ),
                        ),
                        const CustomPaint(painter: _ScreenLines()),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Color(0xA610100D)],
                              stops: [0.48, 1],
                            ),
                          ),
                        ),
                        Align(
                          alignment: AlignmentDirectional.bottomStart,
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: const Color(0xFF23251F),
                                border:
                                    Border.all(color: const Color(0xFF746653)),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 5),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox.square(
                                      dimension: 7,
                                      child: ColoredBox(color: signal),
                                    ),
                                    const SizedBox(width: 7),
                                    Flexible(
                                      child: Text(
                                        status,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                          color: session.isReady
                                              ? ArcadePalette.mint
                                              : ArcadePalette.ivory,
                                        ),
                                      ),
                                    ),
                                  ],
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
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(9, 8, 9, 9),
            child: Row(
              children: [
                Expanded(child: _DeviceButton(onTap: onOpenDevice)),
                const SizedBox(width: 10),
                const _ConsoleSpeaker(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ScreenLines extends CustomPainter {
  const _ScreenLines();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..strokeWidth = 1
      ..color = const Color(0x1E0E0F0B);
    for (double y = 1; y < size.height; y += 3) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_ScreenLines oldDelegate) => false;
}

class _ConsoleSpeaker extends StatelessWidget {
  const _ConsoleSpeaker();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: ArcadePalette.keyShape.copyWith(
              side: const BorderSide(color: Color(0xFFB3A385)),
            ),
            color: const Color(0xFFE4D8BE),
          ),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            child: Column(
              children: [
                _VentSlots(),
                SizedBox(height: 6),
                ArcadeMarkings(),
              ],
            ),
          ),
        ),
      );
}

class _VentSlots extends StatelessWidget {
  const _VentSlots();

  @override
  Widget build(BuildContext context) => const ExcludeSemantics(
        child: SizedBox(
          width: 28,
          height: 12,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _VentSlot(),
              _VentSlot(),
              _VentSlot(),
            ],
          ),
        ),
      );
}

class _VentSlot extends StatelessWidget {
  const _VentSlot();

  @override
  Widget build(BuildContext context) => Container(
        height: 2,
        decoration: BoxDecoration(
          color: const Color(0xFF73654F),
          borderRadius: BorderRadius.circular(1),
        ),
      );
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({
    required this.title,
    required this.icon,
    required this.tint,
    required this.fill,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final Color tint;
  final Color fill;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final studio = StudioPalette.isActive(context);
    final arcade = ArcadePalette.isActive(context);
    if (arcade) {
      return PressScale(
        child: ArcadeFrame(
          color: Color.lerp(fill, ArcadePalette.ivory, 0.25)!,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: Color.lerp(ArcadePalette.cabinet, fill, 0.08)!,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                  child: Row(
                    children: [
                      AppIcon(icon, size: 22, color: fill),
                      const Spacer(),
                      SizedBox(
                          width: 12, height: 3, child: ColoredBox(color: fill)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: ArcadePalette.ink,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const AppIcon(AppIcons.chevronRight,
                          color: ArcadePalette.ink, size: 15),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final art = SizedBox.square(
      dimension: studio ? 52 : 38,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: fill,
          shape: const RoundedSuperellipseBorder(
            borderRadius: BorderRadius.all(Radius.circular(18)),
          ),
        ),
        child: AppIcon(icon, size: studio ? 27 : 21, color: tint),
      ),
    );
    final heading = Text(title, style: theme.textTheme.titleLarge);
    return PressScale(
      child: PaperCard(
        onTap: onTap,
        child: studio
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  art,
                  const SizedBox(height: 21),
                  Row(
                    children: [
                      Expanded(child: heading),
                      const SizedBox(width: 3),
                      AppIcon(
                        AppIcons.chevronRight,
                        size: 17,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ],
              )
            : Row(
                children: [
                  art,
                  const SizedBox(width: 12),
                  Expanded(child: heading),
                  const AppIcon(AppIcons.chevronRight, size: 17),
                ],
              ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.title,
    required this.icon,
    required this.accent,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SettingRow(
        title: title,
        leading: ArcadePalette.isActive(context)
            ? SizedBox.square(
                dimension: 29,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    gradient: ArcadePalette.keyFinishFor(accent),
                    shape: ArcadePalette.keyShape,
                  ),
                  child: AppIcon(icon, size: 17, color: ArcadePalette.ink),
                ),
              )
            : AppIcon(icon, size: 20),
        trailing: AppIcon(
          AppIcons.chevronRight,
          size: 17,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        onTap: onTap,
      );
}

class _DeviceButton extends StatelessWidget {
  const _DeviceButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final colors = Theme.of(context).colorScheme;
    final arcade = ArcadePalette.isActive(context);
    final shape = arcade
        ? ArcadePalette.panelShape
        : StudioPalette.insetShape(StudioPalette.groupRadius, 6);
    return PressScale(
      child: Material(
        color: colors.primary,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: arcade
              ? ShapeDecoration(
                  shape: shape.copyWith(
                      side: const BorderSide(
                    color: Color(0x66492211),
                  )),
                  gradient: ArcadePalette.keyFinish,
                )
              : null,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
              child: Row(
                children: [
                  AppIcon(AppIcons.device, size: 24, color: colors.onPrimary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      session.isReady ? '管理手环' : '连接手环',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(color: colors.onPrimary),
                    ),
                  ),
                  AppIcon(AppIcons.chevronRight,
                      size: 16, color: colors.onPrimary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
