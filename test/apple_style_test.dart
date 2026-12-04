import 'package:chaos_bandpack/main.dart';
import 'package:chaos_bandpack/ui/component/nav_capsule.dart';
import 'package:chaos_bandpack/ui/component/nav_rail.dart';
import 'package:chaos_bandpack/ui/component/resizable_plugin_drawer.dart';
import 'package:chaos_bandpack/ui/prefs.dart';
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
  String style = 'apple',
  String appearance = 'light',
  Size size = const Size(393, 852),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    'theme_style': style,
    'appearance': appearance,
  });
  final prefs = await UiPrefs.load();
  await tester.pumpWidget(ChaosBandpackApp(prefs: prefs));
  await tester.pumpAndSettle();
  return prefs;
}

Finder _appTab(String label) => find.descendant(
      of: find.byType(NavCapsule),
      matching: find.text(label),
    );

void main() {
  testWidgets('原色场设置迁入 Apple 风格，并可在设置中切换', (tester) async {
    final prefs = await _boot(tester, style: 'md3');
    expect(prefs.style, ThemeStyle.apple);
    final nav = find.byType(NavCapsule);
    expect(ApplePalette.isActive(tester.element(nav)), isTrue);
    expect(find.descendant(of: nav, matching: find.byType(AdaptiveGlass)),
        findsOneWidget);

    await tester.tap(_appTab('设置'));
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoSwitch), findsWidgets);
    expect(find.byType(CupertinoSlidingSegmentedControl<ThemeStyle>),
        findsOneWidget);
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
    await tester.pumpAndSettle();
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
    expect(
        ModalRoute.of(tester.element(back)), isA<CupertinoPageRoute<void>>());
    expect(find.byType(SliverAppBar), findsOneWidget);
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
    final drawer = find.byType(ResizablePluginDrawer);
    expect(tester.getSize(drawer).height, 480);
    final handle = find.bySemanticsLabel('调整抽屉高度');
    final drag = await tester.startGesture(tester.getCenter(handle));
    await drag.moveBy(const Offset(0, 120));
    await tester.pump();
    await drag.moveBy(const Offset(0, 40));
    await tester.pump();
    expect(tester.getSize(drawer).height, lessThan(440));
    await drag.up();
    await tester.pumpAndSettle();
    expect(tester.getSize(drawer).height, closeTo(320, 1));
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
