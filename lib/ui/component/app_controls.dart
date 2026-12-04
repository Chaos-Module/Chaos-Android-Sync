import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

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
    final foreground = onPressed == null
        ? colors.onSurfaceVariant
        : style == AppButtonStyle.destructive
            ? colors.error
            : primary
                ? colors.onPrimary
                : colors.primary;
    final text = Theme.of(context).textTheme.labelLarge ?? const TextStyle();
    return GlassButton.custom(
      onTap: onPressed ?? () {},
      enabled: onPressed != null,
      style: switch (style) {
        AppButtonStyle.primary => GlassButtonStyle.prominent,
        AppButtonStyle.plain => GlassButtonStyle.transparent,
        _ => GlassButtonStyle.filled,
      },
      shape: const LiquidRoundedSuperellipse(borderRadius: 28),
      surfaceStyle: GlassSurfaceStyle.solid,
      color: switch (style) {
        AppButtonStyle.primary =>
          onPressed == null ? colors.surfaceContainerHigh : colors.primary,
        AppButtonStyle.destructive => colors.errorContainer,
        AppButtonStyle.plain => null,
        _ => colors.surfaceContainerHigh,
      },
      interactionScale: animationsEnabled(context) ? null : 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: style == AppButtonStyle.plain ? 10 : 17,
            vertical: 9,
          ),
          child: DefaultTextStyle.merge(
            style: text.copyWith(color: foreground),
            child: IconTheme.merge(
              data: IconThemeData(color: foreground),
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
            ),
          ),
        ),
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
          child: GlassTextField(
            controller: controller,
            focusNode: focusNode,
            enabled: enabled,
            autofocus: autofocus,
            autocorrect: autocorrect,
            enableSuggestions: enableSuggestions,
            textInputAction: textInputAction,
            inputFormatters: inputFormatters,
            minHeight: 44,
            textStyle: inputStyle?.copyWith(
                color: enabled ? colors.onSurface : colors.onSurfaceVariant),
            placeholder: decoration.hintText,
            placeholderStyle:
                inputStyle?.copyWith(color: colors.onSurfaceVariant),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            shape: const LiquidRoundedSuperellipse(borderRadius: 16),
            surfaceStyle: GlassSurfaceStyle.solid,
            color: colors.surfaceContainerHigh,
            interactionBehavior: animationsEnabled(context)
                ? GlassInteractionBehavior.full
                : GlassInteractionBehavior.none,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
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
    if (!apple) {
      return IconButton(
          onPressed: onPressed,
          tooltip: tooltip,
          icon: const Icon(Icons.close));
    }
    return Tooltip(
      message: tooltip,
      child: GlassIconButton(
        onPressed: onPressed,
        icon: const Icon(CupertinoIcons.xmark),
        iconColor: colors.onSurfaceVariant,
        iconSize: 17,
        surfaceStyle: GlassSurfaceStyle.solid,
        color: colors.surfaceContainerHigh,
      ),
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
            ? contents
            : PaperCard(
                padding: EdgeInsets.zero,
                child: contents,
              ),
      ),
    );
  }
}

Future<void> showAppInfoSheet(BuildContext context, WidgetBuilder builder) {
  if (ApplePalette.isActive(context)) {
    return GlassSheet.show<void>(
      context: context,
      builder: builder,
      settings: appGlassSettings(context, panel: true),
      padding: EdgeInsets.zero,
      isScrollable: false,
    );
  }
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
  Widget build(BuildContext context) => GlassDialog(
        title: title,
        content: content,
        settings: appGlassSettings(context, panel: true),
        actionTextStyle: Theme.of(context).textTheme.labelLarge,
        actions: [
          GlassDialogAction(
              label: '取消', onPressed: () => Navigator.of(context).pop()),
          GlassDialogAction(
            label: action,
            onPressed: onConfirm,
            isDestructive: destructive,
            isPrimary: !destructive,
          ),
        ],
      );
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
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  return showGlassConfirmationDialog<T>(
    context: context,
    title: title,
    cancelLabel: '取消',
    showCancelButton: true,
    settings: appGlassSettings(context, panel: true),
    actionTextStyle: Theme.of(context).textTheme.labelLarge,
    actions: [
      for (final item in items)
        GlassConfirmationDialogAction(
          label: item.label,
          icon: item.icon == null ? null : AppIcon(item.icon!, size: 19),
          isDestructive: item.destructive,
          dismissOnPress: false,
          onPressed: () => navigator.pop(item.value),
        ),
    ],
  );
}
