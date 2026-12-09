import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_go/models/inspection_report_model.dart';
import 'package:garage_go/models/customer_analytics.dart';
import 'package:garage_go/services/customer_analytics_service.dart';
import 'package:garage_go/services/inspection_report_storage.dart';
import 'package:garage_go/services/order_service.dart';
import 'package:garage_go/services/workshop_analytics_service.dart';

final _asOf = DateTime.utc(2026, 12, 10);
final _completed = Timestamp.fromDate(DateTime.utc(2026, 12, 4));

Map<String, dynamic> _part(int index, String decision, String condition) => {
  'id': 'part-$index',
  'name': index == 0 ? 'Brakes' : 'Part $index',
  'ordinal': index,
  'condition': condition,
  'approvalStatus': decision,
  'partPrice': condition == 'green' ? 0 : index + 10,
  'laborCost': condition == 'green' ? 0 : 2,
  'notes': 'Recorded by the workshop',
};

Map<String, dynamic> _header(String id, int count, int approved) => {
  'orderId': id,
  'workshopId': 'workshop',
  'status': 'reviewed',
  'schemaVersion': 2,
  'itemCount': count,
  'pendingCount': 0,
  'approvedCount': approved,
  'revision': count - 1,
  'createdAt': _completed,
};

({String id, Map<String, dynamic> data}) _order(String id) => (
  id: id,
  data: {
    'workshopId': 'workshop',
    'customerId': 'customer',
    'vehicleId': 'vehicle',
    'status': 'completed',
    'completedAt': _completed,
    'inspectionReportId': 'report-$id',
    'inspectionStatus': 'reviewed',
  },
);

List<({String id, Map<String, dynamic> data})> _items(int count) => [
  for (var index = 0; index < count; index++)
    (
      id: 'part-$index',
      data: _part(
        index,
        index == count - 1
            ? 'notRequired'
            : index.isEven
            ? 'approved'
            : 'rejected',
        index == count - 1
            ? 'green'
            : index.isEven
            ? 'red'
            : 'orange',
      ),
    ),
];

void main() {
  for (final count in [5, 10, 20]) {
    test('hydrates $count ordered items and computes approved-only costs', () {
      final documents = _items(count);
      final total = documents
          .where((item) => item.data['approvalStatus'] == 'approved')
          .fold<num>(
            0,
            (subtotal, item) =>
                subtotal +
                (item.data['partPrice'] as num) +
                (item.data['laborCost'] as num),
          );
      final raw = InspectionReportStorage.withItems(
        _header('first', count, count ~/ 2),
        documents,
      );
      final report = InspectionReport.fromMap('report-first', raw);
      expect(report.items, hasLength(count));
      expect(report.totalApprovedCost, total);
      final order = _order('first');
      final second = _order('second');
      final reports = {
        order.id: raw,
        second.id: InspectionReportStorage.withItems(
          _header(second.id, count, count ~/ 2),
          documents,
        ),
      };
      final workshop = WorkshopAnalyticsCalculator.calculate(
        workshopId: 'workshop',
        asOf: _asOf,
        orders: [order, second],
        reviews: [],
        reports: reports,
      );
      expect(workshop.current.charges, total * 2);
      final customer = CustomerAnalyticsCalculator.prepare(
        customerId: 'customer',
        asOf: _asOf,
        vehicles: [],
        orders: [order, second],
        reports: reports,
      );
      final summary = CustomerAnalyticsCalculator.calculate(customer);
      expect(summary.current.charges, total * 2);
      expect(summary.repairs[RepairPeriod.last30Days], hasLength(count ~/ 2));
      expect(
        customer.visits.every(
          (visit) => visit.parts.any((part) => part.name == 'Brakes'),
        ),
        isTrue,
      );
    });
  }

  test('does not accept missing or inconsistent item documents', () {
    final docs = _items(5);
    expect(
      () => InspectionReportStorage.withItems(
        _header('first', 5, 2),
        docs.take(4).toList(),
      ),
      throwsFormatException,
    );
    expect(
      () => InspectionReportStorage.withItems(_header('first', 5, 1), docs),
      throwsFormatException,
    );
    expect(
      () => InspectionReportStorage.withItems(
        _header('first', 5, 2),
        docs.reversed.toList(),
      ),
      throwsFormatException,
    );
  });

  test(
    'legacy report arrays are read in full and still drive the maintenance gate',
    () {
      final docs = _items(20);
      final raw = {
        'orderId': 'first',
        'workshopId': 'workshop',
        'status': 'reviewed',
        'createdAt': _completed,
        'items': docs.map((item) => item.data).toList(),
      };
      expect(
        InspectionReport.fromMap('report-first', raw).items,
        hasLength(20),
      );
      final order = {..._order('first').data, 'status': 'inspecting'};
      String? next(Map<String, dynamic> inspection) =>
          WorkshopWorkflow.nextStatus(
            order: order,
            report: inspection,
            orderId: 'first',
            uid: 'workshop',
          );
      expect(next(raw), 'fixing');
      expect(next(_header('first', 20, 10)), 'fixing');
      expect(
        () => next({..._header('first', 20, 10), 'pendingCount': 1}),
        throwsA(isA<WorkshopWorkflowException>()),
      );
    },
  );
}
