import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../theme/apple_palette.dart';
import '../theme/motion.dart';
import '../theme/paper_palette.dart';
import '../theme/tone.dart';
import 'app_icons.dart';
import 'glass_surface.dart';

/// 二级页左上角的返回。
///
/// 二级页没有底栏, 退回上一层的唯一出口就是这里, 所以热区按 44dp 给,
/// 不把 22dp 的图标本身当热区。
class BackChevron extends StatelessWidget {
  const BackChevron({required this.onTap, super.key});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final PageTone tone = ToneScope.of(context);
    final apple = ApplePalette.isActive(context);
    if (apple) {
      return Tooltip(
        message: '返回',
        child: GlassIconButton(
          onPressed: onTap,
          icon: const Icon(CupertinoIcons.chevron_back),
          iconSize: 19,
          iconColor: onTap == null ? tone.muted : tone.onField,
          settings: appGlassSettings(context),
          useOwnLayer: true,
        ),
      );
    }
    final button = InkWell(
      onTap: onTap,
      child: SizedBox.square(
        dimension: 44,
        child: AppIcon(
          AppIcons.back,
          size: apple ? 19 : 22,
          color: onTap == null ? tone.muted : tone.onField,
          textDirection: Directionality.of(context),
        ),
      ),
    );
    return PressScale(
      enabled: onTap != null,
      child: Tooltip(
        message: '返回',
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(PaperPalette.shapeSm),
          clipBehavior: Clip.antiAlias,
          child: button,
        ),
      ),
    );
  }
}
