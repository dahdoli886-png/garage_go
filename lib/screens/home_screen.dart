import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/firestore_values.dart';
import '../models/workshop_directory.dart';
import '../providers/auth_provider.dart';
import '../services/workshop_directory_service.dart';
import '../theme/garage_theme.dart';
import '../widgets/garage_theme_toggle.dart';
import '../widgets/notification_inbox.dart';
import '../widgets/workshop_rating_label.dart';
import '../widgets/workshop_specialization_picker.dart';
import 'add_order_screen.dart';
import 'customer_analytics_screen.dart';
import 'my_vehicles_screen.dart';
import 'order_details_screen.dart';
import 'profile_screen.dart';
import 'role_selection_screen.dart';
import 'settings_screen.dart';
import 'support_screen.dart';

class CustomerMainScreen extends StatefulWidget {
  const CustomerMainScreen({super.key});

  @override
  State<CustomerMainScreen> createState() => _CustomerMainScreenState();
}

class _CustomerMainScreenState extends State<CustomerMainScreen> {
  final User? currentUser = FirebaseAuth.instance.currentUser;
  late final _workshopsStream = WorkshopDirectoryService().watchApproved();
  int _currentIndex = 0; // للتحكم بـ Bottom Navigation Bar

  // متغيرات اختيار الموقع
  String _selectedLocation = 'ui_irbid_jordan';
  static const _availableLocations = [
    'ui_irbid_jordan',
    'ui_amman_jordan',
    'ui_zarqa_jordan',
    'ui_mafraq_jordan',
    'ui_jerash_jordan',
  ];

  // دالة تسجيل الخروج
  Future<void> _logout() async {
    final authProvider = context.read<AuthProvider>();
    await authProvider.signOut();
    if (mounted) {
      // 🚀 الحل: ارجع لشاشة الترحيب بدل اللوجن مباشرة
      // هيك الـ Stack بصير فيه Welcome -> Login، فالسهم بشتغل طبيعي!
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const RoleSelectionScreen()),
        (route) => false,
      );
    }
  }

  // دالة إظهار قائمة المواقع السفلية
  void _showLocationPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: context.garageColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'ui_choose_your_current_location'.tr(context: context),
                style: TextStyle(
                  color: context.garageColors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              ..._availableLocations.map(
                (location) => ListTile(
                  leading: Icon(
                    Icons.location_on,
                    color: context.garageColors.accent,
                  ),
                  title: Text(
                    context.tr(location),
                    style: TextStyle(
                      color: context.garageColors.textPrimary,
                      fontSize: 16,
                    ),
                  ),
                  trailing: _selectedLocation == location
                      ? Icon(
                          Icons.check_circle,
                          color: context.garageColors.accent,
                        )
                      : null,
                  onTap: () {
                    setState(() {
                      _selectedLocation = location;
                    });
                    Navigator.pop(context);
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'pending':
        return context.garageColors.warning;
      case 'accepted':
        return context
            .garageColors
            .success; // 🚀 أضفنا حالة القبول باللون الأخضر
      case 'refused':
        return context.garageColors.error; // 🚀 أضفنا حالة الرفض باللون الأحمر
      case 'driver_assigned':
        return context.garageColors.info;
      case 'picked_up':
        return context.garageColors.info;
      case 'inspecting':
        return context.garageColors.info;
      case 'pending_approval':
        return context.garageColors.warning;
      case 'fixing':
        return context.garageColors.success;
      case 'ready':
        return context.garageColors.success;
      case 'completed':
        return context.garageColors.textSecondary;
      case 'cancelled':
        return context.garageColors.error;
      default:
        return context.garageColors.warning;
    }
  }

  String _getStatusText(String status) {
    switch (status) {
      case 'pending':
        return 'tracking_badge_pending'.tr(context: context);
      case 'accepted':
        return 'tracking_badge_accepted'.tr(
          context: context,
        ); // 🚀 ترجمة accepted
      case 'refused':
        return 'tracking_badge_refused'.tr(
          context: context,
        ); // 🚀 ترجمة refused
      case 'driver_assigned':
        return 'tracking_badge_driver_assigned'.tr(context: context);
      case 'picked_up':
        return 'tracking_badge_picked_up'.tr(context: context);
      case 'inspecting':
        return 'tracking_badge_inspecting'.tr(context: context);
      case 'pending_approval':
        return 'tracking_badge_pending_approval'.tr(context: context);
      case 'fixing':
        return 'tracking_badge_fixing'.tr(context: context);
      case 'ready':
        return 'ui_ready_for_handover'.tr(context: context);
      case 'completed':
        return 'tracking_badge_completed'.tr(context: context);
      case 'cancelled':
        return 'tracking_badge_cancelled'.tr(context: context);
      default:
        return status; // في حال ظهرت حالة جديدة غير مسجلة
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.garageColors.background,

      //=========================================
      //=========================================
      appBar: AppBar(
        backgroundColor: context.garageColors.surface,
        elevation: 0,
        centerTitle: true,
        actions: [
          const GarageThemeToggle(),
          NotificationsButton(
            onOpen: (orderId) => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => OrderDetailsScreen(orderId: orderId),
              ),
            ),
          ),
        ],
        title: GestureDetector(
          onTap: _showLocationPicker,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'ui_current_location'.tr(context: context),
                style: TextStyle(
                  fontSize: 12,
                  color: context.garageColors.textSecondary,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.location_on,
                    color: context.garageColors.accent,
                    size: 16,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    context.tr(_selectedLocation),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: context.garageColors.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.keyboard_arrow_down,
                    color: context.garageColors.textSecondary,
                    size: 18,
                  ),
                ],
              ),
            ],
          ),
        ),
        leading: Builder(
          builder: (context) => IconButton(
            icon: Icon(
              Icons.menu_rounded,
              color: context.garageColors.textPrimary,
            ),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
      ),

      //=========================================
      //=========================================
      drawer: Drawer(
        backgroundColor: context.garageColors.surface,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration: BoxDecoration(color: context.garageColors.background),
              child: currentUser == null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        CircleAvatar(
                          radius: 35,
                          backgroundColor: context.garageColors.accentFill,
                          child: Icon(
                            Icons.person,
                            size: 40,
                            color: GarageColors.onAccent,
                          ),
                        ),
                        SizedBox(height: 12),
                        Text(
                          'ui_welcome'.tr(context: context),
                          style: TextStyle(
                            color: context.garageColors.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    )
                  : FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                      future: FirebaseFirestore.instance
                          .collection('users')
                          .doc(currentUser!.uid)
                          .get(),
                      builder: (context, snapshot) {
                        String displayName = 'ui_customer'.tr(context: context);
                        String profileImgUrl = '';

                        if (snapshot.hasData && snapshot.data!.data() != null) {
                          final data = snapshot.data!.data()!;
                          displayName =
                              firestoreString(data['name']) ??
                              'ui_customer'.tr(context: context);
                          profileImgUrl =
                              firestoreImageUrl(data['profileImageUrl']) ?? '';
                        }

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            CircleAvatar(
                              radius: 35,
                              backgroundColor: context.garageColors.accentFill,
                              // فحص إذا كان الرابط غير فارغ يعرض الصورة من الإنترنت
                              backgroundImage: profileImgUrl.isNotEmpty
                                  ? NetworkImage(profileImgUrl)
                                  : null,
                              child: profileImgUrl.isEmpty
                                  ? const Icon(
                                      Icons.person,
                                      size: 40,
                                      color: GarageColors.onAccent,
                                    )
                                  : null,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              context.tr(
                                'ui_welcome_customer',
                                args: [displayName],
                              ),
                              style: TextStyle(
                                color: context.garageColors.textPrimary,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
            _buildDrawerItem(
              icon: Icons.person_outline,
              title: 'ui_my_profile'.tr(context: context),
              onTap: () {
                Navigator.pop(context);
                setState(() => _currentIndex = 2);
              },
            ),
            _buildDrawerItem(
              icon: Icons.directions_car_filled_outlined,
              title: 'ui_my_vehicles'.tr(context: context),
              onTap: () {
                Navigator.pop(context);
                setState(() => _currentIndex = 3);
              },
            ),
            _buildDrawerItem(
              icon: Icons.history_rounded,
              title: 'ui_my_orders'.tr(context: context),
              onTap: () {
                Navigator.pop(context);
                setState(() => _currentIndex = 1);
              },
            ),
            Divider(color: context.garageColors.border, thickness: 1),
            _buildDrawerItem(
              icon: Icons.analytics_outlined,
              title: context.tr('customer_analytics_title'),
              onTap: () {
                final navigator = Navigator.of(context);
                navigator.pop();
                navigator.push(
                  MaterialPageRoute<void>(
                    builder: (_) => const CustomerAnalyticsScreen(),
                  ),
                );
              },
            ),
            _buildDrawerItem(
              icon: Icons.settings_outlined,
              title: 'ui_settings'.tr(context: context),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const SettingsScreen(),
                  ),
                );
              },
            ),
            _buildDrawerItem(
              icon: Icons.support_agent_rounded,
              title: 'ui_support'.tr(context: context),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const SupportScreen(),
                  ),
                );
              },
            ),
            Divider(color: context.garageColors.border, thickness: 1),
            _buildDrawerItem(
              icon: Icons.logout_rounded,
              title: 'driver_sign_out'.tr(),
              color: context.garageColors.error,
              onTap: _logout,
            ),
          ],
        ),
      ),

      //=========================================
      //=========================================
      body: SafeArea(
        child: IndexedStack(
          index: _currentIndex,
          children: [
            _buildHomeContent(), // 0: الرئيسية
            _buildOrdersContent(), // 1: طلباتي 🚀 تم إرجاعها للدالة الصحيحة
            const ProfileScreen(), // 2: حسابي الشخصي
            const MyVehiclesScreen(), // 3: مركباتي
          ],
        ),
      ),

      //=========================================
      //=========================================
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 10,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: BottomNavigationBar(
          backgroundColor: context.garageColors.surface,
          selectedItemColor: context.garageColors.accent,
          unselectedItemColor: context.garageColors.textSecondary,
          currentIndex: _currentIndex,
          type: BottomNavigationBarType.fixed,
          onTap: (index) {
            setState(() {
              _currentIndex = index;
            });
          },
          items: [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_rounded),

              label: 'ui_home'.tr(context: context),
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.receipt_long_rounded),

              label: 'ui_my_orders'.tr(context: context),
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.person_rounded),

              label: 'ui_profile_2'.tr(context: context),
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.directions_car_rounded),

              label: 'ui_my_vehicles'.tr(context: context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHomeContent() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _buildMainActionCard(
                  title: 'ui_new_order'.tr(context: context),
                  subtitle: 'ui_request_maintenance'.tr(context: context),
                  icon: Icons.add_circle_outline_rounded,

                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const AddOrderScreen(),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildMainActionCard(
                  title: 'ui_my_orders'.tr(context: context),
                  subtitle: 'ui_track_your_orders'.tr(context: context),
                  icon: Icons.receipt_long_rounded,
                  onTap: () {
                    setState(() => _currentIndex = 1);
                  },
                ),
              ),
            ],
          ),

          const SizedBox(height: 32),
          _buildMyVehiclesSection(),

          const SizedBox(height: 32),

          Text(
            'ui_quick_services'.tr(context: context),
            style: TextStyle(
              color: context.garageColors.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildServiceIcon(
                title: 'ui_mechanical'.tr(context: context),
                icon: Icons.build_circle_outlined,
              ),
              _buildServiceIcon(
                title: 'ui_electrical'.tr(context: context),
                icon: Icons.electrical_services_rounded,
              ),
              _buildServiceIcon(
                title: 'ui_towing'.tr(context: context),
                icon: Icons.car_crash_outlined,
              ),
              _buildServiceIcon(
                title: 'ui_tires'.tr(context: context),
                icon: Icons.tire_repair_outlined,
              ),
            ],
          ),
          const SizedBox(height: 32),

          Text(
            _workshopLabel('الورشات المعتمدة', 'Approved workshops'),
            style: TextStyle(
              color: context.garageColors.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          _buildRegisteredWorkshops(),
        ],
      ),
    );
  }

  Widget _buildMyVehiclesSection() {
    if (currentUser == null) return const SizedBox();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ui_my_vehicles'.tr(context: context),
          style: TextStyle(
            color: context.garageColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 90, // ارتفاع كرت السيارة
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('users')
                .doc(currentUser!.uid)
                .collection('vehicles')
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return Center(
                  child: CircularProgressIndicator(
                    color: context.garageColors.accent,
                  ),
                );
              }

              // إذا ما في سيارات مضافة (Empty State)
              if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                return GestureDetector(
                  onTap: () {
                    // الانتقال لتاب المركبات
                    setState(() => _currentIndex = 3);
                  },
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: context.garageColors.surface.withValues(
                        alpha: 0.5,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: context.garageColors.accent.withValues(
                          alpha: 0.5,
                        ),
                        style: BorderStyle.solid,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_circle_outline_rounded,
                          color: context.garageColors.accent,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'ui_add_your_first_vehicle'.tr(context: context),
                          style: TextStyle(
                            color: context.garageColors.accent,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              final vehicles = snapshot.data!.docs;

              // عرض السيارات بشكل أفقي (Horizontal ListView)
              return ListView.builder(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: vehicles.length,
                itemBuilder: (context, index) {
                  final vehicle = vehicles[index].data();
                  return Container(
                    width: 200,
                    margin: const EdgeInsets.only(left: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: context.garageColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: context.garageColors.border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: context.garageColors.iconSurface,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.directions_car_rounded,
                            color: context.garageColors.accent,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '${vehicle['brand']} ${vehicle['model']}',
                                style: TextStyle(
                                  color: context.garageColors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${vehicle['plateNumber']}',
                                style: TextStyle(
                                  color: context.garageColors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildOrdersContent() {
    if (currentUser == null) return const SizedBox();

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 20.0, vertical: 10),
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(
              'ui_current_and_past_orders'.tr(context: context),
              style: TextStyle(
                color: context.garageColors.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('orders')
                .where(
                  'customerId',
                  isEqualTo: currentUser!.uid,
                ) // 🚀 تم التعديل من userId إلى customerId
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return Center(
                  child: CircularProgressIndicator(
                    color: context.garageColors.accent,
                  ),
                );
              }
              if (snapshot.hasError) {
                return Center(
                  child: Text(
                    'ui_could_not_load_your_orders_try_again'.tr(
                      context: context,
                    ),
                    style: TextStyle(color: context.garageColors.textPrimary),
                  ),
                );
              }
              if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.car_repair,
                        size: 80,
                        color: context.garageColors.outline,
                      ),
                      SizedBox(height: 16),
                      Text(
                        'ui_no_orders_yet'.tr(context: context),
                        style: TextStyle(
                          fontSize: 18,
                          color: context.garageColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                );
              }

              // ترتيب الطلبات من الأحدث للأقدم برمجياً
              final orders = snapshot.data!.docs.toList();
              orders.sort((a, b) {
                final aData = a.data();
                final bData = b.data();
                final aTime = aData['createdAt'];
                final bTime = bData['createdAt'];
                if (aTime is! Timestamp) return bTime is Timestamp ? 1 : 0;
                if (bTime is! Timestamp) return -1;
                return bTime.compareTo(aTime);
              });

              return ListView.builder(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                itemCount: orders.length,
                itemBuilder: (context, index) {
                  final data = orders[index].data();
                  final status = firestoreString(data['status']) ?? '';
                  final statusColor = _getStatusColor(status);

                  return GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) =>
                              OrderDetailsScreen(orderId: orders[index].id),
                        ),
                      );
                    },
                    child: Card(
                      color: context.garageColors.surface,
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.directions_car,
                                        color: context.garageColors.accent,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          firestoreString(data['carModel']) ??
                                              'ui_vehicle'.tr(context: context),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: context
                                                .garageColors
                                                .textPrimary,
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: statusColor.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: statusColor),
                                  ),
                                  child: Text(
                                    _getStatusText(status),
                                    style: TextStyle(
                                      color: statusColor,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              firestoreString(data['description']) ?? '',
                              style: TextStyle(
                                color: context.garageColors.textSecondary,
                              ),
                            ),
                            if (data['remotePickup'] == true) ...[
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Icon(
                                    Icons.delivery_dining,
                                    size: 16,
                                    color: context.garageColors.accent,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'tracking_pickup_location'.tr(),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: context.garageColors.accent,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildMainActionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final colors = context.garageColors;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.garageColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: colors.accent.withValues(alpha: 0.4),
            width: 1.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.iconSurface,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: colors.accent, size: 30),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(
                color: context.garageColors.textSecondary,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawerItem({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    Color? color,
  }) {
    return ListTile(
      leading: Icon(icon, color: color ?? context.garageColors.textSecondary),
      title: Text(
        title,
        style: TextStyle(
          color: color ?? context.garageColors.textSecondary,
          fontSize: 16,
        ),
      ),
      onTap: onTap,
    );
  }

  Widget _buildServiceIcon({required String title, required IconData icon}) {
    final colors = context.garageColors;
    return Column(
      children: [
        Container(
          width: 70,
          height: 70,
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: IconButton(
            icon: Icon(icon, color: colors.accent, size: 32),
            tooltip: title,
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(context.tr('ui_feature_unavailable'))),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          title,
          style: TextStyle(color: colors.textSecondary, fontSize: 13),
        ),
      ],
    );
  }

  String _workshopLabel(String ar, String en) =>
      context.locale.languageCode == 'ar' ? ar : en;

  Widget _buildRegisteredWorkshops() {
    return StreamBuilder<List<WorkshopDirectoryEntry>>(
      stream: _workshopsStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          final error = snapshot.error;
          final denied =
              error is FirebaseException && error.code == 'permission-denied';
          return Text(
            denied
                ? _workshopLabel(
                    'لا توجد صلاحية لقراءة قائمة الورشات.',
                    'Permission to read workshops was denied.',
                  )
                : _workshopLabel(
                    'تعذر تحميل الورشات. تحقق من الاتصال وحاول لاحقاً.',
                    'Unable to load workshops. Check your connection and try again later.',
                  ),
            style: TextStyle(color: context.garageColors.textSecondary),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Padding(
            padding: EdgeInsets.all(20),
            child: Center(
              child: CircularProgressIndicator(
                color: context.garageColors.accent,
              ),
            ),
          );
        }
        final workshops = snapshot.data ?? const <WorkshopDirectoryEntry>[];
        if (workshops.isEmpty) {
          return Text(
            _workshopLabel(
              'لا توجد ورشات معتمدة حالياً.',
              'No approved workshops are available.',
            ),
            style: TextStyle(color: context.garageColors.textSecondary),
          );
        }
        return Column(
          children: [
            for (final workshop in workshops)
              Padding(
                key: ValueKey(workshop.id),
                padding: const EdgeInsets.only(bottom: 12),
                child: _buildWorkshopCard(workshop),
              ),
          ],
        );
      },
    );
  }

  Widget _buildWorkshopCard(WorkshopDirectoryEntry workshop) {
    final uid = workshop.id;
    final placeholder = Icon(
      Icons.store_mall_directory_rounded,
      color: context.garageColors.textSecondary,
      size: 30,
    );
    final imageUrl = workshop.imageUrl;
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AddOrderScreen(initialWorkshopId: uid),
        ),
      ),
      child: Container(
        key: ValueKey('workshop_$uid'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.garageColors.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: context.garageColors.background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: imageUrl != null
                    ? Image.network(
                        imageUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => placeholder,
                        loadingBuilder: (context, child, progress) =>
                            progress == null
                            ? child
                            : Center(
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: context.garageColors.accent,
                                  ),
                                ),
                              ),
                      )
                    : placeholder,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    workshop.displayName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: context.garageColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  WorkshopRatingLabel(workshop: workshop),
                  WorkshopSpecializationLabels(
                    specializations: workshop.specializations,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
