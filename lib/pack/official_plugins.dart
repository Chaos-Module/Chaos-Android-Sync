import 'package:flutter/services.dart';

import 'chaos_plugin_pack.dart';

enum OfficialPluginGroup {
  interaction('桌面与交互'),
  appearance('系统美化'),
  system('系统工具'),
  diagnostics('连接与诊断');

  const OfficialPluginGroup(this.label);
  final String label;
}

enum PluginEnergyUse {
  monitor('耗电关注'),
  onDemand('按需运行'),
  onEvent('按事件运行');

  const PluginEnergyUse(this.label);
  final String label;
}

class OfficialPluginProfile {
  const OfficialPluginProfile(
    this._file,
    this.group,
    this.staticBytes,
    this.energyUse,
    this.activity, {
    this.catalogLevel = 0,
  });

  final String _file;
  final OfficialPluginGroup group;
  final int staticBytes;
  final PluginEnergyUse energyUse;
  final String activity;
  final int catalogLevel;

  String get memoryLabel {
    final tier = staticBytes >= 384 * 1024
        ? '高'
        : staticBytes >= 128 * 1024
            ? '中'
            : '低';
    return '静态内存$tier · ${(staticBytes / 1024).round()} KiB';
  }
}

typedef OfficialPlugin = ({PluginPack pack, OfficialPluginProfile profile});

/// First-party plugin releases shipped with the synchronizer.
abstract final class OfficialPlugins {
  // Static bytes are the bundled ELF files' .bss + .data.
  static const _profiles = [
    OfficialPluginProfile(
        'chaos-plugin-s541launcher-1.0.1.chx',
        OfficialPluginGroup.interaction,
        558856,
        PluginEnergyUse.onDemand,
        '打开桌面时使用'),
    OfficialPluginProfile(
        'chaos-plugin-floatingball-1.0.0.chx',
        OfficialPluginGroup.interaction,
        302500,
        PluginEnergyUse.monitor,
        '开启后在亮屏期间持续运行'),
    OfficialPluginProfile(
        'chaos-plugin-blur-buffers-1.0.0.chx',
        OfficialPluginGroup.appearance,
        198356,
        PluginEnergyUse.monitor,
        '开启动态模糊时持续渲染'),
    OfficialPluginProfile(
        'chaos-plugin-cc-atlas-1.0.0.chx',
        OfficialPluginGroup.appearance,
        161564,
        PluginEnergyUse.onDemand,
        '打开控制中心时使用'),
    OfficialPluginProfile(
        'chaos-plugin-connect-log-1.0.0.chx',
        OfficialPluginGroup.diagnostics,
        69924,
        PluginEnergyUse.onEvent,
        '连接期间记录操作',
        catalogLevel: 1),
    OfficialPluginProfile('chaos-plugin-app-manager-1.0.0.chx',
        OfficialPluginGroup.system, 90836, PluginEnergyUse.onDemand, '打开管理页时使用',
        catalogLevel: 2),
    OfficialPluginProfile(
        'chaos-plugin-file-manager-1.0.0.chx',
        OfficialPluginGroup.system,
        14180,
        PluginEnergyUse.onDemand,
        '浏览或操作手环文件时使用',
        catalogLevel: 2),
    OfficialPluginProfile(
        'chaos-plugin-icon-animation-1.0.0.chx',
        OfficialPluginGroup.appearance,
        19044,
        PluginEnergyUse.monitor,
        '亮屏桌面播放图标动画时持续渲染',
        catalogLevel: 2),
    OfficialPluginProfile(
        'chaos-plugin-nsh-terminal-1.0.0.chx',
        OfficialPluginGroup.diagnostics,
        39964,
        PluginEnergyUse.onDemand,
        '终端会话开启时运行',
        catalogLevel: 2),
    OfficialPluginProfile(
        'chaos-plugin-bluetooth-pan-1.0.0.chx',
        OfficialPluginGroup.diagnostics,
        70220,
        PluginEnergyUse.monitor,
        '蓝牙联网或网页服务运行时持续通信',
        catalogLevel: 2),
    OfficialPluginProfile(
        'chaos-plugin-font-hot-1.0.0.chx',
        OfficialPluginGroup.appearance,
        7456,
        PluginEnergyUse.onDemand,
        '更换字体后刷新已经打开的界面',
        catalogLevel: 3),
  ];

  static Future<List<OfficialPlugin>> load() async {
    final plugins = <OfficialPlugin>[];
    for (final profile in _profiles) {
      final data =
          await rootBundle.load('assets/official_plugins/${profile._file}');
      final pack = PluginPack.decode(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      plugins.add((pack: pack, profile: profile));
    }
    return plugins;
  }
}
