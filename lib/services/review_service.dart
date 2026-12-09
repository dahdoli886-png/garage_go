import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/service_review.dart';
import 'order_notification.dart';

class ReviewException implements Exception {
  const ReviewException(this.messageKey);

  final String messageKey;
}

class ReviewService {
  final _db = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  CollectionReference<Map<String, dynamic>> get _reviews =>
      _db.collection('serviceReviews');

  CollectionReference<Map<String, dynamic>> _stars(String workshopId) =>
      _db.collection('workshopRatings').doc(workshopId).collection('stars');

  Stream<ServiceReview?> watchOrderReview(String orderId) =>
      _reviews.doc(orderId).snapshots().map((snapshot) {
        final data = snapshot.data();
        return data == null ? null : ServiceReview.fromMap(data);
      });

  Future<void> confirmReceipt(String orderId) async {
    final uid = _requireSession(orderId);
    final orderRef = _db.collection('orders').doc(orderId);
    await _db.runTransaction((tx) async {
      final order = (await tx.get(orderRef)).data();
      final actor = (await tx.get(_db.collection('users').doc(uid))).data();
      _checkSession(uid);
      ReviewPolicy.validateCompletedOrder(uid: uid, actor: actor, order: order);
      if (order?['customerReceivedAt'] is Timestamp) return;
      tx.update(orderRef, {'customerReceivedAt': FieldValue.serverTimestamp()});
      writeOrderNotification(
        tx,
        orderRef,
        order?['workshopId'],
        'receiptConfirmed',
      );
      writeOrderNotification(tx, orderRef, uid, 'ratingReminder');
    });
  }

  Future<void> submit({
    required String orderId,
    required int rating,
    required Set<ReviewCategory> categories,
    required String comment,
  }) async {
    final uid = _requireSession(orderId);
    final users = _db.collection('users');
    final orderRef = _db.collection('orders').doc(orderId);
    final reviewRef = _reviews.doc(orderId);
    await _db.runTransaction((tx) async {
      final order = (await tx.get(orderRef)).data();
      final actor = (await tx.get(users.doc(uid))).data();
      final existing = await tx.get(reviewRef);
      final review = ReviewPolicy.prepareReview(
        orderId: orderId,
        uid: uid,
        actor: actor,
        order: order,
        alreadyReviewed: existing.exists,
        rating: rating,
        categories: categories,
        comment: comment,
      );
      final starRef = _stars(review.workshopId).doc(orderId);
      final existingStar = await tx.get(starRef);
      _checkSession(uid);
      if (existingStar.exists) throw const ReviewException('review_duplicate');
      tx.set(reviewRef, review.toCreateMap());
      // Retain the private paired record for integrity and older data.
      // Directory aggregates are published independently by trusted code.
      tx.set(starRef, {'rating': review.rating});
      writeOrderNotification(tx, orderRef, review.workshopId, 'reviewReceived');
    });
  }

  String _requireSession(String orderId) {
    final uid = _auth.currentUser?.uid;
    if (uid == null || !ReviewPolicy.isDocumentId(orderId)) {
      throw const ReviewException('review_not_owner');
    }
    return uid;
  }

  void _checkSession(String uid) {
    if (_auth.currentUser?.uid != uid) {
      throw const ReviewException('review_not_owner');
    }
  }
}

class ReviewPolicy {
  static bool isDocumentId(Object? value) =>
      value is String && value.trim().isNotEmpty && !value.contains('/');

  static void validateCompletedOrder({
    required String uid,
    required Map<String, dynamic>? actor,
    required Map<String, dynamic>? order,
  }) {
    if (uid.isEmpty ||
        actor?['role'] != 'customer' ||
        order?['customerId'] != uid) {
      throw const ReviewException('review_not_owner');
    }
    if (order?['status'] != 'completed') {
      throw const ReviewException('review_maintenance_required');
    }
  }

  static ServiceReview prepareReview({
    required String orderId,
    required String uid,
    required Map<String, dynamic>? actor,
    required Map<String, dynamic>? order,
    required bool alreadyReviewed,
    required Object? rating,
    required Set<ReviewCategory> categories,
    required String comment,
  }) {
    validateCompletedOrder(uid: uid, actor: actor, order: order);
    if (order?['customerReceivedAt'] is! Timestamp) {
      throw const ReviewException('review_receipt_required');
    }
    if (alreadyReviewed) throw const ReviewException('review_duplicate');
    final workshopId = order?['workshopId'];
    if (!isDocumentId(workshopId) || workshopId == 'all') {
      throw const ReviewException('review_workshop_invalid');
    }
    validateFeedback(
      rating: rating,
      categories: categories,
      comment: comment,
      remotePickup: order?['remotePickup'] == true,
    );
    final vehicleId = order?['vehicleId'];
    return ServiceReview(
      orderId: orderId,
      customerId: uid,
      workshopId: workshopId as String,
      vehicleId: isDocumentId(vehicleId) ? vehicleId as String : null,
      rating: rating as int,
      categories: List.unmodifiable(categories),
      comment: comment.trim(),
    );
  }

  static void validateFeedback({
    required Object? rating,
    required Set<ReviewCategory> categories,
    required String comment,
    required bool remotePickup,
  }) {
    if (rating is! int || rating < 1 || rating > 5) {
      throw const ReviewException('review_rating_invalid');
    }
    if (!remotePickup && categories.contains(ReviewCategory.pickupDelivery)) {
      throw const ReviewException('review_category_invalid');
    }
    if (rating <= 3 && (categories.isEmpty || comment.trim().isEmpty)) {
      throw const ReviewException('review_negative_required');
    }
    if (categories.contains(ReviewCategory.other) && comment.trim().isEmpty) {
      throw const ReviewException('review_other_required');
    }
  }
}
