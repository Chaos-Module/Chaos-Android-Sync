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

final _lens = find.byKey(const ValueKey('dock-selection-lens'));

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
  testWidgets('玻璃透镜按下浮起、跟随横拖、松手再选中页签', (tester) async {
    final changes = <int>[];
    await _show(tester, changes);
    final dock = tester.getRect(find.byType(NavCapsule));
    final initial = tester.getRect(_lens);
    expect(dock.width, inInclusiveRange(344.0, 360.0));
    expect(find.byType(AdaptiveGlass), findsOneWidget);

    final touch = await tester.startGesture(initial.center);
    await tester.pump(const Duration(milliseconds: 130));
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.getRect(_lens).height, greaterThan(initial.height + 6));
    expect(tester.getCenter(_lens).dy, lessThan(initial.center.dy));
    expect(find.byType(AdaptiveGlass), findsNWidgets(2));
    expect(changes, isEmpty);

    final slot =
        tester.getCenter(find.bySemanticsLabel('商店')).dx - initial.center.dx;
    await touch.moveBy(Offset(slot * 2, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(
        tester.getCenter(_lens).dx, closeTo(initial.center.dx + slot * 2, 2));
    expect(changes, isEmpty);

    await touch.up();
    await tester.pumpAndSettle();
    expect(changes, [2]);
    expect(
        tester.getCenter(_lens).dx, closeTo(initial.center.dx + slot * 2, 1));
    expect(tester.getSize(_lens).height, initial.height);
    expect(find.byType(AdaptiveGlass), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('高对比度和减少动态效果时仍可通过语义选中页签', (tester) async {
    final changes = <int>[];
    await _show(tester, changes,
        reduceMotion: true, highContrast: true, labels: false);
    final initial = tester.getRect(_lens);
    final device = find.bySemanticsLabel('设备');
    expect(find.text('设备'), findsNothing);
    expect(find.byType(AdaptiveGlass), findsNothing);
    await tester.tap(device);
    await tester.pump();
    expect(changes, [3]);
    expect(tester.getCenter(_lens).dx, closeTo(tester.getCenter(device).dx, 1));
    expect(tester.getRect(_lens).height, initial.height);
    expect(tester.takeException(), isNull);
  });

  testWidgets('系统取消拖动后回到当前页签', (tester) async {
    final changes = <int>[];
    await _show(tester, changes);
    final initial = tester.getCenter(_lens);
    final touch = await tester.startGesture(initial);
    await touch.moveBy(const Offset(146, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.getCenter(_lens).dx, greaterThan(initial.dx + 100));
    await touch.cancel();
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
    expect(tester.getCenter(_lens).dx, closeTo(initial.dx, 1));
  });
}
