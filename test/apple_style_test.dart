import 'package:chaos_bandpack/chaos/file_engine.dart';
import 'package:chaos_bandpack/chaos/session.dart';
import 'package:chaos_bandpack/chaos/session_scope.dart';
import 'package:chaos_bandpack/main.dart';
import 'package:chaos_bandpack/ui/component/app_controls.dart';
import 'package:chaos_bandpack/ui/component/app_icons.dart';
import 'package:chaos_bandpack/protocol/ops.dart';
import 'package:chaos_bandpack/ui/component/nav_capsule.dart';
import 'package:chaos_bandpack/ui/component/nav_rail.dart';
import 'package:chaos_bandpack/ui/component/resizable_plugin_drawer.dart';
import 'package:chaos_bandpack/ui/component/segmented.dart';
import 'package:chaos_bandpack/ui/prefs.dart';
import 'package:chaos_bandpack/ui/screen/files_screen.dart';
import 'package:chaos_bandpack/ui/theme/apple_palette.dart';
import 'package:chaos_bandpack/ui/theme/motion.dart';
import 'package:chaos_bandpack/ui/theme/tone.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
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
      of: find.byType(NavCapsule),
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
      of: find.byType(PaperNavCapsule),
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

  testWidgets('Apple 图标与模块面板使用对应的 Cupertino 字形', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ApplePalette.theme(Brightness.light),
      home: Material(
        child: Row(
          children: [
            const AppIcon(AppIcons.refresh),
            AppCloseButton(onPressed: () {}),
          ],
        ),
      ),
    ));
    expect(find.byIcon(CupertinoIcons.arrow_clockwise), findsOneWidget);
    final close = find.byTooltip('关闭');
    expect(
        find.descendant(of: close, matching: find.byIcon(CupertinoIcons.xmark)),
        findsOneWidget);
    expect(tester.getSize(close).width, greaterThanOrEqualTo(44));
  });

  testWidgets('新安装默认使用 Apple 风格，制作页显示原生控件', (tester) async {
    final prefs = await _boot(tester);
    expect(prefs.style, ThemeStyle.apple);
    await tester.tap(find.text('字体制作'));
    await tester.pumpAndSettle();
    expect(find.byType(GlassButton), findsWidgets);
    expect(find.byType(GlassTextField), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('文件菜单可重命名，删除需二次确认', (tester) async {
    final session = _FileSession();
    addTearDown(session.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: ApplePalette.theme(Brightness.dark),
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
      of: find.byType(GlassTextField),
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
      final dialog = find.byType(GlassDialog);
      expect(dialog, findsOneWidget);
      final confirm = find.descendant(
        of: dialog,
        matching: find.text('删除'),
      );
      expect(tester.widget<GlassDialog>(dialog).actions.last.isDestructive,
          isTrue);
      await tester.tap(cancel ? find.text('取消').last : confirm);
      await tester.pumpAndSettle();
      expect(find.text('log.txt'), cancel ? findsOneWidget : findsNothing);
    }
    expect(session.engine.changes.last, '/data/chaos/log.txt');
    expect(tester.takeException(), isNull);
  });

  testWidgets('原色场设置迁入 Apple 风格，并可在设置中切换', (tester) async {
    final prefs = await _boot(tester, style: 'md3');
    expect(prefs.style, ThemeStyle.apple);
    final nav = find.byType(NavCapsule);
    expect(ApplePalette.isActive(tester.element(nav)), isTrue);
    expect(find.descendant(of: nav, matching: find.byType(GlassTabBar)),
        findsOneWidget);

    await tester.tap(_appTab('设置'));
    await tester.pumpAndSettle();
    expect(find.byType(GlassSwitch), findsWidgets);
    expect(find.byType(Segmented<ThemeStyle>), findsOneWidget);
    await tester.tap(find.text('纸片'));
    await tester.pumpAndSettle();
    expect(prefs.style, ThemeStyle.paper);
    expect(nav, findsNothing);
    final plainNav = find.byType(PaperNavCapsule);
    expect(ApplePalette.isActive(tester.element(plainNav)), isFalse);
    final stored = await SharedPreferences.getInstance();
    expect(stored.getString('theme_style'), 'paper');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Apple 页签记住滚动位置，制作页支持前缘滑动返回', (tester) async {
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
    expect(
        ModalRoute.of(tester.element(back)), isA<CupertinoPageRoute<void>>());
    expect(find.byType(GlassAppBar), findsOneWidget);
    await tester.dragFrom(const Offset(2, 295), const Offset(340, 0));
    await tester.pumpAndSettle();
    expect(find.text('选择 TTF / OTF'), findsNothing);
    expect(_appTab('首页'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Apple 模块抽屉从 60% 开启，松手后吸附到可用高度', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: ApplePalette.theme(Brightness.light),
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
    final drawer = find.byType(GlassModalSheet);
    expect(tester.widget<GlassModalSheet>(drawer).halfSize, 0.6);
    final handle = find.bySemanticsLabel('Drag handle');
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
    expect(find.byType(PaperNavCapsule), findsNothing);
    expect(find.byType(NavCapsule), findsNothing);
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
