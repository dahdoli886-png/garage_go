import 'package:flutter_test/flutter_test.dart';
import 'package:garage_go/models/firestore_values.dart';
import 'package:garage_go/models/inspection_report_model.dart';
import 'package:garage_go/models/service_review.dart';
import 'package:garage_go/services/auth_service.dart';

void main() {
  const repair = <String, dynamic>{
    'id': 'brake',
    'name': 'Brake pads',
    'condition': 'red',
    'approvalStatus': 'approved',
    'partPrice': 35,
    'laborCost': 7.5,
  };

  test('malformed optional legacy fields leave valid F3 charges intact', () {
    final report = InspectionReport.fromMap('report', {
      'items': [
        {...repair, 'imageUrl': true, 'notes': []},
        {...repair, 'approvalStatus': 'rejected'},
      ],
    });
    expect(report.items.first.imageUrl, isNull);
    expect(report.items.first.notes, isEmpty);
    expect(report.totalEstimatedCost, 85);
    expect(report.totalApprovedCost, 42.5);
  });

  test(
    'malformed F3 records fail without turning invalid prices into totals',
    () {
      final failure = throwsFormatException;
      expect(
        () => InspectionReport.fromMap('report', {
          'items': [false],
        }),
        failure,
      );
      expect(
        () => InspectionReport.fromMap('report', {
          'items': [
            {...repair, 'partPrice': '35'},
          ],
        }),
        failure,
      );
      expect(
        () => InspectionReport.fromMap('report', {'createdAt': 'yesterday'}),
        failure,
      );
    },
  );

  test(
    'optional review fields fail safely while review identity and stars are validated',
    () {
      const review = {
        'orderId': 'order',
        'customerId': 'customer',
        'workshopId': 'workshop',
        'rating': 5,
        'comment': false,
        'vehicleId': 42,
        'feedbackCategories': ['pricing', 'pricing', 12],
      };
      final valid = ServiceReview.fromMap(review);
      expect(valid.rating, 5);
      expect(valid.comment, isEmpty);
      expect(valid.vehicleId, isNull);
      expect(valid.categories, [ReviewCategory.pricing]);
      expect(
        () => ServiceReview.fromMap({...review, 'rating': 5.5}),
        throwsFormatException,
      );
      expect(
        () => ServiceReview.fromMap({...review, 'orderId': null}),
        throwsFormatException,
      );
    },
  );

  test('invalid string, document ID and image URL fields are ignored', () {
    expect(firestoreString(123), isNull);
    expect(firestoreDocumentId('orders/other'), isNull);
    expect(firestoreImageUrl('https://'), isNull);
    expect(firestoreImageUrl('file:///private'), isNull);
    expect(firestoreImageUrl('http://example.com/car.jpg'), isNull);
    expect(firestoreImageUrl('https://someone@example.com/car.jpg'), isNull);
    expect(
      firestoreImageUrl(' https://example.com/car.jpg '),
      'https://example.com/car.jpg',
    );
  });

  test(
    'upload results must use the configured Cloudinary image delivery path',
    () {
      const valid =
          'https://res.cloudinary.com/dw5mlpnlh/image/upload/v1/photo.jpg';
      expect(AuthService.cloudinaryImageUrl(valid), valid);
      for (final url in [
        valid.replaceFirst('https:', 'http:'),
        valid.replaceFirst('res.cloudinary.com', 'res.cloudinary.com.invalid'),
        valid.replaceFirst('dw5mlpnlh', 'other-cloud'),
        valid.replaceFirst('/image/', '/raw/'),
        valid.replaceFirst('/upload/', '/fetch/'),
        valid.replaceFirst('res.cloudinary.com', 'owner@res.cloudinary.com'),
        42,
      ]) {
        expect(AuthService.cloudinaryImageUrl(url), isNull, reason: '$url');
      }
    },
  );
}
