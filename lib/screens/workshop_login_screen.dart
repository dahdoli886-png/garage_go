import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import '../theme/garage_theme.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/auth_service.dart';
import 'workshop_register_screen.dart';
import 'password_reset_screen.dart';
import 'auth_wrapper.dart';

class WorkshopLoginScreen extends StatefulWidget {
  const WorkshopLoginScreen({super.key});

  @override
  State<WorkshopLoginScreen> createState() => _WorkshopLoginScreenState();
}

class _WorkshopLoginScreenState extends State<WorkshopLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final AuthService _authService = AuthService();

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isLoading = false;
  bool _isPasswordVisible = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // ─── دالة تسجيل الدخول المربوطة بالـ API ───────────────────────
  Future<void> _handleLogin() async {
    FocusScope.of(context).unfocus(); // إخفاء الكيبورد
    if (_isLoading || !_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      await _authService.signInWorkshopOrDriver(
        email: _emailController.text,
        password: _passwordController.text,
      );

      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (context) => const AuthWrapper()),
          (route) => false,
        );
      }
    } on FirebaseAuthException catch (e) {
      // صيد أخطاء الفايربيس (مثل كلمة السر غلط، الإيميل مش موجود)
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
      // أي خطأ ثاني (مثل مشكلة بالنت)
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
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // تصميم نظيف وبسيط يركز على الهدف (بدون اللوقو)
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
                          Icons.storefront_rounded, // أيقونة الورشة/المتجر
                          size: 40,
                          color: context.garageColors.accent,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'ui_workshop_and_driver_sign_in'.tr(context: context),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: context.garageColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'ui_sign_in_with_your_workshop_or_driver_account'.tr(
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
                _buildTextField(
                  controller: _emailController,
                  hintText: 'ui_account_email'.tr(context: context),
                  icon: Icons.email_outlined,
                  keyboardType: TextInputType.emailAddress,
                ),
                const SizedBox(height: 20),

                // حقل كلمة المرور
                _buildTextField(
                  controller: _passwordController,
                  hintText: 'ui_password'.tr(context: context),
                  icon: Icons.lock_outline,
                  isPassword: true,
                ),
                const SizedBox(height: 12),

                // زر استعادة كلمة المرور
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const PasswordResetScreen(),
                        ),
                      );
                    },
                    child: Text(
                      'ui_forgot_your_password'.tr(context: context),
                      style: TextStyle(
                        color: context.garageColors.accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 30),

                // زر تسجيل الدخول
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _handleLogin,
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
                            'ui_sign_in'.tr(context: context),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: GarageColors.onAccent,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 40),

                // زر الذهاب لإنشاء ورشة جديدة
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'ui_need_a_workshop_account'.tr(context: context),
                      style: TextStyle(
                        color: context.garageColors.textSecondary,
                        fontSize: 15,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                const WorkshopRegisterScreen(),
                          ),
                        );
                      },
                      child: Text(
                        'ui_register_your_workshop'.tr(context: context),
                        style: TextStyle(
                          color: context.garageColors.accent,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // دالة بناء الحقول
  Widget _buildTextField({
    required TextEditingController controller,
    required String hintText,
    required IconData icon,
    bool isPassword = false,
    TextInputType? keyboardType,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: isPassword && !_isPasswordVisible,
      keyboardType: keyboardType,
      style: TextStyle(color: context.garageColors.textPrimary),
      validator: (val) => (val == null || val.isEmpty)
          ? 'ui_required'.tr(context: context)
          : null,
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: TextStyle(color: context.garageColors.textDisabled),
        prefixIcon: Icon(icon, color: context.garageColors.textSecondary),
        suffixIcon: isPassword
            ? IconButton(
                icon: Icon(
                  _isPasswordVisible ? Icons.visibility : Icons.visibility_off,
                  color: context.garageColors.textSecondary,
                ),
                onPressed: () =>
                    setState(() => _isPasswordVisible = !_isPasswordVisible),
              )
            : null,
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
        errorStyle: TextStyle(color: context.garageColors.error),
      ),
    );
  }
}
