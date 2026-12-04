import 'package:flutter/material.dart';

import '../theme/arcade_palette.dart';
import '../theme/studio_palette.dart';
import '../theme/motion.dart';
import '../theme/paper_palette.dart';
import '../theme/tone.dart';
import 'app_icons.dart';
import 'solid_surface.dart';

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
    final studio = StudioPalette.isActive(context);
    final button = InkWell(
      onTap: onTap,
      child: SizedBox.square(
        dimension: 44,
        child: AppIcon(
          AppIcons.back,
          size: studio ? 19 : 22,
          color: onTap == null ? tone.muted : tone.onField,
          textDirection: Directionality.of(context),
        ),
      ),
    );
    return PressScale(
      enabled: onTap != null,
      child: Tooltip(
        message: '返回',
        child: studio
            ? SolidSurface(
                shape: ArcadePalette.isActive(context)
                    ? ArcadePalette.keyShape
                    : const CircleBorder(),
                child: button,
              )
            : Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(PaperPalette.shapeSm),
                clipBehavior: Clip.antiAlias,
                child: button,
              ),
      ),
    );
  }
}
