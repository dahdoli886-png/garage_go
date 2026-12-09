import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'dart:io';
import 'package:flutter/material.dart';
import '../theme/garage_theme.dart';
import '../models/firestore_values.dart';
import '../widgets/async_edit_sheet.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import '../services/auth_service.dart';
import 'change_password_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final User? user = FirebaseAuth.instance.currentUser;
  final AuthService _authService = AuthService();
  bool _isUploadingImage = false;

  bool _profileEditorOpen = false;
  bool _profileSaving = false;

  Future<void> _pickAndUploadImage() async {
    final uid = user?.uid;
    if (_isUploadingImage || uid == null) return;
    setState(() => _isUploadingImage = true);
    try {
      final pickedFile = await ImagePicker().pickImage(
        source: ImageSource.gallery,
      );
      if (!mounted ||
          pickedFile == null ||
          FirebaseAuth.instance.currentUser?.uid != uid) {
        return;
      }
      final newImageUrl = await _authService.uploadImage(
        File(pickedFile.path),
        'customer_profiles',
        uid,
      );
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) return;
      await _authService.updateUserData(uid, {'profileImageUrl': newImageUrl});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('ui_profile_photo_updated'.tr(context: context)),
          backgroundColor: context.garageColors.successSurface,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'ui_could_not_update_the_profile_photo_try_again'.tr(
              context: context,
            ),
          ),
          backgroundColor: context.garageColors.errorSurface,
        ),
      );
    } finally {
      if (mounted) setState(() => _isUploadingImage = false);
    }
  }

  // دالة فتح نافذة التعديل مع SnackBar للنجاح والفشل
  Future<void> _showEditDialog(
    String fieldName,
    String currentValue,
    String firestoreKey,
  ) async {
    final uid = user?.uid;
    if (uid == null || _profileEditorOpen || _profileSaving) return;
    _profileEditorOpen = true;
    try {
      await showModalBottomSheet(
        context: context,
        backgroundColor: context.garageColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
        ),
        isScrollControlled: true,
        builder: (_) => AsyncEditSheet(
          initialValues: [currentValue],
          successMessage: context.tr(
            'ui_profile_field_saved',
            args: [fieldName],
          ),
          failureMessage: 'ui_could_not_save_the_profile_changes_try_again'.tr(
            context: context,
          ),
          closeOnError: true,
          onSave: (values) async {
            _profileSaving = true;
            try {
              if (FirebaseAuth.instance.currentUser?.uid != uid) {
                throw StateError('Session changed.');
              }
              await _authService.updateUserData(uid, {
                firestoreKey: values.single,
              });
            } finally {
              _profileSaving = false;
            }
          },
          builder: (context, controllers, submit, saving) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
              left: 24,
              right: 24,
              top: 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('ui_edit_profile_field', args: [fieldName]),
                  style: TextStyle(
                    color: context.garageColors.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: controllers.single,
                  style: TextStyle(color: context.garageColors.textPrimary),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: context.garageColors.surfaceRaised,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                      borderSide: BorderSide(
                        color: context.garageColors.accent,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.garageColors.accentFill,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    onPressed: saving
                        ? null
                        : () {
                            if (controllers.single.text.trim().isNotEmpty) {
                              submit();
                            }
                          },
                    child: Text(
                      'ui_save_changes'.tr(context: context),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      );
    } finally {
      _profileEditorOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.garageColors.background,
      appBar: AppBar(
        title: Text(
          'ui_profile'.tr(context: context),
          style: TextStyle(
            color: context.garageColors.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: user == null
            ? null
            : FirebaseFirestore.instance
                  .collection('users')
                  .doc(user!.uid)
                  .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text(
                'ui_could_not_load_your_profile'.tr(context: context),
              ),
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(
              child: CircularProgressIndicator(
                color: context.garageColors.accent,
              ),
            );
          }
          final data = snapshot.data?.data();
          if (data == null) {
            return Center(
              child: Text('ui_profile_unavailable'.tr(context: context)),
            );
          }
          final profileImageUrl =
              firestoreImageUrl(data['profileImageUrl']) ?? '';

          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: GestureDetector(
                    onTap: _pickAndUploadImage,
                    child: Stack(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: context.garageColors.accent.withValues(
                                alpha: 0.5,
                              ),
                              width: 2,
                            ),
                          ),
                          child: CircleAvatar(
                            radius: 55,
                            backgroundColor: context.garageColors.surface,
                            backgroundImage: profileImageUrl.isNotEmpty
                                ? NetworkImage(profileImageUrl)
                                : null,
                            child: profileImageUrl.isEmpty
                                ? Icon(
                                    Icons.person,
                                    size: 50,
                                    color: context.garageColors.textSecondary,
                                  )
                                : null,
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          right: 4,
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: context.garageColors.accent,
                              shape: BoxShape.circle,
                            ),
                            child: _isUploadingImage
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      color: GarageColors.onAccent,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(
                                    Icons.camera_alt,
                                    color: GarageColors.onAccent,
                                    size: 16,
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 40),

                Text(
                  'ui_personal_information'.tr(context: context),
                  style: TextStyle(
                    color: context.garageColors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),

                _buildPremiumEditableField(
                  icon: Icons.person_outline,
                  label: 'ui_full_name'.tr(context: context),
                  value:
                      firestoreString(data['name']) ??
                      'workshop_history_unavailable'.tr(context: context),
                  isEditable: true,
                  onEdit: () => _showEditDialog(
                    'ui_name'.tr(context: context),
                    firestoreString(data['name']) ?? '',
                    'name',
                  ),
                ),

                _buildPremiumEditableField(
                  icon: Icons.email_outlined,
                  label: 'email_hint'.tr(),
                  value:
                      user?.email ??
                      'workshop_history_unavailable'.tr(context: context),
                  isEditable: false,
                ),

                _buildPremiumEditableField(
                  icon: Icons.phone_outlined,
                  label: 'ui_phone_number'.tr(context: context),
                  value:
                      firestoreString(data['phone']) ??
                      'workshop_history_unavailable'.tr(context: context),
                  isEditable: true,
                  onEdit: () => _showEditDialog(
                    'ui_phone_number'.tr(context: context),
                    firestoreString(data['phone']) ?? '',
                    'phone',
                  ),
                ),

                const SizedBox(height: 32),

                Text(
                  'ui_security'.tr(context: context),
                  style: TextStyle(
                    color: context.garageColors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),

                GestureDetector(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ChangePasswordScreen(),
                    ),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: context.garageColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: context.garageColors.border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: context.garageColors.iconSurface,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.lock_outline_rounded,
                            color: context.garageColors.accent,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(
                            'ui_change_password'.tr(context: context),
                            style: TextStyle(
                              color: context.garageColors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          color: context.garageColors.textSecondary,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 30),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildPremiumEditableField({
    required IconData icon,
    required String label,
    required String value,
    required bool isEditable,
    VoidCallback? onEdit,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.garageColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.garageColors.border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: context.garageColors.iconSurface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: context.garageColors.accent),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: context.garageColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: TextStyle(
                    color: context.garageColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          if (isEditable)
            IconButton(
              icon: Icon(
                Icons.edit_rounded,
                color: context.garageColors.textSecondary,
              ),
              onPressed: onEdit,
              splashRadius: 24,
            )
          else
            Padding(
              padding: EdgeInsets.all(8.0),
              child: Icon(
                Icons.lock_outline_rounded,
                color: context.garageColors.outline,
                size: 20,
              ),
            ),
        ],
      ),
    );
  }
}
