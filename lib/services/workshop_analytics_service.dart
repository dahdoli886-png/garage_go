import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/service_review.dart';
import '../models/workshop_analytics.dart';
import 'inspection_report_storage.dart';
import 'order_service.dart';

typedef AnalyticsDocument = ({String id, Map<String, dynamic> data});

class WorkshopAnalyticsService {
  Future<WorkshopAnalytics>? _cached;
  String? _cachedUid;
  DateTime? _cachedMonthStart;

  Future<WorkshopAnalytics> load({bool refresh = false}) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw StateError('Workshop session required.');
    final monthStart = JordanMonth.at(DateTime.now()).startUtc;
    if (refresh || _cachedUid != uid || _cachedMonthStart != monthStart) {
      _cachedUid = uid;
      _cachedMonthStart = monthStart;
      _cached = null;
    }
    return _cached ??= _read(uid);
  }

  Future<WorkshopAnalytics> _read(String uid) async {
    final db = FirebaseFirestore.instance;
    const server = GetOptions(source: Source.server);
    final actor = await db.collection('users').doc(uid).get(server);
    if (actor.data()?['role'] != 'workshop' ||
        FirebaseAuth.instance.currentUser?.uid != uid) {
      throw StateError('Workshop session required.');
    }

    final asOf = DateTime.now().toUtc();
    final earliest = JordanMonth.at(asOf).shift(-5).startUtc;
    // Read completed orders once, including legacy documents without completedAt.
    final data = await Future.wait([
      db
          .collection('orders')
          .where('workshopId', isEqualTo: uid)
          .where('status', isEqualTo: 'completed')
          .get(server),
      db
          .collection('serviceReviews')
          .where('workshopId', isEqualTo: uid)
          .get(server),
    ]);
    final orders = data[0].docs.map((doc) => (id: doc.id, data: doc.data()));
    final reviews = data[1].docs.map((doc) => (id: doc.id, data: doc.data()));
    final reportRefs = <String, DocumentReference<Map<String, dynamic>>>{};
    for (final order in orders) {
      if (order.data['workshopId'] != uid) continue;
      final completedAt = _instant(order.data['completedAt']);
      final reportId = order.data['inspectionReportId'];
      if (completedAt == null ||
          completedAt.isBefore(earliest) ||
          completedAt.isAfter(asOf) ||
          order.data['inspectionStatus'] != 'reviewed' ||
          reportId is! String ||
          reportId.trim().isEmpty ||
          reportId.contains('/')) {
        continue;
      }
      reportRefs[order.id] = db
          .collection('orders')
          .doc(order.id)
          .collection('inspectionReports')
          .doc(reportId);
    }
    final reports = <String, Map<String, dynamic>>{};
    final entries = reportRefs.entries.toList();
    // Bound concurrent reads while fetching only each linked report once.
    const batchSize = 12;
    for (var index = 0; index < entries.length; index += batchSize) {
      if (FirebaseAuth.instance.currentUser?.uid != uid) {
        throw StateError('Workshop session changed.');
      }
      await Future.wait(
        entries.skip(index).take(batchSize).map((entry) async {
          try {
            final report = await InspectionReportStorage.load(entry.value);
            if (report != null) reports[entry.key] = report;
          } on FormatException {
            // The calculator counts unreadable reports as missing totals.
          }
        }),
      );
    }
    if (FirebaseAuth.instance.currentUser?.uid != uid) {
      throw StateError('Workshop session changed.');
    }
    return WorkshopAnalyticsCalculator.calculate(
      workshopId: uid,
      asOf: asOf,
      orders: orders,
      reviews: reviews,
      reports: reports,
    );
  }
}

DateTime? _instant(Object? value) =>
    value is Timestamp ? value.toDate().toUtc() : null;

class WorkshopAnalyticsCalculator {
  static WorkshopAnalytics calculate({
    required String workshopId,
    required DateTime asOf,
    required Iterable<AnalyticsDocument> orders,
    required Iterable<AnalyticsDocument> reviews,
    required Map<String, Map<String, dynamic>> reports,
  }) {
    final buckets = [
      for (var offset = -5; offset <= 0; offset++)
        _MonthBuilder(JordanMonth.at(asOf).shift(offset)),
    ];
    _MonthBuilder? bucketFor(DateTime instant) {
      for (final bucket in buckets) {
        if (bucket.month.contains(instant)) return bucket;
      }
      return null;
    }

    var undatedOrders = 0;
    final countedOrders = <String>{};
    for (final order in orders) {
      final data = order.data;
      if (data['workshopId'] != workshopId ||
          data['status'] != 'completed' ||
          !countedOrders.add(order.id)) {
        continue;
      }
      final completedAt = _instant(data['completedAt']);
      if (completedAt == null) {
        undatedOrders++;
        continue;
      }
      if (completedAt.isAfter(asOf)) continue;
      final bucket = bucketFor(completedAt);
      if (bucket == null) continue;
      bucket.completedOrders++;
      final vehicleId = data['vehicleId'];
      if (vehicleId is String &&
          vehicleId.trim().isNotEmpty &&
          !vehicleId.contains('/')) {
        bucket.vehicles.add(vehicleId);
      } else {
        bucket.ordersWithoutVehicleIds++;
      }
      final charges = _approvedCharges(order, reports[order.id], workshopId);
      if (charges == null || !(bucket.knownCharges + charges).isFinite) {
        bucket.ordersWithoutCharges++;
      } else {
        bucket.knownCharges += charges;
      }
    }

    var undatedReviews = 0;
    final allRatings = <int>[];
    final countedReviews = <String>{};
    for (final review in reviews) {
      final data = review.data;
      final rating = data['rating'];
      if (data['workshopId'] != workshopId ||
          data['orderId'] != review.id ||
          rating is! int ||
          rating < 1 ||
          rating > 5 ||
          !countedReviews.add(review.id)) {
        continue;
      }
      final createdAt = _instant(data['createdAt']);
      if (createdAt?.isAfter(asOf) == true) continue;
      allRatings.add(rating);
      if (createdAt == null) {
        undatedReviews++;
        continue;
      }
      final bucket = bucketFor(createdAt);
      if (bucket == null) continue;
      bucket.ratings.add(rating);
      final categories = data['feedbackCategories'];
      if (rating <= 3 && categories is List) {
        for (final category in ReviewCategory.values) {
          if (categories.contains(category.name)) {
            bucket.negativeCategories.update(
              category,
              (existing) => existing + 1,
              ifAbsent: () => 1,
            );
          }
        }
      }
    }
    final months = List<MonthlyWorkshopAnalytics>.unmodifiable(
      buckets.map((bucket) => bucket.build()),
    );
    return WorkshopAnalytics(
      months: months,
      overallRating: WorkshopRatingSummary.fromRatings(allRatings),
      ordersWithoutCompletionDate: undatedOrders,
      reviewsWithoutDate: undatedReviews,
      asOf: asOf,
      insights: _insights(
        months.last,
        months[months.length - 2],
        undatedOrders,
        undatedReviews,
      ),
    );
  }

  static double? _approvedCharges(
    AnalyticsDocument order,
    Map<String, dynamic>? report,
    String workshopId,
  ) {
    try {
      final hasApproved = WorkshopWorkflow.reviewedRepairs(
        order: order.data,
        report: report,
        orderId: order.id,
        uid: workshopId,
      );
      if (!hasApproved) return 0;
      var total = 0.0;
      for (final item in report!['items'] as List) {
        if (item['approvalStatus'] == 'approved') {
          total += (item['partPrice'] as num) + (item['laborCost'] as num);
        }
      }
      return total.isFinite ? total : null;
    } on WorkshopWorkflowException {
      return null;
    }
  }

  static List<WorkshopInsight> _insights(
    MonthlyWorkshopAnalytics current,
    MonthlyWorkshopAnalytics previous,
    int undatedOrders,
    int undatedReviews,
  ) {
    final currentRating = current.ratings.average;
    final previousRating = previous.ratings.average;
    final issues =
        current.negativeCategories.entries
            .where((issue) => issue.value >= 2)
            .toList()
          ..sort((a, b) {
            final count = b.value.compareTo(a.value);
            return count == 0 ? a.key.index.compareTo(b.key.index) : count;
          });
    return [
      // An increase over a full prior month is meaningful even mid-month.
      if (undatedOrders == 0 &&
          previous.completedOrders > 0 &&
          current.completedOrders > previous.completedOrders)
        WorkshopInsight(
          WorkshopInsightType.ordersIncreased,
          change: AnalyticsChange(
            current.completedOrders,
            previous.completedOrders,
          ),
        ),
      if (undatedOrders == 0 &&
          current.ordersWithoutCharges == 0 &&
          previous.ordersWithoutCharges == 0 &&
          previous.knownCharges > 0 &&
          current.knownCharges > previous.knownCharges)
        WorkshopInsight(
          WorkshopInsightType.chargesIncreased,
          change: AnalyticsChange(current.knownCharges, previous.knownCharges),
        ),
      if (undatedReviews == 0 &&
          current.ratings.reviewCount >= 3 &&
          previous.ratings.reviewCount >= 3 &&
          currentRating != null &&
          previousRating != null &&
          (currentRating * 10).round() < (previousRating * 10).round())
        WorkshopInsight(
          WorkshopInsightType.ratingDeclined,
          change: AnalyticsChange(currentRating, previousRating),
        ),
      if (issues.isNotEmpty)
        WorkshopInsight(
          WorkshopInsightType.repeatedIssue,
          category: issues.first.key,
          count: issues.first.value,
        ),
    ];
  }
}

class _MonthBuilder {
  _MonthBuilder(this.month);

  final JordanMonth month;
  int completedOrders = 0;
  final vehicles = <String>{};
  int ordersWithoutVehicleIds = 0;
  double knownCharges = 0;
  int ordersWithoutCharges = 0;
  final ratings = <int>[];
  final negativeCategories = <ReviewCategory, int>{};

  MonthlyWorkshopAnalytics build() => MonthlyWorkshopAnalytics(
    month: month,
    completedOrders: completedOrders,
    uniqueVehicles: vehicles.length,
    ordersWithoutVehicleIds: ordersWithoutVehicleIds,
    knownCharges: knownCharges,
    ordersWithoutCharges: ordersWithoutCharges,
    ratings: WorkshopRatingSummary.fromRatings(ratings),
    negativeCategories: Map.unmodifiable(negativeCategories),
  );
}
