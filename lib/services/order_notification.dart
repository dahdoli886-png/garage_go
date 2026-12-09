import 'package:cloud_firestore/cloud_firestore.dart';

void writeOrderNotification(
  Transaction transaction,
  DocumentReference<Map<String, dynamic>> order,
  Object? recipient,
  String type,
) {
  if (recipient is! String ||
      recipient.trim().isEmpty ||
      recipient.contains('/') ||
      recipient == 'all') {
    return;
  }
  final event = order.firestore
      .collection('users')
      .doc(recipient)
      .collection('pickupNotifications')
      .doc('${order.id}_$type');
  transaction.set(event, {
    'recipientId': recipient,
    'orderId': order.id,
    'type': type,
    'createdAt': FieldValue.serverTimestamp(),
  });
}
