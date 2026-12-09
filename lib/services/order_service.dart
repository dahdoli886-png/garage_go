import 'package:easy_localization/easy_localization.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/workshop_directory.dart';
import 'order_notification.dart';
import 'workshop_directory_service.dart';

class OrderService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  Future<void> addOrder({
    required String customerName,
    required String carBrand,
    required String carModel,
    required String faultType,
    required String issueDescription,
    required bool remotePickup,
    required String workshopId,
    String? vehicleId,
    String issueImageUrl = '',
    Map<String, String>? pickupAddress,
    List<String> vehiclePhotoUrls = const [],
  }) async {
    final uid = _auth.currentUser?.uid;

    if (uid == null) {
      throw const WorkshopWorkflowException(
        'يرجى تسجيل الدخول مجدداً.',
        'workflow_error_sign_in_again',
      );
    }

    if (workshopId.trim().isEmpty ||
        workshopId == 'all' ||
        workshopId.contains('/')) {
      throw const WorkshopWorkflowException(
        'يرجى اختيار ورشة صحيحة.',
        'workflow_error_select_workshop',
      );
    }

    Map<String, String>? validatedAddress;
    List<String> validatedPhotos = const [];

    // التحقق من عنوان وصور السيارة عند طلب الاستلام
    if (remotePickup) {
      final cityArea = pickupAddress?['cityArea']?.trim() ?? '';
      final street = pickupAddress?['street']?.trim() ?? '';
      final additionalDetails =
          pickupAddress?['additionalDetails']?.trim() ?? '';

      if (cityArea.isEmpty || street.isEmpty) {
        throw const WorkshopWorkflowException(
          'يرجى إدخال المنطقة والشارع لاستلام السيارة.',
          'workflow_error_pickup_address',
        );
      }

      if (vehiclePhotoUrls.length < 2 || vehiclePhotoUrls.length > 6) {
        throw const WorkshopWorkflowException(
          'يرجى إضافة صورتين إلى 6 صور للسيارة.',
          'workflow_error_pickup_photos',
        );
      }

      final photos = vehiclePhotoUrls.map((url) => url.trim()).toList();

      for (final photoUrl in photos) {
        final uri = Uri.tryParse(photoUrl);

        if (uri == null ||
            uri.scheme != 'https' ||
            uri.host.isEmpty ||
            uri.userInfo.isNotEmpty) {
          throw const WorkshopWorkflowException(
            'أحد روابط صور السيارة غير صالح.',
            'workflow_error_photo_link',
          );
        }
      }

      validatedAddress = {
        'cityArea': cityArea,
        'street': street,
        if (additionalDetails.isNotEmpty)
          'additionalDetails': additionalDetails,
      };

      validatedPhotos = List<String>.unmodifiable(photos);
    }

    final selectedRef = WorkshopDirectoryService.collection(
      _firestore,
    ).doc(workshopId);

    final orderRef = _firestore.collection('orders').doc();

    await _firestore.runTransaction((tx) async {
      final workshop = await tx.get(selectedRef);

      validateSelectedWorkshop(workshopId, workshop.data());

      if (vehicleId != null) {
        if (vehicleId.trim().isEmpty || vehicleId.contains('/')) {
          throw const WorkshopWorkflowException(
            'يرجى اختيار مركبة صحيحة.',
            'workflow_error_select_vehicle',
          );
        }
        final vehicle = await tx.get(
          _firestore
              .collection('users')
              .doc(uid)
              .collection('vehicles')
              .doc(vehicleId),
        );
        if (!vehicle.exists) {
          throw const WorkshopWorkflowException(
            'لم تعد المركبة المختارة متاحة.',
            'workflow_error_vehicle_unavailable',
          );
        }
      }

      if (_auth.currentUser?.uid != uid) {
        throw const WorkshopWorkflowException(
          'تغيّرت جلسة الدخول. حاول مجدداً.',
          'workflow_error_session_changed',
        );
      }

      tx.set(orderRef, {
        'customerId': uid,
        'customerName': customerName,
        'carBrand': carBrand,
        'carModel': carModel,
        'vehicleId': ?vehicleId,
        'faultType': faultType,
        'description': issueDescription,
        'issueImageUrl': issueImageUrl,
        'status': 'pending',
        'remotePickup': remotePickup,
        'workshopId': workshopId,
        'createdAt': FieldValue.serverTimestamp(),

        if (remotePickup) ...{
          'pickupAddress': validatedAddress!,
          'vehiclePhotoUrls': validatedPhotos,
        },
      });
      writeOrderNotification(tx, orderRef, workshopId, 'newRequest');
    });
  }

  Future<void> cancelCustomerOrder(String orderId) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || orderId.trim().isEmpty || orderId.contains('/')) {
      throw const WorkshopWorkflowException(
        'يرجى تسجيل الدخول والتحقق من الطلب.',
        'workflow_error_check_sign_in',
      );
    }
    final orderRef = _firestore.collection('orders').doc(orderId);
    final actorRef = _firestore.collection('users').doc(uid);
    await _firestore.runTransaction((tx) async {
      final order = (await tx.get(orderRef)).data();
      final actor = (await tx.get(actorRef)).data();
      if (_auth.currentUser?.uid != uid) {
        throw const WorkshopWorkflowException(
          'تغيّرت جلسة الدخول. يرجى تسجيل الدخول مجدداً.',
          'workflow_error_session_sign_in',
        );
      }
      CustomerOrderCancellation.validate(uid: uid, actor: actor, order: order);
      tx.update(orderRef, {'status': 'cancelled'});
      writeOrderNotification(
        tx,
        orderRef,
        order?['workshopId'],
        'orderCancelled',
      );
    });
  }

  Future<void> transitionWorkshopOrder({
    required String orderId,
    required String newStatus,
  }) async {
    final uid = _auth.currentUser?.uid;

    if (uid == null || orderId.isEmpty || orderId.contains('/')) {
      throw const WorkshopWorkflowException(
        'يرجى تسجيل الدخول والتحقق من الطلب.',
        'workflow_error_check_sign_in',
      );
    }

    final ref = _firestore.collection('orders').doc(orderId);

    await _firestore.runTransaction((tx) async {
      final snapshot = await tx.get(ref);
      final profile = await tx.get(_firestore.collection('users').doc(uid));

      final order = snapshot.data();

      if (_auth.currentUser?.uid != uid ||
          order == null ||
          profile.data()?['role'] != 'workshop') {
        throw const WorkshopWorkflowException(
          'الطلب غير موجود أو الحساب غير مخوّل كورشة.',
          'workflow_error_workshop_access',
        );
      }

      if (order['status'] == 'pending') {
        WorkshopWorkflow.validatePendingDecision(
          order: order,
          uid: uid,
          newStatus: newStatus,
        );

        tx.update(ref, {
          'status': newStatus,
          if (order['remotePickup'] == true && newStatus == 'accepted')
            'pickupStatus': 'awaitingDriver',
        });
        writeOrderNotification(
          tx,
          ref,
          order['customerId'],
          newStatus == 'accepted' ? 'orderAccepted' : 'orderRefused',
        );
        return;
      }

      final reportId = order['inspectionReportId'];
      final report =
          (newStatus == 'fixing' || newStatus == 'completed') &&
              order['status'] != 'ready' &&
              reportId is String &&
              reportId.trim().isNotEmpty &&
              !reportId.contains('/')
          ? (await tx.get(
              ref.collection('inspectionReports').doc(reportId),
            )).data()
          : null;

      WorkshopWorkflow.validate(
        order: order,
        report: report,
        orderId: orderId,
        uid: uid,
        newStatus: newStatus,
      );

      tx.update(ref, {
        'status': newStatus,
        if (newStatus == 'completed')
          'completedAt': FieldValue.serverTimestamp(),
      });
      if (newStatus == 'fixing' || newStatus == 'completed') {
        writeOrderNotification(
          tx,
          ref,
          order['customerId'],
          newStatus == 'fixing' ? 'maintenanceStarted' : 'vehicleReady',
        );
      }
    });
  }

  Future<void> assignPickupDriver({
    required String orderId,
    required String driverId,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null ||
        [
          orderId,
          driverId,
        ].any((id) => id.trim().isEmpty || id.contains('/'))) {
      throw const WorkshopWorkflowException('workshop_assignment_unavailable');
    }

    final users = _firestore.collection('users');
    final orderRef = _firestore.collection('orders').doc(orderId);
    final driverRef = users.doc(driverId);
    final taskRef = driverRef.collection('pickupTasks').doc(orderId);

    await _firestore.runTransaction((tx) async {
      final order = (await tx.get(orderRef)).data();
      final workshop = (await tx.get(users.doc(uid))).data();
      final driver = (await tx.get(driverRef)).data();
      final driverLabel = WorkshopWorkflow.validatePickupAssignment(
        order: order,
        workshop: workshop,
        driver: driver,
        workshopId: uid,
      );
      if (order == null || _auth.currentUser?.uid != uid) {
        throw const WorkshopWorkflowException(
          'workshop_assignment_unavailable',
        );
      }

      tx.update(orderRef, {
        'assignedDriverId': driverId,
        'assignedDriverName': driverLabel,
        'pickupStatus': 'assigned',
        'pickupAssignedAt': FieldValue.serverTimestamp(),
      });
      writeOrderNotification(
        tx,
        orderRef,
        order['customerId'],
        'driverAssigned',
      );
      writeOrderNotification(tx, orderRef, driverId, 'taskAssigned');
      tx.set(taskRef, {
        'workshopId': uid,
        'assignedDriverId': driverId,
        'pickupStatus': 'assigned',
        'assignedAt': FieldValue.serverTimestamp(),
        'carBrand': order['carBrand'] is String ? order['carBrand'] : '',
        'carModel': order['carModel'] is String ? order['carModel'] : '',
        'remotePickup': true,
        'pickupAddress': order['pickupAddress'],
        'vehiclePhotoUrls': order['vehiclePhotoUrls'],
      });
    });
  }

  static void validateSelectedWorkshop(
    String uid,
    Map<String, dynamic>? directory,
  ) {
    if (WorkshopDirectoryEntry.fromMap(uid, directory) == null) {
      throw const WorkshopWorkflowException(
        'الورشة المختارة غير موجودة أو لم تعد حساب ورشة.',
        'workflow_error_workshop_unavailable',
      );
    }
  }
}

class WorkshopWorkflowException implements Exception {
  final String message;

  const WorkshopWorkflowException(this.message, [this.messageKey]);

  final String? messageKey;

  String get localizedMessage => messageKey?.tr() ?? message;
}

class CustomerOrderCancellation {
  static bool isPending(Map<String, dynamic>? order) =>
      order?['status'] == 'pending' &&
      order?['assignedDriverId'] == null &&
      (order?['pickupStatus'] == null || order?['pickupStatus'] == 'pending');

  static void validate({
    required String uid,
    required Map<String, dynamic>? actor,
    required Map<String, dynamic>? order,
  }) {
    if (uid.isEmpty ||
        actor?['role'] != 'customer' ||
        order?['customerId'] != uid) {
      throw const WorkshopWorkflowException(
        'لا يمكنك إلغاء هذا الطلب.',
        'workflow_error_cannot_cancel',
      );
    }
    if (!isPending(order)) {
      throw const WorkshopWorkflowException(
        'لم يعد الطلب بانتظار القبول ولا يمكن إلغاؤه.',
        'workflow_error_too_late_cancel',
      );
    }
  }
}

/// Shared by the UI and the transaction.
/// Not server-enforced authorization.
class WorkshopWorkflow {
  static bool pickupAllowsInspection({
    required bool remotePickup,
    required Object? pickupStatus,
  }) => !remotePickup || pickupStatus == 'delivered';

  static bool canAssignPickupDriver({
    required bool remotePickup,
    required Object? status,
    required Object? pickupStatus,
    required Object? assignedDriverId,
  }) =>
      remotePickup &&
      status == 'accepted' &&
      (pickupStatus == null || pickupStatus == 'awaitingDriver') &&
      assignedDriverId == null;

  static String? driverLabel(Map<String, dynamic> profile) {
    for (final value in [profile['name'], profile['email']]) {
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  static String validatePickupAssignment({
    required Map<String, dynamic>? order,
    required Map<String, dynamic>? workshop,
    required Map<String, dynamic>? driver,
    required String workshopId,
  }) {
    if (workshopId.isEmpty ||
        workshop?['role'] != 'workshop' ||
        order == null ||
        order['workshopId'] != workshopId ||
        !canAssignPickupDriver(
          remotePickup: order['remotePickup'] == true,
          status: order['status'],
          pickupStatus: order['pickupStatus'],
          assignedDriverId: order['assignedDriverId'],
        ) ||
        driver == null ||
        driver['role'] != 'driver' ||
        driver['workshopId'] != workshopId) {
      throw const WorkshopWorkflowException('workshop_assignment_unavailable');
    }

    final label = driverLabel(driver);
    if (label == null) {
      throw const WorkshopWorkflowException('workshop_assignment_unavailable');
    }
    return label;
  }

  static void validatePendingDecision({
    required Map<String, dynamic> order,
    required String uid,
    required String newStatus,
  }) {
    if (uid.isEmpty ||
        order['status'] != 'pending' ||
        order['workshopId'] != uid ||
        !['accepted', 'refused'].contains(newStatus)) {
      throw const WorkshopWorkflowException(
        'لا يمكنك قبول أو رفض هذا الطلب؛ قد يكون تابعاً لورشة أخرى أو تغيّرت حالته.',
        'workflow_error_cannot_decide_order',
      );
    }
  }

  static bool reviewedRepairs({
    required Map<String, dynamic> order,
    required Map<String, dynamic>? report,
    required String orderId,
    required String uid,
  }) {
    if (order['inspectionReportId'] is! String ||
        (order['inspectionReportId'] as String).isEmpty ||
        report == null ||
        report['orderId'] != orderId ||
        report['workshopId'] != uid ||
        order['inspectionStatus'] != 'reviewed' ||
        report['status'] != 'reviewed') {
      throw const WorkshopWorkflowException(
        'يلزم تقرير مرتبط تمت مراجعته بعد اكتمال قرارات الزبون.',
        'workflow_error_reviewed_report',
      );
    }

    final raw = report['items'];
    if (report['schemaVersion'] == 2 && raw == null) {
      final count = report['itemCount'];
      final approved = report['approvedCount'];
      if (count is int &&
          count > 0 &&
          approved is int &&
          approved >= 0 &&
          approved <= count &&
          report['pendingCount'] == 0) {
        return approved > 0;
      }
      throw const WorkshopWorkflowException(
        'بيانات قطع التقرير غير مكتملة.',
        'workflow_error_incomplete_parts',
      );
    }

    if (raw is! List || raw.isEmpty) {
      throw const WorkshopWorkflowException(
        'بيانات قطع التقرير غير مكتملة.',
        'workflow_error_incomplete_parts',
      );
    }

    final ids = <String>{};
    var approved = false;

    for (final entry in raw) {
      if (entry is! Map) {
        throw const WorkshopWorkflowException(
          'بيانات إحدى القطع غير صالحة.',
          'workflow_error_invalid_part',
        );
      }

      final id = entry['id'],
          condition = entry['condition'],
          decision = entry['approvalStatus'];

      final price = entry['partPrice'], labor = entry['laborCost'];

      if (id is! String ||
          id.trim().isEmpty ||
          !ids.add(id) ||
          !['red', 'orange', 'green'].contains(condition) ||
          price is! num ||
          labor is! num ||
          !price.isFinite ||
          !labor.isFinite ||
          price < 0 ||
          labor < 0 ||
          !(price + labor).isFinite ||
          (condition == 'green' &&
              (decision != 'notRequired' || price != 0 || labor != 0)) ||
          (condition != 'green' &&
              !['approved', 'rejected'].contains(decision))) {
        throw const WorkshopWorkflowException(
          'بانتظار قرارات الزبون أو توجد بيانات غير صالحة في التقرير.',
          'workflow_error_decisions_or_invalid',
        );
      }

      if (condition != 'green' && decision == 'approved') {
        approved = true;
      }
    }

    return approved;
  }

  static String? nextStatus({
    required Map<String, dynamic> order,
    required Map<String, dynamic>? report,
    required String orderId,
    required String uid,
  }) {
    if (uid.isEmpty || order['workshopId'] != uid) {
      throw const WorkshopWorkflowException(
        'هذا الطلب غير تابع لورشتك.',
        'workflow_error_other_workshop',
      );
    }
    if (!pickupAllowsInspection(
      remotePickup: order['remotePickup'] == true,
      pickupStatus: order['pickupStatus'],
    )) {
      return null;
    }

    switch (order['status']) {
      case 'accepted':
        return 'inspecting';

      case 'inspecting':
      case 'pending_approval':
        return reviewedRepairs(
              order: order,
              report: report,
              orderId: orderId,
              uid: uid,
            )
            ? 'fixing'
            : 'completed';

      case 'fixing':
        if (!reviewedRepairs(
          order: order,
          report: report,
          orderId: orderId,
          uid: uid,
        )) {
          throw const WorkshopWorkflowException(
            'لا توجد إصلاحات موافق عليها لإنهاء الإصلاح.',
            'workflow_error_no_approved_repairs',
          );
        }
        return 'completed';

      // Compatibility only:
      // The latest stored order must already be ready.
      case 'ready':
        return 'completed';

      case 'completed':
        return null;

      default:
        throw const WorkshopWorkflowException(
          'لا يوجد انتقال صيانة متاح لهذه الحالة.',
          'workflow_error_no_maintenance_action',
        );
    }
  }

  static void validate({
    required Map<String, dynamic> order,
    required Map<String, dynamic>? report,
    required String orderId,
    required String uid,
    required String newStatus,
  }) {
    if (newStatus == 'ready' ||
        nextStatus(order: order, report: report, orderId: orderId, uid: uid) !=
            newStatus) {
      throw const WorkshopWorkflowException(
        'انتقال غير مسموح أو تغيّرت حالة الطلب. حدّث الشاشة.',
        'workflow_error_invalid_transition',
      );
    }
  }
}
