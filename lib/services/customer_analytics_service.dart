import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/customer_analytics.dart';
import '../models/workshop_analytics.dart';
import 'inspection_report_storage.dart';
import 'order_service.dart';

typedef CustomerAnalyticsDocument = ({String id, Map<String, dynamic> data});

class CustomerAnalyticsService {
  Future<CustomerAnalyticsData> load() async {
    final auth = FirebaseAuth.instance;
    final uid = auth.currentUser?.uid;
    if (uid == null) throw StateError('Customer session required.');
    void verifySession() {
      if (auth.currentUser?.uid != uid) {
        throw StateError('Customer session changed.');
      }
    }

    final db = FirebaseFirestore.instance;
    const server = GetOptions(source: Source.server);
    final customer = db.collection('users').doc(uid);
    final profile = await customer.get(server);
    verifySession();
    if (profile.data()?['role'] != 'customer') {
      throw StateError('Customer session required.');
    }

    final asOf = DateTime.now().toUtc();
    final results = await Future.wait([
      db
          .collection('orders')
          .where('customerId', isEqualTo: uid)
          .where('status', isEqualTo: 'completed')
          .get(server),
      customer.collection('vehicles').get(server),
    ]);
    verifySession();
    final orders = results[0].docs
        .map((doc) => (id: doc.id, data: doc.data()))
        .where(
          (order) => CustomerAnalyticsCalculator.ownsCompletedOrder(order, uid),
        )
        .toList();
    final vehicles = results[1].docs.map((doc) {
      final data = doc.data();
      final vehicle = _label([data['brand'], data['model']]);
      final plate = _label([data['plateNumber']]);
      return AnalyticsVehicle(
        doc.id,
        [vehicle, plate].where((part) => part.isNotEmpty).join(' · '),
      );
    });

    final reports = <String, Map<String, dynamic>>{};
    final earliest = CustomerAnalyticsCalculator.earliestNeeded(asOf);
    final candidates = orders.where((order) {
      final completedAt = CustomerAnalyticsCalculator.completionDate(order);
      return completedAt != null &&
          !completedAt.isBefore(earliest) &&
          !completedAt.isAfter(asOf) &&
          order.data['inspectionStatus'] == 'reviewed' &&
          CustomerAnalyticsCalculator.validId(order.data['inspectionReportId']);
    }).toList();
    for (var start = 0; start < candidates.length; start += 12) {
      verifySession();
      await Future.wait(
        candidates.skip(start).take(12).map((order) async {
          final ref = db
              .collection('orders')
              .doc(order.id)
              .collection('inspectionReports')
              .doc(order.data['inspectionReportId'] as String);
          try {
            final data = await InspectionReportStorage.load(ref);
            if (data != null) reports[order.id] = data;
          } on FormatException {
            // Incomplete reports do not turn into zero charges or repairs.
          }
        }),
      );
    }
    verifySession();
    return CustomerAnalyticsCalculator.prepare(
      customerId: uid,
      asOf: asOf,
      vehicles: vehicles,
      orders: orders,
      reports: reports,
    );
  }

  static String _label(List<Object?> parts) => parts
      .whereType<String>()
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .join(' ');
}

class CustomerAnalyticsCalculator {
  static bool validId(Object? id) =>
      id is String && id.isNotEmpty && id.trim() == id && !id.contains('/');

  static bool ownsCompletedOrder(CustomerAnalyticsDocument order, String uid) =>
      uid.isNotEmpty &&
      order.data['customerId'] == uid &&
      order.data['status'] == 'completed';

  static DateTime? completionDate(CustomerAnalyticsDocument order) {
    final value = order.data['completedAt'];
    return value is Timestamp ? value.toDate().toUtc() : null;
  }

  static DateTime earliestNeeded(DateTime asOf) {
    final month = JordanMonth.at(asOf);
    final sixMonths = month.shift(-5).startUtc;
    final year = JordanMonth(month.year, 1).startUtc;
    return year.isBefore(sixMonths) ? year : sixMonths;
  }

  static CustomerAnalyticsData prepare({
    required String customerId,
    required DateTime asOf,
    required Iterable<AnalyticsVehicle> vehicles,
    required Iterable<CustomerAnalyticsDocument> orders,
    required Map<String, Map<String, dynamic>> reports,
  }) {
    final labels = {for (final vehicle in vehicles) vehicle.id: vehicle.label};
    final visits = <CustomerMaintenanceVisit>[];
    final seen = <String>{};
    final earliest = earliestNeeded(asOf);
    for (final order in orders) {
      if (!ownsCompletedOrder(order, customerId) || !seen.add(order.id)) {
        continue;
      }
      final date = completionDate(order);
      if (date != null && (date.isBefore(earliest) || date.isAfter(asOf))) {
        continue;
      }
      final rawVehicleId = order.data['vehicleId'];
      final vehicleId = validId(rawVehicleId) ? rawVehicleId as String : null;
      if (vehicleId != null) {
        final model = order.data['carModel'];
        labels.putIfAbsent(
          vehicleId,
          () => model is String ? model.trim() : '',
        );
      }
      final finalized = _finalizedRepairs(order, reports[order.id]);
      visits.add(
        CustomerMaintenanceVisit(
          orderId: order.id,
          completedAt: date,
          vehicleId: vehicleId,
          charges: finalized?.charges,
          parts: finalized?.parts ?? const [],
        ),
      );
    }
    return CustomerAnalyticsData(
      asOf: asOf,
      vehicles: List.unmodifiable(
        labels.entries.map((entry) => AnalyticsVehicle(entry.key, entry.value)),
      ),
      visits: List.unmodifiable(visits),
    );
  }

  static ({double charges, List<({String key, String name})> parts})?
  _finalizedRepairs(
    CustomerAnalyticsDocument order,
    Map<String, dynamic>? report,
  ) {
    final workshopId = order.data['workshopId'];
    if (!validId(workshopId) || workshopId == 'all') return null;
    try {
      final hasApproved = WorkshopWorkflow.reviewedRepairs(
        order: order.data,
        report: report,
        orderId: order.id,
        uid: workshopId as String,
      );
      if (!hasApproved) return (charges: 0, parts: const []);
      var charges = 0.0;
      final parts = <String, String>{};
      for (final item in report!['items'] as List) {
        if (item['approvalStatus'] != 'approved') continue;
        charges += (item['partPrice'] as num) + (item['laborCost'] as num);
        final rawName = item['name'];
        final name = rawName is String
            ? rawName.trim().replaceAll(RegExp(r'\s+'), ' ')
            : '';
        final partId = item['partId'];
        // F3's item "id" identifies one report row, not a part across visits.
        if (validId(partId)) {
          parts['id:$partId'] = name.isEmpty ? partId as String : name;
        } else if (name.isNotEmpty) {
          parts['name:${name.toLowerCase()}'] = name;
        }
      }
      if (!charges.isFinite) return null;
      return (
        charges: charges,
        parts: [
          for (final part in parts.entries) (key: part.key, name: part.value),
        ],
      );
    } on WorkshopWorkflowException {
      return null;
    }
  }

  static CustomerAnalytics calculate(
    CustomerAnalyticsData data, {
    String? vehicleId,
  }) {
    final month = JordanMonth.at(data.asOf);
    final annualStart = JordanMonth(month.year, 1).startUtc;
    final last30Start = data.asOf.subtract(const Duration(days: 30));
    final scoped = data.visits.where(
      (visit) => vehicleId == null || visit.vehicleId == vehicleId,
    );
    final dated = scoped.where((visit) => visit.completedAt != null).toList();

    MaintenanceExpenses expenses(Iterable<CustomerMaintenanceVisit> visits) {
      var count = 0;
      var missing = 0;
      var total = 0.0;
      for (final visit in visits) {
        count++;
        final value = visit.charges;
        if (value == null || !(total + value).isFinite) {
          missing++;
        } else {
          total += value;
        }
      }
      return MaintenanceExpenses(
        visits: count,
        knownCharges: total,
        missingCharges: missing,
      );
    }

    final previous = month.shift(-1);
    final annual = dated.where(
      (visit) => !visit.completedAt!.isBefore(annualStart),
    );
    final groups = <RepairPeriod, Iterable<CustomerMaintenanceVisit>>{
      RepairPeriod.last30Days: dated.where(
        (visit) => !visit.completedAt!.isBefore(last30Start),
      ),
      RepairPeriod.thisMonth: dated.where(
        (visit) => month.contains(visit.completedAt!),
      ),
      RepairPeriod.lastMonth: dated.where(
        (visit) => previous.contains(visit.completedAt!),
      ),
      RepairPeriod.thisYear: annual,
    };
    return CustomerAnalytics(
      months: [
        for (var offset = -5; offset <= 0; offset++)
          (
            month: month.shift(offset),
            expenses: expenses(
              dated.where(
                (visit) => month.shift(offset).contains(visit.completedAt!),
              ),
            ),
          ),
      ],
      annual: expenses(annual),
      repairs: {
        for (final period in groups.entries)
          period.key: _recurring(period.value, last30Start),
      },
      undatedVisits: scoped.where((visit) => visit.completedAt == null).length,
      visitsWithoutVehicleIds: data.visits
          .where((visit) => visit.vehicleId == null)
          .length,
    );
  }

  static List<RecurringRepair> _recurring(
    Iterable<CustomerMaintenanceVisit> visits,
    DateTime last30Start,
  ) {
    final grouped =
        <(String, String), Map<String, ({String name, DateTime at})>>{};
    for (final visit in visits) {
      final vehicleId = visit.vehicleId;
      if (vehicleId == null) continue;
      for (final part in visit.parts) {
        grouped.putIfAbsent((vehicleId, part.key), () => {})[visit.orderId] = (
          name: part.name,
          at: visit.completedAt!,
        );
      }
    }
    final result = <RecurringRepair>[];
    for (final group in grouped.entries) {
      if (group.value.length < 2) continue;
      final occurrences = group.value.values.toList()
        ..sort((a, b) => b.at.compareTo(a.at));
      result.add(
        RecurringRepair(
          vehicleId: group.key.$1,
          partName: occurrences.first.name,
          dates: occurrences.map((item) => item.at).toList(growable: false),
          last30DayCount: occurrences
              .where((item) => !item.at.isBefore(last30Start))
              .length,
        ),
      );
    }
    return result..sort((a, b) {
      final count = b.count.compareTo(a.count);
      if (count != 0) return count;
      final date = b.dates.first.compareTo(a.dates.first);
      if (date != 0) return date;
      final vehicle = a.vehicleId.compareTo(b.vehicleId);
      return vehicle != 0 ? vehicle : a.partName.compareTo(b.partName);
    });
  }
}
