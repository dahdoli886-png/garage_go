import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_go/models/customer_analytics.dart';
import 'package:garage_go/screens/customer_analytics_screen.dart';
import 'package:garage_go/services/customer_analytics_service.dart';
import 'package:garage_go/theme/garage_theme.dart';

class _Translations extends AssetLoader {
  const _Translations();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async =>
      jsonDecode(File('$path/${locale.languageCode}.json').readAsStringSync())
          as Map<String, dynamic>;
}

class _Service extends CustomerAnalyticsService {
  _Service(this.populated);

  final bool populated;
  int loads = 0;

  @override
  Future<CustomerAnalyticsData> load() async {
    loads++;
    return CustomerAnalyticsData(
      asOf: DateTime.utc(2026, 12, 15),
      vehicles: const [
        AnalyticsVehicle('one', 'Car 1'),
        AnalyticsVehicle('two', 'Car 2'),
      ],
      visits: [
        if (populated)
          for (final day in [1, 6])
            CustomerMaintenanceVisit(
              orderId: 'visit-$day',
              completedAt: DateTime.utc(2026, 12, day),
              vehicleId: 'one',
              charges: 100,
              parts: const [(key: 'id:brakes', name: 'Brake pads')],
            ),
      ],
    );
  }
}

void main() {
  for (final (language, light) in [
    ('en', false),
    ('ar', false),
    ('en', true),
    ('ar', true),
  ]) {
    testWidgets(
      'customer analytics tabs and vehicle filters fit in $language, light: $light',
      (tester) async {
        final ar = language == 'ar';
        final service = _Service(!ar);
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          EasyLocalization(
            supportedLocales: const [Locale('en'), Locale('ar')],
            startLocale: Locale(language),
            saveLocale: false,
            path: 'assets/translations',
            assetLoader: const _Translations(),
            child: Builder(
              builder: (context) => MaterialApp(
                theme: light ? GarageTheme.light : GarageTheme.dark,
                locale: context.locale,
                supportedLocales: context.supportedLocales,
                localizationsDelegates: context.localizationDelegates,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: const TextScaler.linear(1.4)),
                  child: child!,
                ),
                home: CustomerAnalyticsScreen(service: service),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final all = find.text(ar ? 'جميع مركباتي' : 'All my vehicles');
        expect(
          Directionality.of(tester.element(all)),
          ar ? TextDirection.rtl : TextDirection.ltr,
        );
        expect(tester.takeException(), isNull);

        await tester.tap(
          find.byKey(const ValueKey('customer_analytics_expenses')),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            ar
                ? 'رسوم الصيانة آخر 6 أشهر'
                : 'Maintenance charges over six months',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.tap(
          find.byKey(const ValueKey('customer_analytics_issues')),
        );
        await tester.pumpAndSettle();
        if (ar) {
          expect(
            find.text('لا توجد إصلاحات متكررة مؤكدة في هذه الفترة.'),
            findsOneWidget,
          );
        } else {
          expect(find.text('Brake pads'), findsOneWidget);
          await tester.tap(all);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Car 2').last);
          await tester.pumpAndSettle();
          expect(find.text('Brake pads'), findsNothing);
          expect(
            find.text('No verified recurring repairs in this period.'),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull);
        expect(service.loads, 1);
      },
    );
  }
}
