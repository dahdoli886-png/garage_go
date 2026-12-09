import 'service_review.dart';

class JordanMonth {
  const JordanMonth(this.year, this.month);

  final int year;
  final int month;

  // Asia/Amman has used UTC+03 year-round since October 2022.
  static const offset = Duration(hours: 3);

  static DateTime localClock(DateTime instant) => instant.toUtc().add(offset);

  factory JordanMonth.at(DateTime instant) {
    final local = localClock(instant);
    return JordanMonth(local.year, local.month);
  }

  JordanMonth shift(int months) {
    final date = DateTime.utc(year, month + months);
    return JordanMonth(date.year, date.month);
  }

  DateTime get labelDate => DateTime.utc(year, month);
  DateTime get startUtc => labelDate.subtract(offset);
  DateTime get endUtc => shift(1).startUtc;

  bool contains(DateTime instant) =>
      !instant.isBefore(startUtc) && instant.isBefore(endUtc);
}

class AnalyticsChange {
  const AnalyticsChange(this.current, this.previous);

  final num current;
  final num previous;

  num get difference => current - previous;
  double? get percentage => previous == 0 ? null : difference / previous * 100;
}

class MonthlyWorkshopAnalytics {
  const MonthlyWorkshopAnalytics({
    required this.month,
    required this.completedOrders,
    required this.uniqueVehicles,
    required this.ordersWithoutVehicleIds,
    required this.knownCharges,
    required this.ordersWithoutCharges,
    required this.ratings,
    required this.negativeCategories,
  });

  final JordanMonth month;
  final int completedOrders;
  final int uniqueVehicles;
  final int ordersWithoutVehicleIds;
  final double knownCharges;
  final int ordersWithoutCharges;
  final WorkshopRatingSummary ratings;
  final Map<ReviewCategory, int> negativeCategories;

  double? get charges =>
      completedOrders > 0 && completedOrders == ordersWithoutCharges
      ? null
      : knownCharges;

  double? get averageCharge => completedOrders == 0 || ordersWithoutCharges > 0
      ? null
      : knownCharges / completedOrders;

  double? issuePercentage(ReviewCategory category) => ratings.reviewCount == 0
      ? null
      : (negativeCategories[category] ?? 0) / ratings.reviewCount * 100;
}

enum WorkshopInsightType {
  chargesIncreased,
  ordersIncreased,
  ratingDeclined,
  repeatedIssue,
}

class WorkshopInsight {
  const WorkshopInsight(this.type, {this.change, this.category, this.count});

  final WorkshopInsightType type;
  final AnalyticsChange? change;
  final ReviewCategory? category;
  final int? count;
}

class WorkshopAnalytics {
  const WorkshopAnalytics({
    required this.months,
    required this.overallRating,
    required this.ordersWithoutCompletionDate,
    required this.reviewsWithoutDate,
    required this.asOf,
    required this.insights,
  });

  final List<MonthlyWorkshopAnalytics> months;
  final WorkshopRatingSummary overallRating;
  final int ordersWithoutCompletionDate;
  final int reviewsWithoutDate;
  final DateTime asOf;
  final List<WorkshopInsight> insights;

  MonthlyWorkshopAnalytics get current => months.last;
  MonthlyWorkshopAnalytics get previous => months[months.length - 2];
}
