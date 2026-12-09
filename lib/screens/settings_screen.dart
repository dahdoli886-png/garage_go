import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../theme/garage_theme.dart';
import '../widgets/app_language.dart';
import '../widgets/notification_inbox.dart';
import 'order_details_screen.dart';
import 'support_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _deletionPromptOpen = false;

  bool get _arabic => Localizations.localeOf(context).languageCode == 'ar';

  Future<void> _requestAccountDeletion() async {
    if (_deletionPromptOpen) return;
    _deletionPromptOpen = true;
    try {
      final contactSupport = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: context.garageColors.surface,
          title: Text(_arabic ? 'طلب حذف الحساب' : 'Request account deletion'),
          content: Text(
            _arabic
                ? 'تواصل مع الدعم لطلب حذف الحساب ومراجعة كيفية التعامل مع بياناتك وسجل الصيانة.'
                : 'Contact support to request account deletion and review how your data and maintenance history will be handled.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(_arabic ? 'تواصل مع الدعم' : 'Contact support'),
            ),
          ],
        ),
      );
      if (contactSupport == true && mounted) {
        await Navigator.of(
          context,
        ).push<void>(MaterialPageRoute(builder: (_) => const SupportScreen()));
      }
    } finally {
      _deletionPromptOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.garageColors.background,
      appBar: AppBar(
        title: Text(
          'ui_settings'.tr(context: context),
          style: TextStyle(
            color: context.garageColors.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: context.garageColors.textPrimary,
          ),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // قسم تفضيلات التطبيق
            _buildSectionTitle('ui_app_preferences'.tr(context: context)),
            Container(
              decoration: BoxDecoration(
                color: context.garageColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: context.garageColors.border),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  children: [
                    _buildNavigationTile(
                      icon: Icons.notifications_active_outlined,
                      title:
                          Localizations.localeOf(context).languageCode == 'ar'
                          ? 'الإشعارات'
                          : 'Notifications',
                      onTap: () => showNotificationInbox(
                        context,
                        (orderId) => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                OrderDetailsScreen(orderId: orderId),
                          ),
                        ),
                      ),
                    ),
                    Divider(
                      color: context.garageColors.border,
                      height: 1,
                      indent: 60,
                      endIndent: 20,
                    ),
                    _buildNavigationTile(
                      icon: Icons.language_rounded,
                      title: 'app_language'.tr(context: context),
                      trailingText: appLanguageName(
                        Localizations.localeOf(context),
                      ),
                      onTap: () => chooseAppLanguage(context),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 32),

            // قسم الدعم والمساعدة
            _buildSectionTitle('ui_help_and_support'.tr(context: context)),
            Container(
              decoration: BoxDecoration(
                color: context.garageColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: context.garageColors.border),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  children: [
                    _buildNavigationTile(
                      icon: Icons.support_agent_rounded,
                      title: 'ui_contact_us'.tr(context: context),
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => const SupportScreen(),
                        ),
                      ),
                    ),
                    Divider(
                      color: context.garageColors.border,
                      height: 1,
                      indent: 60,
                      endIndent: 20,
                    ),
                    _buildNavigationTile(
                      icon: Icons.description_outlined,
                      title: 'ui_terms_and_conditions'.tr(context: context),
                      onTap: _showUnavailable,
                    ),
                    Divider(
                      color: context.garageColors.border,
                      height: 1,
                      indent: 60,
                      endIndent: 20,
                    ),
                    _buildNavigationTile(
                      icon: Icons.privacy_tip_outlined,
                      title: 'ui_privacy_policy'.tr(context: context),
                      onTap: _showUnavailable,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 32),

            // قسم الحساب (منطقة الخطر)
            _buildSectionTitle('ui_account'.tr(context: context)),
            Container(
              decoration: BoxDecoration(
                color: context.garageColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: context.garageColors.error.withValues(alpha: 0.3),
                ),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 4,
                  ),
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: context.garageColors.error.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.delete_forever_rounded,
                      color: context.garageColors.error,
                    ),
                  ),
                  title: Text(
                    _arabic ? 'طلب حذف الحساب' : 'Request account deletion',
                    style: TextStyle(
                      color: context.garageColors.error,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  onTap: _requestAccountDeletion,
                ),
              ),
            ),
            const SizedBox(height: 40),

            // إصدار التطبيق
            Center(
              child: Text(
                'GarageGo v1.0.0',
                style: TextStyle(
                  color: context.garageColors.textDisabled,
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  // ─── دوال بناء المكونات (Widgets) ───

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, right: 8),
      child: Text(
        title,
        style: TextStyle(
          color: context.garageColors.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildNavigationTile({
    required IconData icon,
    required String title,
    String? trailingText,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: context.garageColors.iconSurface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: context.garageColors.accent),
      ),
      title: Text(
        title,
        style: TextStyle(color: context.garageColors.textPrimary, fontSize: 16),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trailingText != null) ...[
            Text(
              trailingText,
              style: TextStyle(
                color: context.garageColors.textSecondary,
                fontSize: 14,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Icon(
            Icons.arrow_forward_ios_rounded,
            color: context.garageColors.textSecondary,
            size: 16,
          ),
        ],
      ),
      onTap: onTap,
    );
  }

  void _showUnavailable() => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(context.tr('ui_feature_unavailable'))));
}
