import 'package:chaos_bandpack/ui/component/nav_capsule.dart';
import 'package:chaos_bandpack/ui/theme/apple_palette.dart';
import 'package:chaos_bandpack/ui/theme/tone.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

const _items = <NavItem>[
  (label: '首页', icon: Icons.home_outlined, activeIcon: Icons.home),
  (
    label: '商店',
    icon: Icons.shopping_bag_outlined,
    activeIcon: Icons.shopping_bag
  ),
  (label: '设置', icon: Icons.settings_outlined, activeIcon: Icons.settings),
  (label: '设备', icon: Icons.watch_outlined, activeIcon: Icons.watch),
];

Finder _tab(String label) => find.bySemanticsLabel(label).first;

Future<void> _show(
  WidgetTester tester,
  List<int> changes, {
  bool reduceMotion = false,
  bool highContrast = false,
  bool labels = true,
}) async {
  var selected = 0;
  await tester.pumpWidget(MaterialApp(
    theme: ApplePalette.theme(Brightness.light, highContrast: highContrast),
    home: MediaQuery(
      data: MediaQueryData(
          disableAnimations: reduceMotion, highContrast: highContrast),
      child: StatefulBuilder(builder: (context, update) {
        return Scaffold(
            body: Center(
                child: NavCapsule(
          items: _items,
          index: selected,
          labels: labels,
          tone: TonePalette.home(context),
          onSelect: (index) => update(() {
            changes.add(index);
            selected = index;
          }),
        )));
      }),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('库底栏在松手后更新已选页签', (tester) async {
    final changes = <int>[];
    await _show(tester, changes);
    final bar = find.byType(GlassTabBar);
    expect(tester.widget<GlassTabBar>(bar).selectedIndex, 0);
    final start = tester.getCenter(_tab('首页'));
    final end = tester.getCenter(_tab('设置'));
    final touch = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 140));
    await touch.moveBy((end - start) / 2);
    await tester.pump(const Duration(milliseconds: 30));
    await touch.moveBy((end - start) / 2);
    await tester.pump(const Duration(milliseconds: 180));
    expect(changes, isEmpty);
    await touch.up();
    await tester.pumpAndSettle();
    expect(changes, [2]);
    expect(tester.widget<GlassTabBar>(bar).selectedIndex, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('高对比度及减少动画时底栏保留无文字语义和返回结果', (tester) async {
    final changes = <int>[];
    await _show(tester, changes,
        reduceMotion: true, highContrast: true, labels: false);
    expect(find.text('设备'), findsNothing);
    expect(find.byType(GlassTabBar), findsNothing);
    expect(find.byType(PaperNavCapsule), findsOneWidget);
    await tester.tap(_tab('设备'));
    await tester.pump();
    expect(changes, [3]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('系统取消底栏手势时保留已选页签', (tester) async {
    final changes = <int>[];
    await _show(tester, changes);
    final touch = await tester.startGesture(tester.getCenter(_tab('首页')));
    await touch.moveBy(const Offset(65, 0));
    await tester.pump();
    await touch.moveBy(const Offset(95, 0));
    await tester.pump(const Duration(milliseconds: 100));
    await touch.cancel();
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
    expect(
        tester.widget<GlassTabBar>(find.byType(GlassTabBar)).selectedIndex, 0);
  });
}
