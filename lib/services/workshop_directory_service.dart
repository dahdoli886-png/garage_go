import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/workshop_directory.dart';

class WorkshopDirectoryService {
  static CollectionReference<Map<String, dynamic>> collection(
    FirebaseFirestore db,
  ) => db.collection('workshopDirectory');

  Stream<List<WorkshopDirectoryEntry>> watchApproved() =>
      collection(
        FirebaseFirestore.instance,
      ).where('approved', isEqualTo: true).snapshots().map((snapshot) {
        final entries = [
          for (final doc in snapshot.docs)
            ?WorkshopDirectoryEntry.fromMap(doc.id, doc.data()),
        ];
        entries.sort((a, b) {
          final byName = a.displayName.toLowerCase().compareTo(
            b.displayName.toLowerCase(),
          );
          return byName == 0 ? a.id.compareTo(b.id) : byName;
        });
        return entries;
      });
}
