import 'dart:async';
import 'dart:convert';

import 'package:chaos_bandpack/chaos/core_module_delivery.dart';
import 'package:chaos_bandpack/ui/component/feedback_banner.dart';
import 'package:chaos_bandpack/ui/component/core_module_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final modules = CoreModuleCatalog.fromBuildReport(jsonEncode({
  'target_id': 'p67-3.101.043',
  'p2_probe': {
    'protocol': 1,
    'ap_sha256': 'a' * 64,
    'catalog': '/data/chaos/p2.catalog',
    'request': '/data/chaos/p2.request',
    'result': '/data/chaos/p2.result',
    'modules': [
      for (final id in ['file_management', 'another_module'])
        {
          'id': id,
          'artifact': 'p2-$id.ko',
          'inbox': '/data/chaos/p2-$id.ko.incoming',
          'size_bytes': 100,
          'sha256': 'b' * 64,
          'sdk_abi': 2,
        },
    ],
  },
})).modules.values.toList();

Future<void> open(WidgetTester tester, CoreModuleSheet sheet) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(400, 800);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => showModalBottomSheet<ActionFeedback>(
            context: context,
            isScrollControlled: true,
            enableDrag: false,
            builder: (_) => sheet,
          ),
          child: const Text('打开'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('打开'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('未匹配的 Cube 仍可从手环恢复，能按名称搜索并区分已安装', (tester) async {
    var restored = '';
    await open(tester, CoreModuleSheet(
      modules: const [],
      watchIds: const {'brightness', 'feature_pack'},
      names: const {'brightness': '亮度'},
      compatibleIds: const {},
      canContinue: () => true,
      status: (_) async => throw StateError('unexpected individual read'),
      batchStatus: () async => {'brightness': CoreModuleState.disabled, 'feature_pack': CoreModuleState.active},
      enable: (_, __) async => throw StateError('must not send mismatched bytes'),
      restoreCube: (id) async {
        restored = id;
        return const CoreModuleReply(CoreModuleState.active, '');
      },
      disable: (_) async => throw StateError('unexpected removal'),
    ));
    await tester.tap(find.text('可安装'));
    await tester.pumpAndSettle();
    expect(find.text('功能扩展包'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('install-brightness')));
    await tester.pumpAndSettle();
    expect(restored, 'brightness');
    expect(find.text('已安装 1 项。'), findsOneWidget);
    expect(find.text('暂无可安装模块'), findsOneWidget);
    await tester.tap(find.text('已安装'));
    await tester.pumpAndSettle();
    expect(find.text('亮度'), findsOneWidget);
    await tester.tap(find.byTooltip('搜索模块'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), '亮');
    await tester.pumpAndSettle();
    expect(find.text('亮度'), findsOneWidget);
    expect(find.text('功能扩展包'), findsNothing);
    await tester.enterText(find.byType(EditableText), 'BRIGHT');
    await tester.pumpAndSettle();
    expect(find.text('亮度'), findsOneWidget);
  });

  testWidgets('Cube 批量安装，取消移除不发请求，确认后移除并恢复安装入口', (tester) async {
    final ids = modules.map((m) => m.id).toSet();
    final installed = <String>{};
    await open(tester, CoreModuleSheet(
      modules: modules, watchIds: ids, compatibleIds: ids,
      canContinue: () => true,
      status: (_) async => throw StateError('unexpected individual read'),
      batchStatus: () async => {for (final id in ids) id: CoreModuleState.disabled},
      enable: (m, _) async {
        installed.add(m.id);
        return const CoreModuleReply(CoreModuleState.active, '');
      },
      restoreCube: (_) async => throw StateError('unexpected fallback'),
      disable: (id) async {
        installed.remove(id);
        return const CoreModuleReply(CoreModuleState.disabled, '');
      },
    ));
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
    }
    for (final id in ids) { await tap(find.byKey(ValueKey(id))); }
    await tap(find.text('安装 2 项'));
    expect(installed, ids);
    for (final id in ids) { await tap(find.byKey(ValueKey(id))); }
    await tap(find.text('移除 2 项'));
    await tap(find.text('取消'));
    expect(installed, ids);
    await tap(find.text('移除 2 项'));
    await tap(find.text('移除'));
    expect(installed, isEmpty);
    expect(find.text('已移除 2 项。'), findsOneWidget);
    expect(find.text('未安装'), findsNWidgets(2));
  });

  testWidgets('只读授权可以刷新模块状态，隐藏投递操作', (tester) async {
    var reads = 0;
    await open(tester, CoreModuleSheet(
      modules: [modules.first],
      watchIds: {'file_management', 'third_party'},
      compatibleIds: {'file_management'},
      readOnly: true,
      canContinue: () => true,
      status: (_) async => throw StateError('unexpected individual read'),
      batchStatus: () async {
        reads++;
        return {
          'file_management': CoreModuleState.active,
          'third_party': CoreModuleState.disabled,
        };
      },
      enable: (_, __) async => throw StateError('unexpected enable'),
      disable: (_) async => throw StateError('unexpected disable'),
      importModules: () async => throw StateError('unexpected import'),
    ));
    expect(find.text('模块状态'), findsOneWidget);
    expect(find.text('已启用'), findsOneWidget);
    expect(find.text('third_party'), findsOneWidget);
    expect(find.text('已停用'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(find.text('启用所选'), findsNothing);
    expect(find.text('停用所选'), findsNothing);
    expect(find.byTooltip('导入模块包'), findsNothing);
    await tester.tap(find.byTooltip('刷新模块状态'));
    await tester.pumpAndSettle();
    expect(reads, 2);
  });

  testWidgets('独立扩展包只展示状态，不发送未开放的启停命令', (tester) async {
    await open(tester, CoreModuleSheet(
      modules: const [],
      watchIds: const {'feature_pack'},
      compatibleIds: const {},
      canContinue: () => true,
      batchStatus: () async => {'feature_pack': CoreModuleState.active},
      status: (_) async => throw StateError('unexpected read'),
      enable: (_, __) async => throw StateError('unexpected enable'),
      disable: (_) async => throw StateError('unexpected disable'),
    ));
    expect(find.text('功能扩展包'), findsOneWidget);
    expect(find.text('已启用 · 由手环管理'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(find.byTooltip('读取模块诊断'), findsNothing);
  });

  testWidgets('批量读取状态，确认后移除停用的导入包', (tester) async {
    var reads = 0;
    var removed = false;
    await open(
        tester,
        CoreModuleSheet(
          modules: modules,
          watchIds: modules.map((module) => module.id).toSet(),
          compatibleIds: modules.map((module) => module.id).toSet(),
          importedIds: {'another_module'},
          canContinue: () => true,
          status: (_) async =>
              throw StateError('unexpected individual status request'),
          batchStatus: () async {
            reads++;
            return {
              for (final module in modules) module.id: CoreModuleState.disabled
            };
          },
          enable: (_, __) async => throw StateError('unexpected enable'),
          disable: (_) async =>
              const CoreModuleReply(CoreModuleState.disabled, ''),
          removeImport: (module) async {
            expect(module.id, 'another_module');
            removed = true;
          },
        ));
    expect(reads, 1);
    final viewport = tester.getRect(find.byKey(const ValueKey('module-list')));
    final close = tester.getRect(find.byTooltip('关闭'));
    expect(viewport.top - close.bottom, greaterThanOrEqualTo(12));
    for (final label in ['启用所选', '停用所选']) {
      final button = find.ancestor(of: find.text(label),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));
      expect(tester.getTopLeft(button).dy - viewport.bottom, greaterThanOrEqualTo(20));
    }
    await tester.tap(find.byTooltip('移除导入包'));
    await tester.pumpAndSettle();
    expect(removed, isFalse);
    await tester.tap(find.text('移除'));
    await tester.pumpAndSettle();
    expect(removed, isTrue);
    expect(find.byKey(const ValueKey('another_module')), findsNothing);
  });

  testWidgets('导入后的模块与官方模块进入同一批量队列', (tester) async {
    final checked = <String>[];
    final sent = <String>[];
    await open(
        tester,
        CoreModuleSheet(
          modules: [modules.first],
          watchIds: {'file_management', 'another_module'},
          compatibleIds: {'file_management'},
          canContinue: () => true,
          importModules: () async =>
              (modules: [modules[1]], problems: ['一个包未获批准。']),
          status: (id) async {
            checked.add(id);
            return const CoreModuleReply(CoreModuleState.disabled, '');
          },
          disable: (_) async => throw StateError('unexpected disable'),
          enable: (module, _) async {
            sent.add(module.id);
            return const CoreModuleReply(CoreModuleState.active, '');
          },
        ));
    await tester.tap(find.byTooltip('导入模块包'));
    await tester.pumpAndSettle();
    expect(checked, ['file_management', 'another_module', 'another_module']);
    expect(find.textContaining('一个包未获批准'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('file_management')));
    await tester.tap(find.byKey(const ValueKey('another_module')));
    await tester.pump();
    await tester.tap(find.text('启用 2 项'));
    await tester.pumpAndSettle();
    expect(sent, ['file_management', 'another_module']);
  });

  testWidgets('高度默认 60%，启用显示进度，停用重试后确认清理', (tester) async {
    final install = Completer<CoreModuleReply>();
    var attempts = 0;
    await open(
        tester,
        CoreModuleSheet(
          modules: modules,
          watchIds: {'file_management'},
          compatibleIds: {'file_management'},
          canContinue: () => true,
          status: (_) async =>
              const CoreModuleReply(CoreModuleState.disabled, ''),
          enable: (_, progress) async {
            progress((label: '正在传输', fraction: 0.5));
            return install.future;
          },
          disable: (_) async {
            final state = attempts++ == 0
                ? CoreModuleState.cleanupPending
                : CoreModuleState.disabled;
            return CoreModuleReply(state, '');
          },
        ));

    final file = find.byKey(const ValueKey('file_management'));
    final unavailable = find.byKey(const ValueKey('another_module'));
    expect(tester.getSize(find.byType(CoreModuleSheet)).height, 480);
    expect(tester.widget<CheckboxListTile>(unavailable).onChanged, isNull);

    await tester.tap(file);
    await tester.pump();
    await tester.tap(find.text('启用 1 项'));
    await tester.pump();
    final bar = find.byType(LinearProgressIndicator);
    expect(tester.widget<LinearProgressIndicator>(bar).value, 0.5);
    await tester.drag(find.bySemanticsLabel('调整抽屉高度'), const Offset(0, -120));
    await tester.pump();
    expect(
        tester.getSize(find.byType(CoreModuleSheet)).height, greaterThan(500));
    expect(tester.widget<LinearProgressIndicator>(bar).value, 0.5);

    install.complete(
        const CoreModuleReply(CoreModuleState.active, '/data\nnotes.txt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('模块诊断'));
    await tester.pumpAndSettle();
    expect(find.text('/data\nnotes.txt'), findsOneWidget);
    expect(find.text('已启用。'), findsOneWidget);

    await tester.tap(file);
    await tester.pump();
    await tester.tap(find.text('停用 1 项'));
    await tester.pumpAndSettle();
    expect(find.textContaining('仍有文件占用存储'), findsOneWidget);
    expect(find.text('模块诊断'), findsNothing);
    await tester.tap(find.text('停用 1 项'));
    await tester.pumpAndSettle();
    expect(find.text('已停用，部署文件已清理。'), findsOneWidget);
    expect(attempts, 2);
  });

  testWidgets('连接切换后中止批量队列', (tester) async {
    final first = Completer<CoreModuleReply>();
    var connected = true;
    final attempts = <String>[];
    await open(
        tester,
        CoreModuleSheet(
          modules: modules,
          watchIds: modules.map((module) => module.id).toSet(),
          compatibleIds: modules.map((module) => module.id).toSet(),
          canContinue: () => connected,
          status: (_) async =>
              const CoreModuleReply(CoreModuleState.disabled, ''),
          disable: (_) async => throw StateError('unexpected disable'),
          enable: (module, progress) {
            attempts.add(module.id);
            progress((label: '正在传输', fraction: 0.5));
            return first.future;
          },
        ));

    await tester.tap(find.byKey(const ValueKey('file_management')));
    await tester.tap(find.byKey(const ValueKey('another_module')));
    await tester.pump();
    await tester.tap(find.text('启用 2 项'));
    await tester.pump();
    connected = false;
    first.complete(const CoreModuleReply(CoreModuleState.active, ''));
    await tester.pumpAndSettle();
    expect(attempts, ['file_management']);
    expect(find.textContaining('连接已断开'), findsOneWidget);
  });

  testWidgets('手机没有匹配的包时仍能诊断和停用手环模块', (tester) async {
    final stopped = <String>[];
    await open(
      tester,
      CoreModuleSheet(
        modules: [modules.first],
        watchIds: {'file_management', 'cube_sample', 'hello_world'},
        compatibleIds: const {},
        canContinue: () => true,
        batchStatus: () async => {
          'file_management': CoreModuleState.inactiveWithFiles,
          'cube_sample': CoreModuleState.active,
          'hello_world': CoreModuleState.disabled,
        },
        status: (id) async {
          expect(id, 'cube_sample');
          return const CoreModuleReply(CoreModuleState.active, 'cube ready');
        },
        enable: (_, __) async => throw StateError('unexpected upload'),
        disable: (id) async {
          stopped.add(id);
          return const CoreModuleReply(CoreModuleState.disabled, '');
        },
      ),
    );

    expect(find.byKey(const ValueKey('hello_world')), findsNothing);
    expect(find.textContaining('手机没有匹配的模块包'), findsNWidgets(2));
    await tester.tap(find.byTooltip('读取模块诊断'));
    await tester.pumpAndSettle();
    expect(find.text('模块诊断'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('file_management')));
    await tester.tap(find.byKey(const ValueKey('cube_sample')));
    await tester.pump();
    final enable = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '启用所选'),
    );
    expect(enable.onPressed, isNull);
    await tester.tap(find.text('停用 2 项'));
    await tester.pumpAndSettle();
    expect(stopped, ['file_management', 'cube_sample']);
    expect(find.byKey(const ValueKey('cube_sample')), findsNothing);
    expect(find.text('已停用 2 项。'), findsOneWidget);
  });
}
