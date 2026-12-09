import 'package:flutter/material.dart';
import '../theme/garage_theme.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../services/driver_service.dart';
import '../services/pickup_verification_service.dart';
import '../widgets/notification_inbox.dart';
import '../widgets/app_language.dart';
import '../widgets/garage_theme_toggle.dart';
import 'pickup_verification_dialog.dart';
import 'workshop_home_screen.dart' show OrderModel, PickupOrderEvidence;

class DriverDashboardScreen extends StatefulWidget {
  const DriverDashboardScreen({
    super.key,
    required this.onSignOut,
    this.taskId,
  });

  final VoidCallback onSignOut;
  final String? taskId;

  @override
  State<DriverDashboardScreen> createState() => _DriverDashboardScreenState();
}

class _DriverDashboardScreenState extends State<DriverDashboardScreen> {
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  late final _tasks = DriverService().watchMyPickupTasks();
  final _verification = PickupVerificationService();
  final _pickupActionsInProgress = <String>{};

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.garageColors.background,
    appBar: AppBar(
      backgroundColor: context.garageColors.surface,
      foregroundColor: context.garageColors.textPrimary,
      title: Text(context.tr('driver_dashboard_title')),
      actions: [
        if (widget.taskId == null) ...[
          const AppLanguageButton(),
          const GarageThemeToggle(),
          NotificationsButton(
            onOpen: (taskId) => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => DriverDashboardScreen(
                  onSignOut: widget.onSignOut,
                  taskId: taskId,
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: widget.onSignOut,
            tooltip: context.tr('driver_sign_out'),
            icon: Icon(
              Icons.logout_rounded,
              color: context.garageColors.accent,
            ),
          ),
        ],
      ],
    ),
    body: SafeArea(
      child: StreamBuilder(
        stream: _tasks,
        builder: (context, snapshot) {
          if (_uid == null || FirebaseAuth.instance.currentUser?.uid != _uid) {
            return _message(context, 'notifications_related_unavailable');
          }
          if (snapshot.hasError) {
            return _message(context, 'driver_pickup_tasks_failed');
          }
          final result = snapshot.data;
          if (result == null) {
            return Center(
              child: CircularProgressIndicator(
                color: context.garageColors.accent,
              ),
            );
          }
          if (result.metadata.isFromCache) {
            return _message(context, 'driver_pickup_tasks_connect');
          }
          final taskId = widget.taskId;
          final tasks = taskId == null
              ? result.docs
              : result.docs.where((doc) => doc.id == taskId).toList();
          if (tasks.isEmpty) {
            return _message(
              context,
              taskId == null
                  ? 'driver_no_pickup_tasks'
                  : 'notifications_related_unavailable',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: tasks.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final order = OrderModel.fromDoc(tasks[index]);
              final vehicle = '${order.carBrand} ${order.carModel}'.trim();
              return Card(
                key: ValueKey(order.id),
                color: context.garageColors.surface,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        vehicle.isEmpty
                            ? context.tr('driver_dashboard_title')
                            : vehicle,
                        style: TextStyle(
                          color: context.garageColors.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      PickupOrderEvidence(order: order),
                      const SizedBox(height: 8),
                      _buildPickupActions(order),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    ),
  );

  Widget _buildPickupActions(OrderModel order) {
    switch (order.pickupStatus) {
      case 'assigned':
        return FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: context.garageColors.accentFill,
            foregroundColor: GarageColors.onAccent,
          ),
          onPressed: _pickupActionsInProgress.contains(order.id)
              ? null
              : () => _runPickupAction(order.id, _verification.recordArrival),
          child: Text(context.tr('pickup_record_arrival')),
        );
      case 'arrived':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final condition in PickupCondition.values)
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: context.garageColors.accent,
                ),
                onPressed: () => showDialog<void>(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => PickupVerificationDialog(
                    orderId: order.id,
                    condition: condition,
                  ),
                ),
                child: Text(
                  context.tr(
                    condition == PickupCondition.matching
                        ? 'pickup_condition_matching'
                        : 'pickup_condition_non_matching',
                  ),
                ),
              ),
          ],
        );
      case 'awaitingWorkshopApproval':
        return Text(
          context.tr('pickup_driver_waiting'),
          style: TextStyle(color: context.garageColors.textSecondary),
        );
      case 'approved':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.tr('pickup_driver_approved'),
              style: TextStyle(color: context.garageColors.accent),
            ),
            const SizedBox(height: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: context.garageColors.accentFill,
                foregroundColor: GarageColors.onAccent,
              ),
              onPressed: _pickupActionsInProgress.contains(order.id)
                  ? null
                  : () => _runPickupAction(
                      order.id,
                      _verification.recordDelivery,
                    ),
              child: Text(context.tr('pickup_mark_delivered')),
            ),
          ],
        );
      case 'delivered':
        return Text(
          context.tr('workshop_pickup_delivered'),
          style: TextStyle(color: context.garageColors.textSecondary),
        );
      case 'rejected':
        return Text(
          context.tr('pickup_driver_rejected'),
          style: TextStyle(color: context.garageColors.error),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Future<void> _runPickupAction(
    String orderId,
    Future<void> Function(String) action,
  ) async {
    if (_pickupActionsInProgress.contains(orderId)) return;
    setState(() => _pickupActionsInProgress.add(orderId));
    try {
      await action(orderId);
    } catch (error) {
      if (!mounted) return;
      final key = error is PickupVerificationException
          ? error.messageKey
          : 'pickup_action_failed';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.tr(key))));
    } finally {
      if (mounted) setState(() => _pickupActionsInProgress.remove(orderId));
    }
  }

  Widget _message(BuildContext context, String key) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        context.tr(key),
        textAlign: TextAlign.center,
        style: TextStyle(color: context.garageColors.textSecondary),
      ),
    ),
  );
}
