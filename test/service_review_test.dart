import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_go/models/service_review.dart';
import 'package:garage_go/services/review_service.dart';

const _order = {
  'status': 'completed',
  'customerId': 'customer',
  'workshopId': 'workshop',
  'vehicleId': 'vehicle',
};
const _actor = {'role': 'customer'};
final _receivedAt = Timestamp.fromMillisecondsSinceEpoch(1000);

ServiceReview _review({
  Map<String, dynamic> changes = const {},
  String uid = 'customer',
  Map<String, dynamic> actor = _actor,
  Object? rating = 5,
  Set<ReviewCategory> categories = const {},
  String comment = '',
  bool duplicate = false,
}) => ReviewPolicy.prepareReview(
  orderId: 'order',
  uid: uid,
  actor: actor,
  order: {..._order, 'customerReceivedAt': _receivedAt, ...changes},
  alreadyReviewed: duplicate,
  rating: rating,
  categories: categories,
  comment: comment,
);

Matcher _fails(String key) => throwsA(
  isA<ReviewException>().having((error) => error.messageKey, 'key', key),
);

void main() {
  test('unfinished maintenance blocks receipt and review', () {
    expect(
      () => _review(changes: {'status': 'fixing'}),
      _fails('review_maintenance_required'),
    );
    expect(
      () => ReviewPolicy.validateCompletedOrder(
        uid: 'customer',
        actor: _actor,
        order: {..._order, 'status': 'inspecting'},
      ),
      _fails('review_maintenance_required'),
    );
  });

  test('remote delivery to the workshop is separate from customer receipt', () {
    expect(
      () => _review(
        changes: {
          'remotePickup': true,
          'pickupStatus': 'delivered',
          'customerReceivedAt': null,
        },
      ),
      _fails('review_receipt_required'),
    );
  });

  test('review and receipt require the customer who owns the order', () {
    expect(() => _review(uid: 'other'), _fails('review_not_owner'));
    expect(
      () => _review(actor: {'role': 'workshop'}),
      _fails('review_not_owner'),
    );
    expect(
      () => ReviewPolicy.validateCompletedOrder(
        uid: 'other',
        actor: _actor,
        order: _order,
      ),
      _fails('review_not_owner'),
    );
  });

  test('only integer ratings from one to five are valid', () {
    for (final rating in [0, 6, 3.5, 5.0, '5', null]) {
      expect(() => _review(rating: rating), _fails('review_rating_invalid'));
    }
  });

  test('ratings 1–3 require both category and nonblank explanation', () {
    for (final rating in [1, 2, 3]) {
      expect(
        () => _review(rating: rating, comment: 'Late'),
        _fails('review_negative_required'),
      );
      expect(
        () => _review(
          rating: rating,
          categories: {ReviewCategory.completionTime},
          comment: '  ',
        ),
        _fails('review_negative_required'),
      );
      expect(
        _review(
          rating: rating,
          categories: {ReviewCategory.completionTime},
          comment: '  Late  ',
        ).comment,
        'Late',
      );
    }
  });

  test('positive feedback is optional except for the Other category', () {
    expect(_review(rating: 4).categories, isEmpty);
    expect(_review().comment, isEmpty);
    expect(
      () => _review(categories: {ReviewCategory.other}),
      _fails('review_other_required'),
    );
  });

  test(
    'duplicate reviews are rejected and the workshop comes from the order',
    () {
      expect(() => _review(duplicate: true), _fails('review_duplicate'));
      expect(
        () => _review(changes: {'workshopId': 'all'}),
        _fails('review_workshop_invalid'),
      );
      final review = _review(changes: {'workshopId': 'different-workshop'});
      expect(review.orderId, 'order');
      expect(review.customerId, 'customer');
      expect(review.workshopId, 'different-workshop');
      expect(review.vehicleId, 'vehicle');
      expect(
        _review(changes: {'vehicleId': null}).toCreateMap(),
        isNot(contains('vehicleId')),
      );
    },
  );

  test(
    'completed and received drop-off and pickup orders can both be rated',
    () {
      expect(_review().rating, 5);
      expect(
        () => _review(categories: {ReviewCategory.pickupDelivery}),
        _fails('review_category_invalid'),
      );
      final pickup = _review(
        changes: {'remotePickup': true, 'pickupStatus': 'delivered'},
        categories: {ReviewCategory.pickupDelivery},
      );
      expect(pickup.toCreateMap()['feedbackCategories'], ['pickupDelivery']);
    },
  );

  test(
    'summary calculates the average, count, and histogram from real stars',
    () {
      final summary = WorkshopRatingSummary.fromRatings([
        5,
        5,
        2,
        3,
        0,
        7,
        '5',
      ]);
      expect(summary.reviewCount, 4);
      expect(summary.average, 3.75);
      expect(summary.distribution, {1: 0, 2: 1, 3: 1, 4: 0, 5: 2});
      final empty = WorkshopRatingSummary.fromRatings([]);
      expect(empty.average, isNull);
      expect(empty.reviewCount, 0);
      expect(empty.distribution.values, everyElement(0));
    },
  );
}
