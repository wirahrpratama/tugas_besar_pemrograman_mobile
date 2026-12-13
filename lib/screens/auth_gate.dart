import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/report_models.dart';
import '../services/auth_service.dart';
import '../theme/app_icon_size.dart';
import '../theme/app_spacing.dart';
import '../utils/error_messages.dart';
import '../widgets/app_button.dart';
import 'auth/login_screen.dart';
import 'auth/verify_email_screen.dart';
import 'home/admin_dashboard.dart';
import 'home/pelapor_home.dart';
import 'home/teknisi_dashboard.dart';

/// Gerbang navigasi berbasis peran:
/// belum login -> Login; pelapor belum verifikasi email -> Verifikasi;
/// selain itu -> beranda sesuai `users/{uid}.role`.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  AuthService? _auth;
  Stream<User?>? _authStream;
  String? _trackedUid;
  Stream<AppUser?>? _profileStream;
  Timer? _registrationGraceTimer;
  bool _inRegistrationGrace = false;
  String? _lastSignedInUid;
  UserRole? _lastRoutedRole;
  bool _popScheduled = false;

  void _schedulePopToRoot() {
    if (_popScheduled) return;
    _popScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _popScheduled = false;
      if (!mounted) return;
      final ownRoute = ModalRoute.of(context);
      final navigator = Navigator.maybeOf(context);
      if (ownRoute != null && !ownRoute.isCurrent && navigator != null) {
        navigator.popUntil((route) => identical(route, ownRoute));
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextAuth = context.read<AuthService>();
    if (!identical(nextAuth, _auth)) {
      _auth?.registering.removeListener(_onRegisteringChanged);
      _auth?.refreshingVerification.removeListener(
        _onVerificationRefreshChanged,
      );
      _auth = nextAuth;
      _auth!.registering.addListener(_onRegisteringChanged);
      _auth!.refreshingVerification.addListener(_onVerificationRefreshChanged);
      _authStream = _auth!.userChanges();
      _trackedUid = null;
      _profileStream = null;
      _inRegistrationGrace = _auth!.isRegistering;
    }
  }

  void _onVerificationRefreshChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onRegisteringChanged() {
    if (!mounted) return;
    final registering = _auth?.isRegistering ?? false;
    _registrationGraceTimer?.cancel();
    if (registering) {
      setState(() => _inRegistrationGrace = true);
      return;
    }
    setState(() => _inRegistrationGrace = true);
    _registrationGraceTimer = Timer(const Duration(milliseconds: 500), () {
      if (mounted) {
        setState(() => _inRegistrationGrace = false);
      }
    });
  }

  @override
  void dispose() {
    _registrationGraceTimer?.cancel();
    _auth?.registering.removeListener(_onRegisteringChanged);
    _auth?.refreshingVerification.removeListener(_onVerificationRefreshChanged);
    super.dispose();
  }

  Stream<AppUser?> _streamForUser(String uid) {
    if (_trackedUid != uid || _profileStream == null) {
      _trackedUid = uid;
      _profileStream = _auth!.watchAppUser(uid);
    }
    return _profileStream!;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authStream,
      builder: (context, authSnap) {
        if (authSnap.connectionState == ConnectionState.waiting) {
          return const _LoadingScreen();
        }
        final user = authSnap.data;
        if (user == null) {
          _trackedUid = null;
          _profileStream = null;
          if (_lastSignedInUid != null) {
            _lastSignedInUid = null;
            _lastRoutedRole = null;
            _schedulePopToRoot();
          }
          return const LoginScreen();
        }

        return StreamBuilder<AppUser?>(
          stream: _streamForUser(user.uid),
          builder: (context, profileSnap) {
            if (profileSnap.hasError) {
              return const _ProfileProblemScreen(
                message:
                    'Gagal memuat profil akun. Periksa koneksi internet lalu coba lagi.',
              );
            }
            if (!profileSnap.hasData &&
                profileSnap.connectionState == ConnectionState.waiting) {
              return const _LoadingScreen();
            }
            final profile = profileSnap.data;
            if (profile == null) {
              if ((_auth?.isRegistering ?? false) || _inRegistrationGrace) {
                return const _LoadingScreen();
              }
              if (_lastRoutedRole != null ||
                  (_lastSignedInUid != null && _lastSignedInUid != user.uid)) {
                _lastRoutedRole = null;
                _schedulePopToRoot();
              }
              _lastSignedInUid = user.uid;
              return const _ProfileProblemScreen(
                message:
                    'Profil akun tidak ditemukan. Hubungi admin fasilitas.',
              );
            }
            final switchedUser =
                _lastSignedInUid != null && _lastSignedInUid != user.uid;
            final switchedRole =
                _lastSignedInUid == user.uid &&
                _lastRoutedRole != null &&
                _lastRoutedRole != profile.role;
            if (switchedUser || switchedRole) {
              _schedulePopToRoot();
            }
            _lastSignedInUid = user.uid;
            _lastRoutedRole = profile.role;
            if (profile.role == UserRole.pelapor &&
                (!user.emailVerified ||
                    (_auth?.isRefreshingVerification ?? false))) {
              return VerifyEmailScreen(email: user.email ?? profile.email);
            }
            switch (profile.role) {
              case UserRole.admin:
                return AdminDashboard(user: profile);
              case UserRole.teknisi:
                return TeknisiDashboard(user: profile);
              case UserRole.pelapor:
                return PelaporHome(user: profile);
            }
          },
        );
      },
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

class _ProfileProblemScreen extends StatefulWidget {
  const _ProfileProblemScreen({required this.message});

  final String message;

  @override
  State<_ProfileProblemScreen> createState() => _ProfileProblemScreenState();
}

class _ProfileProblemScreenState extends State<_ProfileProblemScreen> {
  bool _signingOut = false;

  Future<void> _signOut() async {
    if (_signingOut) return;
    final auth = context.read<AuthService>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _signingOut = true);
    try {
      await auth.signOut().timeout(const Duration(seconds: 30));
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                error,
                fallback: 'Gagal keluar dari akun. Coba lagi.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: AppSpacing.paddingAllXl,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: AppIconSize.xxl),
                const SizedBox(height: AppSpacing.lg),
                Text(widget.message, textAlign: TextAlign.center),
                const SizedBox(height: AppSpacing.xl),
                AppButton(
                  label: _signingOut ? 'Keluar…' : 'Keluar',
                  variant: AppButtonVariant.outline,
                  onPressed: _signingOut ? null : _signOut,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
