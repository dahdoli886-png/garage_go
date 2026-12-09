import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../theme/garage_theme.dart';

class AddDriverScreen extends StatelessWidget {
  const AddDriverScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.garageColors.background,
    appBar: AppBar(
      backgroundColor: context.garageColors.surface,
      foregroundColor: context.garageColors.textPrimary,
      title: Text(context.tr('workshop_driver_provisioning_title')),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              context.tr('workshop_driver_provisioning_unavailable'),
              textAlign: TextAlign.center,
              style: TextStyle(color: context.garageColors.textPrimary),
            ),
          ),
        ),
      ),
    ),
  );
}
