import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/firestore_values.dart';
import '../services/driver_service.dart';
import '../services/order_service.dart';
import '../services/pickup_verification_service.dart';
import '../theme/garage_theme.dart';
import '../widgets/notification_inbox.dart';
import '../widgets/order_category_label.dart';
import 'add_driver_screen.dart';
import 'create_inspection_report_screen.dart';
import 'inspection_report_details_screen.dart';

class OrderModel {
  final String id;
  final String faultType;
  final String customerName;
  final String carBrand;
  final String carModel;
  final String description;
  final String status;
  final DateTime? createdAt;
  final DateTime? completedAt;
  final DateTime? cancelledAt;
  final String? inspectionReportId;
  final bool remotePickup;
  final Map<String, String> pickupAddress;
  final List<String> vehiclePhotoUrls;
  final String? issueImageUrl;
  final String? pickupStatus;
  final String? assignedDriverId;
  final String? assignedDriverName;
  final String? pickupCondition;
  final List<String> discrepancyPhotoUrls;
  final String? pickupVerificationNotes;

  OrderModel({
    required this.id,
    required this.faultType,
    required this.customerName,
    required this.carBrand,
    required this.carModel,
    required this.description,
    required this.status,
    this.createdAt,
    this.completedAt,
    this.cancelledAt,
    this.inspectionReportId,
    this.remotePickup = false,
    this.pickupAddress = const {},
    this.vehiclePhotoUrls = const [],
    this.issueImageUrl,
    this.pickupStatus,
    this.assignedDriverId,
    this.assignedDriverName,
    this.pickupCondition,
    this.discrepancyPhotoUrls = const [],
    this.pickupVerificationNotes,
  });

  factory OrderModel.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return OrderModel(
      id: doc.id,
      faultType: firestoreString(d['faultType']) ?? 'غير محدد',
      customerName: firestoreString(d['customerName']) ?? 'مجهول',
      carBrand: firestoreString(d['carBrand']) ?? '',
      carModel: firestoreString(d['carModel']) ?? '',
      description: firestoreString(d['description']) ?? '',
      status: firestoreString(d['status']) ?? '',
      inspectionReportId: firestoreDocumentId(d['inspectionReportId']),
      createdAt: _readDate(d['createdAt']),
      completedAt: _readDate(d['completedAt']),
      cancelledAt:
          _readDate(d['cancelledAt']) ??
          (d['pickupDecision'] == 'rejected'
              ? _readDate(d['pickupDecisionAt'])
              : null),
      remotePickup: d['remotePickup'] == true,
      pickupAddress: _readPickupAddress(d['pickupAddress']),
      vehiclePhotoUrls: _readVehiclePhotos(d['vehiclePhotoUrls']),
      issueImageUrl: _readImageUrl(d['issueImageUrl']),
      pickupStatus: _readString(d['pickupStatus']),
      assignedDriverId: _readString(d['assignedDriverId']),
      assignedDriverName: _readString(d['assignedDriverName']),
      pickupCondition: _readString(d['pickupCondition']),
      discrepancyPhotoUrls: _readVehiclePhotos(d['discrepancyPhotoUrls']),
      pickupVerificationNotes: _readString(d['pickupVerificationNotes']),
    );
  }

  static DateTime? _readDate(Object? value) =>
      value is Timestamp ? value.toDate() : null;

  DateTime? get historyDate =>
      (status == 'cancelled' ? cancelledAt : completedAt) ?? createdAt;

  static String? _readString(Object? value) => value is String ? value : null;

  static Map<String, String> _readPickupAddress(Object? value) {
    if (value is! Map) return const {};
    final address = <String, String>{};
    for (final key in ['cityArea', 'street', 'additionalDetails']) {
      final part = value[key];
      if (part is String && part.trim().isNotEmpty) {
        address[key] = part.trim();
      }
    }
    return Map.unmodifiable(address);
  }

  static List<String> _readVehiclePhotos(Object? value) {
    if (value is! List) return const [];
    return List.unmodifiable(value.map(_readImageUrl).whereType<String>());
  }

  static String? _readImageUrl(Object? value) {
    if (value is! String) return null;
    final url = value.trim();
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return url;
  }
}

class StatusConfig {
  final String label;
  final Color color;
  final IconData icon;
  final String emoji;

  const StatusConfig({
    required this.label,
    required this.color,
    required this.icon,
    required this.emoji,
  });
}

Map<String, StatusConfig> _statusConfigs(BuildContext context) => {
  'pending': StatusConfig(
    label: 'ui_new_order',
    color: context.garageColors.accent,
    icon: Icons.notifications_rounded,
    emoji: '🔔',
  ),
  'accepted': StatusConfig(
    label: 'tracking_badge_accepted',
    color: context.garageColors.info,
    icon: Icons.check_circle_rounded,
    emoji: '✅',
  ),
  'inspecting': StatusConfig(
    label: 'ui_inspection_underway',
    color: context.garageColors.info,
    icon: Icons.search_rounded,
    emoji: '🔍',
  ),
  'fixing': StatusConfig(
    label: 'ui_maintenance_underway',
    color: context.garageColors.info,
    icon: Icons.build_circle_rounded,
    emoji: '🔧',
  ),
  'ready': StatusConfig(
    label: 'ui_ready_for_handover',
    color: context.garageColors.successStrong,
    icon: Icons.star_rounded,
    emoji: '✨',
  ),
  'completed': StatusConfig(
    label: 'tracking_badge_completed',
    color: context.garageColors.textSecondary,
    icon: Icons.flag_rounded,
    emoji: '🏁',
  ),
  'refused': StatusConfig(
    label: 'tracking_badge_refused',
    color: context.garageColors.error,
    icon: Icons.cancel_rounded,
    emoji: '❌',
  ),
  'cancelled': StatusConfig(
    label: 'tracking_badge_cancelled',
    color: context.garageColors.error,
    icon: Icons.cancel_outlined,
    emoji: '🚫',
  ),
};

class WorkshopHomeScreen extends StatefulWidget {
  const WorkshopHomeScreen({
    super.key,
    this.history = false,
    this.focusedOrderId,
  });

  final bool history;
  final String? focusedOrderId;

  @override
  State<WorkshopHomeScreen> createState() => _WorkshopHomeScreenState();
}

class _WorkshopHomeScreenState extends State<WorkshopHomeScreen>
    with SingleTickerProviderStateMixin {
  final User? _user = FirebaseAuth.instance.currentUser;
  final _pickupDecisionsInProgress = <String>{};
  static const _historyStatuses = ['completed', 'cancelled'];
  String _historyFilter = 'all';
  late final _focusedOrder = FirebaseFirestore.instance
      .collection('orders')
      .doc(widget.focusedOrderId!)
      .snapshots(includeMetadataChanges: true);
  late final _historyOrders = FirebaseFirestore.instance
      .collection('orders')
      .where('workshopId', isEqualTo: _user!.uid)
      .where('status', whereIn: _historyStatuses)
      .snapshots();
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _updateStatus(String orderId, String newStatus) async {
    try {
      await OrderService().transitionWorkshopOrder(
        orderId: orderId,
        newStatus: newStatus,
      );

      if (!mounted) return;
      final configs = _statusConfigs(context);
      final cfg = configs[newStatus] ?? configs['pending']!;

      // تجهيز الرسالة المناسبة
      String message = context.tr(
        'ui_workshop_order_status_updated',
        args: [cfg.emoji, context.tr(cfg.label)],
      );
      if (newStatus == 'refused') {
        message = 'ui_order_declined'.tr(context: context);
      }
      if (newStatus == 'accepted') {
        message = 'ui_order_accepted'.tr(context: context);
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
          backgroundColor:
              cfg.color, // 🚀 استخدمنا لون الحالة نفسها عشان تطلع ألوان متناسقة
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          duration: const Duration(
            seconds: 2,
          ), // خليناها تختفي أسرع عشان ما تزعج المستخدم
          content: Text(
            message,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: context.garageColors.onAccent,
            ),
            textDirection: Directionality.of(context),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is WorkshopWorkflowException
                ? e.localizedMessage
                : 'ui_could_not_update_the_order_try_again'.tr(
                    context: context,
                  ),
          ),
          backgroundColor: context.garageColors.errorSurface,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.focusedOrderId != null) return _buildFocusedOrder();
    if (widget.history) return _buildHistory();
    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        backgroundColor: context.garageColors.background,
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('orders')
              .where('workshopId', isEqualTo: _user?.uid)
              .orderBy('createdAt', descending: true)
              .snapshots(),
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(child: Text('workshop_orders_load_error'.tr()));
            }
            if (snap.connectionState == ConnectionState.waiting &&
                !snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            List<OrderModel> pending = [];
            List<OrderModel> active = [];
            int completedTodayCount = 0; // 🚀 1. أنشأنا عداد للطلبات المكتملة

            if (snap.hasData) {
              final now = DateTime.now();

              for (final doc in snap.data!.docs) {
                final order = OrderModel.fromDoc(doc);
                final data = doc.data();

                if (order.status == 'pending' &&
                    data['workshopId'] == _user?.uid) {
                  pending.add(order);
                } else if (data['workshopId'] == _user?.uid) {
                  if (order.status == 'completed') {
                    if (order.completedAt != null &&
                        order.completedAt!.year == now.year &&
                        order.completedAt!.month == now.month &&
                        order.completedAt!.day == now.day) {
                      completedTodayCount++; // زيادة العداد
                    }
                  } else if (![
                    '',
                    'pending',
                    'refused',
                    'cancelled',
                  ].contains(order.status)) {
                    active.add(order);
                  }
                }
              }
            }

            return Column(
              children: [
                Row(
                  children: [
                    Expanded(child: _buildAddDriverCard()),
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 12),
                      child: NotificationsButton(
                        onOpen: (orderId) => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                WorkshopHomeScreen(focusedOrderId: orderId),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                _buildSubHeader(
                  pending.length,
                  active.length,
                  completedTodayCount,
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildList(pending, isPending: true),
                      _buildList(active, isPending: false),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildFocusedOrder() {
    final uid = _user?.uid;
    final unavailable = Center(
      child: Text(context.tr('notifications_related_unavailable')),
    );
    return Scaffold(
      backgroundColor: context.garageColors.background,
      appBar: AppBar(title: Text(context.tr('tracking_order_details'))),
      body: uid == null
          ? unavailable
          : StreamBuilder(
              stream: _focusedOrder,
              builder: (context, snapshot) {
                if (snapshot.hasError ||
                    FirebaseAuth.instance.currentUser?.uid != uid) {
                  return unavailable;
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final doc = snapshot.data!;
                if (doc.metadata.isFromCache) {
                  return Center(
                    child: Text(context.tr('pickup_notifications_connect')),
                  );
                }
                final data = doc.data();
                if (data == null || data['workshopId'] != uid) {
                  return unavailable;
                }
                final order = OrderModel.fromDoc(doc);
                final readOnly = const [
                  'completed',
                  'cancelled',
                  'refused',
                ].contains(order.status);
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _buildOrderCard(
                      order,
                      order.status == 'pending',
                      historicalOrder: readOnly ? data : null,
                    ),
                  ],
                );
              },
            ),
    );
  }

  Widget _buildHistory() {
    final uid = _user?.uid;
    if (uid == null || FirebaseAuth.instance.currentUser?.uid != uid) {
      return Center(child: Text(context.tr('workshop_orders_load_error')));
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Wrap(
            spacing: 8,
            children: [
              for (final status in ['all', ..._historyStatuses])
                ChoiceChip(
                  label: Text(context.tr('workshop_history_$status')),
                  selected: _historyFilter == status,
                  onSelected: (_) => setState(() => _historyFilter = status),
                ),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _historyOrders,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Text(context.tr('workshop_orders_load_error')),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final orders =
                  [
                    for (final doc in snapshot.data!.docs)
                      if (doc.data()['workshopId'] == uid &&
                          _historyStatuses.contains(doc.data()['status']) &&
                          (_historyFilter == 'all' ||
                              doc.data()['status'] == _historyFilter))
                        (order: OrderModel.fromDoc(doc), data: doc.data()),
                  ]..sort((a, b) {
                    final aDate = a.order.historyDate;
                    final bDate = b.order.historyDate;
                    final byDate = aDate == null
                        ? (bDate == null ? 0 : 1)
                        : (bDate == null ? -1 : bDate.compareTo(aDate));
                    return byDate == 0
                        ? a.order.id.compareTo(b.order.id)
                        : byDate;
                  });
              if (orders.isEmpty) {
                return Center(
                  child: Text(context.tr('workshop_history_empty')),
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                itemCount: orders.length,
                itemBuilder: (_, index) => _buildOrderCard(
                  orders[index].order,
                  false,
                  historicalOrder: orders[index].data,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildAddDriverCard() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Material(
            color: context.garageColors.surface,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AddDriverScreen(),
                ),
              ),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: context.garageColors.accent.withValues(alpha: 0.6),
                  ),

                  gradient: LinearGradient(
                    colors: [
                      context.garageColors.accent.withValues(alpha: 0.15),
                      context.garageColors.surface,
                    ],
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            context.garageColors.accentFill,
                            context.garageColors.accentLight,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(
                        Icons.person_add_alt_1_rounded,
                        color: GarageColors.onAccent,
                        size: 30,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ui_add_driver'.tr(context: context),
                            style: TextStyle(
                              color: context.garageColors.accentLight,
                              fontSize: 21,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 6),
                          Text(
                            'ui_driver_account_information'.tr(
                              context: context,
                            ),
                            style: TextStyle(
                              color: context.garageColors.textSecondary,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.chevron_left_rounded,
                      color: context.garageColors.accent,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSubHeader(
    int pendingCount,
    int activeCount,
    int completedTodayCount,
  ) {
    return Container(
      color: context.garageColors.surface,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        children: [
          Row(
            children: [
              _buildStatCard(
                '🔔',
                pendingCount.toString(),
                'ui_new_requests'.tr(context: context),
                context.garageColors.accent,
              ),
              const SizedBox(width: 8),
              _buildStatCard(
                '⚙️',
                activeCount.toString(),
                'ui_in_progress'.tr(context: context),
                context.garageColors.info,
              ),
              const SizedBox(width: 8),
              _buildStatCard(
                '✅',
                completedTodayCount.toString(),
                'ui_completed_today'.tr(context: context),
                context.garageColors.successStrong,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: context.garageColors.background,
              borderRadius: BorderRadius.circular(14),
            ),
            padding: const EdgeInsets.all(4),
            child: TabBar(
              controller: _tabController,
              dividerColor: Colors.transparent,
              indicator: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    context.garageColors.accentFill,
                    context.garageColors.accentLight,
                  ],
                ),
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: context.garageColors.accent.withValues(alpha: 0.4),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              labelColor: GarageColors.onAccent,
              unselectedLabelColor: context.garageColors.textDisabled,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
              unselectedLabelStyle: const TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 13,
              ),
              tabs: [
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('ui_new_requests_2'.tr(context: context)),
                      if (pendingCount > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: _tabController.index == 0
                                ? context.garageColors.textPrimary.withValues(
                                    alpha: 0.25,
                                  )
                                : context.garageColors.accent.withValues(
                                    alpha: 0.2,
                                  ),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '$pendingCount',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: _tabController.index == 0
                                  ? GarageColors.onAccent
                                  : context.garageColors.accent,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('ui_in_progress_2'.tr(context: context)),
                      if (activeCount > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: _tabController.index == 1
                                ? context.garageColors.textPrimary.withValues(
                                    alpha: 0.25,
                                  )
                                : context.garageColors.accent.withValues(
                                    alpha: 0.2,
                                  ),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '$activeCount',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: _tabController.index == 1
                                  ? GarageColors.onAccent
                                  : context.garageColors.accent,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(String emoji, String value, String label, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: context.garageColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Column(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 2),
            Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                color: context.garageColors.textDisabled,
                fontSize: 9,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildList(List<OrderModel> orders, {required bool isPending}) {
    if (orders.isEmpty) {
      return _buildEmptyState(
        isPending ? '📭' : '🏭',
        isPending
            ? 'ui_no_new_requests'.tr(context: context)
            : 'ui_no_vehicles_in_progress'.tr(context: context),
        isPending
            ? 'ui_new_requests_will_appear_here'.tr(context: context)
            : 'ui_accept_a_request_to_begin_work'.tr(context: context),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      itemCount: orders.length,
      itemBuilder: (ctx, i) => _buildOrderCard(orders[i], isPending),
    );
  }

  Widget _buildOrderCard(
    OrderModel order,
    bool isPending, {
    Map<String, dynamic>? historicalOrder,
  }) {
    final history = historicalOrder != null;
    final configs = _statusConfigs(context);
    final cfg = configs[order.status] ?? configs['pending']!;
    final canInspect = WorkshopWorkflow.pickupAllowsInspection(
      remotePickup: order.remotePickup,
      pickupStatus: order.pickupStatus,
    );
    final dateFormat = history
        ? DateFormat.yMMMd(context.locale.toString())
        : null;
    final vehicle = '${order.carBrand} ${order.carModel}';

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            context.garageColors.surface,
            context.garageColors.surfaceRaised,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cfg.color.withValues(alpha: 0.3), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: cfg.color.withValues(alpha: 0.1),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        orderCategoryLabel(
                          context,
                          order.faultType == 'غير محدد'
                              ? context.tr('workshop_history_unavailable')
                              : order.faultType,
                        ),
                        style: TextStyle(
                          color: context.garageColors.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      if (!history)
                        Text(
                          _timeAgo(order.createdAt),
                          style: TextStyle(
                            color: context.garageColors.textDisabled,
                            fontSize: 11,
                          ),
                        ),
                    ],
                  ),
                ),
                _buildStatusBadge(
                  cfg,
                  label: history
                      ? context.tr(
                          order.status == 'refused'
                              ? 'tracking_badge_refused'
                              : 'workshop_history_${order.status}',
                        )
                      : null,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Container(
                height: 1,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      context.garageColors.border,
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: _buildInfoCell(
                    '👤',
                    history
                        ? context.tr('workshop_history_customer')
                        : 'workshop_history_customer'.tr(context: context),
                    history
                        ? firestoreString(historicalOrder['customerName']) ??
                              context.tr('workshop_history_unavailable')
                        : order.customerName == 'مجهول'
                        ? context.tr('ui_unknown_customer')
                        : order.customerName,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildInfoCell(
                    '🚗',
                    history
                        ? context.tr('workshop_history_vehicle')
                        : 'workshop_history_vehicle'.tr(context: context),
                    history && vehicle.trim().isEmpty
                        ? context.tr('workshop_history_unavailable')
                        : vehicle,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _buildDescriptionBox(order.description, history: history),
            if (history) ...[
              const SizedBox(height: 10),
              for (final (key, date) in [
                ('created', order.createdAt),
                if (order.status == 'completed')
                  ('finished', order.completedAt),
                if (order.status == 'cancelled')
                  ('cancelled_date', order.cancelledAt),
              ])
                if (date != null)
                  Text(
                    context.tr(
                      'workshop_history_$key',
                      args: [dateFormat!.format(date)],
                    ),
                    style: TextStyle(color: context.garageColors.textSecondary),
                  ),
              if (order.inspectionReportId case final reportId?) ...[
                const SizedBox(height: 16),
                _buildButton(
                  label: context.tr('workshop_history_report'),
                  color: context.garageColors.accentFill,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => InspectionReportDetailsScreen(
                        orderId: order.id,
                        reportId: reportId,
                        historicalOrder: historicalOrder,
                      ),
                    ),
                  ),
                ),
              ],
            ] else ...[
              if (order.remotePickup || order.issueImageUrl != null) ...[
                const SizedBox(height: 12),
                PickupOrderEvidence(order: order),
              ],
              if (!isPending && order.remotePickup) ...[
                const SizedBox(height: 12),
                _buildPickupStatus(order),
              ],
              if (!isPending && canInspect && order.status != 'completed') ...[
                const SizedBox(height: 16),
                _buildProgressBar(order.status),
              ],
              const SizedBox(height: 16),
              if (order.inspectionReportId?.isNotEmpty == true ||
                  (canInspect && order.status == 'inspecting')) ...[
                _buildButton(
                  label: order.inspectionReportId?.isNotEmpty == true
                      ? 'workshop_history_report'.tr(context: context)
                      : 'ui_create_inspection_report'.tr(context: context),
                  color: context.garageColors.accentFill,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          order.inspectionReportId?.isNotEmpty == true
                          ? InspectionReportDetailsScreen(
                              orderId: order.id,
                              reportId: order.inspectionReportId!,
                            )
                          : CreateInspectionReportScreen(orderId: order.id),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (isPending)
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: _buildButton(
                        label: 'ui_accept_order'.tr(context: context),
                        color: context.garageColors.success,
                        onTap: () => _updateStatus(order.id, 'accepted'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: _buildOutlineButton(
                        label: 'ui_decline'.tr(context: context),
                        color: context.garageColors.error,
                        onTap: () => _updateStatus(order.id, 'refused'),
                      ),
                    ),
                  ],
                )
              else if (canInspect)
                _buildManageButton(order, cfg),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPickupStatus(OrderModel order) {
    final statusKey = switch (order.pickupStatus) {
      'assigned' => 'workshop_pickup_driver_assigned',
      'arrived' => 'pickup_driver_arrived',
      'awaitingWorkshopApproval' => 'pickup_review_pending',
      'approved' => 'pickup_approved',
      'delivered' => 'workshop_pickup_delivered',
      _ => 'workshop_pickup_awaiting_driver',
    };
    final conditionKey = switch (order.pickupCondition) {
      'matching' => 'pickup_condition_matching',
      'nonMatching' => 'pickup_condition_non_matching',
      _ => null,
    };
    final deciding = _pickupDecisionsInProgress.contains(order.id);
    final canAssign = WorkshopWorkflow.canAssignPickupDriver(
      remotePickup: order.remotePickup,
      status: order.status,
      pickupStatus: order.pickupStatus,
      assignedDriverId: order.assignedDriverId,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.tr(statusKey),
          style: TextStyle(color: context.garageColors.textSecondary),
        ),
        if (order.assignedDriverName case final name?)
          Text(
            context.tr('workshop_assigned_driver', args: [name]),
            style: TextStyle(color: context.garageColors.textPrimary),
          ),
        if (canAssign)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: context.garageColors.accent,
              side: BorderSide(color: context.garageColors.accent),
            ),
            icon: const Icon(Icons.local_shipping_outlined),
            label: Text(context.tr('workshop_assign_driver')),
            onPressed: () => showDialog<void>(
              context: context,
              barrierDismissible: false,
              builder: (_) => _DriverSelectionDialog(orderId: order.id),
            ),
          ),
        if (conditionKey != null) ...[
          const SizedBox(height: 8),
          Text(
            context.tr(conditionKey),
            style: TextStyle(
              color: context.garageColors.textPrimary,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (order.pickupVerificationNotes?.trim().isNotEmpty == true)
            Text(
              order.pickupVerificationNotes!,
              style: TextStyle(color: context.garageColors.textSecondary),
            ),
          if (order.discrepancyPhotoUrls.isNotEmpty)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: context.garageColors.accent,
              ),
              icon: const Icon(Icons.photo_library_outlined),
              label: Text(
                context.tr(
                  'pickup_view_discrepancies',
                  args: [order.discrepancyPhotoUrls.length.toString()],
                ),
              ),
              onPressed: () => _openPickupPhotoGallery(
                context,
                context.tr('pickup_discrepancy_photos'),
                order.discrepancyPhotoUrls,
              ),
            ),
        ],
        if (order.pickupStatus == 'awaitingWorkshopApproval') ...[
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.garageColors.accentFill,
              foregroundColor: context.garageColors.background,
            ),
            onPressed: deciding
                ? null
                : () => _decidePickup(order.id, approve: true),
            child: Text(context.tr('pickup_approve')),
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: context.garageColors.error,
            ),
            onPressed: deciding
                ? null
                : () => _decidePickup(order.id, approve: false),
            child: Text(context.tr('pickup_reject')),
          ),
        ],
      ],
    );
  }

  Future<void> _decidePickup(String orderId, {required bool approve}) async {
    if (_pickupDecisionsInProgress.contains(orderId)) return;
    setState(() => _pickupDecisionsInProgress.add(orderId));
    try {
      await PickupVerificationService().decide(
        orderId: orderId,
        approve: approve,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(approve ? 'pickup_approved' : 'pickup_rejected'),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      final messageKey = error is PickupVerificationException
          ? error.messageKey
          : 'pickup_action_failed';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.tr(messageKey))));
    } finally {
      if (mounted) setState(() => _pickupDecisionsInProgress.remove(orderId));
    }
  }

  Widget _buildStatusBadge(StatusConfig cfg, {String? label}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: cfg.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cfg.color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(cfg.emoji, style: const TextStyle(fontSize: 12)),
          const SizedBox(width: 4),
          Text(
            label ?? context.tr(cfg.label),
            style: TextStyle(
              color: cfg.color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoCell(String emoji, String label, String value) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: context.garageColors.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.garageColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$emoji $label',
            style: TextStyle(
              color: context.garageColors.textDisabled,
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              color: context.garageColors.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildDescriptionBox(String description, {required bool history}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.garageColors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.garageColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            history
                ? context.tr('workshop_history_description')
                : 'workshop_history_description'.tr(context: context),
            style: TextStyle(
              color: context.garageColors.textDisabled,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            history && description.trim().isEmpty
                ? context.tr('workshop_history_unavailable')
                : description,
            style: TextStyle(
              color: context.garageColors.textSecondary,
              fontSize: 13,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressBar(String status) {
    final steps = [
      {
        'key': 'accepted',
        'label': 'ui_intake'.tr(context: context),
        'emoji': '📥',
      },
      {
        'key': 'inspecting',
        'label': 'ui_inspection'.tr(context: context),
        'emoji': '🔍',
      },
      {
        'key': 'fixing',
        'label': 'ui_repairs'.tr(context: context),
        'emoji': '🔧',
      },
      {
        'key': 'completed',
        'label': 'ui_handover'.tr(context: context),
        'emoji': '🏁',
      },
    ];
    final currentIdx = status == 'ready'
        ? steps.length - 1
        : steps.indexWhere((s) => s['key'] == status);

    return Column(
      children: [
        Row(
          children: List.generate(steps.length * 2 - 1, (i) {
            if (i.isOdd) {
              final lineIdx = i ~/ 2;
              final isActive = lineIdx < currentIdx;
              return Expanded(
                child: Container(
                  height: 2,
                  color: isActive
                      ? context.garageColors.accent
                      : context.garageColors.border,
                ),
              );
            }
            final stepIdx = i ~/ 2;
            final isActive = stepIdx <= currentIdx;
            final isCurrent = stepIdx == currentIdx;
            return Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isCurrent
                    ? context.garageColors.accent
                    : (isActive
                          ? context.garageColors.border
                          : context.garageColors.background),
                border: Border.all(
                  color: isCurrent
                      ? context.garageColors.accent
                      : (isActive
                            ? context.garageColors.accent
                            : context.garageColors.border),
                  width: 2,
                ),
                boxShadow: isCurrent
                    ? [
                        BoxShadow(
                          color: context.garageColors.accent.withValues(
                            alpha: 0.5,
                          ),
                          blurRadius: 12,
                        ),
                      ]
                    : null,
              ),
              child: Center(
                child: Text(
                  steps[stepIdx]['emoji']!,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: steps.map((s) {
            final stepIdx = steps.indexOf(s);
            final isActive = stepIdx <= currentIdx;
            return SizedBox(
              width: 32,
              child: Text(
                s['label']!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 9,
                  color: isActive
                      ? context.garageColors.textSecondary
                      : context.garageColors.border,
                  fontWeight: stepIdx == currentIdx
                      ? FontWeight.w700
                      : FontWeight.w400,
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildButton({
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.4),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: context.garageColors.onAccent,
              fontWeight: FontWeight.w800,
              fontSize: 14,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOutlineButton({
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.6), width: 1.5),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 14,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildManageButton(OrderModel order, StatusConfig cfg) {
    if (order.status == 'completed') return const SizedBox.shrink();
    return GestureDetector(
      onTap: () => _showManageSheet(order),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: cfg.color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: cfg.color.withValues(alpha: 0.5),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(color: cfg.color.withValues(alpha: 0.15), blurRadius: 16),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.settings_suggest_rounded, color: cfg.color, size: 20),
            const SizedBox(width: 8),
            Text(
              'ui_manage_order_status'.tr(context: context),
              style: TextStyle(
                color: cfg.color,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showManageSheet(OrderModel order) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.garageColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _WorkshopWorkflowSheet(orderId: order.id),
    );
  }

  Widget _buildEmptyState(String emoji, String title, String subtitle) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: context.garageColors.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: context.garageColors.border),
            ),
            child: Center(
              child: Text(emoji, style: const TextStyle(fontSize: 36)),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            title,
            style: TextStyle(
              color: context.garageColors.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: TextStyle(
              color: context.garageColors.textDisabled,
              fontSize: 13,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  String _timeAgo(DateTime? dt) {
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) {
      return context.tr(
        'ui_minutes_ago',
        args: ['${diff.inMinutes.clamp(0, 59)}'],
      );
    }
    if (diff.inHours < 24) {
      return context.tr('ui_hours_ago', args: ['${diff.inHours}']);
    }
    return context.tr('ui_days_ago', args: ['${diff.inDays}']);
  }
}

class _DriverSelectionDialog extends StatefulWidget {
  const _DriverSelectionDialog({required this.orderId});

  final String orderId;

  @override
  State<_DriverSelectionDialog> createState() => _DriverSelectionDialogState();
}

class _DriverSelectionDialogState extends State<_DriverSelectionDialog> {
  late final _drivers = DriverService().getWorkshopDrivers();
  String? _selectedDriverId;
  String? _errorKey;
  bool _submitting = false;

  Future<void> _assign() async {
    final driverId = _selectedDriverId;
    if (driverId == null || _submitting) return;
    setState(() {
      _submitting = true;
      _errorKey = null;
    });
    try {
      await OrderService().assignPickupDriver(
        orderId: widget.orderId,
        driverId: driverId,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorKey = error is WorkshopWorkflowException
            ? 'workshop_assignment_unavailable'
            : 'workshop_assignment_failed';
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_submitting,
    child: AlertDialog(
      backgroundColor: context.garageColors.surface,
      title: Text(
        context.tr('workshop_assign_driver'),
        style: TextStyle(color: context.garageColors.textPrimary),
      ),
      scrollable: true,
      content: FutureBuilder<QuerySnapshot<Map<String, dynamic>>>(
        future: _drivers,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Text(
              context.tr('workshop_driver_list_failed'),
              style: TextStyle(color: context.garageColors.textSecondary),
            );
          }
          final result = snapshot.data;
          if (result == null) {
            return Center(
              child: CircularProgressIndicator(
                color: context.garageColors.accent,
              ),
            );
          }
          if (result.docs.isEmpty) {
            return Text(
              context.tr('workshop_no_drivers'),
              style: TextStyle(color: context.garageColors.textSecondary),
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final driver in result.docs) _buildDriverTile(driver),
              if (_errorKey case final errorKey?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    context.tr(errorKey),
                    style: TextStyle(color: context.garageColors.accent),
                  ),
                ),
            ],
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: context.garageColors.accentFill,
            foregroundColor: context.garageColors.background,
          ),
          onPressed: _selectedDriverId == null || _submitting ? null : _assign,
          child: _submitting
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(context.tr('workshop_confirm_driver_assignment')),
        ),
      ],
    ),
  );

  Widget _buildDriverTile(QueryDocumentSnapshot<Map<String, dynamic>> driver) {
    final profile = driver.data();
    final label = WorkshopWorkflow.driverLabel(profile);
    final email = profile['email'];
    final hasName =
        profile['name'] is String &&
        (profile['name'] as String).trim().isNotEmpty;
    final selected = driver.id == _selectedDriverId;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      selected: selected,
      enabled: !_submitting && label != null,
      selectedColor: context.garageColors.accentFill,
      textColor: context.garageColors.textPrimary,
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        color: selected
            ? context.garageColors.accent
            : context.garageColors.textSecondary,
      ),
      title: Text(label ?? context.tr('workshop_driver_name_missing')),
      subtitle: !hasName
          ? Text(
              context.tr('workshop_driver_name_missing'),
              style: TextStyle(color: context.garageColors.textSecondary),
            )
          : email is String && email.trim().isNotEmpty
          ? Text(
              email,
              style: TextStyle(color: context.garageColors.textSecondary),
            )
          : null,
      onTap: _submitting || label == null
          ? null
          : () => setState(() {
              _selectedDriverId = driver.id;
              _errorKey = null;
            }),
    );
  }
}

class PickupOrderEvidence extends StatelessWidget {
  const PickupOrderEvidence({super.key, required this.order});

  final OrderModel order;

  @override
  Widget build(BuildContext context) {
    final issueImageUrl = order.issueImageUrl;
    final photos = order.vehiclePhotoUrls;
    final address = order.pickupAddress.values.join('\n');
    final faultTitle = context.tr('workshop_fault_photo');
    return Directionality(
      textDirection: context.locale.languageCode == 'ar'
          ? TextDirection.rtl
          : TextDirection.ltr,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (order.remotePickup) ...[
            Text(
              context.tr('workshop_pickup_address'),
              style: TextStyle(
                color: context.garageColors.textPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              address.isEmpty
                  ? context.tr('workshop_pickup_address_missing')
                  : address,
              style: TextStyle(color: context.garageColors.textSecondary),
            ),
            const SizedBox(height: 8),
            if (photos.isEmpty)
              Text(
                context.tr('workshop_vehicle_photos_missing'),
                style: TextStyle(color: context.garageColors.textSecondary),
              )
            else
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: context.garageColors.accent,
                  side: BorderSide(color: context.garageColors.accent),
                ),
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(
                  context.tr(
                    'workshop_view_vehicle_photos',
                    args: [photos.length.toString()],
                  ),
                ),
                onPressed: () => _openPickupPhotoGallery(
                  context,
                  context.tr('workshop_vehicle_photos'),
                  photos,
                ),
              ),
          ],
          if (issueImageUrl != null) ...[
            if (order.remotePickup) const SizedBox(height: 12),
            Text(
              faultTitle,
              style: TextStyle(
                color: context.garageColors.textPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Material(
                color: context.garageColors.surfaceRaised,
                child: InkWell(
                  onTap: () => _openPickupPhotoGallery(context, faultTitle, [
                    issueImageUrl,
                  ]),
                  child: SizedBox(
                    height: 145,
                    child: _WorkshopNetworkPhoto(url: issueImageUrl),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

void _openPickupPhotoGallery(
  BuildContext context,
  String title,
  List<String> urls,
) {
  final direction = context.locale.languageCode == 'ar'
      ? TextDirection.rtl
      : TextDirection.ltr;
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => Directionality(
        textDirection: direction,
        child: _WorkshopPhotoGallery(title: title, urls: urls),
      ),
    ),
  );
}

class _WorkshopNetworkPhoto extends StatelessWidget {
  const _WorkshopNetworkPhoto({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) => Image.network(
    url,
    fit: BoxFit.contain,
    loadingBuilder: (context, child, progress) => progress == null
        ? child
        : Center(
            child: CircularProgressIndicator(
              color: context.garageColors.accent,
            ),
          ),
    errorBuilder: (context, error, stackTrace) => Center(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          context.tr('workshop_photo_load_error'),
          textAlign: TextAlign.center,
          style: TextStyle(color: context.garageColors.textSecondary),
        ),
      ),
    ),
  );
}

class _WorkshopPhotoGallery extends StatefulWidget {
  const _WorkshopPhotoGallery({required this.title, required this.urls});

  final String title;
  final List<String> urls;

  @override
  State<_WorkshopPhotoGallery> createState() => _WorkshopPhotoGalleryState();
}

class _WorkshopPhotoGalleryState extends State<_WorkshopPhotoGallery> {
  final _transform = TransformationController();
  int _index = 0;
  Offset _swipe = Offset.zero;
  bool _canSwipe = false;

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _showPhoto(int index) {
    if (index < 0 || index >= widget.urls.length) return;
    setState(() => _index = index);
    _transform.value = Matrix4.identity();
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Scaffold(
      backgroundColor: context.garageColors.background,
      appBar: AppBar(
        backgroundColor: context.garageColors.surface,
        foregroundColor: context.garageColors.textPrimary,
        title: Text(widget.title),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: InteractiveViewer(
                key: ValueKey(_index),
                transformationController: _transform,
                minScale: 1,
                maxScale: 4,
                onInteractionStart: (details) {
                  _swipe = Offset.zero;
                  _canSwipe =
                      _transform.value.getMaxScaleOnAxis() <= 1.01 &&
                      details.pointerCount == 1;
                },
                onInteractionUpdate: (details) {
                  if (details.pointerCount != 1 ||
                      _transform.value.getMaxScaleOnAxis() > 1.01) {
                    _canSwipe = false;
                  }
                  if (_canSwipe) _swipe += details.focalPointDelta;
                },
                onInteractionEnd: (details) {
                  if (!_canSwipe ||
                      details.pointerCount != 0 ||
                      _swipe.dx.abs() < 48 ||
                      _swipe.dx.abs() <= _swipe.dy.abs()) {
                    return;
                  }
                  final forward = rtl ? _swipe.dx > 0 : _swipe.dx < 0;
                  _showPhoto(_index + (forward ? 1 : -1));
                },
                child: SizedBox.expand(
                  child: _WorkshopNetworkPhoto(url: widget.urls[_index]),
                ),
              ),
            ),
            if (widget.urls.length > 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: context.tr('workshop_previous_photo'),
                    color: context.garageColors.accent,
                    disabledColor: context.garageColors.textDisabled,
                    onPressed: _index > 0 ? () => _showPhoto(_index - 1) : null,
                    icon: Icon(rtl ? Icons.chevron_right : Icons.chevron_left),
                  ),
                  Text(
                    '${_index + 1} / ${widget.urls.length}',
                    textDirection: TextDirection.ltr,
                    style: TextStyle(color: context.garageColors.textPrimary),
                  ),
                  IconButton(
                    tooltip: context.tr('workshop_next_photo'),
                    color: context.garageColors.accent,
                    disabledColor: context.garageColors.textDisabled,
                    onPressed: _index < widget.urls.length - 1
                        ? () => _showPhoto(_index + 1)
                        : null,
                    icon: Icon(rtl ? Icons.chevron_left : Icons.chevron_right),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _WorkshopWorkflowSheet extends StatefulWidget {
  final String orderId;
  const _WorkshopWorkflowSheet({required this.orderId});
  @override
  State<_WorkshopWorkflowSheet> createState() => _WorkshopWorkflowSheetState();
}

class _WorkshopWorkflowSheetState extends State<_WorkshopWorkflowSheet> {
  late final _orderStream = FirebaseFirestore.instance
      .collection('orders')
      .doc(widget.orderId)
      .snapshots();
  final _reports = <String, Stream<DocumentSnapshot<Map<String, dynamic>>>>{};
  bool _saving = false;

  Future<void> _advance(String next) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await OrderService().transitionWorkshopOrder(
        orderId: widget.orderId,
        newStatus: next,
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(content: Text('ui_order_status_updated'.tr(context: context))),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is WorkshopWorkflowException
                  ? error.localizedMessage
                  : context.tr('f3_connection_error'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _message(String message) => Text(
    message,
    style: TextStyle(color: context.garageColors.textSecondary),
  );

  Widget _action(Map<String, dynamic> order, Map<String, dynamic>? report) {
    try {
      final next = WorkshopWorkflow.nextStatus(
        order: order,
        report: report,
        orderId: widget.orderId,
        uid: FirebaseAuth.instance.currentUser?.uid ?? '',
      );
      if (next == null) {
        return _message('ui_this_order_is_complete'.tr(context: context));
      }
      final label = order['status'] == 'accepted'
          ? 'ui_start_inspection'.tr(context: context)
          : order['status'] == 'fixing'
          ? 'ui_finish_repairs_and_complete_order'.tr(context: context)
          : order['status'] == 'ready'
          ? 'ui_complete_legacy_order'.tr(context: context)
          : next == 'fixing'
          ? 'ui_start_repairs'.tr(context: context)
          : 'ui_complete_order_without_repairs'.tr(context: context);
      return SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: _saving ? null : () => _advance(next),
          style: FilledButton.styleFrom(
            backgroundColor: context.garageColors.accentFill,
            padding: const EdgeInsets.all(16),
          ),
          child: _saving
              ? CircularProgressIndicator(color: context.garageColors.accent)
              : Text(label),
        ),
      );
    } on WorkshopWorkflowException catch (error) {
      return _message(error.localizedMessage);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: Directionality.of(context),
    child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'ui_update_maintenance_status'.tr(context: context),
              style: TextStyle(
                color: context.garageColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 20),
            StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: _orderStream,
              builder: (context, snap) {
                if (snap.hasError) {
                  return _message(
                    'ui_could_not_load_the_order'.tr(context: context),
                  );
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final order = snap.data!.data();
                if (order == null) {
                  return _message('ui_order_unavailable'.tr(context: context));
                }
                if (![
                  'inspecting',
                  'pending_approval',
                  'fixing',
                ].contains(order['status'])) {
                  return _action(order, null);
                }
                final id = order['inspectionReportId'];
                if (id is! String || id.isEmpty || id.contains('/')) {
                  return _message(
                    'ui_this_order_has_no_saved_inspection_report'.tr(
                      context: context,
                    ),
                  );
                }
                if (order['inspectionStatus'] == 'awaitingApproval') {
                  return _message(
                    'ui_awaiting_customer_decisions'.tr(context: context),
                  );
                }
                return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                  key: ValueKey(id),
                  stream: _reports.putIfAbsent(
                    id,
                    () => FirebaseFirestore.instance
                        .collection('orders')
                        .doc(widget.orderId)
                        .collection('inspectionReports')
                        .doc(id)
                        .snapshots(),
                  ),
                  builder: (context, report) {
                    if (report.hasError) {
                      return _message(
                        'ui_could_not_load_the_inspection_report'.tr(
                          context: context,
                        ),
                      );
                    }
                    if (!report.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    return _action(order, report.data!.data());
                  },
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}
