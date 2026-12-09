import 'dart:io';
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../models/workshop_directory.dart';
import '../widgets/workshop_specialization_picker.dart';
import '../theme/garage_theme.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import '../services/auth_service.dart';
import 'workshop_login_screen.dart';

class WorkshopRegisterScreen extends StatefulWidget {
  const WorkshopRegisterScreen({super.key});

  @override
  State<WorkshopRegisterScreen> createState() => _WorkshopRegisterScreenState();
}

class _WorkshopRegisterScreenState extends State<WorkshopRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final AuthService _authService = AuthService();
  final ImagePicker _picker = ImagePicker();

  // ممسكات النصوص
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController =
      TextEditingController(); // 👈 ممسك تأكيد كلمة المرور

  // متغيرات لحفظ الصور المختارة
  File? _licenseImage;
  File? _shopImage;

  bool _isLoading = false;
  Set<WorkshopSpecialization> _specializations = {};

  // حالة إظهار/إخفاء كلمات المرور
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true; // 👈 حالة لحقل التأكيد

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose(); // 👈 تنظيف الذاكرة
    super.dispose();
  }

  // دالة اختيار الصورة من الاستوديو
  Future<void> _pickImage(bool isLicense) async {
    final XFile? pickedFile = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 70, // تقليل الجودة قليلاً لتسريع الرفع
    );

    if (mounted && pickedFile != null) {
      setState(() {
        if (isLicense) {
          _licenseImage = File(pickedFile.path);
        } else {
          _shopImage = File(pickedFile.path);
        }
      });
    }
  }

  // دالة معالجة التسجيل والرفع
  Future<void> _handleRegister() async {
    if (_isLoading || _formKey.currentState?.validate() != true) return;

    // فحص إجبارية رفع الصور للورشة
    if (_licenseImage == null || _shopImage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'ui_upload_photos_of_the_business_license_and_st'.tr(
              context: context,
            ),
          ),
          backgroundColor: context.garageColors.warningSurface,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      // استدعاء الدالة المحدثة من الـ AuthService
      await _authService.registerWorkshop(
        name: _nameController.text,
        email: _emailController.text,
        password: _passwordController.text,
        phone: _phoneController.text,
        licenseImage: _licenseImage!,
        shopImage: _shopImage!,
        specializations: _specializations,
      );

      if (mounted) {
        // إظهار صندوق الحوار (Dialog) اللي بيشرح خطوات التفعيل
        _showSuccessDialog();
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
              'ui_could_not_submit_the_application_try_again'.tr(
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

  // صندوق الحوار يظهر بعد نجاح العملية لتأكيد الإيميل
  void _showSuccessDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: context.garageColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(
              Icons.check_circle_rounded,
              color: context.garageColors.success,
              size: 30,
            ),
            SizedBox(width: 10),
            Text(
              'ui_application_received'.tr(context: context),
              style: TextStyle(
                color: context.garageColors.textPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ui_workshop_account_verification'.tr(context: context),
              style: TextStyle(
                color: context.garageColors.accent,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            SizedBox(height: 12),
            Text(
              'ui_open_the_verification_link_sent_to_your_emai'.tr(
                context: context,
              ),
              style: TextStyle(
                color: context.garageColors.textSecondary,
                height: 1.4,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (context) => const WorkshopLoginScreen(),
                ),
              );
            },
            child: Text(
              'ui_got_it'.tr(context: context),
              style: TextStyle(
                color: context.garageColors.accent,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ),
        ],
      ),
    );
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
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                          Icons.add_business_rounded,
                          size: 40,
                          color: context.garageColors.accent,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'ui_register_your_workshop_2'.tr(context: context),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: context.garageColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'ui_enter_your_workshop_details_and_upload_the_r'.tr(
                          context: context,
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          color: context.garageColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),

                _buildTextField(
                  controller: _nameController,
                  hintText: 'ui_business_name'.tr(context: context),
                  icon: Icons.business_rounded,
                ),
                const SizedBox(height: 16),
                _buildTextField(
                  controller: _emailController,
                  hintText: 'ui_business_email'.tr(context: context),
                  icon: Icons.email_outlined,
                  keyboardType: TextInputType.emailAddress,
                ),
                const SizedBox(height: 16),
                _buildTextField(
                  controller: _phoneController,
                  hintText: 'ui_workshop_phone_number'.tr(context: context),
                  icon: Icons.phone_android_outlined,
                  keyboardType: TextInputType.phone,
                ),
                const SizedBox(height: 16),

                // 👈 حقل كلمة المرور
                _buildTextField(
                  controller: _passwordController,
                  hintText: 'ui_password'.tr(context: context),
                  icon: Icons.lock_outline,
                  isPassword: true,
                  obscureState: _obscurePassword,
                  onToggleObscure: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  validator: (val) {
                    if (val == null || val.isEmpty) {
                      return 'ui_required'.tr(context: context);
                    }
                    if (val.length < 8) {
                      return 'ui_use_at_least_8_characters_3'.tr(
                        context: context,
                      );
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // 👈 حقل تأكيد كلمة المرور
                _buildTextField(
                  controller: _confirmPasswordController,
                  hintText: 'ui_confirm_password'.tr(context: context),
                  icon: Icons.lock_reset_outlined,
                  isPassword: true,
                  obscureState: _obscureConfirmPassword,
                  onToggleObscure: () => setState(
                    () => _obscureConfirmPassword = !_obscureConfirmPassword,
                  ),
                  validator: (val) {
                    if (val == null || val.isEmpty) {
                      return 'ui_required'.tr(context: context);
                    }
                    if (val != _passwordController.text) {
                      return 'ui_passwords_do_not_match'.tr(context: context);
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 24),
                Text(
                  context.tr('directory_specializations'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                WorkshopSpecializationPicker(
                  selected: _specializations,
                  onChanged: _isLoading
                      ? null
                      : (next) => setState(() => _specializations = next),
                ),
                const SizedBox(height: 24),
                Text(
                  'ui_documents_and_proof_of_ownership'.tr(context: context),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: context.garageColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),

                // أزرار رفع صور الإثباتات (رخصة المهن + واجهة المحل)
                Row(
                  children: [
                    Expanded(
                      child: _buildImagePickerButton(
                        'ui_business_license_photo'.tr(context: context),
                        _licenseImage,
                        () => _pickImage(true),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _buildImagePickerButton(
                        'ui_storefront_photo'.tr(context: context),
                        _shopImage,
                        () => _pickImage(false),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 40),

                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _handleRegister,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.garageColors.accentFill,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: _isLoading
                        ? CircularProgressIndicator(
                            color: context.garageColors.accent,
                          )
                        : Text(
                            'ui_submit_application'.tr(context: context),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: GarageColors.onAccent,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // 👈 دالة الحقول المحدثة لتدعم الفحص المخصص وإدارة الأيقونة من الخارج
  Widget _buildTextField({
    required TextEditingController controller,
    required String hintText,
    required IconData icon,
    bool isPassword = false,
    bool obscureState = false,
    VoidCallback? onToggleObscure,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: isPassword && obscureState,
      keyboardType: keyboardType,
      style: TextStyle(color: context.garageColors.textPrimary),
      validator:
          validator ??
          (val) => val == null || val.isEmpty
              ? 'ui_required'.tr(context: context)
              : null,
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: TextStyle(color: context.garageColors.textDisabled),
        prefixIcon: Icon(icon, color: context.garageColors.textSecondary),
        suffixIcon: isPassword
            ? IconButton(
                icon: Icon(
                  obscureState ? Icons.visibility : Icons.visibility_off,
                  color: context.garageColors.textSecondary,
                ),
                onPressed: onToggleObscure,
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

  Widget _buildImagePickerButton(
    String label,
    File? imageFile,
    VoidCallback onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 120,
        decoration: BoxDecoration(
          color: context.garageColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: imageFile != null
                ? context.garageColors.accent
                : context.garageColors.border,
            width: 1.5,
          ),
        ),
        child: imageFile != null
            ? ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.file(
                  imageFile,
                  fit: BoxFit.cover,
                  width: double.infinity,
                ),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.cloud_upload_outlined,
                    color: context.garageColors.accent,
                    size: 32,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    label,
                    style: TextStyle(
                      color: context.garageColors.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
