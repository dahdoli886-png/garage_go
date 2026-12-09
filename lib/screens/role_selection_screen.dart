import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import '../theme/garage_theme.dart';
import '../widgets/app_language.dart';
import 'customer_welcome_screen.dart';
import 'workshop_welcome_screen.dart';

class RoleSelectionScreen extends StatelessWidget {
  const RoleSelectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.garageColors.background,
      body: SafeArea(
        child: Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24.0),
              child: Column(
                // mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // التعديل صار هون: شلنا المسافات وكبرنا الصورة لتغطي المربع
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.2),
                          blurRadius: 20,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      child: Image.asset(
                        'assets/logo.png',
                        width: 150, // الحجم الجديد
                        height: 150, // الحجم الجديد
                        fit: BoxFit
                            .cover, // بتخلي الصورة تتمدد لتغطي المساحة كاملة
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),
                  Text(
                    'ui_welcome_to_garagego_2'.tr(context: context),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: context.garageColors.textPrimary,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'ui_choose_an_account_type_to_continue'.tr(
                      context: context,
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      color: context.garageColors.textPrimary,
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 48),
                  _buildRoleCard(
                    context,
                    title: 'ui_continue_as_a_customer'.tr(context: context),
                    subtitle: 'ui_find_a_workshop_for_your_vehicle'.tr(
                      context: context,
                    ),
                    icon: Icons.directions_car_rounded,
                    accentColor: context.garageColors.accent,
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const CustomerWelcomeScreen(),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 24),
                  _buildRoleCard(
                    context,
                    title: 'ui_continue_as_a_workshop_or_driver'.tr(
                      context: context,
                    ),
                    subtitle: 'ui_sign_in_as_a_workshop_owner_or_driver'.tr(
                      context: context,
                    ),
                    icon: Icons.handyman_rounded,
                    accentColor: context.garageColors.accent,
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const WorkshopWelcomeScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const PositionedDirectional(
              top: 0,
              end: 0,
              child: AppLanguageButton(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoleCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: context.garageColors.surfaceRaised,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.5),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: 0.15),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(icon, size: 32, color: accentColor),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: context.garageColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 13,
                          color: context.garageColors.textPrimary.withValues(
                            alpha: 0.7,
                          ),
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: context.garageColors.textPrimary.withValues(
                      alpha: 0.05,
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 16,
                    color: accentColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
