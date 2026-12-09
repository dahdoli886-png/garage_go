import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/firestore_values.dart';

class DriverService {
  Future<QuerySnapshot<Map<String, dynamic>>> getWorkshopDrivers() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw StateError('A workshop session is required.');
    return FirebaseFirestore.instance
        .collection('users')
        .where('role', isEqualTo: 'driver')
        .where('workshopId', isEqualTo: uid)
        .get(const GetOptions(source: Source.server));
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchMyPickupTasks() async* {
    final auth = FirebaseAuth.instance;
    final uid = auth.currentUser?.uid;
    if (uid == null) throw StateError('A driver session is required.');
    final driver = FirebaseFirestore.instance.collection('users').doc(uid);
    final profile = (await driver.get(
      const GetOptions(source: Source.server),
    )).data();
    final workshopId = firestoreDocumentId(profile?['workshopId']);
    if (auth.currentUser?.uid != uid ||
        profile?['role'] != 'driver' ||
        workshopId == null) {
      throw StateError('The current driver has no workshop assignment.');
    }
    yield* driver
        .collection('pickupTasks')
        .where('assignedDriverId', isEqualTo: uid)
        .where('workshopId', isEqualTo: workshopId)
        .snapshots(includeMetadataChanges: true);
  }
}
