import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_icon_size.dart';
import '../../theme/app_spacing.dart';
import '../../utils/storage_keys.dart';
import '../auth_gate.dart';
import '../onboarding/onboarding_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    this.autoNavigate = true,
    this.destinationBuilder,
    this.animate = true,
  });

  final bool autoNavigate;
  final Widget Function(BuildContext context, bool isOnboardingCompleted)?
  destinationBuilder;
  final bool animate;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  static const int _circleExpandDur =
      750; // Lingkaran hijau mengembang hingga memenuhi layar
  static const int _circleHoldDur = 150; // Jeda sesaat layar hijau penuh
  static const int _circleFadeDur =
      400; // Layar hijau fade-out ke background putih

  static const int _logoDelay = 1250; // Logo mulai turun dari atas
  static const int _logoDur = 600; // Durasi logo turun

  static const int _textDelay = 1750; // Teks mulai masuk dari kanan
  static const int _textDur = 500; // Durasi teks masuk

  static const int _holdDur = 850; // Jeda tampilan lengkap
  static const int _fadeOutDur = 400; // Fade-out seluruh brand
  static const int _totalAnim = _textDelay + _textDur + _holdDur;

  bool _fadeOut = false;
  Timer? _fadeTimer;
  Timer? _navTimer;

  @override
  void initState() {
    super.initState();

    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersive);

    if (widget.animate && widget.autoNavigate) {
      _fadeTimer = Timer(_totalAnim.ms, () {
        if (!mounted) return;
        setState(() => _fadeOut = true);
      });
      _navTimer = Timer((_totalAnim + _fadeOutDur).ms, _navigate);
    } else if (widget.autoNavigate) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _navigate();
      });
    }
  }

  @override
  void dispose() {
    _fadeTimer?.cancel();
    _navTimer?.cancel();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Future<void> _navigate() async {
    bool completed;
    try {
      completed = await StorageKeys.isOnboardingCompleted().timeout(
        const Duration(seconds: 5),
      );
    } catch (_) {
      completed = false;
    }
    if (!mounted) return;

    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

    final Widget destination;
    if (widget.destinationBuilder != null) {
      destination = widget.destinationBuilder!(context, completed);
    } else if (completed) {
      destination = const AuthGate();
    } else {
      destination = const OnboardingScreen();
    }

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => destination,
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
        transitionDuration: const Duration(milliseconds: 400),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final greenCircle = widget.animate ? const _SplashExpandingCircle() : null;
    final brand = _SplashBrandContent(
      animate: widget.animate,
      fadeOut: _fadeOut,
    );

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
        ),
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.hardEdge,
          children: [
            if (greenCircle != null) Center(child: greenCircle),
            Center(child: brand),
          ],
        ),
      ),
    );
  }
}

class _SplashExpandingCircle extends StatelessWidget {
  const _SplashExpandingCircle();

  @override
  Widget build(BuildContext context) {
    return Container(
          width: 240,
          height: 240,
          decoration: const BoxDecoration(
            color: AppColors.primary,
            shape: BoxShape.circle,
          ),
        )
        .animate()
        .scale(
          begin: const Offset(0.0, 0.0),
          end: const Offset(7.5, 7.5),
          duration: _SplashScreenState._circleExpandDur.ms,
          curve: Curves.easeInOutCubic,
        )
        .then(delay: _SplashScreenState._circleHoldDur.ms)
        .fadeOut(
          duration: _SplashScreenState._circleFadeDur.ms,
          curve: Curves.easeOut,
        );
  }
}

class _SplashBrandContent extends StatelessWidget {
  const _SplashBrandContent({required this.animate, required this.fadeOut});

  final bool animate;
  final bool fadeOut;

  @override
  Widget build(BuildContext context) {
    Widget logoImg = Image.asset(
      'assets/images/Sifasilitas.png',
      width: AppIconSize.splashLogo,
      height: AppIconSize.splashLogo,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => Container(
        width: AppIconSize.splashLogo,
        height: AppIconSize.splashLogo,
        decoration: const BoxDecoration(
          color: AppColors.primaryContainer,
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.apartment_rounded,
          size: AppIconSize.large,
          color: AppColors.primary,
        ),
      ),
    );

    if (animate) {
      logoImg = logoImg
          .animate(delay: _SplashScreenState._logoDelay.ms)
          .slideY(
            begin: -1.8,
            end: 0.0,
            duration: _SplashScreenState._logoDur.ms,
            curve: Curves.easeOutCubic,
          )
          .fadeIn(duration: 400.ms, curve: Curves.easeOut);
    }

    Widget brandText = Text(
      'SiFasilitas',
      style: Theme.of(context).textTheme.displayLarge?.copyWith(
        color: AppColors.primary,
        fontWeight: FontWeight.bold,
        letterSpacing: 1.2,
      ),
    );

    if (animate) {
      brandText = brandText
          .animate(delay: _SplashScreenState._textDelay.ms)
          .slideX(
            begin: 0.6,
            end: 0.0,
            duration: _SplashScreenState._textDur.ms,
            curve: Curves.easeOutCubic,
          )
          .fadeIn(
            duration: _SplashScreenState._textDur.ms,
            curve: Curves.easeOut,
          );
    }

    final brand = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Align(alignment: Alignment.center, heightFactor: 0.48, child: logoImg),
        const SizedBox(height: AppSpacing.sm),
        brandText,
      ],
    );

    if (!animate) return brand;
    return AnimatedOpacity(
      duration: _SplashScreenState._fadeOutDur.ms,
      curve: Curves.easeIn,
      opacity: fadeOut ? 0.0 : 1.0,
      child: brand,
    );
  }
}
