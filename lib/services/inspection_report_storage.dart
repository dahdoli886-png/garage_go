import 'package:cloud_firestore/cloud_firestore.dart';

/// Hydrates immutable item documents into the same data shape used by the
/// historical report model and both analytics calculators.
class InspectionReportStorage {
  static const _server = GetOptions(source: Source.server);

  static Future<Map<String, dynamic>?> load(
    DocumentReference<Map<String, dynamic>> reference,
  ) async => readSnapshot(await reference.get(_server));

  static Future<Map<String, dynamic>?> readSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) async {
    final header = snapshot.data();
    if (header == null) return null;
    if (header['schemaVersion'] == null || header['schemaVersion'] == 1) {
      return header;
    }
    if (header['schemaVersion'] != 2) {
      throw const FormatException('Unknown inspection report version');
    }
    var revision = header['revision'];
    for (var attempt = 0; attempt < 3; attempt++) {
      final items = await snapshot.reference
          .collection('items')
          .orderBy('ordinal')
          .get(_server);
      final current = (await snapshot.reference.get(_server)).data();
      if (current == null) return null;
      if (revision != current['revision']) {
        revision = current['revision'];
        continue;
      }
      return withItems(current, [
        for (final document in items.docs)
          (id: document.id, data: document.data()),
      ]);
    }
    throw const FormatException('Inspection report changed while loading');
  }

  static Map<String, dynamic> withItems(
    Map<String, dynamic> header,
    List<({String id, Map<String, dynamic> data})> documents,
  ) {
    if (header['schemaVersion'] != 2 ||
        documents.isEmpty ||
        documents.length != header['itemCount']) {
      throw const FormatException('Incomplete inspection report');
    }
    var pending = 0;
    var approved = 0;
    final items = <Map<String, dynamic>>[];
    for (var index = 0; index < documents.length; index++) {
      final document = documents[index];
      final data = document.data;
      if (data['ordinal'] != index || data['id'] != document.id) {
        throw const FormatException('Invalid inspection item link');
      }
      if (data['approvalStatus'] == 'pending') pending++;
      if (data['approvalStatus'] == 'approved') approved++;
      items.add(data);
    }
    if (pending != header['pendingCount'] ||
        approved != header['approvedCount'] ||
        header['status'] != (pending == 0 ? 'reviewed' : 'awaitingApproval')) {
      throw const FormatException('Inconsistent inspection report');
    }
    return {...header, 'items': items};
  }
}
