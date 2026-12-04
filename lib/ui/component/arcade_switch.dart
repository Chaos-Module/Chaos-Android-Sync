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
    final border = value ? const Color(0xFF528A78) : const Color(0xFF736958);
    final thumb = value ? ArcadePalette.mint : const Color(0xFFB9AE97);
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
                    color: const Color(0xFF151917),
                    shape: rail.copyWith(
                      side: BorderSide(
                        color: contrast ? ArcadePalette.ivory : border,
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
                                ? ArcadePalette.mint
                                : const Color(0xFF343831),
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
                            gradient: ArcadePalette.keyFinishFor(thumb),
                            shape: rail,
                          ),
                          child: const Icon(Icons.drag_handle,
                              color: ArcadePalette.ink, size: 14),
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
