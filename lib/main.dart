import 'package:flutter/material.dart';

import 'pack/preview_factory.dart';
import 'ui/chaos_app.dart';
import 'ui/prefs.dart';
import 'ui/theme/studio_palette.dart';
import 'ui/theme/paper_palette.dart';
import 'ui/theme/tone.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 预览块光栅化时用的字族。pubspec 把 MiSans 注册成 style 字族, 这里也交给
  // 预览工厂 —— 预览里那行中文要和手环上看到的字形一致, 不能落回系统字体。
  PreviewFactory.fontFamily = 'MiSans';
  final UiPrefs prefs = await UiPrefs.load();
  runApp(ChaosBandpackApp(prefs: prefs));
}

class ChaosBandpackApp extends StatelessWidget {
  const ChaosBandpackApp({required this.prefs, super.key});

  final UiPrefs prefs;

  @override
  Widget build(BuildContext context) {
    // 外观与风格都能在设置页改, 所以这里跟着偏好重建整棵树。
    return AnimatedBuilder(
      animation: prefs,
      builder: (BuildContext context, Widget? _) {
        final studio = prefs.style == ThemeStyle.studio;
        return UiPrefsScope(
          prefs: prefs,
          child: MaterialApp(
            title: 'Chaos 同步器',
            debugShowCheckedModeBanner: false,
            theme: studio
                ? StudioPalette.theme(Brightness.light)
                : PaperPalette.theme(Brightness.light),
            darkTheme: studio
                ? StudioPalette.theme(Brightness.dark)
                : PaperPalette.theme(Brightness.dark),
            highContrastTheme: studio
                ? StudioPalette.theme(Brightness.light, highContrast: true)
                : null,
            highContrastDarkTheme: studio
                ? StudioPalette.theme(Brightness.dark, highContrast: true)
                : null,
            themeAnimationDuration:
                (MediaQuery.maybeOf(context)?.disableAnimations ??
                        WidgetsBinding.instance.platformDispatcher
                            .accessibilityFeatures.disableAnimations)
                    ? Duration.zero
                    : const Duration(milliseconds: 160),
            themeMode: prefs.appearance.mode,
            home: const ChaosApp(),
          ),
        );
      },
    );
  }
}
