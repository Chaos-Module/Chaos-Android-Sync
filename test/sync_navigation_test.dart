import 'package:chaos_bandpack/ui/component/sync_navigation.dart';
import 'package:chaos_bandpack/ui/theme/studio_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
    theme: StudioPalette.theme(Brightness.light, highContrast: highContrast),
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduceMotion,
          highContrast: highContrast,
        ),
        child: StatefulBuilder(builder: (context, update) {
          return Scaffold(
            body: Center(
              child: SyncNavigation(
                items: _items,
                index: selected,
                labels: labels,
                onSelect: (index) => update(() {
                  changes.add(index);
                  selected = index;
                }),
              ),
            ),
          );
        }),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('实色底栏在松手后切换选中项', (tester) async {
    final changes = <int>[];
    await _show(tester, changes);
    final bar = find.byType(SyncNavigation);
    expect(tester.widget<SyncNavigation>(bar).index, 0);
    final touch = await tester.startGesture(tester.getCenter(_tab('设置')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(changes, isEmpty);
    await touch.up();
    await tester.pumpAndSettle();
    expect(changes, [2]);
    expect(tester.widget<SyncNavigation>(bar).index, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('高对比度及减少动画时底栏保留无文字语义和返回结果', (tester) async {
    final changes = <int>[];
    await _show(tester, changes,
        reduceMotion: true, highContrast: true, labels: false);
    expect(find.text('设备'), findsNothing);
    expect(find.byType(SyncNavigation), findsOneWidget);
    await tester.tap(_tab('设备'));
    await tester.pump();
    expect(changes, [3]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('文字显隐平滑收放，悬浮与固定共用已选页签', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 852);
    addTearDown(tester.view.reset);
    var labels = true;
    var floating = true;
    late StateSetter update;
    await tester.pumpWidget(MaterialApp(
      theme: StudioPalette.theme(Brightness.light),
      home: StatefulBuilder(
        builder: (context, setState) {
          update = setState;
          return Scaffold(
            bottomNavigationBar: SyncNavigation(
              items: _items,
              index: 2,
              labels: labels,
              floating: floating,
              onSelect: (_) {},
            ),
          );
        },
      ),
    ));
    final surface = find.byKey(const ValueKey('sync-navigation-surface'));
    final expandedHeight = tester.getSize(surface).height;
    final floatingWidth = tester.getSize(surface).width;
    expect(floatingWidth, lessThan(393));

    update(() => labels = false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('设备'), findsOneWidget);
    final midHeight = tester.getSize(surface).height;
    expect(midHeight, lessThan(expandedHeight));
    await tester.pumpAndSettle();
    expect(find.text('设备'), findsNothing);
    expect(_tab('设备'), findsOneWidget);
    expect(tester.getSize(surface).height, lessThan(midHeight));

    update(() {
      floating = false;
      labels = true;
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    expect(tester.getSize(surface).width, inExclusiveRange(floatingWidth, 393));
    await tester.pumpAndSettle();
    expect(tester.getSize(surface).width, 393);
    expect(tester.getSize(surface).height, expandedHeight);
    expect(tester.widget<SyncNavigation>(find.byType(SyncNavigation)).index, 2);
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
    expect(tester.widget<SyncNavigation>(find.byType(SyncNavigation)).index, 0);
  });
}
