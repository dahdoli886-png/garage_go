import 'package:flutter/material.dart';
import '../theme/garage_theme.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;

import '../models/inspection_item_model.dart';
import '../services/inspection_service.dart';

class CreateInspectionReportScreen extends StatefulWidget {
  final String orderId;

  const CreateInspectionReportScreen({super.key, required this.orderId});

  @override
  State<CreateInspectionReportScreen> createState() =>
      _CreateInspectionReportScreenState();
}

class _CreateInspectionReportScreenState
    extends State<CreateInspectionReportScreen> {
  final List<InspectionItem> _items = [];
  final _inspectionService = InspectionService();
  bool _isSaving = false;
  bool _isAddingItem = false;
  bool _reportSaved = false;

  String _saveError(Object error) => context.tr(
    error is InspectionActionException
        ? error.messageKey
        : 'f3_connection_error',
  );

  Future<void> _saveReport() async {
    if (_isSaving || _reportSaved || _isAddingItem) {
      return;
    }
    if (_items.isEmpty || _items.length > InspectionService.maximumItems) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.tr('f3_item_limit'))));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _isSaving = true);
    try {
      await _inspectionService.createReport(
        orderId: widget.orderId,
        items: List<InspectionItem>.unmodifiable(_items),
      );
      if (!mounted) {
        return;
      }
      _reportSaved = true;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'ui_inspection_report_sent_to_the_customer'.tr(context: context),
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_saveError(error))));
      }
    } finally {
      if (mounted && !_reportSaved) {
        setState(() => _isSaving = false);
      }
    }
  }

  double get _estimatedTotal =>
      _items.fold(0.0, (total, item) => total + item.totalCost);

  String _conditionLabel(PartCondition condition) {
    switch (condition) {
      case PartCondition.red:
        return 'workshop_history_condition_red'.tr(context: context);
      case PartCondition.orange:
        return 'workshop_history_condition_orange'.tr(context: context);
      case PartCondition.green:
        return 'ui_good_condition_no_repair_needed'.tr(context: context);
    }
  }

  Future<void> _addItem() async {
    if (_isSaving || _isAddingItem || _reportSaved) {
      return;
    }
    if (_items.length >= InspectionService.maximumItems) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.tr('f3_item_limit'))));
      return;
    }
    _isAddingItem = true;
    try {
      final item = await showDialog<InspectionItem>(
        context: context,
        builder: (_) => const _InspectionItemDialog(),
      );
      if (!mounted || item == null) {
        return;
      }
      setState(() => _items.add(item));
    } finally {
      _isAddingItem = false;
    }
  }

  Color _conditionColor(PartCondition condition) {
    switch (condition) {
      case PartCondition.red:
        return context.garageColors.error;
      case PartCondition.orange:
        return context.garageColors.warning;
      case PartCondition.green:
        return context.garageColors.successStrong;
    }
  }

  Widget _itemCard(InspectionItem item) {
    final color = _conditionColor(item.condition);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.garageColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.name,
                  style: TextStyle(
                    color: context.garageColors.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                onPressed: () {
                  setState(() => _items.remove(item));
                },
                icon: Icon(
                  Icons.delete_outline,
                  color: context.garageColors.error,
                ),
              ),
            ],
          ),
          Text(_conditionLabel(item.condition), style: TextStyle(color: color)),
          if (item.notes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              item.notes,
              style: TextStyle(color: context.garageColors.textSecondary),
            ),
          ],
          if (item.imageUrl != null) ...[
            const SizedBox(height: 10),
            Image.network(
              item.imageUrl!,
              height: 120,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Text(
                'ui_could_not_display_the_image'.tr(context: context),
                style: TextStyle(color: context.garageColors.textSecondary),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            context.tr(
              'workshop_history_part_price',
              args: [item.partPrice.toStringAsFixed(2)],
            ),
            style: TextStyle(color: context.garageColors.textSecondary),
          ),
          Text(
            context.tr(
              'workshop_history_labor',
              args: [item.laborCost.toStringAsFixed(2)],
            ),
            style: TextStyle(color: context.garageColors.textSecondary),
          ),
          const SizedBox(height: 8),
          Text(
            context.tr(
              'workshop_history_item_total',
              args: [item.totalCost.toStringAsFixed(2)],
            ),
            style: TextStyle(
              color: context.garageColors.accent,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: Directionality.of(context),
      child: PopScope(
        canPop: !_isSaving,
        child: AbsorbPointer(
          absorbing: _isSaving,
          child: Scaffold(
            backgroundColor: context.garageColors.background,
            appBar: AppBar(
              backgroundColor: context.garageColors.surface,
              foregroundColor: context.garageColors.textPrimary,
              title: Text('ui_vehicle_inspection_report'.tr(context: context)),
            ),
            body: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(
                        context.tr(
                          'workshop_history_order_id',
                          args: [widget.orderId],
                        ),
                        style: TextStyle(
                          color: context.garageColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'ui_inspected_parts'.tr(context: context),
                        style: TextStyle(
                          color: context.garageColors.textPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_items.isEmpty)
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: 40),
                          child: Center(
                            child: Text(
                              'ui_no_parts_added_yet'.tr(context: context),
                              style: TextStyle(
                                color: context.garageColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ..._items.map(_itemCard),
                      OutlinedButton.icon(
                        onPressed: _addItem,
                        icon: const Icon(Icons.add),
                        label: Text('ui_add_part'.tr(context: context)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: context.garageColors.accent,
                          side: BorderSide(color: context.garageColors.accent),
                          padding: const EdgeInsets.all(14),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: context.garageColors.surface,
                    border: Border(
                      top: BorderSide(color: context.garageColors.border),
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'ui_estimated_cost'.tr(context: context),
                              style: TextStyle(
                                color: context.garageColors.textPrimary,
                              ),
                            ),
                            Text(
                              context.tr(
                                'ui_amount_jod',
                                args: [_estimatedTotal.toStringAsFixed(2)],
                              ),
                              style: TextStyle(
                                color: context.garageColors.accent,
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: _isSaving ? null : _saveReport,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: context.garageColors.accentFill,
                              foregroundColor: GarageColors.onAccent,
                              padding: const EdgeInsets.all(16),
                            ),
                            child: _isSaving
                                ? Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color:
                                              context.garageColors.textPrimary,
                                        ),
                                      ),
                                      SizedBox(width: 10),
                                      Text(
                                        'ui_saving_report'.tr(context: context),
                                      ),
                                    ],
                                  )
                                : Text(
                                    'ui_save_and_send_report'.tr(
                                      context: context,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InspectionItemDialog extends StatefulWidget {
  const _InspectionItemDialog();

  @override
  State<_InspectionItemDialog> createState() => _InspectionItemDialogState();
}

class _InspectionItemDialogState extends State<_InspectionItemDialog> {
  final nameController = TextEditingController();
  final notesController = TextEditingController();
  final imageController = TextEditingController();
  final priceController = TextEditingController();
  final laborController = TextEditingController();
  PartCondition condition = PartCondition.red;

  @override
  void dispose() {
    // The dialog owns these controllers until its TextFields are unmounted.
    nameController.dispose();
    notesController.dispose();
    imageController.dispose();
    priceController.dispose();
    laborController.dispose();
    super.dispose();
  }

  String _conditionLabel(PartCondition condition) {
    switch (condition) {
      case PartCondition.red:
        return 'workshop_history_condition_red'.tr(context: context);
      case PartCondition.orange:
        return 'workshop_history_condition_orange'.tr(context: context);
      case PartCondition.green:
        return 'ui_good_condition_no_repair_needed'.tr(context: context);
    }
  }

  InputDecoration _decoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: context.garageColors.textSecondary),
      filled: true,
      fillColor: context.garageColors.surfaceRaised,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: context.garageColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: context.garageColors.accent),
      ),
    );
  }

  bool _validImage(String value) {
    if (value.isEmpty) return true;
    final uri = Uri.tryParse(value);
    return value.length <= 2048 &&
        uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty;
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool numeric = false,
    int maxLines = 1,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: numeric
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      style: TextStyle(color: context.garageColors.textPrimary),
      decoration: _decoration(label),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: context.garageColors.surface,
      title: Text(
        'ui_add_an_inspection_part'.tr(context: context),
        style: TextStyle(color: context.garageColors.textPrimary),
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _field(nameController, 'ui_part_name'.tr(context: context)),
              const SizedBox(height: 12),
              DropdownButtonFormField<PartCondition>(
                initialValue: condition,
                dropdownColor: context.garageColors.surface,
                style: TextStyle(color: context.garageColors.textPrimary),
                decoration: _decoration(
                  'ui_part_condition'.tr(context: context),
                ),
                items: PartCondition.values.map((value) {
                  return DropdownMenuItem(
                    value: value,
                    child: Text(_conditionLabel(value)),
                  );
                }).toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() => condition = value);
                  }
                },
              ),
              const SizedBox(height: 12),
              _field(
                notesController,
                'ui_technician_notes'.tr(context: context),
                maxLines: 3,
              ),
              const SizedBox(height: 12),
              _field(
                imageController,
                'ui_image_link_optional'.tr(context: context),
              ),
              const SizedBox(height: 12),
              if (condition != PartCondition.green) ...[
                _field(
                  priceController,
                  'ui_part_price'.tr(context: context),
                  numeric: true,
                ),
                const SizedBox(height: 12),
                _field(
                  laborController,
                  'ui_labor_charge'.tr(context: context),
                  numeric: true,
                ),
              ] else
                Text(
                  'ui_parts_in_good_condition_carry_no_repair_char'.tr(
                    context: context,
                  ),
                  style: TextStyle(color: context.garageColors.textSecondary),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('ui_cancel'.tr(context: context)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: context.garageColors.accentFill,
            foregroundColor: GarageColors.onAccent,
          ),
          onPressed: () {
            final name = nameController.text.trim();
            final price = condition == PartCondition.green
                ? 0.0
                : double.tryParse(priceController.text.trim());
            final labor = condition == PartCondition.green
                ? 0.0
                : double.tryParse(laborController.text.trim());

            if (name.isEmpty ||
                price == null ||
                labor == null ||
                !price.isFinite ||
                !labor.isFinite ||
                price < 0 ||
                price > 1000000000000 ||
                labor < 0 ||
                labor > 1000000000000 ||
                name.length > 200 ||
                notesController.text.trim().length > 4000 ||
                !_validImage(imageController.text.trim())) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(context.tr('f3_invalid_item'))),
              );
              return;
            }

            final newItem = InspectionItem(
              id: DateTime.now().microsecondsSinceEpoch.toString(),
              name: name,
              condition: condition,
              imageUrl: imageController.text.trim().isEmpty
                  ? null
                  : imageController.text.trim(),
              notes: notesController.text.trim(),
              partPrice: price,
              laborCost: labor,
              approvalStatus: condition == PartCondition.green
                  ? PartApprovalStatus.notRequired
                  : PartApprovalStatus.pending,
            );

            FocusScope.of(context).unfocus();
            Navigator.pop(context, newItem);
          },
          child: Text('ui_add'.tr(context: context)),
        ),
      ],
    );
  }
}
