import 'package:flutter/material.dart';
import '../theme/garage_theme.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:firebase_auth/firebase_auth.dart';
import '../models/inspection_item_model.dart';
import '../models/firestore_values.dart';
import '../models/inspection_report_model.dart';
import '../services/inspection_service.dart';
import '../services/order_service.dart';
import '../widgets/customer_order_timeline.dart';
import '../widgets/customer_service_review.dart';
import '../widgets/order_category_label.dart';

class OrderDetailsScreen extends StatefulWidget {
  final String orderId;

  const OrderDetailsScreen({super.key, required this.orderId});

  @override
  State<OrderDetailsScreen> createState() => _OrderDetailsScreenState();
}

class _OrderDetailsScreenState extends State<OrderDetailsScreen> {
  String get orderId => widget.orderId;
  bool _cancelling = false;

  // دوال مساعدة لحالة الطلبات
  // ─── دوال مساعدة لترجمة حالة الطلب وتحديد اللون ────────────────
  Color _getStatusColor(String status) {
    switch (status) {
      case 'pending':
        return context.garageColors.warning;
      case 'accepted':
        return context
            .garageColors
            .success; // 🚀 أضفنا حالة القبول باللون الأخضر
      case 'refused':
        return context.garageColors.error; // 🚀 أضفنا حالة الرفض باللون الأحمر
      case 'driver_assigned':
        return context.garageColors.info;
      case 'picked_up':
        return context.garageColors.info;
      case 'inspecting':
        return context.garageColors.info;
      case 'pending_approval':
        return context.garageColors.warning;
      case 'fixing':
        return context.garageColors.success;
      case 'ready':
        return context.garageColors.success;
      case 'completed':
        return context.garageColors.textSecondary;
      case 'cancelled':
        return context.garageColors.error;
      default:
        return context.garageColors.warning;
    }
  }

  String _getStatusText(String status) => context.tr(switch (status) {
    'pending' ||
    'accepted' ||
    'refused' ||
    'driver_assigned' ||
    'picked_up' ||
    'inspecting' ||
    'pending_approval' ||
    'fixing' ||
    'ready' ||
    'completed' ||
    'cancelled' => 'tracking_badge_$status',
    _ => 'workshop_history_unavailable',
  });

  // دالة لإلغاء الطلب
  Future<void> _cancelOrder() async {
    if (_cancelling) return;
    setState(() => _cancelling = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: context.garageColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Icon(Icons.warning_rounded, color: context.garageColors.error),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  context.tr('tracking_cancel_action'),
                  style: TextStyle(
                    color: context.garageColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            context.tr('tracking_cancel_prompt'),
            style: TextStyle(color: context.garageColors.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                context.tr('tracking_cancel_back'),
                style: TextStyle(color: context.garageColors.textSecondary),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: context.garageColors.errorSurface,
                foregroundColor: context.garageColors.error,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                context.tr('tracking_cancel_confirm'),
                style: TextStyle(color: context.garageColors.textPrimary),
              ),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
      await OrderService().cancelCustomerOrder(orderId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr('tracking_cancelled')),
          backgroundColor: context.garageColors.errorSurface,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is WorkshopWorkflowException
                ? error.localizedMessage
                : context.tr('tracking_cancel_failed'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: context.locale.languageCode == 'ar'
          ? TextDirection.rtl
          : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: context.garageColors.background,
        appBar: AppBar(
          title: Text(
            context.tr('tracking_order_details'),
            style: TextStyle(
              color: context.garageColors.textPrimary,
              fontWeight: FontWeight.bold,
            ),
          ),
          backgroundColor: context.garageColors.background,
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: context.garageColors.textPrimary,
            ),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        body: StreamBuilder<User?>(
          stream: FirebaseAuth.instance.authStateChanges(),
          initialData: FirebaseAuth.instance.currentUser,
          builder: (context, authSnapshot) {
            final user = authSnapshot.data;
            if (authSnapshot.hasError || user == null) {
              return Center(
                child: Text(
                  context.tr('tracking_sign_in'),
                  style: TextStyle(color: context.garageColors.textPrimary),
                ),
              );
            }
            return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              key: ValueKey('$orderId:${user.uid}'),
              stream: FirebaseFirestore.instance
                  .collection('orders')
                  .doc(orderId)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      context.tr('tracking_load_error'),
                      style: TextStyle(color: context.garageColors.textPrimary),
                    ),
                  );
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Center(
                    child: CircularProgressIndicator(
                      color: context.garageColors.warning,
                    ),
                  );
                }
                if (!snapshot.hasData || !snapshot.data!.exists) {
                  return Center(
                    child: Text(
                      context.tr('tracking_not_found'),
                      style: TextStyle(color: context.garageColors.textPrimary),
                    ),
                  );
                }

                final data = snapshot.data!.data() ?? const <String, dynamic>{};
                // Client-side display guard; Firestore Rules must enforce access too.
                if (data['customerId'] != user.uid ||
                    FirebaseAuth.instance.currentUser?.uid != user.uid) {
                  return Center(
                    child: Text(
                      context.tr('tracking_owner_only'),
                      style: TextStyle(color: context.garageColors.textPrimary),
                    ),
                  );
                }
                final reportId = firestoreDocumentId(
                  data['inspectionReportId'],
                );
                final status = firestoreString(data['status']) ?? '';
                final issueImageUrl = firestoreImageUrl(data['issueImageUrl']);
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. بطاقة الحالة العلوية
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: _getStatusColor(
                            status,
                          ).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: _getStatusColor(status),
                            width: 1.5,
                          ),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              color: _getStatusColor(status),
                              size: 40,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _getStatusText(status),
                              style: TextStyle(
                                color: _getStatusColor(status),
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 32),
                      CustomerOrderTimeline(order: data),
                      const SizedBox(height: 32),

                      // 2. تفاصيل المركبة والمشكلة
                      Text(
                        context.tr('tracking_basic_info'),
                        style: TextStyle(
                          color: context.garageColors.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: context.garageColors.surfaceRaised.withValues(
                            alpha: 0.4,
                          ),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Column(
                          children: [
                            _buildDetailRow(
                              Icons.directions_car_rounded,
                              context.tr('workshop_history_vehicle'),
                              firestoreString(data['carModel']) ??
                                  context.tr('workshop_history_unavailable'),
                            ),
                            Divider(
                              color: context.garageColors.border,
                              height: 30,
                            ),
                            // 🚀 تم تعديل الحقل من category إلى faultType
                            _buildDetailRow(
                              Icons.category_rounded,
                              context.tr('tracking_service_type'),
                              orderCategoryLabel(
                                context,
                                firestoreString(data['faultType']) ??
                                    context.tr('workshop_history_unavailable'),
                              ),
                            ),
                            Divider(
                              color: context.garageColors.border,
                              height: 30,
                            ),
                            if (data['remotePickup'] == true) ...[
                              _buildDetailRow(
                                Icons.delivery_dining_rounded,
                                context.tr('tracking_pickup_service'),
                                context.tr('tracking_pickup_location'),
                                iconColor: context.garageColors.warning,
                              ),
                              Divider(
                                color: context.garageColors.border,
                                height: 30,
                              ),
                            ],
                            // 🚀 تم تعديل الحقل من issueDescription إلى description
                            _buildDetailRow(
                              Icons.handyman_rounded,
                              context.tr('tracking_issue'),
                              firestoreString(data['description']) ??
                                  context.tr('tracking_no_description'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 32),

                      _CustomerInspectionReport(
                        key: ValueKey('$orderId:$reportId:${user.uid}'),
                        orderId: orderId,
                        decisionsAllowed: orderNeedsInspectionDecision(data),
                        reportId: reportId,
                      ),
                      const SizedBox(height: 32),

                      // 3. صورة العطل (إن وجدت)
                      if (issueImageUrl != null) ...[
                        Text(
                          context.tr('tracking_issue_photo'),
                          style: TextStyle(
                            color: context.garageColors.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 16),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: Image.network(
                            issueImageUrl,
                            width: double.infinity,
                            height: 200,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => SizedBox(
                              height: 200,
                              child: Center(
                                child: Text(
                                  context.tr('workshop_history_image_error'),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 40),
                      ],

                      if (status == 'completed')
                        CustomerServiceReview(
                          key: ValueKey(widget.orderId),
                          orderId: widget.orderId,
                          received: data['customerReceivedAt'] is Timestamp,
                          remotePickup: data['remotePickup'] == true,
                        ),
                      // 4. زر إلغاء الطلب (يظهر فقط إذا كان بانتظار القبول)
                      if (CustomerOrderCancellation.isPending(data)) ...[
                        SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: OutlinedButton.icon(
                            onPressed: _cancelling ? null : _cancelOrder,
                            icon: Icon(
                              Icons.cancel_rounded,
                              color: context.garageColors.error,
                            ),
                            label: Text(
                              context.tr('tracking_cancel_action'),
                              style: TextStyle(
                                color: context.garageColors.error,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(
                                color: context.garageColors.error,
                                width: 1.5,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  // ويدجت مساعدة لبناء صفوف التفاصيل
  Widget _buildDetailRow(
    IconData icon,
    String title,
    String value, {
    Color? iconColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          color: iconColor ?? context.garageColors.textSecondary,
          size: 20,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: context.garageColors.textSecondary,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: TextStyle(
                  color: context.garageColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CustomerInspectionReport extends StatefulWidget {
  final String orderId;
  final bool decisionsAllowed;
  final String? reportId;

  const _CustomerInspectionReport({
    super.key,
    required this.orderId,
    required this.reportId,
    required this.decisionsAllowed,
  });

  @override
  State<_CustomerInspectionReport> createState() =>
      _CustomerInspectionReportState();
}

class _CustomerInspectionReportState extends State<_CustomerInspectionReport> {
  late final Stream<InspectionReport?>? _reportStream;

  final _inspectionService = InspectionService();
  final Set<String> _savingItems = {};
  final Map<String, PartApprovalStatus> _savedDecisions = {};

  Future<void> _decide(InspectionItem item, PartApprovalStatus decision) async {
    final reportId = widget.reportId;
    if (reportId == null ||
        _savingItems.contains(item.id) ||
        _savedDecisions.containsKey(item.id)) {
      return;
    }
    setState(() => _savingItems.add(item.id));
    try {
      await _inspectionService.decideItem(
        orderId: widget.orderId,
        reportId: reportId,
        itemId: item.id,
        decision: decision,
      );
      if (!mounted) {
        return;
      }
      setState(() => _savedDecisions[item.id] = decision);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            decision == PartApprovalStatus.approved
                ? context.tr('tracking_decision_approved')
                : context.tr('tracking_decision_declined'),
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is InspectionActionException
                  ? context.tr(error.messageKey)
                  : context.tr('f3_connection_error'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _savingItems.remove(item.id));
      }
    }
  }

  Widget _decisionActions(InspectionReport report, InspectionItem item) {
    final saved = _savedDecisions[item.id];
    if (saved != null && item.approvalStatus == PartApprovalStatus.pending) {
      return _message(_approval(saved));
    }
    if (_savingItems.contains(item.id)) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 10),
            Text(
              context.tr('tracking_decision_saving'),
              style: TextStyle(color: context.garageColors.textSecondary),
            ),
          ],
        ),
      );
    }
    if (!widget.decisionsAllowed ||
        report.status != InspectionReportStatus.awaitingApproval ||
        !item.requiresApproval ||
        item.approvalStatus != PartApprovalStatus.pending) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        children: [
          FilledButton(
            onPressed: () => _decide(item, PartApprovalStatus.approved),
            style: FilledButton.styleFrom(
              backgroundColor: context.garageColors.successStrong,
              foregroundColor: context.garageColors.onAccent,
            ),
            child: Text(context.tr('tracking_decision_approve')),
          ),
          OutlinedButton(
            onPressed: () => _decide(item, PartApprovalStatus.rejected),
            style: OutlinedButton.styleFrom(
              foregroundColor: context.garageColors.error,
            ),
            child: Text(context.tr('tracking_decision_decline')),
          ),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    final reportId = widget.reportId;
    _reportStream = reportId == null
        ? null
        : InspectionService().watchReport(
            orderId: widget.orderId,
            reportId: reportId,
          );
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

  Widget _message(String message) => Text(
    message,
    style: TextStyle(color: context.garageColors.textSecondary),
  );

  Widget _card(Widget child) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: context.garageColors.surfaceRaised.withValues(alpha: 0.4),
      borderRadius: BorderRadius.circular(20),
    ),
    child: DefaultTextStyle(
      style: TextStyle(color: context.garageColors.textSecondary, height: 1.6),
      child: child,
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        context.tr('workshop_history_report_title'),
        style: TextStyle(
          color: context.garageColors.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
      ),
      const SizedBox(height: 16),
      if (_reportStream == null)
        _message(context.tr('tracking_report_not_sent'))
      else
        StreamBuilder<InspectionReport?>(
          stream: _reportStream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _message(context.tr('workshop_history_report_error'));
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Center(
                child: CircularProgressIndicator(
                  color: context.garageColors.warning,
                ),
              );
            }
            final report = snapshot.data;
            if (report == null) {
              return _message(context.tr('workshop_history_report_missing'));
            }
            if (report.orderId != widget.orderId ||
                report.id != widget.reportId) {
              return _message(context.tr('tracking_report_bad_link'));
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (report.items.isEmpty)
                  _message(context.tr('tracking_report_empty')),
                ...report.items.map(
                  (item) => _card(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          style: TextStyle(
                            color: context.garageColors.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _condition(item.condition),
                          style: TextStyle(color: _color(item.condition)),
                        ),
                        Text(
                          context.tr(
                            'workshop_history_report_state',
                            args: [
                              _approval(
                                _savedDecisions[item.id] ?? item.approvalStatus,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          context.tr(
                            'tracking_technician_notes',
                            args: [
                              item.notes.isEmpty
                                  ? context.tr('tracking_notes_empty')
                                  : item.notes,
                            ],
                          ),
                        ),
                        if (item.imageUrl != null &&
                            item.imageUrl!.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(
                              item.imageUrl!,
                              width: double.infinity,
                              height: 160,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => _message(
                                context.tr('workshop_history_image_error'),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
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
                          style: TextStyle(
                            color: context.garageColors.warning,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        _decisionActions(report, item),
                      ],
                    ),
                  ),
                ),
                _card(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr(
                          'workshop_history_estimate',
                          args: [report.totalEstimatedCost.toStringAsFixed(2)],
                        ),
                      ),
                      Text(
                        context.tr(
                          'workshop_history_approved_total',
                          args: [report.totalApprovedCost.toStringAsFixed(2)],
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
    ],
  );
}
