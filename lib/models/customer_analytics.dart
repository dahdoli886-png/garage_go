import 'workshop_analytics.dart';

class AnalyticsVehicle {
  const AnalyticsVehicle(this.id, this.label);

  final String id;
  final String label;
}

class CustomerMaintenanceVisit {
  const CustomerMaintenanceVisit({
    required this.orderId,
    required this.completedAt,
    required this.vehicleId,
    required this.charges,
    required this.parts,
  });

  final String orderId;
  final DateTime? completedAt;
  final String? vehicleId;
  final double? charges;
  final List<({String key, String name})> parts;
}

class CustomerAnalyticsData {
  const CustomerAnalyticsData({
    required this.asOf,
    required this.vehicles,
    required this.visits,
  });

  final DateTime asOf;
  final List<AnalyticsVehicle> vehicles;
  final List<CustomerMaintenanceVisit> visits;
}

class MaintenanceExpenses {
  const MaintenanceExpenses({
    required this.visits,
    required this.knownCharges,
    required this.missingCharges,
  });

  final int visits;
  final double knownCharges;
  final int missingCharges;

  double? get charges =>
      visits > 0 && visits == missingCharges ? null : knownCharges;

  double? get average =>
      visits == 0 || missingCharges > 0 ? null : knownCharges / visits;
}

class RecurringRepair {
  const RecurringRepair({
    required this.vehicleId,
    required this.partName,
    required this.dates,
    required this.last30DayCount,
  });

  final String vehicleId;
  final String partName;
  final List<DateTime> dates;
  final int last30DayCount;

  int get count => dates.length;
}

enum RepairPeriod { last30Days, thisMonth, lastMonth, thisYear }

class CustomerAnalytics {
  const CustomerAnalytics({
    required this.months,
    required this.annual,
    required this.repairs,
    required this.undatedVisits,
    required this.visitsWithoutVehicleIds,
  });

  final List<({JordanMonth month, MaintenanceExpenses expenses})> months;
  final MaintenanceExpenses annual;
  final Map<RepairPeriod, List<RecurringRepair>> repairs;
  final int undatedVisits;
  final int visitsWithoutVehicleIds;

  MaintenanceExpenses get current => months.last.expenses;
  MaintenanceExpenses get previous => months[months.length - 2].expenses;

  AnalyticsChange? get visitChange => undatedVisits == 0
      ? AnalyticsChange(current.visits, previous.visits)
      : null;

  AnalyticsChange? get chargeChange =>
      undatedVisits == 0 &&
          current.missingCharges == 0 &&
          previous.missingCharges == 0
      ? AnalyticsChange(current.knownCharges, previous.knownCharges)
      : null;

  AnalyticsChange? get recurringChange =>
      undatedVisits == 0 &&
          visitsWithoutVehicleIds == 0 &&
          current.missingCharges == 0 &&
          previous.missingCharges == 0
      ? AnalyticsChange(
          repairs[RepairPeriod.thisMonth]!.length,
          repairs[RepairPeriod.lastMonth]!.length,
        )
      : null;
}
