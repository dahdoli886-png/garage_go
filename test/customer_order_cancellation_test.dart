import 'package:flutter_test/flutter_test.dart';
import 'package:garage_go/services/order_service.dart';

void main() {
  const actor = {'role': 'customer'};
  const pending = <String, dynamic>{
    'customerId': 'customer',
    'workshopId': 'workshop',
    'status': 'pending',
  };

  void cancel(
    Map<String, dynamic>? order, {
    String uid = 'customer',
    Map<String, dynamic>? identity = actor,
  }) => CustomerOrderCancellation.validate(
    uid: uid,
    actor: identity,
    order: order,
  );

  void accept(Map<String, dynamic> order) =>
      WorkshopWorkflow.validatePendingDecision(
        order: order,
        uid: 'workshop',
        newStatus: 'accepted',
      );

  final declined = throwsA(isA<WorkshopWorkflowException>());
  test('owner may cancel a pending drop-off or remote pickup', () {
    expect(() => cancel(pending), returnsNormally);
    expect(
      () =>
          cancel({...pending, 'remotePickup': true, 'pickupStatus': 'pending'}),
      returnsNormally,
    );
  });

  test(
    'rejects missing orders, signed-out users, non-owners and non-customers',
    () {
      expect(() => cancel(null), declined);
      expect(() => cancel(pending, uid: ''), declined);
      expect(() => cancel(pending, uid: 'other'), declined);
      expect(() => cancel(pending, identity: null), declined);
      expect(() => cancel(pending, identity: {'role': 'workshop'}), declined);
    },
  );

  test('a retry sees the winner of competing acceptance and cancellation', () {
    cancel(pending);
    accept(pending);
    expect(() => cancel({...pending, 'status': 'accepted'}), declined);
    expect(() => accept({...pending, 'status': 'cancelled'}), declined);
    expect(() => cancel({...pending, 'status': 'cancelled'}), declined);
  });

  test(
    'even an inconsistent pending record cannot cancel an assigned pickup',
    () {
      expect(
        () => cancel({...pending, 'assignedDriverId': 'driver'}),
        declined,
      );
      expect(() => cancel({...pending, 'pickupStatus': 'assigned'}), declined);
    },
  );
}
