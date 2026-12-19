import 'package:chaos_bandpack/chaos/file_engine.dart';
import 'package:chaos_bandpack/chaos/session.dart';
import 'package:chaos_bandpack/chaos/session_scope.dart';
import 'package:chaos_bandpack/main.dart';
import 'package:chaos_bandpack/ui/component/app_controls.dart';
import 'package:chaos_bandpack/ui/component/app_icons.dart';
import 'package:chaos_bandpack/ui/component/arcade_switch.dart';
import 'package:chaos_bandpack/ui/component/chaos_logo.dart';
import 'package:chaos_bandpack/ui/component/paper_card.dart';
import 'package:chaos_bandpack/protocol/ops.dart';
import 'package:chaos_bandpack/ui/component/sync_navigation.dart';
import 'package:chaos_bandpack/ui/component/nav_rail.dart';
import 'package:chaos_bandpack/ui/component/resizable_plugin_drawer.dart';
import 'package:chaos_bandpack/ui/component/segmented.dart';
import 'package:chaos_bandpack/ui/prefs.dart';
import 'package:chaos_bandpack/ui/screen/files_screen.dart';
import 'package:chaos_bandpack/ui/theme/arcade_palette.dart';
import 'package:chaos_bandpack/ui/theme/studio_palette.dart';
import 'package:chaos_bandpack/ui/theme/motion.dart';
import 'package:chaos_bandpack/ui/theme/tone.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<UiPrefs> _boot(
  WidgetTester tester, {
  String? style,
  String appearance = 'light',
  Size size = const Size(393, 852),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    if (style != null) 'theme_style': style,
    'appearance': appearance,
  });
  final prefs = await UiPrefs.load();
  await tester.pumpWidget(ChaosBandpackApp(prefs: prefs));
  await tester.pumpAndSettle();
  return prefs;
}

Finder _appTab(String label) => find
    .descendant(
      of: find.byType(SyncNavigation),
      matching: find.bySemanticsLabel(label),
    )
    .first;

class _Files extends Fake implements FileEngine {
  String? name = 'index.txt';
  final changes = <String>[];

  @override
  Future<List<CcEntry>> listAll(String path, {int limit = 16}) async => [
        if (name case final file?) CcEntry(file, false, 128, 0),
      ];

  @override
  Future<void> rename(String from, String to) async {
    changes.add('$from → $to');
    name = to.split('/').last;
  }

  @override
  Future<void> remove(String path) async {
    changes.add(path);
    name = null;
  }
}

class _FileSession extends ChaosSession {
  @override
  final _Files engine = _Files();

  @override
  bool get isReady => true;

  @override
  CcAccess get access => CcAccess(
        android: true,
        policy: CcPolicy.allow,
        authState: 0,
        mask: CcPerm.read | CcPerm.deleteRename,
        token: 0,
        granted: true,
      );
}

void main() {
  testWidgets('街机浅色设置与底栏使用浅色表面，保留黄色选中态', (tester) async {
    await _boot(tester, style: 'arcade');
    await tester.tap(_appTab('设置'));
    await tester.pumpAndSettle();
    final context = tester.element(find.text('浅色').first);
    final colors = Theme.of(context).colorScheme;
    expect(ArcadePalette.isActive(context), isTrue);
    expect(colors.primary, ArcadePalette.yellow);
    expect(ArcadePalette.rail(colors).computeLuminance(), greaterThan(0.65));
    expect(colors.onSurface.computeLuminance(), lessThan(0.1));
    for (final surface in tester.widgetList<Material>(find.byType(Material))) {
      expect(surface.color, isNot(ArcadePalette.cabinet));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('设置可以选择街机主题，深色下仍可操作制作页', (tester) async {
    final prefs = await _boot(tester);
    await tester.tap(_appTab('设置'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('街机'));
    await tester.pumpAndSettle();
    expect(prefs.style, ThemeStyle.arcade);
    final stored = await SharedPreferences.getInstance();
    expect(stored.getString('theme_style'), 'arcade');

    for (final segmented in [
      find.byType(Segmented<Appearance>),
      find.byType(Segmented<ThemeStyle>),
    ]) {
      final track =
          find.descendant(of: segmented, matching: find.byType(Material));
      expect(tester.widget<Material>(track.first).shape,
          isA<BeveledRectangleBorder>());
    }

    final dockLabel = find.text('悬浮底栏');
    final dockRow =
        find.ancestor(of: dockLabel, matching: find.byType(SettingRow));
    final dockSwitch =
        find.descendant(of: dockRow, matching: find.byType(ArcadeSwitch));
    await tester.ensureVisible(dockSwitch);
    await tester.pumpAndSettle();
    final floating = prefs.floatingDock;
    final rail = find.descendant(
        of: dockSwitch, matching: find.byType(AnimatedContainer));
    final decoration = tester.widget<AnimatedContainer>(rail.first).decoration;
    expect(
        (decoration as ShapeDecoration).shape, isA<BeveledRectangleBorder>());
    await tester.tap(dockSwitch);
    await tester.pumpAndSettle();
    expect(prefs.floatingDock, !floating);
    await tester.tap(dockLabel);
    await tester.pumpAndSettle();
    expect(prefs.floatingDock, floating);
    expect(Theme.of(tester.element(dockLabel)).textTheme.bodyMedium?.fontFamily,
        'SmileySans');

    await tester.tap(_appTab('首页'));
    await tester.pumpAndSettle();
    final masthead = find.byKey(const ValueKey('arcade-home-masthead'));
    expect(masthead, findsOneWidget);
    expect(find.descendant(of: masthead, matching: find.byType(ChaosLogo)),
        findsOneWidget);
    expect(find.text('连接手环'), findsOneWidget);
    expect(find.text('未连接'), findsOneWidget);
    expect(ArcadePalette.isActive(tester.element(masthead)), isTrue);
    prefs.setAppearance(Appearance.dark);
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(masthead)).brightness, Brightness.dark);

    await tester.tap(find.text('字体制作'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('返回'), findsOneWidget);
    expect(find.byType(TextField), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('纸片风格在窄屏大字号下保持文字层级，分段选项可操作', (tester) async {
    tester.binding.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(
        tester.binding.platformDispatcher.clearTextScaleFactorTestValue);
    final prefs =
        await _boot(tester, style: 'paper', size: const Size(320, 760));
    final homeTitle = find.text('Chaos 同步器');
    expect(tester.widget<Text>(homeTitle).style?.fontSize, 34);
    final typography = Theme.of(tester.element(homeTitle)).textTheme;
    expect(typography.bodyLarge?.fontSize, 17);
    expect(typography.bodySmall?.fontSize, 13);
    await tester.tap(find.descendant(
      of: find.byType(SyncNavigation),
      matching: find.text('设置'),
    ));
    await tester.pumpAndSettle();
    final mode = find.byType(Segmented<Appearance>);
    final dark = find.descendant(of: mode, matching: find.text('深色'));
    expect(tester.getSize(mode).height, greaterThan(44));
    await tester.ensureVisible(dark);
    await tester.tap(dark);
    await tester.pumpAndSettle();
    expect(prefs.appearance, Appearance.dark);
    expect(tester.takeException(), isNull);
  });

  testWidgets('简洁风格的刷新和关闭操作使用统一图标', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: StudioPalette.theme(Brightness.light),
      home: Material(
        child: Row(
          children: [
            const AppIcon(AppIcons.refresh),
            AppCloseButton(onPressed: () {}),
          ],
        ),
      ),
    ));
    expect(find.byIcon(AppIcons.refresh), findsOneWidget);
    final close = find.byTooltip('关闭');
    expect(find.descendant(of: close, matching: find.byIcon(AppIcons.close)),
        findsOneWidget);
    expect(tester.getSize(close).width, greaterThanOrEqualTo(44));
  });

  testWidgets('新安装默认使用简洁风格，制作页显示原生控件', (tester) async {
    final prefs = await _boot(tester);
    expect(prefs.style, ThemeStyle.studio);
    await tester.tap(find.text('字体制作'));
    await tester.pumpAndSettle();
    expect(find.byType(AppButton), findsWidgets);
    expect(find.byType(TextField), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('文件菜单可重命名，删除需二次确认', (tester) async {
    final session = _FileSession();
    addTearDown(session.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: StudioPalette.theme(Brightness.dark),
      home: Scaffold(
        body: SessionScope(session: session, child: const FilesScreen()),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('index.txt'));
    await tester.pumpAndSettle();
    expect(find.text('重命名'), findsOneWidget);
    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    final field = find.descendant(
      of: find.byType(TextField),
      matching: find.byType(EditableText),
    );
    await tester.enterText(field, 'log.txt');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('log.txt'), findsOneWidget);
    expect(session.engine.changes,
        ['/data/chaos/index.txt → /data/chaos/log.txt']);

    for (final cancel in [true, false]) {
      await tester.tap(find.byTooltip('更多'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      final dialog = find.byType(AppAlert);
      expect(dialog, findsOneWidget);
      final confirm = find.descendant(
        of: dialog,
        matching: find.text('删除'),
      );
      expect(tester.widget<AppAlert>(dialog).destructive, isTrue);
      await tester.tap(cancel ? find.text('取消').last : confirm);
      await tester.pumpAndSettle();
      expect(find.text('log.txt'), cancel ? findsOneWidget : findsNothing);
    }
    expect(session.engine.changes.last, '/data/chaos/log.txt');
    expect(tester.takeException(), isNull);
  });

  testWidgets('原色场设置迁入简洁风格，并可在设置中切换', (tester) async {
    final prefs = await _boot(tester, style: 'md3');
    expect(prefs.style, ThemeStyle.studio);
    final nav = find.byType(SyncNavigation);
    expect(StudioPalette.isActive(tester.element(nav)), isTrue);

    await tester.tap(_appTab('设置'));
    await tester.pumpAndSettle();
    expect(find.text('外观与打包默认值'), findsNothing);
    expect(find.text('液态玻璃底栏'), findsNothing);
    expect(find.byType(SyncNavigation), findsOneWidget);
    expect(find.byType(Segmented<ThemeStyle>), findsOneWidget);
    await tester.tap(find.text('纸片'));
    await tester.pumpAndSettle();
    expect(prefs.style, ThemeStyle.paper);
    final plainNav = find.byType(SyncNavigation);
    expect(StudioPalette.isActive(tester.element(plainNav)), isFalse);
    final stored = await SharedPreferences.getInstance();
    expect(stored.getString('theme_style'), 'paper');
    expect(tester.takeException(), isNull);
  });

  testWidgets('页签记住滚动位置，制作页支持系统返回', (tester) async {
    await _boot(tester, size: const Size(393, 545));
    final initial = tester.getTopLeft(find.text('字体制作'));
    await tester.drag(find.byType(ListView).first, const Offset(0, -250));
    await tester.pumpAndSettle();
    final homeList =
        tester.state<ScrollableState>(find.byType(Scrollable).first);
    final offset = homeList.position.pixels;
    expect(offset, greaterThan(40));
    await tester.tap(_appTab('设置'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 72));
    final transition = find.byKey(const ValueKey('tab-transition-settings'));
    expect(
        tester.widget<Opacity>(transition).opacity, inExclusiveRange(0.12, 1));
    await tester.pumpAndSettle();
    expect(tester.widget<Opacity>(transition).opacity, 1);
    await tester.tap(_appTab('首页'));
    await tester.pumpAndSettle();
    expect(homeList.position.pixels, closeTo(offset, 1));
    homeList.position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('字体制作')), initial);

    await tester.tap(find.text('字体制作'));
    await tester.pump();
    await tester.pumpAndSettle();
    final back = find.byTooltip('返回');
    expect(tester.getTopLeft(back).dx, 20);
    expect(ModalRoute.of(tester.element(back)), isA<PageRouteBuilder<void>>());
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('选择 TTF / OTF'), findsNothing);
    expect(_appTab('首页'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('模块抽屉从 60% 开启，松手后吸附到可用高度', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: StudioPalette.theme(Brightness.light),
      home: Builder(
          builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  enableDrag: false,
                  sheetAnimationStyle: sheetAnimationStyle(context),
                  builder: (_) => ResizablePluginDrawer(
                    canClose: true,
                    builder: (_, handle) =>
                        Column(children: [handle, const Text('模块')]),
                  ),
                ),
                child: const Text('打开'),
              )),
    ));
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    final drawer = find.byType(ResizablePluginDrawer);
    expect(tester.getSize(drawer).height, 480);
    final handle = find.bySemanticsLabel('调整抽屉高度');
    final initial = tester.getCenter(handle).dy;
    final drag = await tester.startGesture(tester.getCenter(handle));
    await drag.moveBy(const Offset(0, 120));
    await tester.pump();
    await drag.moveBy(const Offset(0, 40));
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
    expect(tester.getCenter(handle).dy, greaterThan(initial + 100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('减少动态效果时保持操作，宽屏深色使用侧栏', (tester) async {
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(
            disableAnimations: true, highContrast: true);
    addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _boot(tester, appearance: 'dark', size: const Size(1150, 780));
    expect(find.byType(SyncNavigation), findsNothing);
    final rail = find.byType(NavRail);
    expect(rail, findsOneWidget);
    final railContext = tester.element(rail);
    final theme = Theme.of(railContext);
    expect(theme.brightness, Brightness.dark);
    expect(theme.colorScheme.onSurfaceVariant, theme.colorScheme.onSurface);
    expect(animationsEnabled(railContext), isFalse);
    expect(sheetAnimationStyle(railContext), AnimationStyle.noAnimation);

    await tester.tap(find.text('图标制作'));
    await tester.pump();
    final back = find.byTooltip('返回');
    final route = ModalRoute.of(tester.element(back))! as PageRoute<void>;
    expect(route.transitionDuration, Duration.zero);
    expect(tester.takeException(), isNull);
  });

  testWidgets('在窄屏使用两倍文字尺寸时仍可切换风格', (tester) async {
    tester.binding.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(
        tester.binding.platformDispatcher.clearTextScaleFactorTestValue);
    final prefs = await _boot(tester, size: const Size(320, 760));
    await tester.tap(_appTab('设置'));
    await tester.pumpAndSettle();
    final paper = find.text('纸片');
    await tester.ensureVisible(paper);
    await tester.pumpAndSettle();
    expect(tester.getSize(paper).height, greaterThan(20));
    await tester.tap(paper);
    await tester.pumpAndSettle();
    expect(prefs.style, ThemeStyle.paper);
    expect(tester.takeException(), isNull);
  });
}
