import 'package:flutter_test/flutter_test.dart';
import 'package:garage_go/services/order_service.dart';

void main() {
  test(
    'Pickup assignment validates the accepted order and driver ownership',
    () {
      const order = {
        'status': 'accepted',
        'remotePickup': true,
        'workshopId': 'shop',
      };
      const workshop = {'role': 'workshop'};
      const driver = {
        'role': 'driver',
        'workshopId': 'shop',
        'name': '  Registered Driver  ',
        'email': 'driver@example.com',
      };
      String validate({
        Map<String, dynamic> data = order,
        Map<String, dynamic> owner = workshop,
        Map<String, dynamic> profile = driver,
      }) => WorkshopWorkflow.validatePickupAssignment(
        order: data,
        workshop: owner,
        driver: profile,
        workshopId: 'shop',
      );

      expect(validate(), 'Registered Driver');
      expect(
        validate(data: {...order, 'pickupStatus': 'awaitingDriver'}),
        'Registered Driver',
      );
      expect(
        validate(profile: {...driver, 'name': null}),
        'driver@example.com',
      );
      for (final invalidOrder in [
        {...order, 'status': 'pending'},
        {...order, 'status': 'cancelled'},
        {...order, 'remotePickup': false},
        {...order, 'workshopId': 'other'},
        {...order, 'assignedDriverId': 'another-driver'},
        {...order, 'pickupStatus': 'assigned'},
        {...order, 'pickupStatus': 'delivered'},
      ]) {
        expect(
          () => validate(data: invalidOrder),
          throwsA(isA<WorkshopWorkflowException>()),
        );
      }
      expect(
        () => validate(profile: {...driver, 'workshopId': 'other'}),
        throwsA(isA<WorkshopWorkflowException>()),
      );
      expect(
        () => validate(profile: {...driver, 'role': 'customer'}),
        throwsA(isA<WorkshopWorkflowException>()),
      );
      expect(
        () => validate(owner: {'role': 'driver'}),
        throwsA(isA<WorkshopWorkflowException>()),
      );
    },
  );

  test('Remote inspection requires delivery while drop-off can proceed', () {
    String? next(Map<String, dynamic> order) => WorkshopWorkflow.nextStatus(
      order: {'workshopId': 'shop', 'status': 'accepted', ...order},
      report: null,
      orderId: 'order',
      uid: 'shop',
    );

    for (final pickupStatus in [
      null,
      'awaitingDriver',
      'assigned',
      'collected',
    ]) {
      expect(
        next({'remotePickup': true, 'pickupStatus': pickupStatus}),
        isNull,
      );
    }
    expect(
      next({'remotePickup': true, 'pickupStatus': 'delivered'}),
      'inspecting',
    );
    expect(next({}), 'inspecting');
  });

  test('Only approved directory projections are eligible destinations', () {
    expect(
      () => OrderService.validateSelectedWorkshop('shop', {
        'workshopId': 'shop',
        'displayName': 'Workshop',
        'approved': true,
      }),
      returnsNormally,
    );
    expect(
      () => OrderService.validateSelectedWorkshop('shop', {
        'workshopId': 'shop',
        'displayName': 'Workshop',
        'approved': false,
      }),
      throwsA(isA<WorkshopWorkflowException>()),
    );
  });
  test(
    'Missing, invalid, public and non-workshop destinations are rejected',
    () {
      for (final uid in ['', 'all', 'a/b']) {
        expect(
          () =>
              OrderService.validateSelectedWorkshop(uid, {'role': 'workshop'}),
          throwsA(isA<WorkshopWorkflowException>()),
        );
      }
      for (final profile in <Map<String, dynamic>?>[
        null,
        {},
        {'role': 'customer'},
      ]) {
        expect(
          () => OrderService.validateSelectedWorkshop('shop', profile),
          throwsA(isA<WorkshopWorkflowException>()),
        );
      }
    },
  );
  test(
    'Only assigned workshop can accept or refuse a directed pending order',
    () {
      for (final status in ['accepted', 'refused']) {
        expect(
          () => WorkshopWorkflow.validatePendingDecision(
            order: {'status': 'pending', 'workshopId': 'shop'},
            uid: 'shop',
            newStatus: status,
          ),
          returnsNormally,
        );
        expect(
          () => WorkshopWorkflow.validatePendingDecision(
            order: {'status': 'pending', 'workshopId': 'shop'},
            uid: 'other',
            newStatus: status,
          ),
          throwsA(isA<WorkshopWorkflowException>()),
        );
      }
    },
  );
  test(
    'Legacy broadcasts, repeated decisions and skipped steps are rejected',
    () {
      for (final data in [
        {'status': 'pending', 'workshopId': 'all'},
        {'status': 'accepted', 'workshopId': 'shop'},
        {'status': 'refused', 'workshopId': 'shop'},
      ]) {
        expect(
          () => WorkshopWorkflow.validatePendingDecision(
            order: data,
            uid: 'shop',
            newStatus: 'accepted',
          ),
          throwsA(isA<WorkshopWorkflowException>()),
        );
      }
      expect(
        () => WorkshopWorkflow.validatePendingDecision(
          order: {'status': 'pending', 'workshopId': 'shop'},
          uid: 'shop',
          newStatus: 'fixing',
        ),
        throwsA(isA<WorkshopWorkflowException>()),
      );
    },
  );
}
