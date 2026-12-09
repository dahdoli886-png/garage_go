import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import '../theme/garage_theme.dart';

import '../models/service_review.dart';
import '../models/workshop_analytics.dart';
import '../services/workshop_analytics_service.dart';

enum _AnalyticsTab {
  overview('analytics_overview_tab', Icons.dashboard_outlined),
  revenue('analytics_revenue_tab', Icons.bar_chart_rounded),
  reviews('analytics_reviews_tab', Icons.star_outline_rounded);

  const _AnalyticsTab(this.label, this.icon);

  final String label;
  final IconData icon;
}

class WorkshopAnalyticsScreen extends StatefulWidget {
  const WorkshopAnalyticsScreen({super.key, required this.service});

  final WorkshopAnalyticsService service;

  @override
  WorkshopAnalyticsScreenState createState() => WorkshopAnalyticsScreenState();
}

class WorkshopAnalyticsScreenState extends State<WorkshopAnalyticsScreen> {
  late var _analytics = widget.service.load();
  _AnalyticsTab _tab = _AnalyticsTab.overview;
  bool _previousMonth = false;

  void refresh() => setState(() {
    _analytics = widget.service.load(refresh: true);
  });

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: context.locale.languageCode == 'ar'
        ? TextDirection.rtl
        : TextDirection.ltr,
    child: ColoredBox(
      color: context.garageColors.background,
      child: FutureBuilder<WorkshopAnalytics>(
        future: _analytics,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(
              child: CircularProgressIndicator(
                color: context.garageColors.accent,
              ),
            );
          }
          final analytics = snapshot.data;
          if (snapshot.hasError || analytics == null) {
            final error = snapshot.error;
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _text(
                      context.tr(
                        error is FirebaseException &&
                                error.code == 'permission-denied'
                            ? 'analytics_permission_error'
                            : 'analytics_load_error',
                      ),
                      color: context.garageColors.accent,
                    ),
                    TextButton(
                      onPressed: refresh,
                      child: Text(context.tr('analytics_retry')),
                    ),
                  ],
                ),
              ),
            );
          }
          return _dashboard(analytics);
        },
      ),
    ),
  );

  Widget _dashboard(WorkshopAnalytics data) {
    final current = data.current;
    final previous = data.previous;
    final shown = _previousMonth ? previous : current;
    final metrics = _operatingMetrics(data, shown);
    final sections = switch (_tab) {
      _AnalyticsTab.overview => [
        _summaryRow(metrics.revenue, metrics.orders),
        const SizedBox(height: 10),
        _summaryRow(
          metrics.average,
          _metric(
            title: 'analytics_satisfaction',
            icon: Icons.star_rounded,
            current: current.ratings.average,
            previous: previous.ratings.average,
            format: _ratingValue,
            differenceFormat: _decimal,
            comparable: data.reviewsWithoutDate == 0,
            showStars: true,
          ),
        ),
        const SizedBox(height: 12),
        _panel('analytics_revenue_comparison', Icons.bar_chart_rounded, [
          _revenueChart([previous, current], comparison: true),
        ]),
        _recommendationsCard(data.insights),
      ],
      _AnalyticsTab.revenue => [
        metrics.revenue,
        const SizedBox(height: 12),
        _panel('analytics_revenue_chart', Icons.bar_chart_rounded, [
          _revenueChart(data.months),
        ]),
        _summaryRow(metrics.orders, metrics.vehicles),
        const SizedBox(height: 10),
        metrics.average,
        const SizedBox(height: 12),
      ],
      _AnalyticsTab.reviews => [
        _ratingsCard(data, shown),
        _complaintsCard(shown),
      ],
    };
    return SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                child: _sectionTabs(),
              ),
              Expanded(
                child: SingleChildScrollView(
                  key: PageStorageKey<_AnalyticsTab>(_tab),
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _periodHeader(),
                      const SizedBox(height: 12),
                      ...sections,
                      _dataInformation(data),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  ({Widget revenue, Widget orders, Widget vehicles, Widget average})
  _operatingMetrics(WorkshopAnalytics data, MonthlyWorkshopAnalytics shown) {
    final current = data.current;
    final previous = data.previous;
    final datedOrders = data.ordersWithoutCompletionDate == 0;
    final completeCharges =
        datedOrders &&
        current.ordersWithoutCharges == 0 &&
        previous.ordersWithoutCharges == 0;
    final vehicleIdsComplete =
        datedOrders &&
        current.ordersWithoutVehicleIds == 0 &&
        previous.ordersWithoutVehicleIds == 0;
    return (
      revenue: _metric(
        title: 'analytics_card_revenue',
        icon: Icons.monetization_on_outlined,
        current: current.charges,
        previous: previous.charges,
        format: _money,
        comparable: completeCharges,
        isPartial: shown.ordersWithoutCharges > 0 && shown.charges != null,
        alternativeIsPartial:
            (_previousMonth ? current : previous).ordersWithoutCharges > 0,
      ),
      orders: _metric(
        title: 'analytics_card_orders',
        icon: Icons.directions_car_filled_rounded,
        current: current.completedOrders,
        previous: previous.completedOrders,
        format: _integer,
        comparable: datedOrders,
      ),
      vehicles: _metric(
        title: 'analytics_card_vehicles',
        icon: Icons.garage_outlined,
        current: _vehicleCount(current),
        previous: _vehicleCount(previous),
        format: _integer,
        comparable: vehicleIdsComplete,
        isPartial:
            shown.ordersWithoutVehicleIds > 0 && _vehicleCount(shown) != null,
        alternativeIsPartial:
            (_previousMonth ? current : previous).ordersWithoutVehicleIds > 0,
      ),
      average: _metric(
        title: 'analytics_card_average',
        icon: Icons.build_rounded,
        current: current.averageCharge,
        previous: previous.averageCharge,
        format: _money,
        comparable: completeCharges,
        neutralTrend: true,
      ),
    );
  }

  Widget _sectionTabs() => Material(
    color: context.garageColors.surface,
    shape: RoundedRectangleBorder(
      side: BorderSide(color: context.garageColors.border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        for (final tab in _AnalyticsTab.values)
          Expanded(
            child: Semantics(
              selected: _tab == tab,
              button: true,
              child: InkWell(
                key: ValueKey(tab.label),
                borderRadius: BorderRadius.circular(12),
                onTap: _tab == tab ? null : () => setState(() => _tab = tab),
                child: Ink(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: _tab == tab
                        ? context.garageColors.accent.withValues(alpha: 0.12)
                        : null,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        tab.icon,
                        color: _tab == tab
                            ? context.garageColors.accent
                            : context.garageColors.textSecondary,
                        size: 20,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        context.tr(tab.label),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _tab == tab
                              ? context.garageColors.accent
                              : context.garageColors.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _periodHeader() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _text(
            context.tr(
              _previousMonth
                  ? 'analytics_performance_previous'
                  : 'analytics_performance_current',
            ),
            size: 19,
            color: context.garageColors.textPrimary,
            weight: FontWeight.w800,
          ),
          _periodSelector(),
        ],
      ),
      const SizedBox(height: 4),
      _text(context.tr('analytics_period_compact'), size: 12),
    ],
  );

  Widget _periodSelector() => PopupMenuButton<bool>(
    tooltip: context.tr('analytics_choose_period'),
    color: context.garageColors.surface,
    initialValue: _previousMonth,
    onSelected: (previous) => setState(() => _previousMonth = previous),
    itemBuilder: (_) => [
      for (final previous in [false, true])
        PopupMenuItem(
          value: previous,
          child: _text(
            _periodLabel(previous),
            color: context.garageColors.textPrimary,
          ),
        ),
    ],
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: _decoration(radius: 9),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.calendar_month_outlined,
            size: 15,
            color: context.garageColors.textPrimary,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: _text(
              context.tr(
                _previousMonth
                    ? 'analytics_last_month'
                    : 'analytics_period_current_short',
              ),
              color: context.garageColors.textPrimary,
              size: 12,
            ),
          ),
          Icon(
            Icons.expand_more,
            size: 17,
            color: context.garageColors.textSecondary,
          ),
        ],
      ),
    ),
  );

  String _periodLabel(bool previous) =>
      context.tr(previous ? 'analytics_last_month' : 'analytics_this_month');

  Widget _summaryRow(Widget first, Widget second) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: first),
        const SizedBox(width: 10),
        Expanded(child: second),
      ],
    ),
  );

  Widget _metric({
    required String title,
    required IconData icon,
    required num? current,
    required num? previous,
    required String Function(num) format,
    required bool comparable,
    String Function(num)? differenceFormat,
    bool isPartial = false,
    bool alternativeIsPartial = false,
    bool showStars = false,
    bool neutralTrend = false,
  }) {
    final value = _previousMonth ? previous : current;
    final alternative = _previousMonth ? current : previous;
    final change = comparable && current != null && previous != null
        ? AnalyticsChange(current, previous)
        : null;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: _decoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _text(context.tr(title), size: 12)),
              const SizedBox(width: 4),
              Icon(icon, color: context.garageColors.accent, size: 25),
            ],
          ),
          const SizedBox(height: 3),
          if (value == null)
            _text(context.tr('analytics_unavailable'), size: 15)
          else ...[
            if (showStars) _ratingStars(value.toDouble()),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: _text(
                format(value),
                size: 24,
                color: context.garageColors.textPrimary,
                weight: FontWeight.w800,
              ),
            ),
          ],
          if (isPartial)
            _text(
              context.tr('analytics_partial_value'),
              color: context.garageColors.accent,
              size: 11,
            ),
          if (alternative != null) ...[
            const SizedBox(height: 3),
            _text(
              context.tr(
                'analytics_period_value',
                args: [
                  _periodLabel(!_previousMonth),
                  alternativeIsPartial
                      ? context.tr(
                          'analytics_partial_period_value',
                          args: [format(alternative)],
                        )
                      : format(alternative),
                ],
              ),
              size: 11,
            ),
          ],
          if (change != null) ...[
            const SizedBox(height: 5),
            _changeBadge(
              change,
              differenceFormat ?? format,
              neutral: neutralTrend,
            ),
          ],
        ],
      ),
    );
  }

  num? _vehicleCount(MonthlyWorkshopAnalytics month) =>
      month.completedOrders > 0 &&
          month.completedOrders == month.ordersWithoutVehicleIds
      ? null
      : month.uniqueVehicles;

  Widget _ratingsCard(WorkshopAnalytics data, MonthlyWorkshopAnalytics shown) {
    final rating = shown.ratings.average;
    final current = data.current.ratings.average;
    final previous = data.previous.ratings.average;
    final change =
        current != null && previous != null && data.reviewsWithoutDate == 0
        ? AnalyticsChange(current, previous)
        : null;
    final other = _previousMonth ? data.current : data.previous;
    final overall = data.overallRating;
    return _panel('analytics_ratings', Icons.star_rounded, [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _text(_periodLabel(_previousMonth), size: 11),
                if (rating == null)
                  _text(context.tr('review_no_reviews'))
                else ...[
                  Semantics(
                    label: _stars(rating),
                    child: ExcludeSemantics(child: _ratingStars(rating)),
                  ),
                  _text(
                    _stars(rating),
                    weight: FontWeight.w800,
                    size: 22,
                    color: context.garageColors.textPrimary,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: Container(
              padding: const EdgeInsetsDirectional.only(start: 10),
              decoration: BoxDecoration(
                border: BorderDirectional(
                  start: BorderSide(color: context.garageColors.border),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.chat_bubble_outline_rounded,
                    size: 16,
                    color: context.garageColors.accent,
                  ),
                  _text(context.tr('analytics_card_review_count'), size: 11),
                  _text(
                    _integer(shown.ratings.reviewCount),
                    size: 21,
                    weight: FontWeight.w800,
                    color: context.garageColors.textPrimary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 5),
      _text(
        context.tr(
          'analytics_rating_other_period',
          args: [
            _periodLabel(!_previousMonth),
            other.ratings.average == null
                ? context.tr('review_no_reviews')
                : _stars(other.ratings.average!),
            _integer(other.ratings.reviewCount),
          ],
        ),
        size: 12,
      ),
      if (change != null)
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: _changeBadge(change, _decimal),
        ),
      if (data.reviewsWithoutDate == 0)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: _text(
            context.tr(
              'analytics_review_count_change',
              args: [
                _changeText(
                  AnalyticsChange(
                    data.current.ratings.reviewCount,
                    data.previous.ratings.reviewCount,
                  ),
                  _integer,
                ),
              ],
            ),
            size: 12,
          ),
        ),
      const SizedBox(height: 6),
      _text(
        context.tr(
          'analytics_overall_rating',
          args: [
            overall.average == null
                ? context.tr('review_no_reviews')
                : _stars(overall.average!),
            _integer(overall.reviewCount),
          ],
        ),
        color: context.garageColors.textPrimary,
        size: 12,
      ),
      if (shown.ratings.reviewCount > 0)
        _expander('analytics_rating_distribution', [
          for (var stars = 5; stars >= 1; stars--)
            _distributionRow(
              stars,
              shown.ratings.distribution[stars]!,
              shown.ratings.reviewCount,
            ),
        ]),
    ]);
  }

  Widget _ratingStars(double rating) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var star = 0; star < 5; star++)
          Icon(
            rating >= star + 1
                ? Icons.star_rounded
                : rating > star
                ? Icons.star_half_rounded
                : Icons.star_outline_rounded,
            color: context.garageColors.accent,
            size: 26,
          ),
      ],
    ),
  );

  Widget _distributionRow(int stars, int count, int total) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        _text('★ ${_integer(stars)}', color: context.garageColors.accent),
        const SizedBox(width: 7),
        Expanded(
          child: LinearProgressIndicator(
            value: count / total,
            color: context.garageColors.accent,
            backgroundColor: context.garageColors.border,
          ),
        ),
        const SizedBox(width: 7),
        _text(_integer(count)),
      ],
    ),
  );

  Widget _revenueChart(
    List<MonthlyWorkshopAnalytics> months, {
    bool comparison = false,
  }) {
    final maximum = months.fold<double>(
      0,
      (best, month) => month.knownCharges > best ? month.knownCharges : best,
    );
    const plotHeight = 106.0;
    final locale = context.locale.languageCode;
    return Directionality(
      // Dates progress chronologically from left to right on the chart.
      textDirection: TextDirection.ltr,
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 42,
                height: plotHeight + 18,
                child: Padding(
                  padding: const EdgeInsets.only(top: 12, right: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (var step = 4; step >= 0; step--)
                        if (maximum > 0 || step == 0)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: _text(
                              _chartNumber(maximum * step / 4),
                              size: 10,
                            ),
                          )
                        else
                          const SizedBox.shrink(),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: SizedBox(
                  height: plotHeight + 18,
                  child: Stack(
                    children: [
                      for (var step = 0; step <= 4; step++)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: step * plotHeight / 4,
                          child: Divider(
                            height: 1,
                            color: context.garageColors.border,
                          ),
                        ),
                      Positioned.fill(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (final month in months)
                              Expanded(
                                child: _revenueBar(
                                  month,
                                  maximum,
                                  plotHeight,
                                  maxWidth: comparison ? 64 : null,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              const SizedBox(width: 42),
              for (final (index, month) in months.indexed)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: _text(
                        comparison
                            ? _periodLabel(index == 0)
                            : DateFormat.MMM(
                                locale,
                              ).format(month.month.labelDate),
                        size: 11,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 7),
          _text(context.tr('analytics_chart_unit'), size: 11),
        ],
      ),
    );
  }

  Widget _revenueBar(
    MonthlyWorkshopAnalytics month,
    double maximum,
    double plotHeight, {
    double? maxWidth,
  }) {
    final amount = month.charges;
    final partial = amount != null && month.ordersWithoutCharges > 0;
    final value = amount == null
        ? context.tr('analytics_unavailable')
        : partial
        ? context.tr('analytics_known_subtotal', args: [_money(amount)])
        : _money(amount);
    return Tooltip(
      message: context.tr(
        'analytics_period_value',
        args: [
          DateFormat.yMMM(
            context.locale.languageCode,
          ).format(month.month.labelDate),
          value,
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 17,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: _text(
                  amount == null
                      ? '–'
                      : '${_chartNumber(amount)}${partial ? '*' : ''}',
                  size: 10,
                  color: amount == null || partial
                      ? context.garageColors.accent
                      : context.garageColors.textPrimary,
                ),
              ),
            ),
            Container(
              width: maxWidth ?? double.infinity,
              height: amount == null || maximum == 0
                  ? 0
                  : amount / maximum * plotHeight,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(5),
                ),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: partial
                      ? [
                          context.garageColors.chartPartialTop,
                          context.garageColors.chartPartialBottom,
                        ]
                      : [
                          context.garageColors.accentLight,
                          context.garageColors.accentStrong,
                        ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _complaintsCard(MonthlyWorkshopAnalytics month) {
    final issues = month.negativeCategories.entries.toList()
      ..sort((a, b) {
        final result = b.value.compareTo(a.value);
        return result == 0 ? a.key.index.compareTo(b.key.index) : result;
      });
    return _panel('analytics_negative_feedback', Icons.warning_amber_rounded, [
      _text(_periodLabel(_previousMonth), size: 12),
      if (issues.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: _text(
            context.tr(
              month.ratings.reviewCount == 0
                  ? 'review_no_reviews'
                  : 'analytics_no_complaints',
            ),
          ),
        ),
      for (final issue in issues)
        _notice(
          icon: Icons.chat_bubble_outline_rounded,
          color: context.garageColors.accent,
          text: context.tr(
            'analytics_issue_count',
            args: [
              _category(issue.key),
              _integer(issue.value),
              _percentage(month.issuePercentage(issue.key)!),
            ],
          ),
        ),
      if (month.ratings.reviewCount > 0)
        _expander('analytics_feedback_info', [
          _text(
            context.tr(
              'analytics_feedback_denominator',
              args: [_integer(month.ratings.reviewCount)],
            ),
          ),
        ]),
    ]);
  }

  Widget _recommendationsCard(
    List<WorkshopInsight> insights,
  ) => _panel('analytics_insights', Icons.lightbulb_outline_rounded, [
    if (insights.isEmpty) _text(context.tr('analytics_no_insights')),
    for (final type in [
      WorkshopInsightType.repeatedIssue,
      WorkshopInsightType.ratingDeclined,
      WorkshopInsightType.chargesIncreased,
      WorkshopInsightType.ordersIncreased,
    ])
      for (final insight in insights.where((item) => item.type == type))
        _notice(
          icon: switch (insight.type) {
            WorkshopInsightType.chargesIncreased ||
            WorkshopInsightType.ordersIncreased => Icons.trending_up,
            WorkshopInsightType.ratingDeclined => Icons.trending_down,
            WorkshopInsightType.repeatedIssue => Icons.warning_amber_rounded,
          },
          color: switch (insight.type) {
            WorkshopInsightType.chargesIncreased ||
            WorkshopInsightType.ordersIncreased => context.garageColors.success,
            WorkshopInsightType.ratingDeclined => context.garageColors.error,
            WorkshopInsightType.repeatedIssue => context.garageColors.accent,
          },
          text: _insightText(insight),
        ),
  ]);

  Widget _dataInformation(WorkshopAnalytics data) {
    final current = data.current;
    final previous = data.previous;
    final missingCharges = data.months.any(
      (month) => month.ordersWithoutCharges > 0,
    );
    final missingIds =
        current.ordersWithoutVehicleIds + previous.ordersWithoutVehicleIds > 0;
    final hasWarnings =
        missingCharges ||
        missingIds ||
        data.ordersWithoutCompletionDate > 0 ||
        data.reviewsWithoutDate > 0;
    final date = DateFormat.yMMMd(
      context.locale.languageCode,
    ).add_jm().format(JordanMonth.localClock(data.asOf));
    return DecoratedBox(
      decoration: _decoration(),
      child: _expander(
        'analytics_data_info',
        [
          _text(context.tr('analytics_updated', args: [date])),
          _text(context.tr('analytics_period_note')),
          _text(context.tr('analytics_charges_note')),
          _text(context.tr('analytics_no_baseline')),
          if (missingCharges)
            _text(
              context.tr('analytics_missing_charges'),
              color: context.garageColors.accent,
            ),
          if (missingIds)
            _text(
              context.tr(
                'analytics_missing_vehicle_ids',
                args: [
                  _integer(current.ordersWithoutVehicleIds),
                  _integer(previous.ordersWithoutVehicleIds),
                ],
              ),
              color: context.garageColors.accent,
            ),
          if (data.ordersWithoutCompletionDate > 0)
            _text(
              context.tr(
                'analytics_missing_completion_dates',
                args: [_integer(data.ordersWithoutCompletionDate)],
              ),
              color: context.garageColors.accent,
            ),
          if (data.reviewsWithoutDate > 0)
            _text(
              context.tr(
                'analytics_missing_review_dates',
                args: [_integer(data.reviewsWithoutDate)],
              ),
              color: context.garageColors.accent,
            ),
        ],
        icon: hasWarnings ? Icons.warning_amber_rounded : Icons.info_outline,
        iconColor: hasWarnings
            ? context.garageColors.accent
            : context.garageColors.textSecondary,
      ),
    );
  }

  Widget _expander(
    String title,
    List<Widget> children, {
    IconData? icon,
    Color? iconColor,
  }) => Material(
    type: MaterialType.transparency,
    child: ExpansionTile(
      // Store expansion state separately from the tab's scroll offset.
      key: PageStorageKey<String>(title),
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: const EdgeInsets.symmetric(horizontal: 10),
      childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      iconColor: context.garageColors.accent,
      collapsedIconColor: context.garageColors.textSecondary,
      leading: icon == null
          ? null
          : Icon(
              icon,
              size: 18,
              color: iconColor ?? context.garageColors.textSecondary,
            ),
      title: _text(
        context.tr(title),
        size: 13,
        color: context.garageColors.textPrimary,
      ),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final child in children)
          Padding(padding: const EdgeInsets.only(bottom: 5), child: child),
      ],
    ),
  );

  Widget _panel(String title, IconData icon, List<Widget> children) =>
      Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: _decoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: context.garageColors.accent, size: 22),
                const SizedBox(width: 7),
                Expanded(
                  child: _text(
                    context.tr(title),
                    size: 16,
                    weight: FontWeight.w800,
                    color: context.garageColors.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      );

  Widget _notice({
    required IconData icon,
    required Color color,
    required String text,
  }) => Container(
    margin: const EdgeInsets.only(top: 6),
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: context.garageColors.border.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      children: [
        CircleAvatar(
          radius: 14,
          backgroundColor: color.withValues(alpha: 0.12),
          child: Icon(icon, color: color, size: 17),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _text(text, color: context.garageColors.textPrimary, size: 13),
        ),
      ],
    ),
  );

  Widget _changeBadge(
    AnalyticsChange change,
    String Function(num) format, {
    bool neutral = false,
  }) {
    final difference = change.difference;
    final color = neutral
        ? context.garageColors.textSecondary
        : difference > 0
        ? context.garageColors.success
        : difference < 0
        ? context.garageColors.error
        : context.garageColors.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        border: Border.all(color: color.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Wrap(
        spacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(
            difference > 0
                ? Icons.arrow_upward
                : difference < 0
                ? Icons.arrow_downward
                : Icons.remove,
            color: color,
            size: 12,
          ),
          _text(_changeText(change, format), color: color, size: 11),
        ],
      ),
    );
  }

  String _changeText(AnalyticsChange change, String Function(num) format) {
    final difference = change.difference;
    final percentage = change.percentage;
    final sign = difference > 0
        ? '+'
        : difference < 0
        ? '−'
        : '';
    return context.tr(
      percentage == null
          ? 'analytics_short_difference_only'
          : 'analytics_short_difference',
      args: [
        '$sign${format(difference.abs())}',
        if (percentage != null) '$sign${_percentage(percentage.abs())}',
      ],
    );
  }

  String _insightText(WorkshopInsight insight) => switch (insight.type) {
    WorkshopInsightType.chargesIncreased => context.tr(
      'analytics_insight_charges',
      args: [_percentage(insight.change!.percentage!)],
    ),
    WorkshopInsightType.ordersIncreased => context.tr(
      'analytics_insight_orders',
      args: [_integer(insight.change!.difference)],
    ),
    WorkshopInsightType.ratingDeclined => context.tr(
      'analytics_insight_rating',
      args: [
        _decimal(insight.change!.previous),
        _decimal(insight.change!.current),
      ],
    ),
    WorkshopInsightType.repeatedIssue => context.tr(
      'analytics_insight_issue',
      args: [
        _integer(insight.count!),
        _category(insight.category!),
        context.tr('analytics_tip_${insight.category!.name}'),
      ],
    ),
  };

  String _category(ReviewCategory category) =>
      context.tr('review_category_${category.name}');
  String _integer(num value) =>
      NumberFormat.decimalPattern(context.locale.languageCode).format(value);
  String _decimal(num value) =>
      NumberFormat('0.0', context.locale.languageCode).format(value);
  String _money(num value) => context.tr(
    'analytics_jod',
    args: [
      NumberFormat('#,##0.###', context.locale.languageCode).format(value),
    ],
  );
  String _chartNumber(num value) =>
      NumberFormat('#,##0.###', context.locale.languageCode).format(value);
  String _stars(num value) =>
      context.tr('analytics_stars', args: [_decimal(value)]);
  String _ratingValue(num value) =>
      context.tr('analytics_rating_out_of_five', args: [_decimal(value)]);
  String _percentage(num value) =>
      NumberFormat('0.#%', context.locale.languageCode).format(value / 100);

  BoxDecoration _decoration({double radius = 13}) => BoxDecoration(
    color: context.garageColors.surface,
    border: Border.all(color: context.garageColors.border),
    borderRadius: BorderRadius.circular(radius),
  );

  Widget _text(
    String text, {
    Color? color,
    double size = 14,
    FontWeight? weight,
  }) => Text(
    text,
    style: TextStyle(
      color: color ?? context.garageColors.textSecondary,
      fontSize: size,
      fontWeight: weight,
    ),
  );
}
