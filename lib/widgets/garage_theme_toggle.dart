import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/garage_theme.dart';
import '../theme/garage_theme_preference.dart';

class GarageThemeToggle extends StatelessWidget {
  const GarageThemeToggle({super.key});

  @override
  Widget build(BuildContext context) {
    final preference = context.watch<GarageThemePreference?>();
    if (preference == null) return const SizedBox.shrink();
    final light = preference.mode == ThemeMode.light;
    return IconButton(
      tooltip: context.tr(light ? 'theme_switch_dark' : 'theme_switch_light'),
      icon: Icon(
        light ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
        color: context.garageColors.accent,
      ),
      onPressed: () async {
        final saved = await preference.toggle();
        if (!saved && context.mounted) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(content: Text(context.tr('theme_save_failed'))),
          );
        }
      },
    );
  }
}
