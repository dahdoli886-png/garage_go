import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import '../theme/garage_theme.dart';
import '../models/inspection_item_model.dart';
import '../models/inspection_report_model.dart';
import '../services/inspection_service.dart';
import '../services/order_service.dart';

class InspectionReportDetailsScreen extends StatefulWidget {
  final String orderId;
  final String reportId;
  final Map<String, dynamic>? historicalOrder;

  const InspectionReportDetailsScreen({
    super.key,
    required this.orderId,
    required this.reportId,
    this.historicalOrder,
  });

  @override
  State<InspectionReportDetailsScreen> createState() =>
      _InspectionReportDetailsScreenState();
}

class _InspectionReportDetailsScreenState
    extends State<InspectionReportDetailsScreen> {
  late final Stream<({InspectionReport report, double? charges})?>
  _reportStream;

  @override
  void initState() {
    super.initState();
    _reportStream = InspectionService()
        .watchReportData(orderId: widget.orderId, reportId: widget.reportId)
        .map((data) {
          if (data == null) return null;
          final report = InspectionReport.fromMap(widget.reportId, data);
          final order = widget.historicalOrder;
          final workshopId = order?['workshopId'];
          if (order != null &&
              ((report.orderId.isNotEmpty &&
                      report.orderId != widget.orderId) ||
                  (report.workshopId.isNotEmpty &&
                      report.workshopId != workshopId))) {
            throw const FormatException('Invalid historical inspection link');
          }
          double? charges;
          if (order != null &&
              order['status'] == 'completed' &&
              workshopId is String) {
            try {
              WorkshopWorkflow.reviewedRepairs(
                order: order,
                report: data,
                orderId: widget.orderId,
                uid: workshopId,
              );
              final total = report.totalApprovedCost;
              if (total.isFinite) charges = total;
            } on WorkshopWorkflowException {
              // Legacy or incomplete reports can still show recorded decisions.
            }
          }
          return (report: report, charges: charges);
        });
  }

  Color _color(PartCondition condition) => switch (condition) {
    PartCondition.red => context.garageColors.error,
    PartCondition.orange => context.garageColors.warning,
    PartCondition.green => context.garageColors.successStrong,
  };

  String _condition(PartCondition condition) => switch (condition) {
    PartCondition.red => context.tr('workshop_history_condition_red'),
    PartCondition.orange => context.tr('workshop_history_condition_orange'),
    PartCondition.green => context.tr('workshop_history_condition_green'),
  };

  String _approval(PartApprovalStatus status) => switch (status) {
    PartApprovalStatus.pending => context.tr(
      'workshop_history_decision_pending',
    ),
    PartApprovalStatus.approved => context.tr(
      'workshop_history_decision_approved',
    ),
    PartApprovalStatus.rejected => context.tr(
      'workshop_history_decision_rejected',
    ),
    PartApprovalStatus.notRequired => context.tr(
      'workshop_history_decision_optional',
    ),
  };

  String _status(InspectionReportStatus status) => switch (status) {
    InspectionReportStatus.draft => context.tr('workshop_history_report_draft'),
    InspectionReportStatus.awaitingApproval => context.tr(
      'workshop_history_decision_pending',
    ),
    InspectionReportStatus.reviewed => context.tr(
      'workshop_history_report_reviewed',
    ),
  };

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: context.locale.languageCode == 'ar'
        ? TextDirection.rtl
        : TextDirection.ltr,
    child: Scaffold(
      backgroundColor: context.garageColors.background,
      appBar: AppBar(
        backgroundColor: context.garageColors.surface,
        foregroundColor: context.garageColors.textPrimary,
        title: Text(context.tr('workshop_history_report_title')),
      ),
      body: StreamBuilder(
        stream: _reportStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text(
                context.tr('workshop_history_report_error'),
                style: TextStyle(color: context.garageColors.error),
              ),
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final result = snapshot.data;
          if (result == null) {
            return Center(
              child: Text(
                context.tr('workshop_history_report_missing'),
                style: TextStyle(color: context.garageColors.textSecondary),
              ),
            );
          }
          final report = result.report;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _panel(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr(
                        'workshop_history_order_id',
                        args: [report.orderId],
                      ),
                    ),
                    Text(
                      context.tr(
                        'workshop_history_report_id',
                        args: [report.id],
                      ),
                    ),
                    Text(
                      context.tr(
                        'workshop_history_report_state',
                        args: [_status(report.status)],
                      ),
                    ),
                  ],
                ),
              ),
              ...report.items.map(
                (item) => _panel(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: TextStyle(
                          color: _color(item.condition),
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                        ),
                      ),
                      Text(_condition(item.condition)),
                      Text(_approval(item.approvalStatus)),
                      Text(
                        item.condition == PartCondition.green
                            ? context.tr('workshop_history_repair_info')
                            : item.approvalStatus == PartApprovalStatus.approved
                            ? context.tr('workshop_history_repair_allowed')
                            : item.approvalStatus == PartApprovalStatus.rejected
                            ? context.tr('workshop_history_repair_declined')
                            : context.tr('workshop_history_repair_pending'),
                      ),
                      if (item.notes.isNotEmpty) Text(item.notes),
                      if (item.imageUrl != null && item.imageUrl!.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Image.network(
                            item.imageUrl!,
                            height: 140,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Text(
                              context.tr('workshop_history_image_error'),
                            ),
                          ),
                        ),
                      Text(
                        context.tr(
                          'workshop_history_part_price',
                          args: [item.partPrice.toStringAsFixed(2)],
                        ),
                      ),
                      Text(
                        context.tr(
                          'workshop_history_labor',
                          args: [item.laborCost.toStringAsFixed(2)],
                        ),
                      ),
                      Text(
                        context.tr(
                          'workshop_history_item_total',
                          args: [item.totalCost.toStringAsFixed(2)],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _panel(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr(
                        'workshop_history_estimate',
                        args: [report.totalEstimatedCost.toStringAsFixed(2)],
                      ),
                    ),
                    if (widget.historicalOrder == null)
                      Text(
                        context.tr(
                          'workshop_history_approved_total',
                          args: [report.totalApprovedCost.toStringAsFixed(2)],
                        ),
                      ),
                    if (result.charges case final charges?)
                      Text(
                        context.tr(
                          'workshop_history_final_charges',
                          args: [charges.toStringAsFixed(2)],
                        ),
                      ),
                    if (report.status == InspectionReportStatus.reviewed &&
                        !report.items.any(
                          (item) =>
                              item.requiresApproval &&
                              item.approvalStatus ==
                                  PartApprovalStatus.approved,
                        ))
                      Text(context.tr('workshop_history_no_approved')),
                    Text(context.tr('workshop_history_billing_note')),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ),
  );

  Widget _panel(Widget child) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: context.garageColors.surface,
      border: Border.all(color: context.garageColors.border),
      borderRadius: BorderRadius.circular(16),
    ),
    child: DefaultTextStyle(
      style: TextStyle(color: context.garageColors.textPrimary, height: 1.7),
      child: child,
    ),
  );
}
