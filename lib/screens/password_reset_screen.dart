import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import '../theme/garage_theme.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/auth_service.dart';

class PasswordResetScreen extends StatefulWidget {
  const PasswordResetScreen({super.key});

  @override
  State<PasswordResetScreen> createState() => _PasswordResetScreenState();
}

class _PasswordResetScreenState extends State<PasswordResetScreen> {
  final _formKey = GlobalKey<FormState>();
  final AuthService _authService = AuthService();
  final _emailController = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  // دالة التعامل مع إرسال الطلب عبر الـ API
  Future<void> _handleResetPassword() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      // استدعاء الدالة من الـ AuthService
      await _authService.sendPasswordReset(_emailController.text);

      if (mounted) {
        // إظهار سناك بار أخضر بالنجاح
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'ui_a_password_reset_link_was_sent_to_your_email'.tr(
                context: context,
              ),
            ),
            backgroundColor: context.garageColors.successSurface,
            duration: Duration(seconds: 4),
          ),
        );
        // الرجوع لصفحة اللوقن تلقائياً بعد الإرسال
        Navigator.pop(context);
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        String errorMsg = _authService.getErrorMessage(e.code);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMsg),
            backgroundColor: context.garageColors.errorSurface,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'ui_connection_failed_try_again'.tr(context: context),
            ),
            backgroundColor: context.garageColors.errorSurface,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.garageColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: context.garageColors.textPrimary,
          ),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // رأس الشاشة (متناسق ونظيف)
                Center(
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: context.garageColors.iconSurface,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Icon(
                          Icons.lock_reset_rounded, // أيقونة إعادة تعيين القفل
                          size: 40,
                          color: context.garageColors.accent,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'ui_forgot_your_password_2'.tr(context: context),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: context.garageColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'ui_enter_your_account_email_to_receive_a_passwo'.tr(
                          context: context,
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          color: context.garageColors.textSecondary,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 40),

                // حقل البريد الإلكتروني
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  style: TextStyle(color: context.garageColors.textPrimary),
                  validator: (val) => (val == null || val.isEmpty)
                      ? 'ui_enter_your_email'.tr(context: context)
                      : null,
                  decoration: InputDecoration(
                    hintText: 'email_hint'.tr(),
                    hintStyle: TextStyle(
                      color: context.garageColors.textDisabled,
                    ),
                    prefixIcon: Icon(
                      Icons.email_outlined,
                      color: context.garageColors.textSecondary,
                    ),
                    filled: true,
                    fillColor: context.garageColors.surfaceRaised,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: context.garageColors.accent,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 32),

                // زر الإرسال الرئيسي
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _handleResetPassword,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.garageColors.accentFill,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 5,
                      shadowColor: context.garageColors.accent.withValues(
                        alpha: 0.5,
                      ),
                    ),
                    child: _isLoading
                        ? CircularProgressIndicator(
                            color: context.garageColors.accent,
                          )
                        : Text(
                            'ui_send_reset_link'.tr(context: context),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: GarageColors.onAccent,
                            ),
                          ),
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
