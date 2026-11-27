import 'dart:typed_data';

import 'package:chaos_bandpack/chaos/plugin_sync.dart';
import 'package:chaos_bandpack/icon/device_target.dart';
import 'package:chaos_bandpack/pack/chaos_plugin_pack.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List code([int fill = 0]) {
  final out = Uint8List(16);
  out.setAll(0, <int>[0x43, 0x58, 0x42, 0x31]);
  out[4] = 0x01;
  out[15] = fill;
  return out;
}

PluginPack pack({
  List<PluginTarget>? targets,
  Set<PluginCapability>? capabilities,
}) {
  return PluginPack(
    id: 'demo',
    name: '演示',
    versionName: '1.0.0',
    targets: targets ??
        <PluginTarget>[
          const PluginTarget(
            device: DeviceTarget.tenPro,
            firmware: '3.101.043',
            entry: 'main.cxb',
          ),
        ],
    capabilities: capabilities ?? <PluginCapability>{PluginCapability.uiPage},
    events: const <String>{},
    files: <String, Uint8List>{'main.cxb': code()},
  );
}

void main() {
  test('机型与固件都匹配时才放行', () {
    final p = pack();
    expect(PluginSync.compatibility(p, DeviceTarget.tenPro, '3.101.043'), isNull);
  });

  test('固件补丁号不同就拒绝，并说明支持范围', () {
    final reason = PluginSync.compatibility(pack(), DeviceTarget.tenPro, '3.101.044');
    expect(reason, isNotNull);
    expect(reason, contains('3.101.043'));
    expect(reason, contains('3.101.044'));
  });

  test('机型不同也拒绝', () {
    final reason = PluginSync.compatibility(pack(), DeviceTarget.ninePro, '3.101.043');
    expect(reason, isNotNull);
  });

  test('多机型段时任一匹配即可', () {
    final p = pack(targets: <PluginTarget>[
      const PluginTarget(device: DeviceTarget.tenPro, firmware: '3.101.043', entry: 'main.cxb'),
      const PluginTarget(device: DeviceTarget.ninePro, firmware: '3.1.187', entry: 'main.cxb'),
    ]);
    expect(PluginSync.compatibility(p, DeviceTarget.ninePro, '3.1.187'), isNull);
    expect(PluginSync.compatibility(p, DeviceTarget.ninePro, '3.101.043'), isNotNull);
  });

  test('错误文案不会把内部异常原样抛给用户', () {
    final text = PluginSync.readableError(const PluginPackError('手环没有完成安装'));
    expect(text, '手环没有完成安装');
    expect(text, isNot(contains('Exception')));
  });

  test('读取流有上限，超过就中止', () async {
    final big = Stream<List<int>>.fromIterable(<List<int>>[
      List<int>.filled(PluginPack.maxBytes, 0),
      <int>[1, 2, 3],
    ]);
    expect(
      () => PluginSync.readBounded(big),
      throwsA(isA<PluginPackError>()),
    );
  });

  test('读取流在限额内正常拼装', () async {
    final data = await PluginSync.readBounded(
      Stream<List<int>>.fromIterable(<List<int>>[
        <int>[1, 2],
        <int>[3, 4],
      ]),
    );
    expect(data, <int>[1, 2, 3, 4]);
  });
}
