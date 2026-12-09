import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_go/models/service_review.dart';
import 'package:garage_go/models/workshop_analytics.dart';
import 'package:garage_go/services/workshop_analytics_service.dart';

final _asOf = DateTime.utc(2026, 12, 6, 14);
final _current = DateTime.utc(2026, 12, 2);
final _previous = DateTime.utc(2026, 11, 19);

AnalyticsDocument _order(
  String id, {
  DateTime? at,
  String workshop = 'shop',
  String status = 'completed',
  String? vehicle = 'vehicle',
}) => (
  id: id,
  data: {
    'workshopId': workshop,
    'vehicleId': vehicle,
    'status': status,
    if (at != null) 'completedAt': Timestamp.fromDate(at),
    'inspectionReportId': 'report-$id',
    'inspectionStatus': 'reviewed',
  },
);

Map<String, dynamic> _part(
  String id,
  num price, {
  num labor = 0,
  String decision = 'approved',
  String condition = 'red',
}) => {
  'id': id,
  'partPrice': price,
  'laborCost': labor,
  'condition': condition,
  'approvalStatus': decision,
};

Map<String, dynamic> _report(
  String id,
  List<Map<String, dynamic>> items, {
  String workshop = 'shop',
}) => {
  'orderId': id,
  'workshopId': workshop,
  'status': 'reviewed',
  'items': items,
};

AnalyticsDocument _review(
  String id,
  int rating, {
  DateTime? at,
  String workshop = 'shop',
  String? orderId,
  List<String> categories = const [],
}) => (
  id: id,
  data: {
    'workshopId': workshop,
    'orderId': orderId ?? id,
    'rating': rating,
    if (at != null) 'createdAt': Timestamp.fromDate(at),
    'feedbackCategories': categories,
  },
);

WorkshopAnalytics _calculate({
  List<AnalyticsDocument> orders = const [],
  List<AnalyticsDocument> reviews = const [],
  Map<String, Map<String, dynamic>> reports = const {},
}) => WorkshopAnalyticsCalculator.calculate(
  workshopId: 'shop',
  asOf: _asOf,
  orders: orders,
  reviews: reviews,
  reports: reports,
);

void main() {
  test('uses half-open Jordan months across UTC and year boundaries', () {
    final december = JordanMonth.at(_asOf);
    expect(december.startUtc, DateTime.utc(2026, 11, 30, 21));
    expect(december.endUtc, DateTime.utc(2026, 12, 31, 21));
    expect(december.shift(1).year, 2027);
    expect(december.shift(1).month, 1);

    final start = december.startUtc;
    final before = start.subtract(const Duration(milliseconds: 1));
    final result = _calculate(
      orders: [
        _order('a', at: before),
        _order('b', at: start),
        _order('c', at: _asOf.add(const Duration(seconds: 1))),
        _order('d'),
        _order('e', at: december.shift(-6).startUtc),
      ],
      reviews: [
        _review('a', 3, at: before),
        _review('b', 4, at: start),
      ],
    );
    expect(result.months, hasLength(6));
    expect(result.current.completedOrders, 1);
    expect(result.previous.completedOrders, 1);
    expect(result.current.ratings.average, 4);
    expect(result.previous.ratings.average, 3);
    expect(result.ordersWithoutCompletionDate, 1);
  });

  test('charges include approved parts and labor once per completed order', () {
    final a = _order('a', at: _current);
    final result = _calculate(
      orders: [
        a,
        a,
        _order('b', at: _current),
        _order('cancelled', at: _current, status: 'cancelled'),
      ],
      reports: {
        'a': _report('a', [
          _part('approved', 15, labor: 5),
          _part('rejected', 100, labor: 20, decision: 'rejected'),
          _part('healthy', 0, decision: 'notRequired', condition: 'green'),
        ]),
        'b': _report('b', [_part('rejected', 50, decision: 'rejected')]),
        'cancelled': _report('cancelled', [_part('x', 500)]),
      },
    );
    expect(result.current.completedOrders, 2);
    expect(result.current.uniqueVehicles, 1);
    expect(result.current.charges, 20);
    expect(result.current.averageCharge, 10);
  });

  test('missing or unfinalized reports never enter charges as zeros', () {
    final result = _calculate(
      orders: [
        _order('valid', at: _current),
        _order('missing', at: _current, vehicle: null),
        _order('pending', at: _previous),
        _order('foreign', at: _previous),
      ],
      reports: {
        'valid': _report('valid', [_part('x', 40)]),
        'pending': _report('pending', [_part('x', 600, decision: 'pending')]),
        'foreign': _report('foreign', [_part('x', 600)], workshop: 'other'),
      },
    );
    expect(result.current.charges, 40);
    expect(result.current.ordersWithoutCharges, 1);
    expect(result.current.ordersWithoutVehicleIds, 1);
    expect(result.current.averageCharge, isNull);
    expect(result.previous.charges, isNull);
    expect(result.previous.ordersWithoutCharges, 2);
    expect(result.insights, isEmpty);
  });

  test('monthly changes have signed differences and no percentage at zero', () {
    expect(const AnalyticsChange(150, 100).difference, 50);
    expect(const AnalyticsChange(150, 100).percentage, 50);
    expect(const AnalyticsChange(0, 100).percentage, -100);
    expect(const AnalyticsChange(2, 0).difference, 2);
    expect(const AnalyticsChange(2, 0).percentage, isNull);
    expect(const AnalyticsChange(0, 0).percentage, isNull);
  });

  test('empty data returns a real zero count and no rating or insights', () {
    final result = _calculate();
    expect(result.current.completedOrders, 0);
    expect(result.current.charges, 0);
    expect(result.current.averageCharge, isNull);
    expect(result.current.issuePercentage(ReviewCategory.pricing), isNull);
    expect(result.overallRating.average, isNull);
    expect(result.insights, isEmpty);
  });

  test(
    'ratings and issues are scoped, deduplicated, and use all period reviews',
    () {
      final complaint = _review(
        'a',
        1,
        at: _current,
        categories: ['pricing', 'pricing'],
      );
      final result = _calculate(
        orders: [_order('other', at: _current, workshop: 'other')],
        reviews: [
          complaint,
          complaint,
          _review(
            'b',
            2,
            at: _current,
            categories: ['pricing', 'communication'],
          ),
          _review('c', 5, at: _current, categories: ['pricing']),
          _review('d', 4, at: _previous),
          _review('undated', 3),
          _review('foreign', 1, workshop: 'other', at: _current),
          _review('duplicate-key', 1, orderId: 'a', at: _current),
        ],
      );
      expect(result.current.completedOrders, 0);
      expect(result.current.ratings.average, closeTo(8 / 3, 0.0001));
      expect(result.current.ratings.distribution, {
        1: 1,
        2: 1,
        3: 0,
        4: 0,
        5: 1,
      });
      expect(result.overallRating.reviewCount, 5);
      expect(result.overallRating.average, 3);
      expect(result.reviewsWithoutDate, 1);
      expect(result.current.negativeCategories, {
        ReviewCategory.pricing: 2,
        ReviewCategory.communication: 1,
      });
      expect(
        result.current.issuePercentage(ReviewCategory.pricing),
        closeTo(200 / 3, 0.0001),
      );
      expect(result.insights.single.category, ReviewCategory.pricing);
    },
  );

  test('insights describe supported changes and repeated issues only', () {
    final result = _calculate(
      orders: [
        _order('a', at: _current),
        _order('b', at: _current),
        _order('p', at: _previous),
      ],
      reports: {
        'a': _report('a', [_part('x', 30)]),
        'b': _report('b', [_part('x', 20)]),
        'p': _report('p', [_part('x', 40)]),
      },
      reviews: [
        _review('a', 2, at: _current, categories: ['repairQuality']),
        _review('b', 3, at: _current, categories: ['repairQuality']),
        _review('c', 4, at: _current),
        for (var i = 0; i < 3; i++) _review('p$i', 5, at: _previous),
      ],
    );
    expect(result.insights.map((item) => item.type), [
      WorkshopInsightType.ordersIncreased,
      WorkshopInsightType.chargesIncreased,
      WorkshopInsightType.ratingDeclined,
      WorkshopInsightType.repeatedIssue,
    ]);
    expect(result.insights[1].change!.percentage, 25);
    expect(result.insights[2].change!.previous, 5);
    expect(result.insights[2].change!.current, 3);
  });
}
