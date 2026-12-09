import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import '../theme/garage_theme.dart';

import '../models/customer_analytics.dart';
import '../models/workshop_analytics.dart';
import '../services/customer_analytics_service.dart';

enum _CustomerTab {
  overview('analytics_overview_tab', Icons.dashboard_outlined),
  expenses('customer_analytics_expenses', Icons.payments_outlined),
  issues('customer_analytics_issues', Icons.build_outlined);

  const _CustomerTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

class CustomerAnalyticsScreen extends StatefulWidget {
  const CustomerAnalyticsScreen({super.key, this.service});

  final CustomerAnalyticsService? service;

  @override
  State<CustomerAnalyticsScreen> createState() =>
      _CustomerAnalyticsScreenState();
}

class _CustomerAnalyticsScreenState extends State<CustomerAnalyticsScreen> {
  late final _service = widget.service ?? CustomerAnalyticsService();
  late var _data = _service.load();
  _CustomerTab _tab = _CustomerTab.overview;
  RepairPeriod _period = RepairPeriod.last30Days;
  String? _vehicleId;

  void _refresh() => setState(() => _data = _service.load());

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: context.locale.languageCode == 'ar'
        ? TextDirection.rtl
        : TextDirection.ltr,
    child: Scaffold(
      backgroundColor: context.garageColors.background,
      appBar: AppBar(
        backgroundColor: context.garageColors.background,
        foregroundColor: context.garageColors.textPrimary,
        centerTitle: true,
        title: Text(context.tr('customer_analytics_title')),
        actions: [
          IconButton(
            onPressed: _refresh,
            color: context.garageColors.accent,
            tooltip: context.tr('analytics_refresh'),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: FutureBuilder<CustomerAnalyticsData>(
          future: _data,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Center(
                child: CircularProgressIndicator(
                  color: context.garageColors.accent,
                ),
              );
            }
            final data = snapshot.data;
            if (snapshot.hasError || data == null) {
              final error = snapshot.error;
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _text(
                        context.tr(
                          error is FirebaseException &&
                                  error.code == 'permission-denied'
                              ? 'customer_analytics_permission_error'
                              : 'analytics_load_error',
                        ),
                        color: context.garageColors.accent,
                      ),
                      TextButton(
                        onPressed: _refresh,
                        child: Text(context.tr('analytics_retry')),
                      ),
                    ],
                  ),
                ),
              );
            }
            return _dashboard(data);
          },
        ),
      ),
    ),
  );

  Widget _dashboard(CustomerAnalyticsData data) {
    final selected = data.vehicles.any((vehicle) => vehicle.id == _vehicleId)
        ? _vehicleId
        : null;
    final analytics = CustomerAnalyticsCalculator.calculate(
      data,
      vehicleId: selected,
    );
    final vehicles = {
      for (final vehicle in data.vehicles) vehicle.id: _vehicleLabel(vehicle),
    };
    final panels = switch (_tab) {
      _CustomerTab.overview => _overview(analytics, vehicles),
      _CustomerTab.expenses => _expenses(analytics),
      _CustomerTab.issues => _issues(analytics, vehicles),
    };
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _tabs(),
                  const SizedBox(height: 8),
                  _selector(
                    icon: Icons.directions_car_outlined,
                    label: 'customer_analytics_vehicle_filter',
                    value: selected ?? '',
                    items: {
                      '': context.tr('customer_analytics_all_vehicles'),
                      ...vehicles,
                    },
                    onChanged: (value) => setState(
                      () => _vehicleId = value.isEmpty ? null : value,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                key: PageStorageKey<_CustomerTab>(_tab),
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _text(context.tr('analytics_period_compact'), size: 12),
                    const SizedBox(height: 10),
                    if (analytics.months.every(
                          (month) => month.expenses.visits == 0,
                        ) &&
                        analytics.annual.visits == 0)
                      _panel('analytics_empty_title', Icons.inbox_outlined, [
                        _text(context.tr('customer_analytics_no_visits')),
                      ]),
                    ...panels,
                    _dataInfo(data, analytics),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabs() => Material(
    color: context.garageColors.surface,
    borderRadius: BorderRadius.circular(12),
    child: Row(
      children: [
        for (final tab in _CustomerTab.values)
          Expanded(
            child: Semantics(
              selected: _tab == tab,
              button: true,
              child: InkWell(
                key: ValueKey(tab.label),
                onTap: () => setState(() => _tab = tab),
                borderRadius: BorderRadius.circular(12),
                child: Ink(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: _tab == tab
                        ? context.garageColors.accent.withValues(alpha: 0.13)
                        : null,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        tab.icon,
                        size: 20,
                        color: _tab == tab
                            ? context.garageColors.accent
                            : context.garageColors.textSecondary,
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

  List<Widget> _overview(
    CustomerAnalytics data,
    Map<String, String> vehicles,
  ) => [
    _pair(
      _metric(
        'customer_analytics_visits',
        Icons.build_circle_outlined,
        _integer(data.current.visits),
        change: data.visitChange,
        format: _integer,
      ),
      _metric(
        'customer_analytics_monthly_charges',
        Icons.payments_outlined,
        _charges(data.current),
        change: data.chargeChange,
        format: _money,
      ),
    ),
    const SizedBox(height: 8),
    _pair(
      _metric(
        'customer_analytics_annual_charges',
        Icons.calendar_month_outlined,
        _charges(data.annual),
      ),
      _metric(
        'customer_analytics_recurring',
        Icons.repeat_rounded,
        _integer(data.repairs[RepairPeriod.thisMonth]!.length),
        change: data.recurringChange,
        format: _integer,
      ),
    ),
    const SizedBox(height: 10),
    _panel(
      'customer_analytics_advice',
      Icons.lightbulb_outline,
      _insights(data, vehicles),
    ),
  ];

  List<Widget> _expenses(CustomerAnalytics data) {
    final completeAverage =
        data.undatedVisits == 0 &&
        data.current.average != null &&
        data.previous.average != null;
    return [
      _panel('customer_analytics_expenses', Icons.payments_outlined, [
        _valueRow('analytics_this_month', _charges(data.current)),
        _valueRow('analytics_last_month', _charges(data.previous)),
        if (data.chargeChange case final change?) _delta(change, _money),
        const SizedBox(height: 6),
        _valueRow('customer_analytics_annual_charges', _charges(data.annual)),
        _valueRow(
          'analytics_average_charge',
          data.current.average == null
              ? context.tr('analytics_unavailable')
              : _money(data.current.average!),
        ),
        if (completeAverage)
          _delta(
            AnalyticsChange(data.current.average!, data.previous.average!),
            _money,
          ),
        const SizedBox(height: 5),
        _text(context.tr('analytics_charges_note'), size: 12),
      ]),
      _panel('customer_analytics_six_months', Icons.bar_chart_rounded, [
        _expenseChart(data),
      ]),
    ];
  }

  List<Widget> _issues(CustomerAnalytics data, Map<String, String> vehicles) {
    final repairs = data.repairs[_period]!;
    return [
      _panel('customer_analytics_recurring', Icons.repeat_rounded, [
        _selector(
          icon: Icons.calendar_month_outlined,
          label: 'analytics_choose_period',
          value: _period.name,
          items: {
            for (final period in RepairPeriod.values)
              period.name: context.tr('customer_repair_period_${period.name}'),
          },
          onChanged: (value) =>
              setState(() => _period = RepairPeriod.values.byName(value)),
        ),
        const SizedBox(height: 8),
        _text(context.tr('customer_analytics_repair_note'), size: 12),
        if (repairs.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _text(context.tr('customer_analytics_no_recurring')),
          ),
        for (final repair in repairs) _repairCard(repair, vehicles),
      ]),
      _panel(
        'customer_analytics_advice',
        Icons.lightbulb_outline,
        _insights(data, vehicles),
      ),
    ];
  }

  List<Widget> _insights(CustomerAnalytics data, Map<String, String> vehicles) {
    final visits = data.visitChange;
    final charges = data.chargeChange;
    final repeated = data.repairs[RepairPeriod.last30Days]!.firstOrNull;
    final items = [
      if (repeated != null)
        _text(
          context.tr(
            'customer_analytics_repair_advice',
            args: [
              repeated.partName,
              vehicles[repeated.vehicleId] ?? '',
              _integer(repeated.last30DayCount),
            ],
          ),
          color: context.garageColors.accent,
        ),
      if (visits != null && visits.previous > 0 && visits.difference != 0)
        _text(
          context.tr(
            'customer_analytics_visit_insight',
            args: [_integer(visits.current), _integer(visits.previous)],
          ),
        ),
      if (charges != null && charges.previous > 0 && charges.difference != 0)
        _text(
          context.tr(
            'customer_analytics_charge_insight',
            args: [_money(charges.current), _money(charges.previous)],
          ),
        ),
    ];
    return items.isEmpty
        ? [_text(context.tr('customer_analytics_no_insights'))]
        : [
            for (final item in items)
              Padding(padding: const EdgeInsets.only(bottom: 7), child: item),
          ];
  }

  Widget _repairCard(RecurringRepair repair, Map<String, String> vehicles) {
    final dateFormat = DateFormat.yMMMd(context.locale.languageCode);
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: _decoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _text(
            repair.partName,
            color: context.garageColors.textPrimary,
            size: 17,
          ),
          _text(vehicles[repair.vehicleId] ?? repair.vehicleId),
          _text(
            context.tr(
              'customer_analytics_repair_count',
              args: [_integer(repair.count)],
            ),
            color: context.garageColors.accent,
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final date in repair.dates)
                _text(
                  dateFormat.format(JordanMonth.localClock(date)),
                  size: 12,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _expenseChart(CustomerAnalytics data) {
    final maximum = data.months.fold<double>(
      0,
      (max, bucket) => bucket.expenses.knownCharges > max
          ? bucket.expenses.knownCharges
          : max,
    );
    final monthFormat = DateFormat.MMM(context.locale.languageCode);
    return Column(
      children: [
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final bucket in data.months)
                Expanded(
                  child: Tooltip(
                    message:
                        '${monthFormat.format(bucket.month.labelDate)} · ${_charges(bucket.expenses)}',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Column(
                        children: [
                          SizedBox(
                            height: 17,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: _text(
                                bucket.expenses.charges == null
                                    ? '–'
                                    : _number(bucket.expenses.knownCharges),
                                color: bucket.expenses.missingCharges > 0
                                    ? context.garageColors.accent
                                    : context.garageColors.textPrimary,
                                size: 10,
                              ),
                            ),
                          ),
                          Container(
                            width: double.infinity,
                            height: maximum == 0
                                ? 0
                                : bucket.expenses.knownCharges / maximum * 98,
                            decoration: BoxDecoration(
                              color: bucket.expenses.missingCharges > 0
                                  ? context.garageColors.accent.withValues(
                                      alpha: 0.55,
                                    )
                                  : context.garageColors.accent,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(5),
                              ),
                            ),
                          ),
                          Divider(
                            height: 1,
                            color: context.garageColors.border,
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: _text(
                              monthFormat.format(bucket.month.labelDate),
                              size: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 7),
        _text(context.tr('customer_analytics_chart_note'), size: 11),
      ],
    );
  }

  Widget _dataInfo(CustomerAnalyticsData data, CustomerAnalytics analytics) {
    final date = DateFormat.yMMMd(
      context.locale.languageCode,
    ).add_jm().format(JordanMonth.localClock(data.asOf));
    final missingCharges =
        analytics.annual.missingCharges > 0 ||
        analytics.months.any((month) => month.expenses.missingCharges > 0);
    return Material(
      color: context.garageColors.surface,
      borderRadius: BorderRadius.circular(12),
      child: ExpansionTile(
        key: const PageStorageKey<String>('customer-analytics-data-info'),
        collapsedIconColor: context.garageColors.accent,
        iconColor: context.garageColors.accent,
        shape: const Border(),
        collapsedShape: const Border(),
        leading: Icon(Icons.info_outline, color: context.garageColors.accent),
        title: _text(
          context.tr('analytics_data_info'),
          color: context.garageColors.textPrimary,
        ),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        children: [
          _text(context.tr('analytics_updated', args: [date])),
          _text(context.tr('analytics_period_note')),
          _text(context.tr('analytics_charges_note')),
          _text(context.tr('analytics_no_baseline')),
          if (analytics.undatedVisits > 0)
            _text(
              context.tr(
                'analytics_missing_completion_dates',
                args: [_integer(analytics.undatedVisits)],
              ),
              color: context.garageColors.accent,
            ),
          if (missingCharges)
            _text(
              context.tr('analytics_missing_charges'),
              color: context.garageColors.accent,
            ),
          if (analytics.visitsWithoutVehicleIds > 0)
            _text(
              context.tr(
                'customer_analytics_missing_vehicle_ids',
                args: [_integer(analytics.visitsWithoutVehicleIds)],
              ),
              color: context.garageColors.accent,
            ),
          _text(context.tr('customer_analytics_names_note')),
        ],
      ),
    );
  }

  Widget _selector({
    required IconData icon,
    required String label,
    required String value,
    required Map<String, String> items,
    required ValueChanged<String> onChanged,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: _decoration(),
    child: Row(
      children: [
        Icon(icon, color: context.garageColors.accent, size: 19),
        const SizedBox(width: 7),
        Expanded(
          child: Semantics(
            label: context.tr(label),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: value,
                isExpanded: true,
                dropdownColor: context.garageColors.surface,
                style: TextStyle(color: context.garageColors.textPrimary),
                items: [
                  for (final item in items.entries)
                    DropdownMenuItem(
                      value: item.key,
                      child: Text(item.value, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (choice) {
                  if (choice != null) onChanged(choice);
                },
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _pair(Widget first, Widget second) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: first),
        const SizedBox(width: 8),
        Expanded(child: second),
      ],
    ),
  );

  Widget _metric(
    String label,
    IconData icon,
    String value, {
    AnalyticsChange? change,
    String Function(num)? format,
  }) => Container(
    decoration: _decoration(),
    padding: const EdgeInsets.all(11),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _text(context.tr(label), size: 12)),
            const SizedBox(width: 4),
            Icon(icon, size: 23, color: context.garageColors.accent),
          ],
        ),
        const SizedBox(height: 6),
        _text(
          value,
          color: context.garageColors.textPrimary,
          size: 21,
          bold: true,
        ),
        if (change != null && format != null) _delta(change, format),
      ],
    ),
  );

  Widget _delta(AnalyticsChange change, String Function(num) format) {
    final difference = change.difference;
    final sign = difference > 0
        ? '+'
        : difference < 0
        ? '−'
        : '';
    final percentage = change.percentage;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: _text(
        context.tr(
          percentage == null
              ? 'analytics_short_difference_only'
              : 'analytics_short_difference',
          args: [
            '$sign${format(difference.abs())}',
            if (percentage != null)
              '$sign${NumberFormat('0.#%', context.locale.languageCode).format(percentage.abs() / 100)}',
          ],
        ),
        color: difference > 0
            ? context.garageColors.accent
            : difference < 0
            ? context.garageColors.success
            : context.garageColors.textSecondary,
        size: 12,
      ),
    );
  }

  Widget _valueRow(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        Expanded(child: _text(context.tr(label))),
        const SizedBox(width: 8),
        Flexible(
          child: _text(
            value,
            color: context.garageColors.textPrimary,
            bold: true,
          ),
        ),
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
                Icon(icon, size: 22, color: context.garageColors.accent),
                const SizedBox(width: 7),
                Expanded(
                  child: _text(
                    context.tr(title),
                    color: context.garageColors.textPrimary,
                    size: 17,
                    bold: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      );

  String _vehicleLabel(AnalyticsVehicle vehicle) => vehicle.label.isNotEmpty
      ? vehicle.label
      : context.tr(
          'customer_analytics_vehicle_name',
          args: [
            vehicle.id.length > 6
                ? vehicle.id.substring(vehicle.id.length - 6)
                : vehicle.id,
          ],
        );

  String _charges(MaintenanceExpenses expenses) {
    final amount = expenses.charges;
    if (amount == null) return context.tr('analytics_unavailable');
    final formatted = _money(amount);
    return expenses.missingCharges > 0
        ? context.tr('analytics_known_subtotal', args: [formatted])
        : formatted;
  }

  String _integer(num value) =>
      NumberFormat.decimalPattern(context.locale.languageCode).format(value);
  String _number(num value) =>
      NumberFormat('#,##0.###', context.locale.languageCode).format(value);
  String _money(num value) =>
      context.tr('analytics_jod', args: [_number(value)]);

  BoxDecoration _decoration() => BoxDecoration(
    color: context.garageColors.surface,
    border: Border.all(color: context.garageColors.border),
    borderRadius: BorderRadius.circular(12),
  );

  Widget _text(
    String text, {
    Color? color,
    double size = 14,
    bool bold = false,
  }) => Text(
    text,
    style: TextStyle(
      color: color ?? context.garageColors.textSecondary,
      fontSize: size,
      fontWeight: bold ? FontWeight.w800 : null,
    ),
  );
}
