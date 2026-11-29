import 'package:flutter/material.dart';

import '../../pack/chaos_plugin_pack.dart';
import '../theme/tone.dart';

/// 安装前的权限确认。
///
/// 两段分开列：普通能力默认勾上（插件没有这些就是个空壳），高危能力默认
/// 不勾，必须用户主动点。高危项即使在这里勾了，手环上还会再确认一次。
class PluginGrantDialog extends StatefulWidget {
  const PluginGrantDialog({super.key, required this.pack});

  final PluginPack pack;

  @override
  State<PluginGrantDialog> createState() => _PluginGrantDialogState();
}

class _PluginGrantDialogState extends State<PluginGrantDialog> {
  late final Set<PluginCapability> _granted = <PluginCapability>{
    for (final c in widget.pack.capabilities)
      if (!c.dangerous) c,
  };

  @override
  Widget build(BuildContext context) {
    final tone = TonePalette.device(context);
    final caps = widget.pack.capabilities.toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    final normal = caps.where((c) => !c.dangerous).toList();
    final dangerous = caps.where((c) => c.dangerous).toList();

    return AlertDialog(
      backgroundColor: tone.card,
      titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            widget.pack.name,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: tone.onField),
          ),
          const SizedBox(height: 4),
          Text(
            '版本 ${widget.pack.versionName} · ${widget.pack.id}',
            style: TextStyle(fontSize: 12, color: tone.muted),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (normal.isNotEmpty) ...<Widget>[
                const _GroupLabel('普通权限'),
                for (final c in normal)
                  _CapabilityTile(
                    capability: c,
                    tone: tone,
                    checked: _granted.contains(c),
                    onChanged: (v) => setState(() {
                      if (v) {
                        _granted.add(c);
                      } else {
                        _granted.remove(c);
                      }
                    }),
                  ),
              ],
              if (dangerous.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                const _GroupLabel('高危权限'),
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 6),
                  child: Text(
                    '勾了之后手环还会再问一次。不确定就先不勾, 插件装上去也能再补。',
                    style: TextStyle(fontSize: 11.5, color: tone.muted, height: 1.45),
                  ),
                ),
                for (final c in dangerous)
                  _CapabilityTile(
                    capability: c,
                    tone: tone,
                    checked: _granted.contains(c),
                    onChanged: (v) => setState(() {
                      if (v) {
                        _granted.add(c);
                      } else {
                        _granted.remove(c);
                      }
                    }),
                  ),
              ],
              if (caps.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    widget.pack.kind == PluginKind.native
                        ? '原生插件安装到手环后由 Chaos 加载。'
                        : '这份插件没有申请任何权限。',
                    style: TextStyle(fontSize: 12.5, color: tone.muted),
                  ),
                ),
            ],
          ),
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_granted),
          child: const Text('安装'),
        ),
      ],
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final tone = TonePalette.device(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.6,
          color: tone.muted,
        ),
      ),
    );
  }
}

class _CapabilityTile extends StatelessWidget {
  const _CapabilityTile({
    required this.capability,
    required this.tone,
    required this.checked,
    required this.onChanged,
  });

  final PluginCapability capability;
  final PageTone tone;
  final bool checked;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => onChanged(!checked),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Checkbox(
              value: checked,
              onChanged: (v) => onChanged(v ?? false),
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    _title(capability),
                    style: TextStyle(
                      fontSize: 13,
                      color: tone.onField,
                      fontWeight: capability.dangerous ? FontWeight.w500 : FontWeight.w400,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    _detail(capability),
                    style: TextStyle(fontSize: 11.5, color: tone.muted, height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _title(PluginCapability c) => switch (c) {
        PluginCapability.uiPage => '添加自己的页面',
        PluginCapability.uiCard => '往首页放卡片',
        PluginCapability.chaosConfig => '保存自己的设置',
        PluginCapability.eventSubscribe => '订阅系统事件',
        PluginCapability.fsWrite => '写 /data 任意路径',
        PluginCapability.shellExec => '执行 shell 命令',
        PluginCapability.settingsWrite => '改系统设置',
        PluginCapability.capture => '截屏与录屏',
        PluginCapability.radio => '蓝牙与网络收发',
        PluginCapability.appsRead => '读取其他应用数据',
      };

  static String _detail(PluginCapability c) => switch (c) {
        PluginCapability.uiPage => '在 Chaos 里出现一个入口，点进去是它自己的页面。',
        PluginCapability.uiCard => '在 Chaos 首页显示一张可交互的卡片。',
        PluginCapability.chaosConfig => '读写它自己的配置，不会碰别人的。',
        PluginCapability.eventSubscribe => '亮屏、充电、蓝牙、电量变化时收到通知。',
        PluginCapability.fsWrite => '能改系统文件和别的应用数据。',
        PluginCapability.shellExec => '等于拿到手环的完整控制权。',
        PluginCapability.settingsWrite => '能改亮度、音量、息屏时间这类全局设置。',
        PluginCapability.capture => '能读屏幕内容，可能涉及隐私。',
        PluginCapability.radio => '能对外收发数据。',
        PluginCapability.appsRead => '能看到别人的应用清单和配置。',
      };
}
