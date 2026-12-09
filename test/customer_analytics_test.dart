import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_go/models/customer_analytics.dart';
import 'package:garage_go/services/customer_analytics_service.dart';

final _asOf = DateTime.utc(2026, 12, 12, 12);
final _current = DateTime.utc(2026, 12, 5);
final _prior = DateTime.utc(2026, 11, 22);

CustomerAnalyticsDocument _order(
  String id, {
  DateTime? at,
  String? vehicle = 'one',
  String owner = 'customer',
  String status = 'completed',
}) => (
  id: id,
  data: {
    'customerId': owner,
    'status': status,
    'vehicleId': vehicle,
    'carModel': 'Recorded vehicle',
    'workshopId': 'workshop',
    'inspectionReportId': 'report-$id',
    'inspectionStatus': 'reviewed',
    if (at != null) 'completedAt': Timestamp.fromDate(at),
  },
);

Map<String, dynamic> _part(
  String id,
  String name,
  num price, {
  num labor = 0,
  String decision = 'approved',
  String? partId,
}) => {
  'id': id,
  'name': name,
  'condition': 'red',
  'partPrice': price,
  'laborCost': labor,
  'approvalStatus': decision,
  'partId': ?partId,
};

Map<String, dynamic> _report(
  String id,
  List<Map<String, dynamic>> parts, {
  String workshop = 'workshop',
  String status = 'reviewed',
}) => {'orderId': id, 'workshopId': workshop, 'status': status, 'items': parts};

CustomerAnalyticsData _prepare(
  List<CustomerAnalyticsDocument> orders,
  Map<String, Map<String, dynamic>> reports,
) => CustomerAnalyticsCalculator.prepare(
  customerId: 'customer',
  asOf: _asOf,
  vehicles: const [AnalyticsVehicle('one', 'First vehicle')],
  orders: orders,
  reports: reports,
);

void main() {
  test(
    'filters ownership, completions, Jordan months and the calendar year',
    () {
      final data = _prepare(
        [
          _order('current', at: DateTime.utc(2026, 11, 30, 21)),
          _order('previous', at: DateTime.utc(2026, 11, 30, 20, 59)),
          _order('january', at: DateTime.utc(2025, 12, 31, 21)),
          _order('last-year', at: DateTime.utc(2025, 12, 31, 20, 59)),
          _order('future', at: _asOf.add(const Duration(seconds: 1))),
          _order('foreign', at: _current, owner: 'other'),
          _order('cancelled', at: _current, status: 'cancelled'),
        ],
        {
          'current': _report('current', [_part('a', 'Brakes', 100, labor: 10)]),
          'previous': _report('previous', [_part('a', 'Brakes', 50)]),
          'january': _report('january', [_part('a', 'Brakes', 15)]),
        },
      );
      final result = CustomerAnalyticsCalculator.calculate(data);
      expect(result.months, hasLength(6));
      expect(result.current.visits, 1);
      expect(result.previous.visits, 1);
      expect(result.annual.visits, 3);
      expect(result.current.charges, 110);
      expect(result.annual.charges, 175);
      expect(result.chargeChange!.difference, 60);
      expect(result.chargeChange!.percentage, 120);
    },
  );

  test('deduplicates orders and bills only finalized approved F3 charges', () {
    final one = _order('one', at: _current);
    final data = _prepare(
      [
        one,
        one,
        _order('two', at: _current),
        _order('three', at: _prior),
        _order('four', at: _current, status: 'fixing'),
      ],
      {
        'one': _report('one', [
          _part('a', 'Brakes', 55, labor: 5),
          _part('b', 'Tyres', 100, decision: 'rejected'),
        ]),
        'two': _report('two', [_part('a', 'Tyres', 999, decision: 'rejected')]),
        'three': _report('three', [
          _part('a', 'Tyres', 500, decision: 'pending'),
        ]),
        'four': _report('four', [_part('a', 'Tyres', 1000)]),
      },
    );
    final result = CustomerAnalyticsCalculator.calculate(data);
    expect(result.current.visits, 2);
    expect(result.current.charges, 60);
    expect(result.current.average, 30);
    expect(result.previous.charges, isNull);
    expect(result.chargeChange, isNull);
  });

  test(
    'recurrence uses distinct visits, normalized names and verified vehicle IDs',
    () {
      final data = _prepare(
        [
          _order('a', at: _prior),
          _order('b', at: _current),
          _order('outside-window', at: DateTime.utc(2026, 10, 10)),
          _order('other-vehicle', at: _current, vehicle: 'two'),
          _order('unknown', at: _current, vehicle: null),
          _order('unknown-2', at: _prior, vehicle: null),
        ],
        {
          'a': _report('a', [
            _part('a1', 'Brake   Pads', 12),
            _part('a2', 'Brake Pads', 2),
          ]),
          'b': _report('b', [_part('b1', 'brake pads', 15)]),
          'outside-window': _report('outside-window', [
            _part('c', 'brake pads', 10),
          ]),
          'other-vehicle': _report('other-vehicle', [
            _part('d', 'brake pads', 31),
          ]),
          'unknown': _report('unknown', [_part('e', 'brake pads', 5)]),
          'unknown-2': _report('unknown-2', [_part('f', 'brake pads', 7)]),
        },
      );
      final all = CustomerAnalyticsCalculator.calculate(data);
      final onlyOne = CustomerAnalyticsCalculator.calculate(
        data,
        vehicleId: 'one',
      );
      final onlyTwo = CustomerAnalyticsCalculator.calculate(
        data,
        vehicleId: 'two',
      );
      final recent = all.repairs[RepairPeriod.last30Days]!.single;
      expect(recent.vehicleId, 'one');
      expect(recent.partName, 'brake pads');
      expect(recent.dates, [_current, _prior]);
      expect(all.repairs[RepairPeriod.thisYear]!.single.count, 3);
      expect(all.repairs[RepairPeriod.thisMonth], isEmpty);
      expect(all.visitsWithoutVehicleIds, 2);
      expect(all.current.charges, 51);
      expect(onlyOne.current.charges, 15);
      expect(onlyTwo.current.charges, 31);
      expect(onlyTwo.repairs[RepairPeriod.last30Days], isEmpty);
    },
  );

  test('stable part IDs match across names while report-row IDs do not', () {
    final data = _prepare(
      [_order('a', at: _prior), _order('b', at: _current)],
      {
        'a': _report('a', [
          _part('row1', 'Brake Pads', 10, partId: 'brake-pads'),
          _part('row2', 'Steering', 10),
        ]),
        'b': _report('b', [
          _part('row7', 'فحمات الفرامل', 10, partId: 'brake-pads'),
          _part('row2', 'Radiator', 10),
        ]),
      },
    );
    final result = CustomerAnalyticsCalculator.calculate(data);
    final recent = result.repairs[RepairPeriod.last30Days]!.single;
    expect(recent.partName, 'فحمات الفرامل');
    expect(recent.count, 2);
  });

  test('missing dates and foreign reports yield explicit limitations', () {
    final result = CustomerAnalyticsCalculator.calculate(
      _prepare(
        [
          _order('dated', at: _current),
          _order('undated'),
          _order('foreign-report', at: _current),
        ],
        {
          'dated': _report('dated', [_part('a', 'Brakes', 10)]),
          'foreign-report': _report('foreign-report', [
            _part('b', 'Brakes', 100),
          ], workshop: 'other'),
        },
      ),
    );
    expect(result.undatedVisits, 1);
    expect(result.current.visits, 2);
    expect(result.current.charges, 10);
    expect(result.current.missingCharges, 1);
    expect(result.current.average, isNull);
    expect(result.visitChange, isNull);
    expect(result.chargeChange, isNull);
    expect(result.repairs[RepairPeriod.thisMonth], isEmpty);
  });

  test(
    'empty baselines keep zero totals and omit percentages without division',
    () {
      final empty = CustomerAnalyticsCalculator.calculate(_prepare([], {}));
      expect(empty.current.charges, 0);
      expect(empty.annual.charges, 0);
      expect(empty.visitChange!.percentage, isNull);
      expect(empty.chargeChange!.percentage, isNull);
      expect(empty.current.average, isNull);
      expect(empty.repairs.values, everyElement(isEmpty));
    },
  );
}
