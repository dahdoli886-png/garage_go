import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../models/firestore_values.dart';
import '../theme/garage_theme.dart';

bool orderNeedsInspectionDecision(Map<String, dynamic> order) =>
    const ['inspecting', 'pending_approval'].contains(order['status']) &&
    order['inspectionStatus'] == 'awaitingApproval' &&
    firestoreDocumentId(order['inspectionReportId']) != null;

class CustomerOrderTimeline extends StatelessWidget {
  const CustomerOrderTimeline({super.key, required this.order});

  final Map<String, dynamic> order;

  @override
  Widget build(BuildContext context) {
    final status = order['status'];
    final pickup = order['pickupStatus'];
    final remote = order['remotePickup'] == true;
    final pickupRejected =
        remote &&
        (pickup == 'rejected' || order['pickupDecision'] == 'rejected');
    final cancelled = status == 'cancelled';
    final refused = status == 'refused';
    final stopped = cancelled || refused || pickupRejected;
    final pickupProgress = !remote
        ? 0
        : pickupRejected
        ? 4
        : switch (pickup) {
            'assigned' => 1,
            'arrived' => 2,
            'awaitingWorkshopApproval' => 3,
            'approved' => 4,
            'delivered' => 5,
            null when status == 'driver_assigned' || status == 'picked_up' => 1,
            _ => 0,
          };
    final dateFormat = DateFormat.yMMMd(context.locale.toString()).add_jm();
    final rows = <Widget>[];

    void stage(
      String key, {
      String? timeField,
      String? detailKey,
      IconData icon = Icons.check_circle_outline_rounded,
      Color? color,
    }) {
      final time = timeField == null ? null : order[timeField];
      rows.add(
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          minLeadingWidth: 24,
          leading: Icon(
            icon,
            color: color ?? context.garageColors.textSecondary,
          ),
          title: Text(context.tr(key)),
          subtitle: detailKey == null && time is! Timestamp
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (detailKey != null) Text(context.tr(detailKey)),
                    if (time is Timestamp)
                      Text(dateFormat.format(time.toDate())),
                  ],
                ),
        ),
      );
    }

    stage('tracking_submitted', timeField: 'createdAt');
    if (status == 'pending' && !stopped) {
      stage('tracking_awaiting_workshop', icon: Icons.schedule_rounded);
    }
    if (!stopped &&
        const [
          'accepted',
          'driver_assigned',
          'picked_up',
          'inspecting',
          'pending_approval',
          'fixing',
          'ready',
          'completed',
        ].contains(status)) {
      stage('tracking_accepted');
    }

    if (remote) {
      if (!stopped &&
          pickupProgress == 0 &&
          (pickup == 'awaitingDriver' ||
              (pickup == null && status == 'accepted'))) {
        stage('workshop_pickup_awaiting_driver', icon: Icons.schedule_rounded);
      }
      if (pickupProgress >= 1) {
        stage('workshop_pickup_driver_assigned', timeField: 'pickupAssignedAt');
      }
      if (pickupProgress >= 2) {
        stage('pickup_driver_arrived', timeField: 'pickupArrivedAt');
      }
      if (pickupProgress >= 3) {
        stage(
          'tracking_condition_verified',
          timeField: 'pickupVerifiedAt',
          detailKey: switch (order['pickupCondition']) {
            'matching' => 'pickup_condition_matching',
            'nonMatching' => 'pickup_condition_non_matching',
            _ => null,
          },
        );
      }
      if (pickupProgress == 3 && !stopped) {
        stage(
          'tracking_awaiting_pickup_decision',
          icon: Icons.schedule_rounded,
        );
      }
      if (pickupProgress >= 4 && !pickupRejected) {
        stage('pickup_approved', timeField: 'pickupDecisionAt');
      }
      if (pickupProgress == 5) {
        stage('workshop_pickup_delivered', timeField: 'deliveredAt');
      } else if (!stopped && pickup == null && status == 'picked_up') {
        stage('tracking_legacy_collected');
      }
    }

    if (stopped) {
      stage(
        pickupRejected
            ? 'pickup_rejected'
            : cancelled
            ? 'tracking_cancelled'
            : 'tracking_refused',
        timeField: pickupRejected
            ? 'pickupDecisionAt'
            : cancelled
            ? 'cancelledAt'
            : 'refusedAt',
        icon: Icons.cancel_outlined,
        color: context.garageColors.error,
      );
    } else {
      final inspectionReviewed = order['inspectionStatus'] == 'reviewed';
      final decisionRequired = orderNeedsInspectionDecision(order);
      if (inspectionReviewed) {
        stage('tracking_inspection_reviewed');
      } else if (decisionRequired) {
        stage('tracking_inspection_submitted');
      } else if (status == 'inspecting') {
        stage('tracking_inspection_underway', icon: Icons.schedule_rounded);
      } else if (status == 'pending_approval') {
        stage(
          'tracking_inspection_unavailable',
          icon: Icons.info_outline_rounded,
        );
      }
      if (decisionRequired) {
        stage(
          'tracking_action_required',
          detailKey: 'tracking_review_inspection',
          icon: Icons.priority_high_rounded,
          color: context.garageColors.warning,
        );
      }
      if (status == 'fixing') {
        stage('tracking_maintenance_underway', icon: Icons.build_outlined);
      }
      if (status == 'ready' || status == 'completed') {
        stage(
          'tracking_vehicle_ready',
          timeField: status == 'completed' ? 'completedAt' : null,
        );
      }
      if (status == 'completed') {
        if (order['customerReceivedAt'] is Timestamp) {
          stage('tracking_received', timeField: 'customerReceivedAt');
        } else if (order['customerReceivedAt'] == null) {
          stage(
            'tracking_action_required',
            detailKey: 'tracking_confirm_receipt',
            icon: Icons.priority_high_rounded,
            color: context.garageColors.warning,
          );
        }
      }
    }
    if (rows.length == 1) {
      stage('tracking_unavailable', icon: Icons.info_outline_rounded);
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: context.garageColors.surfaceRaised.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('tracking_title'),
            style: TextStyle(
              color: context.garageColors.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          for (final (index, row) in rows.indexed) ...[
            if (index != 0)
              Divider(height: 1, color: context.garageColors.border),
            row,
          ],
        ],
      ),
    );
  }
}
