import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../models/firestore_values.dart';
import '../models/workshop_directory.dart';

class AuthService {
  static Completer<void>? _pendingSignIn;
  static const _cloudName = 'dw5mlpnlh';
  static const _uploadPreset = 'GrageGo';
  static const _maximumImageBytes = 10 * 1024 * 1024;
  static const _uploadTimeout = Duration(seconds: 60);

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // مراقبة حالة المستخدم
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  // المستخدم الحالي
  User? get currentUser => _auth.currentUser;
  bool isStrongPassword(String password) {
    // يجب أن تحتوي على: 8 أحرف على الأقل، حرف كبير، حرف صغير، رقم، ورمز خاص
    final regex = RegExp(
      r'^(?=.*?[A-Z])(?=.*?[a-z])(?=.*?[0-9])(?=.*?[!@#\$&*~]).{8,}$',
    );
    return regex.hasMatch(password);
  }

  Future<UserCredential?> signIn({
    required String email,
    required String password,
    required String expectedRole,
  }) => _signIn(email, password.trim(), {expectedRole});

  Future<UserCredential> signInWorkshopOrDriver({
    required String email,
    required String password,
  }) => _signIn(email, password, const {'workshop', 'driver'});

  Future<UserCredential> _signIn(
    String email,
    String password,
    Set<String> allowedRoles,
  ) async {
    if (_pendingSignIn != null) {
      throw FirebaseAuthException(code: 'sign-in-in-progress');
    }
    final pendingSignIn = Completer<void>();
    _pendingSignIn = pendingSignIn;

    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user;
      try {
        if (user == null) {
          throw FirebaseAuthException(code: 'user-not-found');
        }
        final role = await _getVerifiedRole(user);
        // The admin signs in from either login screen.
        if (role != 'admin' && !allowedRoles.contains(role)) {
          throw FirebaseAuthException(code: 'wrong-role');
        }
      } catch (_) {
        if (_auth.currentUser?.uid == user?.uid) await _auth.signOut();
        rethrow;
      }
      return credential;
    } finally {
      _pendingSignIn = null;
      pendingSignIn.complete();
    }
  }

  Future<String> getSessionRole(User user) async {
    // Firebase can emit the user before sign-in finishes checking access.
    final pendingSignIn = _pendingSignIn;
    if (pendingSignIn != null) await pendingSignIn.future;
    if (_auth.currentUser?.uid != user.uid) {
      throw FirebaseAuthException(code: 'user-not-found');
    }
    return _getVerifiedRole(user);
  }

  Future<String> _getVerifiedRole(User user) async {
    if (!user.emailVerified) {
      throw FirebaseAuthException(code: 'email-not-verified');
    }
    final profile = await _firestore
        .collection('users')
        .doc(user.uid)
        .get(const GetOptions(source: Source.server));
    if (profile.data()?['isBlocked'] == true) {
      throw FirebaseAuthException(code: 'account-blocked');
    }
    final role = profile.data()?['role'];
    if (role is! String || role.isEmpty) {
      throw FirebaseAuthException(code: 'invalid-user-profile');
    }
    return role;
  }

  Future<void> updateUserData(String uid, Map<String, dynamic> data) async {
    await _firestore.collection('users').doc(uid).update(data);
  }

  Future<String> uploadImage(
    File imageFile,
    String folderName,
    String userId,
  ) async {
    if (_auth.currentUser?.uid != userId) {
      throw FirebaseAuthException(code: 'cloudinary-upload-failed');
    }
    final image = await http.MultipartFile.fromPath('file', imageFile.path);
    if (image.length <= 0 || image.length > _maximumImageBytes) {
      throw FirebaseAuthException(code: 'cloudinary-upload-failed');
    }
    final request =
        http.MultipartRequest(
            'POST',
            Uri.https('api.cloudinary.com', '/v1_1/$_cloudName/image/upload'),
          )
          ..followRedirects = false
          ..fields['upload_preset'] = _uploadPreset
          ..fields['folder'] = 'GarageGo/$folderName'
          ..files.add(image);
    final client = http.Client();
    try {
      if (_auth.currentUser?.uid != userId) {
        throw FirebaseAuthException(code: 'cloudinary-upload-failed');
      }
      final response = await client.send(request).timeout(_uploadTimeout);
      if (response.statusCode != 200) {
        throw FirebaseAuthException(code: 'cloudinary-upload-failed');
      }
      final bytes = await response.stream.toBytes().timeout(_uploadTimeout);
      final result = jsonDecode(utf8.decode(bytes));
      final url = result is Map
          ? cloudinaryImageUrl(result['secure_url'])
          : null;
      if (url == null || _auth.currentUser?.uid != userId) {
        throw FirebaseAuthException(code: 'cloudinary-upload-failed');
      }
      return url;
    } on Exception {
      throw FirebaseAuthException(code: 'cloudinary-upload-failed');
    } finally {
      client.close();
    }
  }

  static String? cloudinaryImageUrl(Object? value) {
    final url = firestoreImageUrl(value);
    if (url == null) return null;
    final uri = Uri.parse(url);
    final path = uri.pathSegments;
    return uri.host == 'res.cloudinary.com' &&
            !uri.hasPort &&
            path.length >= 4 &&
            path[0] == _cloudName &&
            path[1] == 'image' &&
            path[2] == 'upload' &&
            path.last.isNotEmpty
        ? url
        : null;
  }

  Future<void> _rollBackRegistration(
    User? user, {
    required bool profileWriteStarted,
    required Object error,
  }) async {
    final rejected =
        error is FirebaseException && error.code == 'permission-denied';
    if (user == null ||
        _auth.currentUser?.uid != user.uid ||
        (profileWriteStarted && !rejected)) {
      return;
    }
    try {
      await user.delete();
    } catch (_) {
      // Preserve the registration error if account cleanup cannot be confirmed.
    }
  }

  Future<UserCredential?> register({
    required String name,
    required String email,
    required String password,
    required String phone,
    required String role,
    File? profileImage, // استقبال الصورة الشخصية للعميل (اختيارية)
  }) async {
    if (!isStrongPassword(password)) {
      throw FirebaseAuthException(code: 'weak-password-regex');
    }

    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password.trim(),
    );

    var profileWriteStarted = false;
    try {
      await credential.user!.sendEmailVerification();

      String uid = credential.user!.uid;
      String profileImageUrl = '';

      if (profileImage != null) {
        profileImageUrl = await uploadImage(
          profileImage,
          'customer_profiles',
          uid,
        );
      }

      profileWriteStarted = true;
      await _firestore.collection('users').doc(uid).set({
        'uid': uid,
        'name': name.trim(),
        'email': email.trim(),
        'phone': phone.trim(),
        'role': role,
        'profileImageUrl': profileImageUrl,
        'preferredLang': 'ar',
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      await _rollBackRegistration(
        credential.user,
        profileWriteStarted: profileWriteStarted,
        error: error,
      );
      rethrow;
    }

    return credential;
  }

  Future<void> sendPasswordReset(String email) async {
    await _auth.sendPasswordResetEmail(email: email.trim());
  }

  Future<UserCredential?> registerWorkshop({
    required String name,
    required String email,
    required String password,
    required String phone,
    required File licenseImage, // صورة رخصة المهن
    required File shopImage, // صورة واجهة المحل
    required Set<WorkshopSpecialization> specializations,
  }) async {
    if (!isStrongPassword(password)) {
      throw FirebaseAuthException(code: 'weak-password-regex');
    }

    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password.trim(),
    );

    var profileWriteStarted = false;
    try {
      // إرسال إيميل التفعيل
      await credential.user!.sendEmailVerification();

      String uid = credential.user!.uid;

      // رفع الصور لـ Cloudinary واستلام الروابط
      String licenseUrl = await uploadImage(
        licenseImage,
        'workshop_licenses',
        uid,
      );
      String shopImageUrl = await uploadImage(
        shopImage,
        'workshop_images',
        uid,
      );

      // حفظ بيانات الورشة في Firestore مع الروابط وحالة "قيد المراجعة"
      profileWriteStarted = true;
      await _firestore.collection('users').doc(uid).set({
        'uid': uid,
        'name': name.trim(),
        'email': email.trim(),
        'phone': phone.trim(),
        'role': 'workshop',
        'status': 'pending', // أهم نقطة: الحساب مش مفعل فوراً
        'licenseImageUrl': licenseUrl,
        'shopImageUrl': shopImageUrl,
        'specializationIds': WorkshopSpecialization.ids(specializations),
        'preferredLang': 'ar',
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      await _rollBackRegistration(
        credential.user,
        profileWriteStarted: profileWriteStarted,
        error: error,
      );
      rethrow;
    }

    return credential;
  }

  Future<void> signOut() async {
    await _auth.signOut();
  }

  Future<DocumentSnapshot> getUserData(String uid) async {
    return await _firestore.collection('users').doc(uid).get();
  }

  String getErrorMessage(String code) => switch (code) {
    'invalid-credential' ||
    'wrong-password' => 'auth_error_wrong_password'.tr(),
    'user-not-found' => 'auth_error_user_not_found'.tr(),
    'email-already-in-use' => 'auth_error_email_already_in_use'.tr(),
    'weak-password' => 'auth_error_weak_password'.tr(),
    'weak-password-regex' => 'auth_error_weak_password_regex'.tr(),
    'email-not-verified' => 'auth_error_email_not_verified'.tr(),
    'invalid-user-profile' => 'auth_error_invalid_user_profile'.tr(),
    'sign-in-in-progress' => 'auth_error_sign_in_in_progress'.tr(),
    'wrong-role' => 'auth_error_wrong_role'.tr(),
    'account-blocked' => 'auth_error_account_blocked'.tr(),
    'cloudinary-upload-failed' => 'auth_error_cloudinary_upload_failed'.tr(),
    'invalid-email' => 'auth_error_invalid_email'.tr(),
    'network-request-failed' => 'auth_error_network_request_failed'.tr(),
    _ => 'auth_error_default'.tr(),
  };
}
