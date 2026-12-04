import 'package:flutter/material.dart';

import '../../font/charset.dart';
import '../component/app_controls.dart';
import '../component/arcade_frame.dart';
import '../component/layout.dart';
import '../component/maker_scaffold.dart';
import '../component/segmented.dart';
import '../component/paper_card.dart';
import '../prefs.dart';
import '../theme/arcade_palette.dart';
import '../theme/tone.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final UiPrefs prefs = UiPrefsScope.of(context);

    return MakerScaffold(
      title: '设置',
      children: <Widget>[
        ..._group(
          context,
          '外观',
          ArcadePalette.mint,
          child: Column(
            children: <Widget>[
              const _SettingLabel('主题'),
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 6),
                child: Segmented<Appearance>(
                  value: prefs.appearance,
                  items: const <Appearance, String>{
                    Appearance.system: '跟随系统',
                    Appearance.light: '浅色',
                    Appearance.dark: '深色',
                  },
                  onChanged: prefs.setAppearance,
                ),
              ),
              const Divider(height: 24),
              const _SettingLabel('界面风格'),
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 6),
                child: Segmented<ThemeStyle>(
                  value: prefs.style,
                  items: const <ThemeStyle, String>{
                    ThemeStyle.paper: '纸片',
                    ThemeStyle.studio: '简洁',
                    ThemeStyle.arcade: '街机',
                  },
                  onChanged: prefs.setStyle,
                ),
              ),
              const Divider(height: 24),
              SettingToggle(
                value: prefs.navLabels,
                onChanged: prefs.setNavLabels,
                title: '导航显示文字',
              ),
              if (!Layout.isRail(context)) ...[
                const Divider(height: 1),
                SettingToggle(
                  value: prefs.floatingDock,
                  onChanged: prefs.setFloatingDock,
                  title: '悬浮底栏',
                ),
              ],
            ],
          ),
        ),
        ..._group(
          context,
          '制作',
          ArcadePalette.amber,
          child: Column(
            children: <Widget>[
              const _SettingLabel('字集档'),
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 6),
                child: Segmented<Kind>(
                  value: prefs.defaultKind,
                  items: const <Kind, String>{
                    Kind.simplified: '精简',
                    Kind.withTraditional: '含繁体',
                  },
                  onChanged: prefs.setDefaultKind,
                ),
              ),
              const Divider(height: 24),
              SettingToggle(
                value: prefs.defaultNormalize,
                onChanged: prefs.setDefaultNormalize,
                title: '归一化垂直度量',
              ),
            ],
          ),
        ),
        ..._group(
          context,
          '关于',
          ArcadePalette.coral,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
          child: SettingRow(
            title: 'Chaos 同步器',
            trailing: const Text('2.0.0'),
            onTap: () => showAppInfoSheet(
              context,
              (_) => const AppInfoSheet(
                title: 'Chaos 同步器',
                children: [
                  SettingRow(title: '兼容手环', subtitle: '小米手环 10 Pro / 9 Pro'),
                  Divider(),
                  SettingRow(title: '固件', subtitle: '3.101.043 · 3.1.187'),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _group(
    BuildContext context,
    String title,
    Color accent, {
    required Widget child,
    EdgeInsets? padding,
  }) {
    if (ArcadePalette.isActive(context)) {
      return [
        ArcadeInstrument(
          title: title,
          accent: accent,
          padding: padding ?? const EdgeInsets.fromLTRB(12, 10, 12, 8),
          child: child,
        ),
      ];
    }
    return [
      SectionLabel(title),
      PaperCard(
        padding: padding ?? const EdgeInsets.all(18),
        child: child,
      ),
    ];
  }
}

class _SettingLabel extends StatelessWidget {
  const _SettingLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );
}
