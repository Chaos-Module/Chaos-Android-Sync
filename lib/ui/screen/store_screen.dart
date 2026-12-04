import 'package:flutter/material.dart';

import '../component/app_icons.dart';
import '../component/maker_scaffold.dart';

class StoreScreen extends StatelessWidget {
  const StoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MakerScaffold(
      title: '资源商店',
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 80),
          child: Column(
            children: [
              SizedBox.square(
                dimension: 68,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: const AppIcon(AppIcons.store, size: 29),
                ),
              ),
              const SizedBox(height: 14),
              Text('暂无资源', style: theme.textTheme.titleMedium),
            ],
          ),
        ),
      ],
    );
  }
}
