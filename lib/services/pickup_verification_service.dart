import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'order_notification.dart';

enum PickupCondition { matching, nonMatching }

class PickupVerificationException implements Exception {
  const PickupVerificationException(this.messageKey);

  final String messageKey;
}

class PickupVerificationService {
  final _auth = FirebaseAuth.instance;
  final _firestore = FirebaseFirestore.instance;

  Stream<QuerySnapshot<Map<String, dynamic>>> watchMyNotifications() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return const Stream.empty();
    return _firestore
        .collection('users')
        .doc(uid)
        .collection('pickupNotifications')
        .orderBy('createdAt', descending: true)
        .snapshots(includeMetadataChanges: true);
  }

  Future<void> setNotificationRead(String uid, String id, bool read) async {
    if (_auth.currentUser?.uid != uid || !PickupVerification.isDocumentId(id)) {
      throw const PickupVerificationException('notifications_update_failed');
    }
    await _firestore
        .collection('users')
        .doc(uid)
        .collection('pickupNotifications')
        .doc(id)
        .update({'readAt': read ? FieldValue.serverTimestamp() : null});
  }

  Future<void> recordArrival(String orderId) => _updateFromDriver(orderId);

  Future<void> recordDelivery(String orderId) =>
      _updateFromDriver(orderId, deliver: true);

  Future<void> submitVerification({
    required String orderId,
    required PickupCondition condition,
    List<String> discrepancyPhotoUrls = const [],
    String notes = '',
  }) => _updateFromDriver(
    orderId,
    condition: condition,
    discrepancyPhotoUrls: discrepancyPhotoUrls,
    notes: notes,
  );

  Future<void> _updateFromDriver(
    String orderId, {
    PickupCondition? condition,
    List<String> discrepancyPhotoUrls = const [],
    String notes = '',
    bool deliver = false,
  }) async {
    final uid = _requireActor(orderId);
    final actorRef = _firestore.collection('users').doc(uid);
    final taskRef = actorRef.collection('pickupTasks').doc(orderId);
    final orderRef = _firestore.collection('orders').doc(orderId);
    await _firestore.runTransaction((tx) async {
      final actor = (await tx.get(actorRef)).data();
      final task = (await tx.get(taskRef)).data();
      _checkSession(uid);
      final timestamp = FieldValue.serverTimestamp();
      final fields = deliver
          ? PickupVerification.driverDelivery(
              uid: uid,
              actor: actor,
              task: task,
              timestamp: timestamp,
            )
          : PickupVerification.driverUpdate(
              uid: uid,
              actor: actor,
              task: task,
              condition: condition,
              discrepancyPhotoUrls: discrepancyPhotoUrls,
              notes: notes,
              timestamp: timestamp,
            );
      // Rules must validate the paired source order with get/getAfter. The
      // driver's Firestore client never reads the source order.
      tx.update(orderRef, fields);
      tx.update(taskRef, {...fields, if (deliver) 'completed': true});
      if (condition != null || deliver) {
        _writeEvent(
          tx,
          recipientId: task!['workshopId'] as String,
          orderId: orderId,
          type: deliver ? 'pickupDelivered' : 'verificationSubmitted',
          vehicle: _vehicleLabel(task),
          timestamp: timestamp,
        );
      }
    });
  }

  Future<void> decide({required String orderId, required bool approve}) async {
    final uid = _requireActor(orderId);
    final users = _firestore.collection('users');
    final orderRef = _firestore.collection('orders').doc(orderId);
    await _firestore.runTransaction((tx) async {
      final actor = (await tx.get(users.doc(uid))).data();
      final order = (await tx.get(orderRef)).data();
      final driverId = order?['assignedDriverId'];
      if (actor?['role'] != 'workshop' ||
          order?['workshopId'] != uid ||
          !PickupVerification.isDocumentId(driverId)) {
        throw const PickupVerificationException('pickup_action_unavailable');
      }
      final driverRef = users.doc(driverId as String);
      final taskRef = driverRef.collection('pickupTasks').doc(orderId);
      final driver = (await tx.get(driverRef)).data();
      final task = (await tx.get(taskRef)).data();
      _checkSession(uid);
      final timestamp = FieldValue.serverTimestamp();
      final decision = PickupVerification.workshopDecision(
        uid: uid,
        actor: actor,
        order: order,
        task: task,
        driver: driver,
        approve: approve,
        timestamp: timestamp,
      );
      tx.update(orderRef, decision.order);
      tx.update(taskRef, decision.task);
      writeOrderNotification(
        tx,
        orderRef,
        order?['customerId'],
        approve ? 'customerPickupApproved' : 'customerPickupRejected',
      );
      _writeEvent(
        tx,
        recipientId: driverId,
        orderId: orderId,
        type: approve ? 'pickupApproved' : 'pickupRejected',
        vehicle: _vehicleLabel(order!),
        timestamp: timestamp,
      );
    });
  }

  void _writeEvent(
    Transaction tx, {
    required String recipientId,
    required String orderId,
    required String type,
    required String vehicle,
    required FieldValue timestamp,
  }) {
    final suffix = switch (type) {
      'verificationSubmitted' => 'verification',
      'pickupDelivered' => 'delivery',
      _ => 'decision',
    };
    final eventId = '${orderId}_$suffix';
    final eventRef = _firestore
        .collection('users')
        .doc(recipientId)
        .collection('pickupNotifications')
        .doc(eventId);
    tx.set(eventRef, {
      'recipientId': recipientId,
      'orderId': orderId,
      'type': type,
      'vehicle': vehicle,
      'createdAt': timestamp,
    });
  }

  String _vehicleLabel(Map<String, dynamic> data) =>
      [data['carBrand'], data['carModel']]
          .whereType<String>()
          .map((part) => part.trim())
          .where((part) => part.isNotEmpty)
          .join(' ');

  String _requireActor(String orderId) {
    final uid = _auth.currentUser?.uid;
    if (uid == null || !PickupVerification.isDocumentId(orderId)) {
      throw const PickupVerificationException('pickup_action_unavailable');
    }
    return uid;
  }

  void _checkSession(String uid) {
    if (_auth.currentUser?.uid != uid) {
      throw const PickupVerificationException('pickup_action_unavailable');
    }
  }
}

/// Builds application-level transitions. Firestore Rules must enforce these
/// invariants for direct client writes too.
class PickupVerification {
  static const maximumDiscrepancyPhotos = 6;
  static bool isDocumentId(Object? value) =>
      value is String && value.trim().isNotEmpty && !value.contains('/');

  static bool _isAssignedDriver(
    String uid,
    Map<String, dynamic>? actor,
    Map<String, dynamic>? task,
  ) =>
      uid.isNotEmpty &&
      actor?['role'] == 'driver' &&
      task?['assignedDriverId'] == uid &&
      task?['remotePickup'] == true &&
      isDocumentId(task?['workshopId']) &&
      actor?['workshopId'] == task?['workshopId'];

  static Map<String, dynamic> driverDelivery({
    required String uid,
    required Map<String, dynamic>? actor,
    required Map<String, dynamic>? task,
    required Object timestamp,
  }) {
    if (!_isAssignedDriver(uid, actor, task) ||
        task?['pickupStatus'] != 'approved' ||
        task?['pickupDecision'] != 'approved' ||
        task?['pickupDecidedBy'] != task?['workshopId'] ||
        task?['pickupDecisionAt'] == null ||
        task?['completed'] == true ||
        task?['deliveredAt'] != null) {
      throw const PickupVerificationException('pickup_action_unavailable');
    }
    return {'pickupStatus': 'delivered', 'deliveredAt': timestamp};
  }

  static Map<String, dynamic> driverUpdate({
    required String uid,
    required Map<String, dynamic>? actor,
    required Map<String, dynamic>? task,
    required Object timestamp,
    PickupCondition? condition,
    List<String> discrepancyPhotoUrls = const [],
    String notes = '',
  }) {
    final expectedStatus = condition == null ? 'assigned' : 'arrived';
    if (!_isAssignedDriver(uid, actor, task) ||
        task?['pickupStatus'] != expectedStatus) {
      throw const PickupVerificationException('pickup_action_unavailable');
    }

    if (condition == null) {
      return {'pickupStatus': 'arrived', 'pickupArrivedAt': timestamp};
    }
    if (discrepancyPhotoUrls.length > maximumDiscrepancyPhotos) {
      throw const PickupVerificationException('pickup_discrepancy_limit');
    }
    final photos = discrepancyPhotoUrls.map((url) => url.trim()).toList();
    final originals = task?['vehiclePhotoUrls'];
    if (!_validEvidence(condition.name, photos) ||
        (originals is List && photos.any(originals.contains))) {
      throw const PickupVerificationException('pickup_discrepancy_required');
    }
    return {
      'pickupStatus': 'awaitingWorkshopApproval',
      'pickupCondition': condition.name,
      'discrepancyPhotoUrls': photos,
      'pickupVerificationNotes': notes.trim(),
      'pickupVerifiedAt': timestamp,
    };
  }

  static ({Map<String, dynamic> order, Map<String, dynamic> task})
  workshopDecision({
    required String uid,
    required Map<String, dynamic>? actor,
    required Map<String, dynamic>? order,
    required Map<String, dynamic>? task,
    required Map<String, dynamic>? driver,
    required bool approve,
    required Object timestamp,
  }) {
    if (uid.isEmpty ||
        actor?['role'] != 'workshop' ||
        order?['workshopId'] != uid ||
        order?['remotePickup'] != true ||
        order?['status'] != 'accepted' ||
        order?['pickupStatus'] != 'awaitingWorkshopApproval' ||
        !isDocumentId(order?['assignedDriverId']) ||
        driver?['role'] != 'driver' ||
        driver?['workshopId'] != uid ||
        task?['workshopId'] != uid ||
        task?['remotePickup'] != true ||
        task?['assignedDriverId'] != order?['assignedDriverId'] ||
        task?['pickupStatus'] != 'awaitingWorkshopApproval' ||
        task?['pickupCondition'] != order?['pickupCondition'] ||
        task?['pickupVerificationNotes'] != order?['pickupVerificationNotes'] ||
        task?['pickupVerifiedAt'] == null ||
        task?['pickupVerifiedAt'] != order?['pickupVerifiedAt'] ||
        !_validEvidence(
          order?['pickupCondition'],
          order?['discrepancyPhotoUrls'],
        ) ||
        !_samePhotos(
          order?['discrepancyPhotoUrls'],
          task?['discrepancyPhotoUrls'],
        )) {
      throw const PickupVerificationException('pickup_action_unavailable');
    }

    final fields = <String, dynamic>{
      'pickupStatus': approve ? 'approved' : 'rejected',
      'pickupDecision': approve ? 'approved' : 'rejected',
      'pickupDecisionAt': timestamp,
      'pickupDecidedBy': uid,
    };
    return (
      order: {...fields, if (!approve) 'status': 'cancelled'},
      task: fields,
    );
  }

  static bool _validEvidence(Object? condition, Object? photos) {
    if (photos is! List || photos.length > maximumDiscrepancyPhotos) {
      return false;
    }
    if (condition == PickupCondition.matching.name) return photos.isEmpty;
    return condition == PickupCondition.nonMatching.name &&
        photos.isNotEmpty &&
        photos.every((photo) {
          final uri = photo is String ? Uri.tryParse(photo) : null;
          return uri != null &&
              uri.scheme == 'https' &&
              uri.host.isNotEmpty &&
              uri.userInfo.isEmpty;
        });
  }

  static bool _samePhotos(Object? first, Object? second) {
    if (first is! List || second is! List || first.length != second.length) {
      return false;
    }
    return Iterable<int>.generate(
      first.length,
    ).every((index) => first[index] == second[index]);
  }
}
