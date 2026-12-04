import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/apple_palette.dart';
import '../theme/motion.dart';
import 'app_icons.dart';
import 'glass_surface.dart';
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
    if (!ApplePalette.isActive(context)) {
      return switch (style) {
        AppButtonStyle.primary => leading == null
            ? FilledButton(onPressed: onPressed, child: label)
            : FilledButton.icon(
                onPressed: onPressed, icon: leading, label: label),
        AppButtonStyle.tinted => FilledButton.tonalIcon(
            onPressed: onPressed, icon: leading, label: label),
        AppButtonStyle.plain => leading == null
            ? TextButton(onPressed: onPressed, child: label)
            : TextButton.icon(
                onPressed: onPressed, icon: leading, label: label),
        AppButtonStyle.secondary => leading == null
            ? OutlinedButton(onPressed: onPressed, child: label)
            : OutlinedButton.icon(
                onPressed: onPressed, icon: leading, label: label),
        AppButtonStyle.destructive =>
          TextButton(onPressed: onPressed, child: label),
      };
    }
    final colors = Theme.of(context).colorScheme;
    final primary = style == AppButtonStyle.primary;
    return CupertinoButton(
      onPressed: onPressed,
      minimumSize: const Size(44, 44),
      padding: EdgeInsets.symmetric(
        horizontal: style == AppButtonStyle.plain ? 10 : 17,
        vertical: 9,
      ),
      borderRadius: BorderRadius.circular(999),
      color: switch (style) {
        AppButtonStyle.primary => colors.primary,
        AppButtonStyle.plain => null,
        AppButtonStyle.destructive => colors.errorContainer,
        _ => colors.surfaceContainerHigh,
      },
      disabledColor: colors.surfaceContainerHigh,
      foregroundColor: onPressed == null
          ? colors.onSurfaceVariant
          : style == AppButtonStyle.destructive
              ? colors.error
              : primary
                  ? colors.onPrimary
                  : colors.primary,
      child: leading == null
          ? label
          : Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                leading,
                const SizedBox(width: 7),
                Flexible(child: label),
              ],
            ),
    );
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
  Widget build(BuildContext context) {
    if (!ApplePalette.isActive(context)) {
      return TextField(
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

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final label = decoration.labelText;
    final detail = decoration.errorText ?? decoration.helperText;
    final counter = decoration.counterText;
    final hasError = decoration.errorText != null;
    final inputStyle = theme.textTheme.bodyLarge?.merge(style);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: ExcludeSemantics(
                child: Text(label, style: theme.textTheme.labelLarge)),
          ),
        Semantics(
          label: label,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: colors.surfaceContainerHigh,
                shape: ApplePalette.insetShape(ApplePalette.groupRadius, 12,
                        minimum: 16)
                    .copyWith(
                        side: hasError
                            ? BorderSide(color: colors.error)
                            : BorderSide.none),
              ),
              child: CupertinoTextField(
                controller: controller,
                focusNode: focusNode,
                enabled: enabled,
                autofocus: autofocus,
                autocorrect: autocorrect,
                enableSuggestions: enableSuggestions,
                textInputAction: textInputAction,
                inputFormatters: inputFormatters,
                cursorColor: colors.primary,
                style: inputStyle?.copyWith(
                    color:
                        enabled ? colors.onSurface : colors.onSurfaceVariant),
                placeholder: decoration.hintText,
                placeholderStyle:
                    inputStyle?.copyWith(color: colors.onSurfaceVariant),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: null,
                onChanged: onChanged,
                onSubmitted: onSubmitted,
              ),
            ),
          ),
        ),
        if (detail != null || counter != null)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Wrap(
              spacing: 10,
              runSpacing: 2,
              children: [
                if (detail != null)
                  Semantics(
                    liveRegion: hasError,
                    child: Text(detail,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color:
                              hasError ? colors.error : colors.onSurfaceVariant,
                        )),
                  ),
                if (counter != null)
                  Text(counter, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
      ],
    );
  }
}

class AppActivityIndicator extends StatelessWidget {
  const AppActivityIndicator({this.size = 18, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: ApplePalette.isActive(context)
            ? Center(
                child: CupertinoActivityIndicator(
                radius: size / 2 - 1,
                animating: animationsEnabled(context),
              ))
            : const CircularProgressIndicator(strokeWidth: 2),
      );
}

class AppCloseButton extends StatelessWidget {
  const AppCloseButton(
      {required this.onPressed, this.tooltip = '关闭', super.key});

  final VoidCallback? onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final apple = ApplePalette.isActive(context);
    final colors = Theme.of(context).colorScheme;
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      style: apple
          ? IconButton.styleFrom(
              backgroundColor: colors.surfaceContainerHigh,
              foregroundColor: colors.onSurfaceVariant,
              minimumSize: const Size.square(44),
              shape: const CircleBorder(),
            )
          : null,
      icon: apple
          ? const Icon(CupertinoIcons.xmark, size: 17)
          : const Icon(Icons.close),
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
    final apple = ApplePalette.isActive(context);
    final theme = Theme.of(context);
    void close() => Navigator.of(context).pop();
    final contents = Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (apple)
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
              if (apple)
                AppCloseButton(
                  onPressed: close,
                  tooltip: closeLabel,
                ),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
          if (!apple)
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
        child: apple
            ? GlassSurface(
                shape: ApplePalette.sheetShape,
                panel: true,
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
      shape: ApplePalette.sheetShape,
      clipBehavior: Clip.antiAlias,
      child: GlassSurface(
        shape: ApplePalette.sheetShape,
        panel: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 338),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge),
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
        if (ApplePalette.isActive(dialog)) {
          return AppAlert(
            title: title,
            content: Text(message, textAlign: TextAlign.center),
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
                child: GlassSurface(
                  shape: ApplePalette.sheetShape,
                  panel: true,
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
                          color: theme.colorScheme.surfaceContainerHigh
                              .withValues(alpha: 0.83),
                          shape: ApplePalette.insetShape(
                              ApplePalette.sheetRadius, 14),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final (index, item) in items.indexed) ...[
                                if (index > 0)
                                  const Divider(
                                      height: 1, indent: 14, endIndent: 14),
                                CupertinoButton(
                                  onPressed: () =>
                                      Navigator.of(dialog).pop(item.value),
                                  minimumSize: const Size(44, 50),
                                  foregroundColor: item.destructive
                                      ? theme.colorScheme.error
                                      : theme.colorScheme.onSurface,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 15, vertical: 10),
                                  child: Row(children: [
                                    if (item.icon case final icon?) ...[
                                      AppIcon(icon, size: 20),
                                      const SizedBox(width: 12),
                                    ],
                                    Expanded(child: Text(item.label)),
                                  ]),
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
