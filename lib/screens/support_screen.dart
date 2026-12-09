import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import '../theme/garage_theme.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  final _messageController = TextEditingController();
  bool _isSending = false;

  // ─── دوال التواصل الخارجي (url_launcher) ───
  Future<void> _launchURL(String urlString) async {
    final Uri url = Uri.parse(urlString);
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'ui_could_not_open_the_link_check_that_the_requi'.tr(
                context: context,
              ),
            ),
          ),
        );
      }
    }
  }

  // ─── إرسال تذكرة دعم للفايربيس ───
  Future<void> _submitTicket() async {
    if (_messageController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('ui_enter_a_message_first'.tr(context: context)),
          backgroundColor: context.garageColors.warningSurface,
        ),
      );
      return;
    }

    setState(() => _isSending = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      await FirebaseFirestore.instance.collection('support_tickets').add({
        'userId': user?.uid ?? 'guest',
        'email':
            user?.email ?? 'workshop_history_unavailable'.tr(context: context),
        'message': _messageController.text.trim(),
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        _messageController.clear();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'ui_message_sent_support_will_get_back_to_you'.tr(
                context: context,
              ),
            ),
            backgroundColor: context.garageColors.successSurface,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'ui_could_not_send_your_message_try_again'.tr(context: context),
            ),
            backgroundColor: context.garageColors.errorSurface,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.garageColors.background,
      appBar: AppBar(
        title: Text(
          'ui_support'.tr(context: context),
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
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // صورة أو أيقونة ترحيبية
            Center(
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: context.garageColors.iconSurface,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.support_agent_rounded,
                      size: 60,
                      color: context.garageColors.accent,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'ui_how_can_we_help'.tr(context: context),
                    style: TextStyle(
                      color: context.garageColors.textPrimary,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'ui_contact_support_for_help_with_your_account_o'.tr(
                      context: context,
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: context.garageColors.textSecondary,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 40),

            // 1. طرق التواصل السريعة
            Text(
              'ui_contact_support'.tr(context: context),
              style: TextStyle(
                color: context.garageColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _buildContactCard(
                    icon: Icons.chat_rounded,
                    title: 'ui_whatsapp'.tr(context: context),
                    color: context.garageColors.success,
                    onTap: () => _launchURL('https://wa.me/+962775685457'),
                  ),
                ), // حط رقمك هون
                const SizedBox(width: 12),
                Expanded(
                  child: _buildContactCard(
                    icon: Icons.phone_rounded,
                    title: 'ui_call'.tr(context: context),
                    color: context.garageColors.info,
                    onTap: () => _launchURL('tel:+962775685457'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildContactCard(
                    icon: Icons.email_rounded,
                    title: 'ui_email'.tr(context: context),
                    color: context.garageColors.error,
                    onTap: () => _launchURL('mailto:support@garagego.com'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 40),

            // 2. إرسال رسالة من التطبيق
            Text(
              'ui_send_us_a_message'.tr(context: context),
              style: TextStyle(
                color: context.garageColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.garageColors.surface,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  TextField(
                    controller: _messageController,
                    maxLines: 4,
                    style: TextStyle(color: context.garageColors.textPrimary),
                    decoration: InputDecoration(
                      hintText: 'ui_describe_your_question_or_issue'.tr(
                        context: context,
                      ),
                      hintStyle: TextStyle(
                        color: context.garageColors.textDisabled,
                      ),
                      filled: true,
                      fillColor: context.garageColors.surfaceRaised,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(15),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: _isSending ? null : _submitTicket,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.garageColors.accentFill,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      child: _isSending
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                color: context.garageColors.accent,
                                strokeWidth: 2,
                              ),
                            )
                          : Text(
                              'ui_send_message'.tr(context: context),
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: GarageColors.onAccent,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 40),

            // 3. الأسئلة الشائعة (FAQ)
            Text(
              'ui_frequently_asked_questions'.tr(context: context),
              style: TextStyle(
                color: context.garageColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            _buildFAQTile(
              'ui_how_do_i_request_maintenance'.tr(context: context),
              'ui_tap_new_order_on_the_home_screen_and_enter_y'.tr(
                context: context,
              ),
            ),
            _buildFAQTile(
              'ui_how_are_repair_charges_determined'.tr(context: context),
              'ui_after_inspecting_your_vehicle_the_workshop_s'.tr(
                context: context,
              ),
            ),
            _buildFAQTile(
              'ui_can_i_cancel_an_order'.tr(context: context),
              'ui_you_can_cancel_while_the_order_is_awaiting_a'.tr(
                context: context,
              ),
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  // كرت طرق التواصل المربع
  Widget _buildContactCard({
    required IconData icon,
    required String title,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: context.garageColors.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 30),
            const SizedBox(height: 8),
            Text(
              title,
              style: TextStyle(
                color: context.garageColors.textPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // تصميم سؤال وجواب
  Widget _buildFAQTile(String question, String answer) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: context.garageColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          iconColor: context.garageColors.accent,
          collapsedIconColor: context.garageColors.textSecondary,
          title: Text(
            question,
            style: TextStyle(
              color: context.garageColors.textPrimary,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 16, bottom: 16),
              child: Text(
                answer,
                style: TextStyle(
                  color: context.garageColors.textSecondary,
                  height: 1.5,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
