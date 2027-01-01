import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../theme/garage_theme.dart';

import '../services/auth_service.dart';
import 'admin_dashboard_screen.dart';
import 'driver_dashboard_screen.dart';
import 'home_screen.dart';
import 'role_selection_screen.dart';
import 'workshop_main_screen.dart';

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  final _authService = AuthService();
  late final _authState = _authService.authStateChanges;

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: _authState,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return _AuthMessage(
          message: 'ui_could_not_verify_your_sign_in_session'.tr(
            context: context,
          ),
        );
      }
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const _AuthLoading();
      }
      final user = snapshot.data;
      if (user == null) return const RoleSelectionScreen();
      return _VerifiedSession(
        key: ValueKey(user.uid),
        authService: _authService,
        user: user,
      );
    },
  );
}

class _VerifiedSession extends StatefulWidget {
  const _VerifiedSession({
    super.key,
    required this.authService,
    required this.user,
  });

  final AuthService authService;
  final User user;

  @override
  State<_VerifiedSession> createState() => _VerifiedSessionState();
}

class _VerifiedSessionState extends State<_VerifiedSession> {
  late final _role = widget.authService.getSessionRole(widget.user);
  late final _profile = FirebaseFirestore.instance
      .collection('users')
      .doc(widget.user.uid)
      .snapshots();

  /// Removes the screen as soon as the admin blocks a signed-in account.
  Widget _unlessBlocked(Widget child) => StreamBuilder(
    stream: _profile,
    builder: (context, snapshot) => snapshot.data?.data()?['isBlocked'] == true
        ? _AuthMessage(
            message: widget.authService.getErrorMessage('account-blocked'),
            onSignOut: _signOut,
          )
        : child,
  );

  Future<void> _signOut() async {
    try {
      await widget.authService.signOut();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('ui_could_not_sign_out_try_again'.tr(context: context)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: _role,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const _AuthLoading();
      }

      if (widget.authService.currentUser?.uid != widget.user.uid) {
        return const _AuthLoading();
      }
      switch (snapshot.data) {
        case 'admin':
          return _unlessBlocked(AdminDashboardScreen(onSignOut: _signOut));
        case 'customer':
          return _unlessBlocked(const CustomerMainScreen());
        case 'workshop':
          return _unlessBlocked(const WorkshopMainScreen());
        case 'driver':
          return _unlessBlocked(DriverDashboardScreen(onSignOut: _signOut));
      }
      final error = snapshot.error;
      return _AuthMessage(
        message: switch (error) {
          FirebaseAuthException() => widget.authService.getErrorMessage(
            error.code,
          ),
          null => widget.authService.getErrorMessage('invalid-user-profile'),
          _ => 'ui_could_not_verify_your_account_check_your_con'.tr(
            context: context,
          ),
        },
        onSignOut: _signOut,
      );
    },
  );
}

class _AuthLoading extends StatelessWidget {
  const _AuthLoading();

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.garageColors.background,
    body: Center(
      child: CircularProgressIndicator(color: context.garageColors.accent),
    ),
  );
}

class _AuthMessage extends StatelessWidget {
  const _AuthMessage({required this.message, this.onSignOut});

  final String message;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.garageColors.background,
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.garageColors.textPrimary),
            ),
            if (onSignOut != null)
              TextButton(
                onPressed: onSignOut,
                child: Text('driver_sign_out'.tr()),
              ),
          ],
        ),
      ),
    ),
  );
}
