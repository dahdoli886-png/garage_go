import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_go/theme/garage_theme.dart';
import 'package:garage_go/widgets/customer_order_timeline.dart';

class _Translations extends AssetLoader {
  const _Translations();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async =>
      jsonDecode(File('$path/${locale.languageCode}.json').readAsStringSync())
          as Map<String, dynamic>;
}

Future<ValueNotifier<Map<String, dynamic>>> _showTimeline(
  WidgetTester tester,
  Map<String, dynamic> order, {
  Locale locale = const Locale('en'),
}) async {
  final data = ValueNotifier(order);
  addTearDown(data.dispose);
  await tester.pumpWidget(
    EasyLocalization(
      supportedLocales: const [Locale('en'), Locale('ar')],
      startLocale: locale,
      saveLocale: false,
      path: 'assets/translations',
      assetLoader: const _Translations(),
      child: Builder(
        builder: (context) => MaterialApp(
          locale: context.locale,
          localizationsDelegates: context.localizationDelegates,
          supportedLocales: context.supportedLocales,
          theme: GarageTheme.dark,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ValueListenableBuilder(
                valueListenable: data,
                builder: (_, order, _) => CustomerOrderTimeline(order: order),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return data;
}

void main() {
  testWidgets('drop-off tracks inspection and repairs without pickup stages', (
    tester,
  ) async {
    final data = await _showTimeline(tester, {
      'status': 'inspecting',
      'remotePickup': false,
      'pickupStatus': 'delivered',
    });
    expect(find.text('Inspection underway'), findsOneWidget);
    expect(find.text('Vehicle delivered to the workshop'), findsNothing);
    expect(find.text('Pickup assigned to a driver'), findsNothing);

    data.value = {
      ...data.value,
      'status': 'fixing',
      'inspectionStatus': 'reviewed',
    };
    await tester.pump();
    expect(find.text('Inspection review complete'), findsOneWidget);
    expect(find.text('Repairs underway'), findsOneWidget);
  });

  testWidgets('remote pickup follows each recorded milestone as data changes', (
    tester,
  ) async {
    final data = await _showTimeline(tester, {
      'status': 'accepted',
      'remotePickup': true,
      'pickupStatus': 'awaitingDriver',
    });
    expect(find.text('Pickup awaiting driver assignment'), findsOneWidget);
    expect(find.text('The driver has arrived'), findsNothing);

    data.value = {...data.value, 'pickupStatus': 'assigned'};
    await tester.pump();
    expect(find.text('Pickup assigned to a driver'), findsOneWidget);
    expect(find.text('The driver has arrived'), findsNothing);

    data.value = {...data.value, 'pickupStatus': 'arrived'};
    await tester.pump();
    expect(find.text('The driver has arrived'), findsOneWidget);
    expect(find.text('Vehicle condition verified'), findsNothing);

    data.value = {
      ...data.value,
      'pickupStatus': 'awaitingWorkshopApproval',
      'pickupCondition': 'nonMatching',
    };
    await tester.pump();
    expect(find.text('Vehicle condition verified'), findsOneWidget);
    expect(find.text('The photos do not match'), findsOneWidget);
    expect(
      find.text('Awaiting the workshop’s pickup decision'),
      findsOneWidget,
    );
    expect(find.text('Vehicle collection approved'), findsNothing);

    data.value = {...data.value, 'pickupStatus': 'approved'};
    await tester.pump();
    expect(find.text('Vehicle collection approved'), findsOneWidget);
    expect(find.text('Vehicle delivered to the workshop'), findsNothing);

    data.value = {...data.value, 'pickupStatus': 'delivered'};
    await tester.pump();
    expect(find.text('Vehicle delivered to the workshop'), findsOneWidget);
    expect(find.text('Inspection underway'), findsNothing);
  });

  testWidgets('cancellation and refusal stop the timeline', (tester) async {
    final data = await _showTimeline(tester, {
      'status': 'cancelled',
      'inspectionStatus': 'reviewed',
      'completedAt': Timestamp.fromDate(DateTime(2026, 12, 9)),
    });
    expect(find.text('Order cancelled'), findsOneWidget);
    expect(find.text('Vehicle ready for handover'), findsNothing);
    expect(find.text('Inspection review complete'), findsNothing);

    data.value = {...data.value, 'status': 'refused'};
    await tester.pump();
    expect(find.text('Workshop declined the order'), findsOneWidget);

    data.value = {
      ...data.value,
      'status': 'cancelled',
      'remotePickup': true,
      'pickupStatus': 'rejected',
    };
    await tester.pump();
    expect(find.text('Pickup assigned to a driver'), findsOneWidget);
    expect(find.text('Vehicle collection approved'), findsNothing);
    expect(find.text('Vehicle delivered to the workshop'), findsNothing);
    expect(
      find.text('Vehicle collection rejected and pickup cancelled'),
      findsOneWidget,
    );
    expect(find.text('Your action is required'), findsNothing);
  });

  testWidgets('pending decisions point to the linked inspection only', (
    tester,
  ) async {
    final data = await _showTimeline(tester, {
      'status': 'inspecting',
      'inspectionStatus': 'awaitingApproval',
      'inspectionReportId': 'report',
    });
    expect(find.text('Inspection report submitted'), findsOneWidget);
    expect(find.text('Your action is required'), findsOneWidget);
    expect(
      find.text(
        'Review the inspection report below and decide on pending repairs.',
      ),
      findsOneWidget,
    );

    data.value = {
      ...data.value,
      'status': 'pending_approval',
      'inspectionReportId': 'invalid/report',
    };
    await tester.pump();
    expect(find.text('Your action is required'), findsNothing);
    expect(
      find.text('Inspection decision details are unavailable'),
      findsOneWidget,
    );
  });

  testWidgets('legacy orders omit unknown dates and support Arabic RTL', (
    tester,
  ) async {
    final data = await _showTimeline(tester, {
      'status': 'ready',
      'createdAt': 'unrecognized legacy date',
      'remotePickup': null,
    }, locale: const Locale('ar'));
    final title = find.text('تتبّع الطلب');
    expect(Directionality.of(tester.element(title)), TextDirection.rtl);
    expect(find.text('المركبة جاهزة للتسليم'), findsOneWidget);
    expect(find.text('unrecognized legacy date'), findsNothing);
    expect(find.byIcon(Icons.priority_high_rounded), findsNothing);

    data.value = {};
    await tester.pump();
    expect(find.text('لا تتوفر معلومات إضافية عن تقدم الطلب.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('completion waits for a recorded customer receipt', (
    tester,
  ) async {
    final completedAt = Timestamp.fromDate(DateTime(2026, 12, 8, 10));
    final receivedAt = Timestamp.fromDate(DateTime(2026, 12, 9, 12));
    final data = await _showTimeline(tester, {
      'status': 'completed',
      'completedAt': completedAt,
    });
    expect(find.text('Vehicle ready for handover'), findsOneWidget);
    expect(find.text('Vehicle receipt confirmed'), findsNothing);
    expect(
      find.text('After you receive your vehicle, confirm receipt below.'),
      findsOneWidget,
    );

    data.value = {...data.value, 'customerReceivedAt': receivedAt};
    await tester.pump();
    final receipt = find.text('Vehicle receipt confirmed');
    expect(receipt, findsOneWidget);
    expect(Directionality.of(tester.element(receipt)), TextDirection.ltr);
    expect(find.text('Your action is required'), findsNothing);
    expect(
      find.text(DateFormat.yMMMd('en').add_jm().format(receivedAt.toDate())),
      findsOneWidget,
    );
  });
}
