import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/firestore_values.dart';
import '../models/workshop_directory.dart';

class AdminActionException implements Exception {
  const AdminActionException(this.key);

  /// Translation key of the message shown to the admin.
  final String key;
}

/// Admin operations. Firestore rules verify the admin role on every write.
class AdminService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  static const _contract = 'users-status-v1';

  Stream<QuerySnapshot<Map<String, dynamic>>> watchUsers(String role) =>
      _db.collection('users').where('role', isEqualTo: role).snapshots();

  /// Approves, rejects, or re-publishes a workshop.
  Future<void> setWorkshopStatus(String id, String status) =>
      _apply(id, status: status);

  Future<void> setBlocked(String id, bool blocked) =>
      _apply(id, blocked: blocked);

  Future<void> _apply(String id, {String? status, bool? blocked}) async {
    final adminId = _auth.currentUser?.uid;
    if (adminId == null) throw const AdminActionException('admin_error');

    // Queries cannot run inside a client transaction.
    final reviews = await _db
        .collection('serviceReviews')
        .where('workshopId', isEqualTo: id)
        .get();
    final ratings = [
      for (final review in reviews.docs)
        if (review.data()['rating'] case final int rating
            when rating >= 1 && rating <= 5)
          rating,
    ];

    final userRef = _db.collection('users').doc(id);
    final publicationRef = _db.collection('workshopPublication').doc(id);
    final directoryRef = _db.collection('workshopDirectory').doc(id);
    final configRef = _db.collection('directoryPublisherConfig').doc('active');

    await _db.runTransaction((tx) async {
      final profile = (await tx.get(userRef)).data();
      final config = (await tx.get(configRef)).data();
      if (profile == null) throw const AdminActionException('admin_error');

      final isWorkshop = profile['role'] == 'workshop';
      final nextStatus = status ?? profile['status'];
      final nextBlocked = blocked ?? profile['isBlocked'] == true;
      final publish = isWorkshop && nextStatus == 'approved' && !nextBlocked;

      final name = firestoreString(profile['name'])?.trim() ?? '';
      if (publish) {
        if (config?['enabled'] != true ||
            config?['contractVersion'] != _contract ||
            config?['reviewsTrustedFrom'] is! Timestamp) {
          throw const AdminActionException('admin_error_directory_config');
        }
        if (name.isEmpty || name.length > 200) {
          throw const AdminActionException('admin_error_workshop_name');
        }
      }

      tx.update(userRef, {
        'status': ?status,
        'isBlocked': ?blocked,
        'moderatedBy': adminId,
        'moderatedAt': FieldValue.serverTimestamp(),
      });
      if (!isWorkshop) return;

      final image = firestoreImageUrl(profile['shopImageUrl']);
      tx.set(publicationRef, {
        'contractVersion': _contract,
        'approved': publish,
        'publicStorefrontUrl': publish ? image : null,
      });
      if (publish) {
        tx.set(directoryRef, {
          'workshopId': id,
          'displayName': name,
          'imageUrl': image,
          'specializationIds': WorkshopSpecialization.ids(
            WorkshopSpecialization.read(profile['specializationIds']),
          ),
          'approved': true,
          'reviewCount': ratings.length,
          'averageRating': ratings.isEmpty
              ? null
              : ratings.reduce((a, b) => a + b) / ratings.length,
        });
      } else {
        tx.delete(directoryRef);
      }
    });
  }
}
