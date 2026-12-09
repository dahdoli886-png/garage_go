import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/firestore_values.dart';
import '../services/pickup_verification_service.dart';
import '../theme/garage_theme.dart';

typedef _NotificationSnapshot = QuerySnapshot<Map<String, dynamic>>;

class NotificationsButton extends StatefulWidget {
  const NotificationsButton({super.key, required this.onOpen});

  final ValueChanged<String> onOpen;

  @override
  State<NotificationsButton> createState() => _NotificationsButtonState();
}

class _NotificationsButtonState extends State<NotificationsButton> {
  final _auth = FirebaseAuth.instance;
  late final _authChanges = _auth.authStateChanges();
  String? _uid;
  Stream<_NotificationSnapshot>? _events;

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: _authChanges,
    initialData: _auth.currentUser,
    builder: (context, auth) {
      final uid = auth.data?.uid;
      if (auth.hasError || uid == null || _auth.currentUser?.uid != uid) {
        return const SizedBox.shrink();
      }
      if (_uid != uid) {
        _uid = uid;
        _events = PickupVerificationService().watchMyNotifications();
      }
      return StreamBuilder(
        key: ValueKey(uid),
        stream: _events,
        builder: (context, snapshot) {
          final data = snapshot.data;
          final unread =
              data != null &&
                  !data.metadata.isFromCache &&
                  !snapshot.hasError &&
                  _auth.currentUser?.uid == uid
              ? data.docs.where((doc) {
                  final event = doc.data();
                  return event['recipientId'] == uid &&
                      _messageKey(event['type']) != null &&
                      event['readAt'] == null;
                }).length
              : 0;
          return IconButton(
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text(unread > 99 ? '99+' : '$unread'),
              child: Icon(
                Icons.notifications_outlined,
                color: context.garageColors.accent,
              ),
            ),
            tooltip: unread == 0
                ? context.tr('notifications_title')
                : context.tr('notifications_unread_count', args: ['$unread']),
            onPressed: () => showNotificationInbox(context, widget.onOpen),
          );
        },
      );
    },
  );
}

Future<void> showNotificationInbox(
  BuildContext context,
  ValueChanged<String> onOpen,
) async {
  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (uid == null) {
    _showMessage(context, 'notifications_sign_in');
    return;
  }
  final orderId = await showDialog<String>(
    context: context,
    builder: (_) => _NotificationInbox(uid: uid),
  );
  if (context.mounted &&
      orderId != null &&
      FirebaseAuth.instance.currentUser?.uid == uid) {
    onOpen(orderId);
  }
}

class _NotificationInbox extends StatefulWidget {
  const _NotificationInbox({required this.uid});

  final String uid;

  @override
  State<_NotificationInbox> createState() => _NotificationInboxState();
}

class _NotificationInboxState extends State<_NotificationInbox> {
  final _auth = FirebaseAuth.instance;
  final _service = PickupVerificationService();
  late final _authChanges = _auth.authStateChanges();
  late final _events = _service.watchMyNotifications();
  final _updating = <String>{};

  Future<void> _update(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    bool read, {
    bool open = false,
  }) async {
    if (_auth.currentUser?.uid != widget.uid || _updating.contains(doc.id)) {
      return;
    }
    setState(() => _updating.add(doc.id));
    try {
      final event = doc.data();
      if ((event['readAt'] != null) != read) {
        await _service.setNotificationRead(widget.uid, doc.id, read);
      }
      if (!open ||
          !mounted ||
          _auth.currentUser?.uid != widget.uid ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      final orderId = firestoreDocumentId(event['orderId']);
      if (orderId == null) {
        _showMessage(context, 'notifications_related_unavailable');
      } else {
        Navigator.of(context).pop(orderId);
      }
    } catch (_) {
      if (mounted) _showMessage(context, 'notifications_update_failed');
    } finally {
      if (mounted) setState(() => _updating.remove(doc.id));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: context.garageColors.surface,
    title: Text(context.tr('notifications_title')),
    content: SizedBox(
      width: 400,
      height: 320,
      child: StreamBuilder(
        stream: _authChanges,
        initialData: _auth.currentUser,
        builder: (context, auth) {
          if (auth.hasError ||
              auth.data?.uid != widget.uid ||
              _auth.currentUser?.uid != widget.uid) {
            return _message('notifications_sign_in');
          }
          return StreamBuilder(
            stream: _events,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return _message('pickup_notifications_failed');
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
                return _message('pickup_notifications_connect');
              }
              final events = result.docs.where((doc) {
                final data = doc.data();
                return data['recipientId'] == widget.uid &&
                    _messageKey(data['type']) != null;
              }).toList();
              if (events.isEmpty) return _message('pickup_notifications_empty');
              final format = DateFormat.yMMMd(
                context.locale.toString(),
              ).add_jm();
              return ListView.builder(
                itemCount: events.length,
                itemBuilder: (context, index) {
                  final doc = events[index];
                  final event = doc.data();
                  final unread = event['readAt'] == null;
                  final vehicle = firestoreString(event['vehicle']);
                  final time = event['createdAt'];
                  final details = [
                    ?vehicle,
                    if (time is Timestamp) format.format(time.toDate()),
                  ];
                  final busy = _updating.contains(doc.id);
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    textColor: context.garageColors.textPrimary,
                    title: Text(
                      context.tr(_messageKey(event['type'])!),
                      style: TextStyle(
                        fontWeight: unread
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                    subtitle: details.isEmpty ? null : Text(details.join('\n')),
                    onTap: busy ? null : () => _update(doc, true, open: true),
                    trailing: IconButton(
                      tooltip: context.tr(
                        unread
                            ? 'notifications_mark_read'
                            : 'notifications_mark_unread',
                      ),
                      icon: Icon(
                        unread
                            ? Icons.mark_email_unread_outlined
                            : Icons.drafts_outlined,
                        color: unread
                            ? context.garageColors.accent
                            : context.garageColors.textSecondary,
                      ),
                      onPressed: busy ? null : () => _update(doc, unread),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(MaterialLocalizations.of(context).closeButtonLabel),
      ),
    ],
  );

  Widget _message(String key) => Center(
    child: Text(
      context.tr(key),
      textAlign: TextAlign.center,
      style: TextStyle(color: context.garageColors.textSecondary),
    ),
  );
}

void _showMessage(BuildContext context, String key) =>
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(context.tr(key))));

String? _messageKey(Object? type) => switch (type) {
  'verificationSubmitted' => 'pickup_review_pending',
  'pickupApproved' => 'pickup_driver_approved',
  'pickupRejected' => 'pickup_driver_rejected',
  'pickupDelivered' || 'customerPickupDelivered' => 'workshop_pickup_delivered',
  'driverAssigned' => 'workshop_pickup_driver_assigned',
  'driverArrived' => 'pickup_driver_arrived',
  'customerPickupApproved' => 'pickup_approved',
  'customerPickupRejected' => 'pickup_rejected',
  'newRequest' => 'notifications_new_request',
  'orderAccepted' => 'tracking_accepted',
  'orderRefused' => 'tracking_refused',
  'orderCancelled' => 'notifications_order_cancelled',
  'inspectionReady' => 'notifications_inspection_ready',
  'inspectionDecided' => 'notifications_inspection_decided',
  'maintenanceStarted' => 'tracking_maintenance_underway',
  'vehicleReady' => 'tracking_vehicle_ready',
  'receiptConfirmed' => 'tracking_received',
  'ratingReminder' => 'notifications_rating_reminder',
  'reviewReceived' => 'notifications_review_received',
  'taskAssigned' => 'notifications_task_assigned',
  _ => null,
};
