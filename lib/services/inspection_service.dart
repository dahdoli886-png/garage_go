import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/inspection_item_model.dart';
import '../models/inspection_report_model.dart';
import 'inspection_report_storage.dart';
import 'order_notification.dart';
import 'order_service.dart';

class InspectionService {
  static const maximumItems = 4;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  CollectionReference<Map<String, dynamic>> _reports(String orderId) {
    return _firestore
        .collection('orders')
        .doc(orderId)
        .collection('inspectionReports');
  }

  static InspectionReportStatus initialReportStatus(
    List<InspectionItem> items,
  ) => items.any((item) => item.requiresApproval)
      ? InspectionReportStatus.awaitingApproval
      : InspectionReportStatus.reviewed;

  Future<String> createReport({
    required String orderId,
    required List<InspectionItem> items,
  }) async {
    if (items.isEmpty || items.length > maximumItems) {
      throw const InspectionActionException('f3_item_limit');
    }
    final uid = _verifiedUid();
    final ids = <String>{};
    for (final item in items) {
      final image = item.imageUrl;
      final uri = image == null ? null : Uri.tryParse(image);
      if (item.id.trim().isEmpty ||
          !ids.add(item.id) ||
          item.name.trim().isEmpty ||
          item.name.length > 200 ||
          item.notes.length > 4000 ||
          !item.partPrice.isFinite ||
          !item.laborCost.isFinite ||
          item.partPrice < 0 ||
          item.laborCost < 0 ||
          item.partPrice > 1000000000000 ||
          item.laborCost > 1000000000000 ||
          (image != null &&
              (uri == null ||
                  uri.scheme != 'https' ||
                  uri.host.isEmpty ||
                  image.length > 2048)) ||
          item.approvalStatus !=
              (item.requiresApproval
                  ? PartApprovalStatus.pending
                  : PartApprovalStatus.notRequired)) {
        throw const InspectionActionException('f3_invalid_item');
      }
    }
    final orderRef = _firestore.collection('orders').doc(orderId);
    final reportRef = _reports(orderId).doc();
    final status = initialReportStatus(items).name;
    final parts = items.map((item) => item.toMap()).toList();
    await _firestore.runTransaction((tx) async {
      final order = (await tx.get(orderRef)).data();
      if (_auth.currentUser?.uid != uid ||
          order == null ||
          order['workshopId'] != uid) {
        throw const InspectionActionException('f3_access_denied');
      }
      _requireDelivery(order);
      if (order['status'] != 'inspecting') {
        throw const InspectionActionException('f3_status_unavailable');
      }
      final existing = order['inspectionReportId'];
      if (existing != null && existing != '') {
        throw const InspectionActionException('f3_report_exists');
      }
      tx.set(reportRef, {
        'orderId': orderId,
        'workshopId': uid,
        'items': parts,
        'status': status,
        'createdAt': FieldValue.serverTimestamp(),
      });
      tx.update(orderRef, {
        'inspectionReportId': reportRef.id,
        'inspectionStatus': status,
      });
      if (status == 'awaitingApproval') {
        writeOrderNotification(
          tx,
          orderRef,
          order['customerId'],
          'inspectionReady',
        );
      }
    });
    return reportRef.id;
  }

  Future<void> decideItem({
    required String orderId,
    required String reportId,
    required String itemId,
    required PartApprovalStatus decision,
  }) async {
    final uid = _verifiedUid();
    final orderRef = _firestore.collection('orders').doc(orderId);
    final reportRef = _reports(orderId).doc(reportId);
    await _firestore.runTransaction((tx) async {
      final order = (await tx.get(orderRef)).data();
      final report = (await tx.get(reportRef)).data();
      if (_auth.currentUser?.uid != uid ||
          order == null ||
          order['customerId'] != uid) {
        throw const InspectionActionException('f3_access_denied');
      }
      _requireDelivery(order);
      if (report == null ||
          order['inspectionReportId'] != reportId ||
          report['orderId'] != orderId ||
          report['workshopId'] != order['workshopId']) {
        throw const InspectionActionException('f3_invalid_report');
      }
      if (!['inspecting', 'pending_approval'].contains(order['status']) ||
          order['inspectionStatus'] != 'awaitingApproval' ||
          report['status'] != 'awaitingApproval') {
        throw const InspectionActionException('f3_decision_unavailable');
      }
      final parts = report['items'];
      final version = report['schemaVersion'];
      if (version == 2 || (parts is List && parts.length > maximumItems)) {
        throw const InspectionActionException('f3_historical_report_read_only');
      }
      final InspectionDecisionResult result;
      try {
        result = prepareItemDecision(
          rawItems: parts,
          itemId: itemId,
          decision: decision,
        );
      } on InspectionDecisionException {
        throw const InspectionActionException('f3_decision_unavailable');
      }
      final status = result.reviewed ? 'reviewed' : 'awaitingApproval';
      tx.update(reportRef, {'items': result.items, 'status': status});
      if (result.reviewed) {
        tx.update(orderRef, {'inspectionStatus': status});
        writeOrderNotification(
          tx,
          orderRef,
          order['workshopId'],
          'inspectionDecided',
        );
      }
    });
  }

  String _verifiedUid() {
    final user = _auth.currentUser;
    if (user == null || !user.emailVerified) {
      throw const InspectionActionException('f3_sign_in');
    }
    return user.uid;
  }

  static void _requireDelivery(Map<String, dynamic> order) {
    if (!WorkshopWorkflow.pickupAllowsInspection(
      remotePickup: order['remotePickup'] == true,
      pickupStatus: order['pickupStatus'],
    )) {
      throw const InspectionActionException('f3_delivery_required');
    }
  }

  /// Uses server-read maps so unknown fields and all unrelated values survive.
  static InspectionDecisionResult prepareItemDecision({
    required Object? rawItems,
    required String itemId,
    required PartApprovalStatus decision,
  }) {
    if (![
      PartApprovalStatus.approved,
      PartApprovalStatus.rejected,
    ].contains(decision)) {
      throw const InspectionDecisionException('اختر الموافقة أو الرفض فقط.');
    }
    if (rawItems is! List || rawItems.isEmpty) {
      throw const InspectionDecisionException('بيانات قطع التقرير غير مكتملة.');
    }
    final ids = <String>{};
    final items = <Map<String, dynamic>>[];
    for (final raw in rawItems) {
      if (raw is! Map || raw.keys.any((key) => key is! String)) {
        throw const InspectionDecisionException('بيانات إحدى القطع غير صالحة.');
      }
      final item = Map<String, dynamic>.from(raw);
      final id = item['id'];
      final condition = item['condition'];
      final approval = item['approvalStatus'];
      final price = item['partPrice'];
      final labor = item['laborCost'];
      if (id is! String ||
          id.trim().isEmpty ||
          !ids.add(id) ||
          !['red', 'orange', 'green'].contains(condition) ||
          ![
            'pending',
            'approved',
            'rejected',
            'notRequired',
          ].contains(approval) ||
          price is! num ||
          labor is! num ||
          !price.isFinite ||
          !labor.isFinite ||
          price < 0 ||
          labor < 0 ||
          !(price + labor).isFinite ||
          (condition == 'green' &&
              (price != 0 || labor != 0 || approval != 'notRequired')) ||
          (condition != 'green' && approval == 'notRequired')) {
        throw const InspectionDecisionException(
          'بيانات التقرير قديمة أو غير صالحة. يرجى مراجعة الورشة.',
        );
      }
      items.add(item);
    }
    final index = items.indexWhere((item) => item['id'] == itemId);
    if (index < 0) {
      throw const InspectionDecisionException('القطعة المطلوبة غير موجودة.');
    }
    final selected = items[index];
    if (selected['condition'] == 'green') {
      throw const InspectionDecisionException(
        'القطعة السليمة لا تتطلب قرار إصلاح.',
      );
    }
    if (selected['approvalStatus'] != 'pending') {
      throw const InspectionDecisionException(
        'تم اتخاذ قرار لهذه القطعة بالفعل.',
      );
    }
    selected['approvalStatus'] = decision.name;
    final reviewed = !items.any(
      (item) =>
          ['red', 'orange'].contains(item['condition']) &&
          item['approvalStatus'] == 'pending',
    );
    return InspectionDecisionResult(items: items, reviewed: reviewed);
  }

  Stream<InspectionReport?> watchReport({
    required String orderId,
    required String reportId,
  }) => watchReportData(orderId: orderId, reportId: reportId).map(
    (data) => data == null ? null : InspectionReport.fromMap(reportId, data),
  );

  Stream<Map<String, dynamic>?> watchReportData({
    required String orderId,
    required String reportId,
  }) => _reports(
    orderId,
  ).doc(reportId).snapshots().asyncMap(InspectionReportStorage.readSnapshot);
}

class InspectionActionException implements Exception {
  const InspectionActionException(this.messageKey);

  final String messageKey;
}

class InspectionDecisionException implements Exception {
  final String message;
  const InspectionDecisionException(this.message);
}

class InspectionDecisionResult {
  final List<Map<String, dynamic>> items;
  final bool reviewed;
  const InspectionDecisionResult({required this.items, required this.reviewed});
}
