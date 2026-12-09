import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import '../theme/garage_theme.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isLoading = false;
  bool _isNewPasswordVisible = false;
  bool _isConfirmPasswordVisible = false;

  @override
  void dispose() {
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _changePassword() async {
    FocusScope.of(context).unfocus(); // إخفاء الكيبورد
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      await FirebaseAuth.instance.currentUser!.updatePassword(
        _newPasswordController.text,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'ui_password_changed'.tr(context: context),
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            backgroundColor: context.garageColors.successSurface,
          ),
        );
        Navigator.pop(context); // الرجوع لصفحة البروفايل
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      String errorMsg = 'ui_could_not_change_the_password'.tr(context: context);
      // الفايربيس بيطلب تسجيل دخول حديث أحياناً لتغيير الباسوورد كإجراء أمني
      if (e.code == 'requires-recent-login') {
        errorMsg = 'ui_sign_in_again_before_changing_your_password'.tr(
          context: context,
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMsg),
            backgroundColor: context.garageColors.errorSurface,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'ui_could_not_change_your_password_try_again'.tr(
                context: context,
              ),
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
        title: Text(
          'ui_change_password'.tr(context: context),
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
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                // أيقونة قفل جمالية في الأعلى
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: context.garageColors.iconSurface,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.lock_reset_rounded,
                    size: 60,
                    color: context.garageColors.accent,
                  ),
                ),
                const SizedBox(height: 24),

                Text(
                  'ui_create_a_strong_new_password_to_protect_your'.tr(
                    context: context,
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: context.garageColors.textSecondary,
                    fontSize: 16,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 40),

                // حقل كلمة المرور الجديدة
                _buildPasswordField(
                  controller: _newPasswordController,
                  label: 'ui_new_password'.tr(context: context),
                  isVisible: _isNewPasswordVisible,
                  onVisibilityChanged: () {
                    setState(
                      () => _isNewPasswordVisible = !_isNewPasswordVisible,
                    );
                  },
                  validator: (val) {
                    if (val == null || val.isEmpty) {
                      return 'ui_enter_a_new_password'.tr(context: context);
                    }
                    if (val.length < 8) {
                      return 'ui_use_at_least_8_characters'.tr(
                        context: context,
                      );
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 20),

                // حقل تأكيد كلمة المرور
                _buildPasswordField(
                  controller: _confirmPasswordController,
                  label: 'ui_confirm_new_password'.tr(context: context),
                  isVisible: _isConfirmPasswordVisible,
                  onVisibilityChanged: () {
                    setState(
                      () => _isConfirmPasswordVisible =
                          !_isConfirmPasswordVisible,
                    );
                  },
                  validator: (val) {
                    if (val == null || val.isEmpty) {
                      return 'ui_confirm_your_password'.tr(context: context);
                    }
                    if (val != _newPasswordController.text) {
                      return 'ui_passwords_do_not_match'.tr(context: context);
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 40),

                // زر الحفظ
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _changePassword,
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
                        ? SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              color: context.garageColors.accent,
                              strokeWidth: 2.5,
                            ),
                          )
                        : Text(
                            'ui_update_password'.tr(context: context),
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

  // دالة مساعدة لبناء حقول كلمة المرور بشكل أنيق وموحد
  Widget _buildPasswordField({
    required TextEditingController controller,
    required String label,
    required bool isVisible,
    required VoidCallback onVisibilityChanged,
    required String? Function(String?) validator,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: !isVisible,
      style: TextStyle(color: context.garageColors.textPrimary),
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: context.garageColors.textSecondary),
        prefixIcon: Icon(
          Icons.lock_outline_rounded,
          color: context.garageColors.textSecondary,
        ),
        suffixIcon: IconButton(
          icon: Icon(
            isVisible ? Icons.visibility_rounded : Icons.visibility_off_rounded,
            color: context.garageColors.textSecondary,
          ),
          onPressed: onVisibilityChanged,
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
        errorStyle: TextStyle(color: context.garageColors.error),
      ),
    );
  }
}
