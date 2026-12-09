import 'package:flutter/material.dart';
import '../theme/garage_theme.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import '../services/workshop_analytics_service.dart';
import 'workshop_analytics_screen.dart';
import 'workshop_home_screen.dart';
import 'workshop_specializations_screen.dart';
import '../widgets/app_language.dart';
import '../widgets/garage_theme_toggle.dart';

// ─── الألوان ─────────────────────────────────────────────────────────────

class WorkshopMainScreen extends StatefulWidget {
  const WorkshopMainScreen({super.key});

  @override
  State<WorkshopMainScreen> createState() => _WorkshopMainScreenState();
}

class _WorkshopMainScreenState extends State<WorkshopMainScreen> {
  int _currentIndex = 0;
  late final Stream<User?> _authChanges = FirebaseAuth.instance
      .authStateChanges();
  final _profiles = <String, Stream<DocumentSnapshot<Map<String, dynamic>>>>{};
  final _analyticsService = WorkshopAnalyticsService();
  final _analyticsKey = GlobalKey<WorkshopAnalyticsScreenState>();

  String _label(BuildContext context, String ar, String en) =>
      context.locale.languageCode == 'ar' ? ar : en;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authChanges,
      initialData: FirebaseAuth.instance.currentUser,
      builder: (context, auth) {
        final user = auth.data;
        final fallback = _label(
          context,
          'لوحة تحكم الورشة',
          'Workshop dashboard',
        );
        if (auth.hasError ||
            user == null ||
            FirebaseAuth.instance.currentUser?.uid != user.uid) {
          return _buildLayout(context, fallback);
        }
        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          key: ValueKey(user.uid),
          stream: _profiles.putIfAbsent(
            user.uid,
            () => FirebaseFirestore.instance
                .collection('users')
                .doc(user.uid)
                .snapshots(),
          ),
          builder: (context, profile) {
            if (profile.hasError) {
              return _buildLayout(
                context,
                _label(
                  context,
                  'تعذر تحميل اسم الورشة',
                  'Unable to load workshop name',
                ),
              );
            }
            if (profile.connectionState == ConnectionState.waiting) {
              return _buildLayout(
                context,
                _label(
                  context,
                  'جارٍ تحميل اسم الورشة...',
                  'Loading workshop name...',
                ),
              );
            }
            final rawName = profile.data?.data()?['name'];
            final name = rawName is String ? rawName.trim() : '';
            return _buildLayout(context, name.isEmpty ? fallback : name);
          },
        );
      },
    );
  }

  Widget _buildLayout(BuildContext context, String workshopName) {
    return Directionality(
      textDirection: context.locale.languageCode != 'ar'
          ? TextDirection.ltr
          : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: context.garageColors.background,
        appBar: _buildAppBar(context, workshopName),
        drawer: _buildDrawer(context, workshopName),
        body: switch (_currentIndex) {
          1 => WorkshopHomeScreen(
            key: ValueKey(FirebaseAuth.instance.currentUser?.uid),
            history: true,
          ),
          2 => _specializationsScreen(context),
          3 => WorkshopAnalyticsScreen(
            key: _analyticsKey,
            service: _analyticsService,
          ),
          _ => const WorkshopHomeScreen(),
        },
        bottomNavigationBar: _buildBottomNav(),
      ),
    );
  }

  Widget _specializationsScreen(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return uid == null
        ? Center(child: Text(context.tr('directory_profile_error')))
        : WorkshopSpecializationsScreen(key: ValueKey(uid), workshopId: uid);
  }

  // ─── AppBar ديناميكي ─────────────────────────────────────────────────────
  PreferredSizeWidget _buildAppBar(BuildContext context, String workshopName) {
    if (_currentIndex == 3) {
      return AppBar(
        backgroundColor: context.garageColors.background,
        foregroundColor: context.garageColors.textPrimary,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        title: Text(
          context.tr('analytics_tab'),
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        actions: [
          const AppLanguageButton(),
          const GarageThemeToggle(),
          IconButton(
            tooltip: context.tr('analytics_refresh'),
            color: context.garageColors.accent,
            onPressed: () => _analyticsKey.currentState?.refresh(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: context.garageColors.border),
        ),
      );
    }
    String title = '';
    switch (_currentIndex) {
      case 0:
        title = workshopName;
        break;
      case 1:
        title = 'ui_order_history'.tr(context: context);
        break;
      case 2:
        title = context.tr('directory_workshop_profile');
        break;
    }

    return AppBar(
      backgroundColor: context.garageColors.surface,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      toolbarHeight: 64,
      actions: const [AppLanguageButton(), GarageThemeToggle()],
      leading: Padding(
        padding: const EdgeInsets.all(10),
        child: Builder(
          builder: (ctx) => GestureDetector(
            onTap: () => Scaffold.of(ctx).openDrawer(),
            child: Container(
              decoration: BoxDecoration(
                color: context.garageColors.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: context.garageColors.border),
              ),
              child: Icon(
                Icons.menu_rounded,
                color: context.garageColors.textSecondary,
                size: 22,
              ),
            ),
          ),
        ),
      ),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_currentIndex == 0) ...[
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    context.garageColors.accentFill,
                    context.garageColors.accentLight,
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: context.garageColors.accent.withValues(alpha: 0.5),
                    blurRadius: 12,
                  ),
                ],
              ),
              child: const Icon(
                Icons.build_rounded,
                color: GarageColors.onAccent,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: context.garageColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (_currentIndex == 0)
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: context.garageColors.successStrong,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: context.garageColors.successStrong
                                  .withValues(alpha: 0.6),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'ui_online'.tr(context: context),
                        style: TextStyle(
                          color: context.garageColors.successStrong,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
      centerTitle: true,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: context.garageColors.border),
      ),
    );
  }

  // ─── Bottom Navigation Bar ────────────────────────────────────────────────
  Widget _buildBottomNav() {
    // 🚀 التعديل هنا: إضافة لون مخصص لكل زر
    final items = [
      _NavItem(
        icon: Icons.inbox_rounded,
        label: 'ui_orders'.tr(context: context),
        activeColor: context.garageColors.accent,
      ),
      _NavItem(
        icon: Icons.history_rounded,
        label: _label(context, 'السجل', 'History'),
        activeColor: context.garageColors.accent,
      ),
      _NavItem(
        icon: Icons.storefront_rounded,
        label: _label(context, 'حسابي', 'Profile'),
        activeColor: context.garageColors.accent,
      ),
      _NavItem(
        icon: Icons.analytics_rounded,
        label: context.tr('analytics_tab'),
        activeColor: context.garageColors.accent,
      ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: context.garageColors.surface,
        border: Border(
          top: BorderSide(color: context.garageColors.border, width: 1),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: List.generate(items.length, (i) {
              final isActive = _currentIndex == i;
              final activeColor =
                  items[i].activeColor; // 🚀 قراءة اللون من القائمة

              return Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _currentIndex = i),
                  behavior: HitTestBehavior.opaque,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: isActive
                        ? BoxDecoration(
                            color: activeColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: activeColor.withValues(alpha: 0.3),
                            ),
                          )
                        : null,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          items[i].icon,
                          size: isActive ? 26 : 22,
                          color: isActive
                              ? activeColor
                              : context.garageColors.textDisabled,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          items[i].label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: isActive
                                ? FontWeight.w700
                                : FontWeight.w400,
                            color: isActive
                                ? activeColor
                                : context.garageColors.textDisabled,
                          ),
                        ),
                        if (isActive) ...[
                          const SizedBox(height: 4),
                          Container(
                            width: 4,
                            height: 4,
                            decoration: BoxDecoration(
                              color: activeColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  // ─── Drawer ───────────────────────────────────────────────────────────────
  Widget _buildDrawer(BuildContext context, String workshopName) {
    return Drawer(
      backgroundColor: context.garageColors.surface,
      child: Directionality(
        textDirection: Directionality.of(context),
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Container(
              width: double.infinity,
              color: context.garageColors.background,
              padding: EdgeInsets.fromLTRB(
                20,
                MediaQuery.of(context).padding.top + 24,
                20,
                24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          context.garageColors.accentFill,
                          context.garageColors.accentLight,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: context.garageColors.accent.withValues(
                            alpha: 0.4,
                          ),
                          blurRadius: 16,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.handyman_rounded,
                      color: GarageColors.onAccent,
                      size: 26,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    workshopName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: context.garageColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'ui_welcome_2'.tr(context: context),
                    style: TextStyle(
                      color: context.garageColors.textDisabled,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Container(height: 1, color: context.garageColors.border),
            const SizedBox(height: 8),
            _drawerItem(
              icon: Icons.dashboard_rounded,
              label: 'ui_dashboard'.tr(context: context),
              color: context.garageColors.accent,
              isActive: _currentIndex == 0,
              onTap: () {
                setState(() => _currentIndex = 0);
                Navigator.pop(context);
              },
            ),
            _drawerItem(
              icon: Icons.history_rounded,
              label: _label(context, 'سجل الطلبات', 'Order history'),
              color: context.garageColors.accent,
              isActive: _currentIndex == 1,
              onTap: () {
                setState(() => _currentIndex = 1);
                Navigator.pop(context);
              },
            ),
            // 🚀 التعديل هنا: إضافة زر حساب الورشة لتطابق الشريط السفلي
            _drawerItem(
              icon: Icons.storefront_rounded,
              label: context.tr('directory_workshop_profile'),
              color: context.garageColors.accent,
              isActive: _currentIndex == 2,
              onTap: () {
                setState(() => _currentIndex = 2);
                Navigator.pop(context);
              },
            ),
            _drawerItem(
              icon: Icons.bar_chart_rounded,
              label: context.tr('analytics_tab'),
              color: context.garageColors.accent,
              isActive: _currentIndex == 3,
              onTap: () {
                setState(() => _currentIndex = 3);
                Navigator.pop(context);
              },
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Container(height: 1, color: context.garageColors.border),
            ),
            _drawerItem(
              icon: Icons.logout_rounded,
              label: 'driver_sign_out'.tr(),
              color: context.garageColors.error,
              onTap: () async {
                Navigator.pop(context);
                await FirebaseAuth.instance.signOut();
                if (context.mounted) {
                  Navigator.pushNamedAndRemoveUntil(context, '/', (r) => false);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _drawerItem({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    bool isActive = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: ListTile(
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        tileColor: isActive
            ? color.withValues(alpha: 0.08)
            : Colors.transparent,
        leading: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        title: Text(
          label,
          style: TextStyle(
            color: isActive ? color : context.garageColors.textPrimary,
            fontSize: 14,
            fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        trailing: isActive
            ? Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              )
            : null,
      ),
    );
  }
}

// 🚀 التعديل هنا: إضافة خاصية activeColor للكلاس
class _NavItem {
  final IconData icon;
  final String label;
  final Color activeColor;
  const _NavItem({
    required this.icon,
    required this.label,
    required this.activeColor,
  });
}
