import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../models/workshop_directory.dart';
import '../theme/garage_theme.dart';

class WorkshopRatingLabel extends StatelessWidget {
  const WorkshopRatingLabel({super.key, required this.workshop});

  final WorkshopDirectoryEntry workshop;

  @override
  Widget build(BuildContext context) {
    final average = workshop.averageRating;
    final count = workshop.reviewCount;
    final locale = context.locale.languageCode;
    final label = average == null || count == null
        ? context.tr(
            count == 0 ? 'review_no_reviews' : 'review_summary_unavailable',
          )
        : context.tr(
            'review_summary',
            args: [
              NumberFormat('0.0', locale).format(average),
              NumberFormat.decimalPattern(locale).format(count),
            ],
          );
    return Text(
      label,
      style: TextStyle(
        color: average == null
            ? context.garageColors.textSecondary
            : context.garageColors.accentLight,
      ),
    );
  }
}
