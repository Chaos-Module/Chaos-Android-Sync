import 'package:flutter/material.dart';

import '../theme/arcade_palette.dart';
import '../theme/studio_palette.dart';
import '../theme/paper_palette.dart';
import 'app_icons.dart';

enum FeedbackKind { success, info, warning, error }

class ActionFeedback {
  const ActionFeedback(this.message, this.kind);
  const ActionFeedback.success(String message)
      : this(message, FeedbackKind.success);
  const ActionFeedback.info(String message) : this(message, FeedbackKind.info);
  const ActionFeedback.warning(String message)
      : this(message, FeedbackKind.warning);
  const ActionFeedback.error(String message)
      : this(message, FeedbackKind.error);

  final String message;
  final FeedbackKind kind;
}

class FeedbackBanner extends StatelessWidget {
  const FeedbackBanner(this.feedback, {super.key});

  final ActionFeedback feedback;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (icon, background, foreground) = switch (feedback.kind) {
      FeedbackKind.success => (
          AppIcons.ok,
          colors.secondaryContainer,
          colors.onSecondaryContainer
        ),
      FeedbackKind.info => (
          AppIcons.info,
          colors.primaryContainer,
          colors.onPrimaryContainer
        ),
      FeedbackKind.warning => theme.brightness == Brightness.dark
          ? (AppIcons.warn, const Color(0xFF4D390F), const Color(0xFFFFE2A6))
          : (AppIcons.warn, const Color(0xFFFFEFCD), const Color(0xFF573C00)),
      FeedbackKind.error => (
          AppIcons.error,
          colors.errorContainer,
          colors.onErrorContainer
        ),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: ShapeDecoration(
          color: background,
          shape: ArcadePalette.isActive(context)
              ? ArcadePalette.keyShape
              : StudioPalette.isActive(context)
                  ? StudioPalette.insetShape(StudioPalette.groupRadius, 8)
                  : const RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(
                          Radius.circular(PaperPalette.shapeMd)),
                    ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppIcon(icon, color: foreground, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                feedback.message,
                style: theme.textTheme.bodyMedium?.copyWith(color: foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
