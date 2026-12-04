import 'package:flutter/material.dart';

import '../chaos/session.dart';
import '../chaos/session_scope.dart';
import '../project/project_store.dart';
import 'component/app_icons.dart';
import 'component/layout.dart';
import 'component/sync_navigation.dart';
import 'component/nav_rail.dart';
import 'prefs.dart';
import 'screen/device_screen.dart';
import 'screen/home_screen.dart';
import 'screen/settings_screen.dart';
import 'screen/store_screen.dart';
import 'theme/motion.dart';
import 'theme/tone.dart';

/// 底栏的四个目的地: 首页、资源商店、设置、设备。
///
/// 字体页与图标页从首页的卡片进去 —— 它们是一次性的活, 不是每天要巡视的地方,
/// 占底栏会把真正常用的四格挤掉。
enum Dest { home, store, settings, device }

extension DestInfo on Dest {
  String get label => switch (this) {
        Dest.home => '首页',
        Dest.store => '商店',
        Dest.settings => '设置',
        Dest.device => '设备',
      };

  IconData get icon => switch (this) {
        Dest.home => AppIcons.home,
        Dest.store => AppIcons.store,
        Dest.settings => AppIcons.settings,
        Dest.device => AppIcons.device,
      };

  IconData get activeIcon => switch (this) {
        Dest.home => AppIcons.homeActive,
        Dest.store => AppIcons.storeActive,
        Dest.settings => AppIcons.settingsActive,
        Dest.device => AppIcons.deviceActive,
      };

  PageTone tone(BuildContext c) => switch (this) {
        Dest.home => TonePalette.home(c),
        Dest.store => TonePalette.store(c),
        Dest.settings => TonePalette.settings(c),
        Dest.device => TonePalette.device(c),
      };
}

/// 应用外壳与一级导航。
class ChaosApp extends StatefulWidget {
  const ChaosApp({super.key});

  @override
  State<ChaosApp> createState() => _ChaosAppState();
}

class _ChaosAppState extends State<ChaosApp>
    with SingleTickerProviderStateMixin {
  Dest _dest = Dest.home;
  Dest _previous = Dest.home;
  final _visited = {Dest.home};
  int _dir = 1;
  late final AnimationController _switch = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: 1,
  );

  /// 一条会话活到应用末尾: 页面来回切换不该断链路(重连要重新配对握手,
  /// 手环那边还会弹确认)。设备页只负责展示与控制。
  late final ChaosSession _session = ChaosSession();

  /// 一份工程活到应用末尾: 在字体页做的包、在图标页选的图, 切页回来还在。
  late final ProjectStore _project = ProjectStore();

  @override
  void dispose() {
    _project.dispose();
    _session.dispose();
    _switch.dispose();
    super.dispose();
  }

  void _go(Dest next) {
    if (next == _dest) return;
    final motion = animationsEnabled(context);
    setState(() {
      _dir = next.index < _dest.index ? -1 : 1;
      _previous = _dest;
      _dest = next;
      _visited.add(next);
    });
    if (motion) {
      _switch.forward(from: 0);
    } else {
      _switch.value = 1;
    }
  }

  Widget _stage(bool motion) {
    final textDirection = Directionality.of(context);
    final direction = textDirection == TextDirection.ltr ? _dir : -_dir;
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.hardEdge,
      children: [
        for (final destination in [
          ..._visited.where((item) => item != _dest),
          _dest
        ])
          AnimatedBuilder(
            key: ValueKey(destination),
            animation: _switch,
            child: TickerMode(
                enabled: destination == _dest, child: _page(destination)),
            builder: (context, child) {
              final current = destination == _dest;
              final outgoing =
                  motion && destination == _previous && _switch.value < 1;
              final t =
                  motion ? Curves.easeOutCubic.transform(_switch.value) : 1.0;
              final alpha = current ? (0.12 + 0.88 * t) : (1 - t);
              final dx =
                  current ? direction * 18 * (1 - t) : -direction * 9 * t;
              return Offstage(
                offstage: !current && !outgoing,
                child: ExcludeSemantics(
                  excluding: !current,
                  child: IgnorePointer(
                    ignoring: !current,
                    child: Opacity(
                      key: ValueKey('tab-transition-${destination.name}'),
                      opacity: alpha,
                      child: Transform.translate(
                          offset: Offset(dx, 0), child: child),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _page(Dest destination) => switch (destination) {
        Dest.home => HomeScreen(onOpen: _go),
        Dest.store => const StoreScreen(),
        Dest.settings => const SettingsScreen(),
        Dest.device => const DeviceScreen(),
      };

  @override
  Widget build(BuildContext context) {
    final PageTone tone = _dest.tone(context);
    final bool motion = animationsEnabled(context);
    final UiPrefs prefs = UiPrefsScope.of(context);
    final bool navLabels = prefs.navLabels;
    final bool rail = Layout.isRail(context);

    final stage = SafeArea(bottom: rail, child: _stage(motion));

    final List<NavItem> navItems = <NavItem>[
      for (final Dest d in Dest.values)
        (label: d.label, icon: d.icon, activeIcon: d.activeIcon),
    ];

    return SessionScope(
      session: _session,
      child: ProjectScope(
        store: _project,
        child: ToneScope(
          tone: tone,
          child: PopScope(
            canPop: _dest == Dest.home,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              _go(Dest.home);
            },
            child: Material(
              color: tone.field,
              child: rail
                  ? Row(
                      children: [
                        NavRail(
                          items: navItems,
                          index: _dest.index,
                          onSelect: (i) => _go(Dest.values[i]),
                          tone: tone,
                          labels: navLabels,
                          collapsed: prefs.railCollapsed,
                          onToggle: () =>
                              prefs.setRailCollapsed(!prefs.railCollapsed),
                        ),
                        Expanded(child: stage),
                      ],
                    )
                  : Column(
                      children: [
                        Expanded(child: stage),
                        SyncNavigation(
                          items: navItems,
                          index: _dest.index,
                          onSelect: (i) => _go(Dest.values[i]),
                          labels: navLabels,
                          floating: prefs.floatingDock,
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
