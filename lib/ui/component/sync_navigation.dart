import 'package:flutter/material.dart';

import '../theme/motion.dart';
import 'app_icons.dart';
import 'layout.dart';

typedef NavItem = ({String label, IconData icon, IconData activeIcon});

class SyncNavigation extends StatelessWidget {
  const SyncNavigation({
    required this.items,
    required this.index,
    required this.onSelect,
    this.labels = true,
    super.key,
  });

  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onSelect;
  final bool labels;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainer,
      shape: Border(top: BorderSide(color: colors.outlineVariant)),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Layout.maxNav),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (i, item) in items.indexed)
                    Expanded(
                      child: _NavTab(
                        item: item,
                        selected: i == index,
                        labels: labels,
                        onTap: () => onSelect(i),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  const _NavTab({
    required this.item,
    required this.selected,
    required this.labels,
    required this.onTap,
  });

  final NavItem item;
  final bool selected;
  final bool labels;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final duration = animationsEnabled(context)
        ? const Duration(milliseconds: 230)
        : Duration.zero;
    return Semantics(
      label: item.label,
      selected: selected,
      button: true,
      onTap: onTap,
      child: ExcludeSemantics(
        child: Tooltip(
          message: item.label,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(18),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedContainer(
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    width: selected ? 52 : 42,
                    height: 33,
                    decoration: BoxDecoration(
                      color:
                          selected ? colors.primary : colors.surfaceContainer,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: TweenAnimationBuilder<Color?>(
                      duration: duration,
                      tween: ColorTween(
                          end: selected
                              ? colors.onPrimary
                              : colors.onSurfaceVariant),
                      builder: (context, color, _) => AppIcon(
                        selected ? item.activeIcon : item.icon,
                        color: color,
                        size: 22,
                      ),
                    ),
                  ),
                  if (labels)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(2, 4, 2, 1),
                      child: Text(
                        item.label,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: selected
                              ? colors.onSurface
                              : colors.onSurfaceVariant,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
