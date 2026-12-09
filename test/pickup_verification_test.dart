import 'package:flutter_test/flutter_test.dart';
import 'package:garage_go/services/order_service.dart';
import 'package:garage_go/services/pickup_verification_service.dart';

const _driver = {'role': 'driver', 'workshopId': 'shop'};
const _workshop = {'role': 'workshop'};
const _original = 'https://example.com/customer.jpg';
const _evidence = 'https://example.com/discrepancy.jpg';
const _taskDetails = {
  'remotePickup': true,
  'workshopId': 'shop',
  'assignedDriverId': 'driver',
  'vehiclePhotoUrls': [_original],
};
const _task = {..._taskDetails, 'pickupStatus': 'assigned'};
const _arrived = {..._taskDetails, 'pickupStatus': 'arrived'};
final _invalid = throwsA(isA<PickupVerificationException>());

Map<String, dynamic> _submit({
  PickupCondition condition = PickupCondition.matching,
  List<String> photos = const [],
  Map<String, dynamic> task = _arrived,
  Map<String, dynamic> actor = _driver,
  String uid = 'driver',
}) => PickupVerification.driverUpdate(
  uid: uid,
  actor: actor,
  task: task,
  condition: condition,
  discrepancyPhotoUrls: photos,
  notes: '  Driver note  ',
  timestamp: 'submitted time',
);

({Map<String, dynamic> order, Map<String, dynamic> task}) _decide({
  required Map<String, dynamic> submission,
  required bool approve,
  String uid = 'shop',
  Map<String, dynamic> actor = _workshop,
  Map<String, dynamic> driver = _driver,
  Map<String, dynamic> orderChanges = const {},
  Map<String, dynamic> taskChanges = const {},
}) => PickupVerification.workshopDecision(
  uid: uid,
  actor: actor,
  order: {..._task, 'status': 'accepted', ...submission, ...orderChanges},
  task: {..._task, ...submission, ...taskChanges},
  driver: driver,
  approve: approve,
  timestamp: 'decision time',
);

void main() {
  test('six discrepancy photos are accepted and a seventh is blocked', () {
    final photos = List.generate(
      7,
      (index) => 'https://example.com/photo-$index.jpg',
    );
    final result = _submit(
      condition: PickupCondition.nonMatching,
      photos: photos.take(6).toList(),
    );
    expect(result['discrepancyPhotoUrls'], hasLength(6));
    expect(
      () => _submit(condition: PickupCondition.nonMatching, photos: photos),
      throwsA(
        isA<PickupVerificationException>().having(
          (error) => error.messageKey,
          'messageKey',
          'pickup_discrepancy_limit',
        ),
      ),
    );
  });

  test('assigned driver can record arrival once with a timestamp', () {
    Map<String, dynamic> arrive(Map<String, dynamic> task) =>
        PickupVerification.driverUpdate(
          uid: 'driver',
          actor: _driver,
          task: task,
          timestamp: 'arrival time',
        );
    expect(arrive(_task), {
      'pickupStatus': 'arrived',
      'pickupArrivedAt': 'arrival time',
    });
    expect(() => arrive(_arrived), _invalid);
  });

  test('matching submits without evidence and waits for workshop approval', () {
    final result = _submit();
    expect(result, {
      'pickupStatus': 'awaitingWorkshopApproval',
      'pickupCondition': 'matching',
      'discrepancyPhotoUrls': isEmpty,
      'pickupVerificationNotes': 'Driver note',
      'pickupVerifiedAt': 'submitted time',
    });
    expect(() => _submit(task: _task), _invalid);
    expect(() => _submit(task: {..._task, ...result}), _invalid);
  });

  test('non-matching requires valid new evidence and preserves originals', () {
    for (final photos in <List<String>>[
      [],
      ['http://example.com/image'],
      [_original],
    ]) {
      expect(
        () => _submit(condition: PickupCondition.nonMatching, photos: photos),
        _invalid,
      );
    }
    final result = _submit(
      condition: PickupCondition.nonMatching,
      photos: [_evidence, 'https://example.com/second.jpg'],
    );
    expect(result['pickupCondition'], 'nonMatching');
    expect(result['pickupStatus'], 'awaitingWorkshopApproval');
    expect(result['discrepancyPhotoUrls'], hasLength(2));
    expect(result, isNot(contains('vehiclePhotoUrls')));
  });

  test('the workshop can approve either submitted outcome', () {
    for (final submission in [
      _submit(),
      _submit(condition: PickupCondition.nonMatching, photos: [_evidence]),
    ]) {
      final result = _decide(submission: submission, approve: true);
      expect(result.order, result.task);
      expect(result.task, {
        'pickupStatus': 'approved',
        'pickupDecision': 'approved',
        'pickupDecisionAt': 'decision time',
        'pickupDecidedBy': 'shop',
      });
    }
  });

  test('rejection cancels the order and preserves a rejected driver task', () {
    final result = _decide(submission: _submit(), approve: false);
    expect(result.task['pickupStatus'], 'rejected');
    expect(result.task['pickupDecision'], 'rejected');
    expect(result.task['pickupDecisionAt'], 'decision time');
    expect(result.order, {...result.task, 'status': 'cancelled'});
  });

  test(
    'delivery keeps order acceptance and unlocks the existing inspection',
    () {
      final approval = _decide(submission: _submit(), approve: true);
      final delivery = PickupVerification.driverDelivery(
        uid: 'driver',
        actor: _driver,
        task: {..._task, ...approval.task},
        timestamp: 'delivery time',
      );
      expect(delivery, {
        'pickupStatus': 'delivered',
        'deliveredAt': 'delivery time',
      });

      final order = {
        ..._task,
        'status': 'accepted',
        ...approval.order,
        ...delivery,
      };
      expect(order['status'], 'accepted');
      expect(
        WorkshopWorkflow.nextStatus(
          order: order,
          report: null,
          orderId: 'order',
          uid: 'shop',
        ),
        'inspecting',
      );
    },
  );

  test(
    'delivery requires a recorded workshop approval and the assigned driver',
    () {
      final approval = _decide(submission: _submit(), approve: true);
      final approved = {..._task, ...approval.task};
      final rejection = _decide(submission: _submit(), approve: false);
      void deliver(
        Map<String, dynamic> task, {
        String uid = 'driver',
        Map<String, dynamic> actor = _driver,
      }) => PickupVerification.driverDelivery(
        uid: uid,
        actor: actor,
        task: task,
        timestamp: 'delivery time',
      );

      for (final task in [
        _task,
        _arrived,
        {..._task, ..._submit()},
        {..._task, ...rejection.task},
        {...approved, 'pickupDecision': 'rejected'},
        {...approved, 'pickupDecidedBy': 'other'},
        {...approved, 'pickupDecisionAt': null},
        {...approved, 'pickupStatus': 'delivered'},
        {...approved, 'completed': true},
        {...approved, 'deliveredAt': 'delivery time'},
      ]) {
        expect(() => deliver(task), _invalid);
      }
      expect(() => deliver(approved, uid: 'other-driver'), _invalid);
      expect(() => deliver(approved, actor: _workshop), _invalid);
      expect(
        () => deliver(approved, actor: {..._driver, 'workshopId': 'other'}),
        _invalid,
      );
    },
  );

  test('rejects unrelated drivers, workshops, and wrong actor roles', () {
    expect(() => _submit(uid: 'other-driver'), _invalid);
    expect(() => _submit(actor: {..._driver, 'workshopId': 'other'}), _invalid);
    expect(() => _submit(actor: _workshop), _invalid);
    final submission = _submit();
    expect(
      () => _decide(submission: submission, approve: true, uid: 'other'),
      _invalid,
    );
    expect(
      () => _decide(submission: submission, approve: false, actor: _driver),
      _invalid,
    );
    expect(
      () => _decide(
        submission: submission,
        approve: true,
        driver: {..._driver, 'workshopId': 'other'},
      ),
      _invalid,
    );
  });

  test(
    'rejects duplicate decisions and inconsistent verification evidence',
    () {
      final submission = _submit();
      for (final approve in [true, false]) {
        final decision = _decide(submission: submission, approve: approve);
        expect(
          () => _decide(
            submission: submission,
            approve: !approve,
            orderChanges: decision.order,
            taskChanges: decision.task,
          ),
          _invalid,
        );
      }
      expect(
        () => _decide(
          submission: submission,
          approve: true,
          taskChanges: {
            'discrepancyPhotoUrls': [_evidence],
          },
        ),
        _invalid,
      );
      expect(
        () => _decide(submission: {'pickupStatus': 'arrived'}, approve: true),
        _invalid,
      );
    },
  );

  test('final approval still cannot unlock maintenance without delivery', () {
    String? next({required bool remotePickup, required String pickupStatus}) =>
        WorkshopWorkflow.nextStatus(
          order: {
            'workshopId': 'shop',
            'status': 'accepted',
            'remotePickup': remotePickup,
            'pickupStatus': pickupStatus,
          },
          report: null,
          orderId: 'order',
          uid: 'shop',
        );
    for (final status in [
      'arrived',
      'awaitingWorkshopApproval',
      'approved',
      'rejected',
    ]) {
      expect(next(remotePickup: true, pickupStatus: status), isNull);
    }
    expect(next(remotePickup: true, pickupStatus: 'delivered'), 'inspecting');
    expect(next(remotePickup: false, pickupStatus: 'approved'), 'inspecting');
  });
}
