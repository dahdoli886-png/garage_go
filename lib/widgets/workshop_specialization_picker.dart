import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../models/workshop_directory.dart';

class WorkshopSpecializationPicker extends StatelessWidget {
  const WorkshopSpecializationPicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final Set<WorkshopSpecialization> selected;
  final ValueChanged<Set<WorkshopSpecialization>>? onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final specialization in WorkshopSpecialization.values)
        FilterChip(
          key: ValueKey(specialization.name),
          label: Text(context.tr(specialization.labelKey)),
          selected: selected.contains(specialization),
          onSelected: onChanged == null
              ? null
              : (checked) {
                  final next = {...selected};
                  if (checked) {
                    next.add(specialization);
                  } else {
                    next.remove(specialization);
                  }
                  onChanged!(next);
                },
        ),
    ],
  );
}

class WorkshopSpecializationLabels extends StatelessWidget {
  const WorkshopSpecializationLabels({
    super.key,
    required this.specializations,
  });
  final List<WorkshopSpecialization> specializations;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text(
      specializations.isEmpty
          ? context.tr('directory_no_specializations')
          : specializations
                .map((item) => context.tr(item.labelKey))
                .join(' • '),
      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}
