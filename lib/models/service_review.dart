import 'package:cloud_firestore/cloud_firestore.dart';

import 'firestore_values.dart';

enum ReviewCategory {
  repairQuality,
  pricing,
  completionTime,
  customerTreatment,
  pickupDelivery,
  communication,
  other,
}

class ServiceReview {
  const ServiceReview({
    required this.orderId,
    required this.customerId,
    required this.workshopId,
    this.vehicleId,
    required this.rating,
    required this.categories,
    required this.comment,
    this.createdAt,
  });

  final String orderId;
  final String customerId;
  final String workshopId;
  final String? vehicleId;
  final int rating;
  final List<ReviewCategory> categories;
  final String comment;
  final DateTime? createdAt;

  factory ServiceReview.fromMap(Map<String, dynamic> data) {
    final categories = data['feedbackCategories'];
    final createdAt = data['createdAt'];
    final orderId = firestoreDocumentId(data['orderId']);
    final customerId = firestoreDocumentId(data['customerId']);
    final workshopId = firestoreDocumentId(data['workshopId']);
    final rating = data['rating'];
    if (orderId == null ||
        customerId == null ||
        workshopId == null ||
        rating is! int ||
        rating < 1 ||
        rating > 5) {
      throw const FormatException('Invalid service review');
    }
    return ServiceReview(
      orderId: orderId,
      customerId: customerId,
      workshopId: workshopId,
      vehicleId: firestoreDocumentId(data['vehicleId']),
      rating: rating,
      categories: [
        if (categories is List)
          for (final category in ReviewCategory.values)
            if (categories.contains(category.name)) category,
      ],
      comment: firestoreString(data['comment']) ?? '',
      createdAt: createdAt is Timestamp ? createdAt.toDate() : null,
    );
  }

  Map<String, dynamic> toCreateMap() => {
    'orderId': orderId,
    'customerId': customerId,
    'workshopId': workshopId,
    if (vehicleId != null) 'vehicleId': vehicleId,
    'rating': rating,
    'feedbackCategories': categories.map((category) => category.name).toList(),
    'comment': comment,
    'createdAt': FieldValue.serverTimestamp(),
  };
}

/// Summary of star-only records. It contains no customer or vehicle data.
class WorkshopRatingSummary {
  WorkshopRatingSummary.fromRatings(Iterable<Object?> ratings) {
    final counts = List<int>.filled(5, 0);
    var score = 0;
    var count = 0;
    for (final rating in ratings) {
      if (rating is! int || rating < 1 || rating > 5) continue;
      counts[rating - 1]++;
      score += rating;
      count++;
    }
    distribution = Map.unmodifiable({
      for (var stars = 1; stars <= 5; stars++) stars: counts[stars - 1],
    });
    reviewCount = count;
    average = count == 0 ? null : score / count;
  }

  late final Map<int, int> distribution;
  late final int reviewCount;
  late final double? average;
}
