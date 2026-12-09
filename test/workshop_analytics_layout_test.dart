import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_go/models/service_review.dart';
import 'package:garage_go/models/workshop_analytics.dart';
import 'package:garage_go/screens/workshop_analytics_screen.dart';
import 'package:garage_go/services/workshop_analytics_service.dart';
import 'package:garage_go/theme/garage_theme.dart';

class _Translations extends AssetLoader {
  const _Translations();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async =>
      jsonDecode(File('$path/${locale.languageCode}.json').readAsStringSync())
          as Map<String, dynamic>;
}

class _DashboardService extends WorkshopAnalyticsService {
  _DashboardService({this.populated = true});

  final bool populated;
  int loadCount = 0;

  @override
  Future<WorkshopAnalytics> load({bool refresh = false}) async {
    loadCount++;
    const month = JordanMonth(2026, 12);
    return WorkshopAnalytics(
      months: [
        for (var offset = -5; offset <= 0; offset++)
          MonthlyWorkshopAnalytics(
            month: month.shift(offset),
            completedOrders: populated ? 42 : 0,
            uniqueVehicles: populated ? 39 : 0,
            ordersWithoutVehicleIds: populated ? 1 : 0,
            knownCharges: populated ? 4200.525 + offset * 200.025 : 0,
            ordersWithoutCharges: populated && offset == -3 ? 1 : 0,
            ratings: WorkshopRatingSummary.fromRatings(
              populated ? [5, 4, 2] : [],
            ),
            negativeCategories: populated
                ? const {ReviewCategory.pricing: 1}
                : const {},
          ),
      ],
      overallRating: WorkshopRatingSummary.fromRatings(
        populated ? [5, 4, 2, 3] : [],
      ),
      ordersWithoutCompletionDate: 0,
      reviewsWithoutDate: populated ? 1 : 0,
      asOf: DateTime.utc(2026, 12, 6),
      insights: populated
          ? const [
              WorkshopInsight(
                WorkshopInsightType.repeatedIssue,
                category: ReviewCategory.pricing,
                count: 2,
              ),
            ]
          : const [],
    );
  }
}

Future<void> _pumpDashboard(
  WidgetTester tester,
  _DashboardService service,
  String language, {
  bool light = false,
}) async {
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
          home: Scaffold(body: WorkshopAnalyticsScreen(service: service)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openTab(WidgetTester tester, String tab) async {
  await tester.tap(find.byKey(ValueKey('analytics_${tab}_tab')));
  await tester.pumpAndSettle();
}

void main() {
  for (final tab in ['overview', 'revenue']) {
    testWidgets(
      '$tab restores its scroll offset without reusing it as expansion state',
      (tester) async {
        final service = _DashboardService();
        await _pumpDashboard(tester, service, 'en');
        await _openTab(tester, tab);
        final scroll = find.byType(Scrollable);
        final details = find.text('About these figures');
        expect(find.textContaining('4,200.525 JOD'), findsWidgets);
        expect(find.textContaining('+5%'), findsWidgets);
        await tester.drag(scroll, const Offset(0, -300));
        await tester.pumpAndSettle();
        final originalOffset = tester
            .state<ScrollableState>(scroll)
            .position
            .pixels;
        expect(originalOffset, greaterThan(0));

        await _openTab(tester, 'reviews');
        await _openTab(tester, tab);
        expect(tester.takeException(), isNull);
        expect(
          tester.state<ScrollableState>(scroll).position.pixels,
          originalOffset,
        );

        await tester.ensureVisible(details);
        await tester.tap(details);
        await tester.pumpAndSettle();
        final warning = find.textContaining('lack a finalized F3 total');
        expect(warning, findsOneWidget);
        await tester.ensureVisible(warning);
        final bounds = tester.getRect(warning);
        expect(bounds.left, greaterThanOrEqualTo(0));
        expect(bounds.right, lessThanOrEqualTo(320));
        await _openTab(tester, 'reviews');
        await _openTab(tester, tab);
        expect(warning, findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(service.loadCount, 1);
      },
    );
  }

  for (final (language, light) in [
    ('en', false),
    ('ar', false),
    ('en', true),
    ('ar', true),
  ]) {
    testWidgets('analytics fits a narrow phone in $language, light: $light', (
      tester,
    ) async {
      final service = _DashboardService();
      await _pumpDashboard(tester, service, language, light: light);
      final isArabic = language == 'ar';
      final heading = find.text(
        isArabic ? 'أداء ورشتك هذا الشهر' : 'Workshop performance this month',
      );
      expect(heading, findsOneWidget);
      expect(
        Directionality.of(tester.element(heading)),
        isArabic ? TextDirection.rtl : TextDirection.ltr,
      );
      expect(tester.takeException(), isNull);
      expect(
        find.text(isArabic ? 'مقارنة الإيرادات' : 'Revenue comparison'),
        findsOneWidget,
      );
      expect(
        find.text(isArabic ? 'رضا العملاء' : 'Customer satisfaction'),
        findsOneWidget,
      );

      await tester.tap(find.byType(PopupMenuButton<bool>));
      await tester.pumpAndSettle();
      await tester.tap(
        find.text(isArabic ? 'الشهر الماضي' : 'Last month').last,
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          isArabic
              ? 'أداء ورشتك الشهر الماضي'
              : 'Workshop performance last month',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('analytics_revenue_tab')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          isArabic
              ? 'إيرادات الصيانة آخر 6 أشهر'
              : 'Maintenance revenue over six months',
        ),
        findsOneWidget,
      );
      expect(
        find.text(isArabic ? 'عدد المركبات المختلفة' : 'Unique vehicles'),
        findsOneWidget,
      );
      final dataInfo = find.text(
        isArabic ? 'حول هذه الأرقام' : 'About these figures',
      );
      await tester.ensureVisible(dataInfo);
      await tester.tap(dataInfo);
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          isArabic ? 'إجمالي نهائي للتقرير' : 'lack a finalized F3 total',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('analytics_reviews_tab')));
      await tester.pumpAndSettle();
      expect(
        find.text(isArabic ? 'تقييمات العملاء' : 'Customer ratings'),
        findsOneWidget,
      );
      expect(
        find.text(isArabic ? 'أكثر المشكلات وروداً' : 'Most reported issues'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.star_rounded), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('analytics_overview_tab')));
      await tester.pumpAndSettle();
      expect(
        find.text(isArabic ? 'مقارنة الإيرادات' : 'Revenue comparison'),
        findsOneWidget,
      );
      expect(service.loadCount, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'all three tabs fit empty analytics in $language, light: $light',
      (tester) async {
        final service = _DashboardService(populated: false);
        await _pumpDashboard(tester, service, language, light: light);
        final isArabic = language == 'ar';
        expect(
          find.text(isArabic ? 'مقارنة الإيرادات' : 'Revenue comparison'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await _openTab(tester, 'revenue');
        expect(
          find.text(
            isArabic
                ? 'إيرادات الصيانة آخر 6 أشهر'
                : 'Maintenance revenue over six months',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await _openTab(tester, 'reviews');
        expect(
          find.text(isArabic ? 'لا توجد تقييمات بعد' : 'No reviews yet'),
          findsWidgets,
        );
        expect(tester.takeException(), isNull);
        expect(service.loadCount, 1);
      },
    );
  }
}
