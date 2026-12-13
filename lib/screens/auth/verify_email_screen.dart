import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/auth_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_icon_size.dart';
import '../../theme/app_spacing.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/loading_button.dart';
import 'auth_scaffold.dart';

class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({super.key, required this.email});

  final String email;

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen>
    with WidgetsBindingObserver {
  static const _pollInterval = Duration(seconds: 30);
  static const _resendCooldownSeconds = 60;
  static const _requestTimeout = Duration(seconds: 30);

  Timer? _pollTimer;
  Timer? _cooldownTimer;
  int _cooldownLeft = 0;
  bool _checking = false;
  bool _checkingInFlight = false;
  bool _sending = false;
  bool _signingOut = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pollTimer = Timer.periodic(
      _pollInterval,
      (_) => _checkVerified(showFeedback: false),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkVerified(showFeedback: false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    _cooldownTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkVerified({required bool showFeedback}) async {
    if (!mounted || _checkingInFlight) return;
    _checkingInFlight = true;
    final auth = context.read<AuthService>();
    final messenger = ScaffoldMessenger.of(context);
    if (showFeedback) {
      setState(() => _checking = true);
    }
    try {
      final verified = await auth.refreshEmailVerified().timeout(
        _requestTimeout,
      );
      if (verified) {
        _pollTimer?.cancel();
      } else if (showFeedback && messenger.mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Email belum terverifikasi. Buka tautan di email Anda.',
            ),
          ),
        );
      }
    } on AuthException catch (e) {
      if (showFeedback && messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (e) {
      if (showFeedback && messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                e,
                fallback: 'Gagal memeriksa status verifikasi email.',
              ),
            ),
          ),
        );
      }
    } finally {
      _checkingInFlight = false;
      if (mounted && _checking) {
        setState(() => _checking = false);
      }
    }
  }

  Future<void> _resend() async {
    if (_sending || _cooldownLeft > 0) return;
    final auth = context.read<AuthService>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _sending = true);
    try {
      await auth.resendEmailVerification().timeout(_requestTimeout);
      if (!mounted) return;
      if (messenger.mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Email verifikasi sudah dikirim ulang.'),
          ),
        );
      }
      _startCooldown();
    } on AuthException catch (e) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (e) {
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                e,
                fallback: 'Gagal mengirim ulang email verifikasi.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _signOut() async {
    if (_signingOut) return;
    final auth = context.read<AuthService>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _signingOut = true);
    try {
      await auth.signOut().timeout(_requestTimeout);
    } catch (e) {
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                e,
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

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _cooldownLeft = _resendCooldownSeconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return timer.cancel();
      setState(() => _cooldownLeft--);
      if (_cooldownLeft <= 0) timer.cancel();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canResend = !_sending && _cooldownLeft <= 0;
    return AuthScaffold(
      appBar: const AppTopBar(title: 'Verifikasi Email'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(
            Icons.mark_email_unread_outlined,
            size: AppIconSize.large,
            color: AppColors.primary,
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Kami telah mengirim tautan verifikasi ke',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge,
          ),
          Text(
            widget.email,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          const Text(
            'Buka tautan tersebut, lalu kembali ke aplikasi. '
            'Cek folder spam jika email tidak ada di kotak masuk.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xxl),
          LoadingButton(
            label: 'Saya Sudah Verifikasi',
            loading: _checking,
            onPressed: () => _checkVerified(showFeedback: true),
          ),
          const SizedBox(height: AppSpacing.md),
          AppButton(
            label: _cooldownLeft > 0
                ? 'Kirim Ulang ($_cooldownLeft detik)'
                : 'Kirim Ulang Email',
            variant: AppButtonVariant.outline,
            onPressed: canResend ? _resend : null,
          ),
          const SizedBox(height: AppSpacing.md),
          AppButton(
            label: _signingOut ? 'Keluar…' : 'Keluar / Ganti Akun',
            variant: AppButtonVariant.text,
            onPressed: _signingOut ? null : _signOut,
          ),
        ],
      ),
    );
  }
}
