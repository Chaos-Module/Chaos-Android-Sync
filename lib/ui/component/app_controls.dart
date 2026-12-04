import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/arcade_palette.dart';
import '../theme/studio_palette.dart';
import '../theme/motion.dart';
import 'app_icons.dart';
import 'solid_surface.dart';
import 'paper_card.dart';

enum AppButtonStyle { primary, tinted, plain, secondary, destructive }

class AppButton extends StatelessWidget {
  const AppButton({
    required this.onPressed,
    required this.label,
    this.icon,
    this.style = AppButtonStyle.primary,
    super.key,
  });

  final VoidCallback? onPressed;
  final Widget label;
  final Widget? icon;
  final AppButtonStyle style;

  @override
  Widget build(BuildContext context) {
    final leading = icon;
    final colors = Theme.of(context).colorScheme;
    return switch (style) {
      AppButtonStyle.primary => leading == null
          ? FilledButton(onPressed: onPressed, child: label)
          : FilledButton.icon(
              onPressed: onPressed, icon: leading, label: label),
      AppButtonStyle.tinted => FilledButton.tonalIcon(
          onPressed: onPressed, icon: leading, label: label),
      AppButtonStyle.plain => leading == null
          ? TextButton(onPressed: onPressed, child: label)
          : TextButton.icon(onPressed: onPressed, icon: leading, label: label),
      AppButtonStyle.secondary => leading == null
          ? OutlinedButton(onPressed: onPressed, child: label)
          : OutlinedButton.icon(
              onPressed: onPressed, icon: leading, label: label),
      AppButtonStyle.destructive => FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: colors.errorContainer,
            foregroundColor: colors.error,
          ),
          child: label,
        ),
    };
  }
}

/// Text entry used by both the named fields in a form and the terminal input.
class AppTextField extends StatelessWidget {
  const AppTextField({
    required this.controller,
    required this.decoration,
    this.focusNode,
    this.enabled = true,
    this.autofocus = false,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.textInputAction,
    this.inputFormatters,
    this.style,
    this.onChanged,
    this.onSubmitted,
    super.key,
  });

  final TextEditingController controller;
  final InputDecoration decoration;
  final FocusNode? focusNode;
  final bool enabled;
  final bool autofocus;
  final bool autocorrect;
  final bool enableSuggestions;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final TextStyle? style;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        decoration: decoration,
        focusNode: focusNode,
        enabled: enabled,
        autofocus: autofocus,
        autocorrect: autocorrect,
        enableSuggestions: enableSuggestions,
        textInputAction: textInputAction,
        inputFormatters: inputFormatters,
        style: style,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
      );
}

class AppActivityIndicator extends StatelessWidget {
  const AppActivityIndicator({this.size = 18, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          value: animationsEnabled(context) ? null : 0.35,
        ),
      );
}

class AppCloseButton extends StatelessWidget {
  const AppCloseButton(
      {required this.onPressed, this.tooltip = '关闭', super.key});

  final VoidCallback? onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final studio = StudioPalette.isActive(context);
    final colors = Theme.of(context).colorScheme;
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      style: studio
          ? IconButton.styleFrom(
              backgroundColor: colors.surfaceContainerHigh,
              foregroundColor: colors.onSurfaceVariant,
              minimumSize: const Size.square(44),
              shape: ArcadePalette.isActive(context)
                  ? ArcadePalette.keyShape
                  : const CircleBorder(),
            )
          : null,
      icon: const AppIcon(AppIcons.close, size: 19),
    );
  }
}

class AppInfoSheet extends StatelessWidget {
  const AppInfoSheet({
    required this.title,
    required this.children,
    this.closeLabel = '关闭',
    super.key,
  });

  final String title;
  final List<Widget> children;
  final String closeLabel;

  @override
  Widget build(BuildContext context) {
    final studio = StudioPalette.isActive(context);
    final theme = Theme.of(context);
    void close() => Navigator.of(context).pop();
    final contents = Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (studio)
            Center(
              child: Container(
                width: 34,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          Row(
            children: [
              Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
              if (studio)
                AppCloseButton(
                  onPressed: close,
                  tooltip: closeLabel,
                ),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
          if (!studio)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: close, child: Text(closeLabel)),
            ),
        ],
      ),
    );
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      child: SingleChildScrollView(
        child: studio
            ? SolidSurface(
                shape: StudioPalette.sheetShape,
                child: contents,
              )
            : PaperCard(
                padding: EdgeInsets.zero,
                child: contents,
              ),
      ),
    );
  }
}

Future<void> showAppInfoSheet(BuildContext context, WidgetBuilder builder) {
  return showModalBottomSheet<void>(
    context: context,
    builder: builder,
    isScrollControlled: true,
    sheetAnimationStyle: sheetAnimationStyle(context),
    backgroundColor: Colors.transparent,
  );
}

class AppAlert extends StatelessWidget {
  const AppAlert({
    required this.title,
    required this.content,
    required this.action,
    required this.onConfirm,
    this.destructive = false,
    super.key,
  });

  final String title;
  final Widget content;
  final String action;
  final VoidCallback onConfirm;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
      backgroundColor: Colors.transparent,
      shape: ArcadePalette.isActive(context)
          ? const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(16)),
            )
          : StudioPalette.sheetShape,
      clipBehavior: Clip.antiAlias,
      child: SolidSurface(
        shape: StudioPalette.sheetShape,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 338),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: theme.textTheme.titleLarge),
                const SizedBox(height: 10),
                content,
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: AppButtonStyle.secondary,
                        label: const Text('取消', textAlign: TextAlign.center),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AppButton(
                        onPressed: onConfirm,
                        style: destructive
                            ? AppButtonStyle.destructive
                            : AppButtonStyle.primary,
                        label: Text(action, textAlign: TextAlign.center),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<bool?> showAppConfirmation({
  required BuildContext context,
  required String title,
  required String message,
  required String action,
  bool destructive = false,
}) =>
    showDialog<bool>(
      context: context,
      animationStyle: dialogAnimationStyle(context),
      builder: (dialog) {
        void close(bool value) => Navigator.of(dialog).pop(value);
        if (StudioPalette.isActive(dialog)) {
          return AppAlert(
            title: title,
            content: Text(message),
            action: action,
            onConfirm: () => close(true),
            destructive: destructive,
          );
        }
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(onPressed: () => close(false), child: const Text('取消')),
            FilledButton(onPressed: () => close(true), child: Text(action)),
          ],
        );
      },
    );

class AppActionSheetItem<T> {
  const AppActionSheetItem(this.value, this.label,
      {this.icon, this.destructive = false});

  final T value;
  final String label;
  final IconData? icon;
  final bool destructive;
}

Future<T?> showAppActionSheet<T>(
  BuildContext context, {
  required String title,
  required List<AppActionSheetItem<T>> items,
}) =>
    showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '关闭操作菜单',
      transitionDuration: animationsEnabled(context)
          ? const Duration(milliseconds: 280)
          : Duration.zero,
      barrierColor: Colors.black.withValues(alpha: 0.32),
      pageBuilder: (dialog, _, __) {
        final theme = Theme.of(dialog);
        return Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SafeArea(
              minimum: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: SingleChildScrollView(
                child: SolidSurface(
                  shape: StudioPalette.sheetShape,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 6, 12, 11),
                          child: Text(title,
                              textAlign: TextAlign.start,
                              style: theme.textTheme.titleMedium),
                        ),
                        Material(
                          color: theme.colorScheme.surfaceContainerHigh,
                          shape: StudioPalette.insetShape(
                              StudioPalette.sheetRadius, 14),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final (index, item) in items.indexed) ...[
                                if (index > 0)
                                  const Divider(
                                      height: 1, indent: 14, endIndent: 14),
                                ListTile(
                                  onTap: () =>
                                      Navigator.of(dialog).pop(item.value),
                                  leading: item.icon == null
                                      ? null
                                      : AppIcon(item.icon!, size: 20),
                                  title: Text(item.label),
                                  textColor: item.destructive
                                      ? theme.colorScheme.error
                                      : null,
                                  iconColor: item.destructive
                                      ? theme.colorScheme.error
                                      : null,
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        AppButton(
                          onPressed: () => Navigator.of(dialog).pop(),
                          style: AppButtonStyle.secondary,
                          label: const Text('取消'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (_, animation, __, child) {
        final eased = animation.drive(CurveTween(curve: Curves.easeOutCubic));
        return FadeTransition(
          opacity: eased,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.16), end: Offset.zero)
                .animate(eased),
            child: child,
          ),
        );
      },
    );
