import 'package:flutter/material.dart';

import '../theme/arcade_palette.dart';
import '../theme/motion.dart';

/// An inset slide switch used by the arcade theme.
class ArcadeSwitch extends StatelessWidget {
  const ArcadeSwitch({
    required this.value,
    required this.onChanged,
    super.key,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    final VoidCallback? toggle = change == null ? null : () => change(!value);
    final duration = animationsEnabled(context)
        ? const Duration(milliseconds: 220)
        : Duration.zero;
    final colors = Theme.of(context).colorScheme;
    final light = colors.brightness == Brightness.light;
    final border = light
        ? (value ? const Color(0xFF8C7820) : colors.outlineVariant)
        : (value ? ArcadePalette.yellow : const Color(0xFF676975));
    final thumb = value
        ? ArcadePalette.yellow
        : light
            ? colors.surfaceContainer
            : const Color(0xFFA9ABB6);
    const rail = ArcadePalette.keyShape;
    final contrast = MediaQuery.highContrastOf(context);
    return Semantics(
      toggled: value,
      enabled: toggle != null,
      onTap: toggle,
      child: ExcludeSemantics(
        child: InkWell(
          customBorder: rail,
          onTap: toggle,
          child: SizedBox(
            width: 66,
            height: 48,
            child: Center(
              child: AnimatedOpacity(
                duration: duration,
                opacity: toggle == null ? 0.48 : 1,
                child: AnimatedContainer(
                  duration: duration,
                  width: 62,
                  height: 26,
                  padding: const EdgeInsets.all(3),
                  decoration: ShapeDecoration(
                    color: light
                        ? (value
                            ? colors.primaryContainer
                            : colors.surfaceContainerHigh)
                        : const Color(0xFF16171B),
                    shape: rail.copyWith(
                      side: BorderSide(
                        color: contrast ? colors.onSurface : border,
                      ),
                    ),
                  ),
                  child: Stack(
                    children: [
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(start: 6),
                          child: AnimatedContainer(
                            width: 15,
                            height: 3,
                            duration: duration,
                            color: value
                                ? (light
                                    ? ArcadePalette.ink
                                    : ArcadePalette.yellow)
                                : const Color(0xFF3A3C46),
                          ),
                        ),
                      ),
                      AnimatedAlign(
                        alignment: value
                            ? AlignmentDirectional.centerEnd
                            : AlignmentDirectional.centerStart,
                        duration: duration,
                        curve: Curves.easeOutCubic,
                        child: Container(
                          width: 30,
                          height: double.infinity,
                          decoration: ShapeDecoration(
                            color: thumb,
                            shape: ArcadePalette.keyShape,
                          ),
                          child: Icon(
                            value ? Icons.check : Icons.remove,
                            color: ArcadePalette.ink,
                            size: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
