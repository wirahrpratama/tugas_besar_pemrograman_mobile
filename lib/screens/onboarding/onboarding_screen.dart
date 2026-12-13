import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_icon_size.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../utils/storage_keys.dart';
import '../auth_gate.dart';

/// Data model untuk satu slide onboarding.
class OnboardingSlideData {
  const OnboardingSlideData({
    required this.title,
    required this.description,
    required this.icon,
    required this.accentColor,
  });

  final String title;
  final String description;
  final IconData icon;
  final Color accentColor;
}

/// Halaman onboarding 3 slide dengan tata letak bersih terpusat (ilustrasi,
/// judul, deskripsi, indikator titik, dan tombol pill utama) sesuai desain
/// sistem SiFasilitas.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    this.onCompleted,
    this.slides,
    this.animateForever = true,
  });

  final VoidCallback? onCompleted;
  final List<OnboardingSlideData>? slides;
  final bool animateForever;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pageController = PageController();
  int _currentIndex = 0;
  bool _finishing = false;

  List<OnboardingSlideData> get _slides =>
      widget.slides ??
      const [
        OnboardingSlideData(
          title: 'Lapor Kerusakan',
          description:
              'Scan QR lokasi, ambil foto, dan buat laporan kerusakan fasilitas kampus dengan mudah.',
          icon: Icons.qr_code_scanner_rounded,
          accentColor: AppColors.primary,
        ),
        OnboardingSlideData(
          title: 'Pantau Perbaikan',
          description:
              'Lacak status laporan secara real-time dari dilaporkan hingga selesai diperbaiki.',
          icon: Icons.verified_user_rounded,
          accentColor: AppColors.primary,
        ),
        OnboardingSlideData(
          title: 'Login Sesuai Peran',
          description:
              'Masuk sebagai Pelapor, Admin, atau Teknisi untuk akses fitur yang sesuai dengan tugas Anda.',
          icon: Icons.check_circle_rounded,
          accentColor: AppColors.primary,
        ),
      ];

  Future<void> _markCompleted() async {
    await StorageKeys.setOnboardingCompleted(true);
  }

  void _next() {
    if (_currentIndex < _slides.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      _finish();
    }
  }

  void _skip() {
    _finish();
  }

  Future<void> _finish() async {
    if (_finishing) return;
    _finishing = true;
    try {
      try {
        await _markCompleted().timeout(const Duration(seconds: 5));
      } catch (_) {}
      if (!mounted) return;
      if (widget.onCompleted != null) {
        widget.onCompleted!();
      } else {
        Navigator.of(
          context,
        ).pushReplacement(MaterialPageRoute(builder: (_) => const AuthGate()));
      }
    } finally {
      _finishing = false;
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _currentIndex == _slides.length - 1;
    final activeColor = _slides[_currentIndex].accentColor;

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _OnboardingSkipBar(isLast: isLast, onSkip: _skip),
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                onPageChanged: (index) => setState(() => _currentIndex = index),
                itemCount: _slides.length,
                itemBuilder: (context, index) => _OnboardingSlidePage(
                  data: _slides[index],
                  animate: widget.animateForever,
                ),
              ),
            ),
            _OnboardingBottomControls(
              slideCount: _slides.length,
              currentIndex: _currentIndex,
              isLast: isLast,
              activeColor: activeColor,
              onNext: _next,
            ),
          ],
        ),
      ),
    );
  }
}

class _OnboardingSkipBar extends StatelessWidget {
  const _OnboardingSkipBar({required this.isLast, required this.onSkip});

  final bool isLast;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        0,
      ),
      child: SizedBox(
        height: 44,
        child: Align(
          alignment: Alignment.centerRight,
          child: isLast
              ? const SizedBox.shrink()
              : TextButton(
                  onPressed: onSkip,
                  style: TextButton.styleFrom(foregroundColor: AppColors.muted),
                  child: const Text('Lewati'),
                ),
        ),
      ),
    );
  }
}

class _OnboardingBottomControls extends StatelessWidget {
  const _OnboardingBottomControls({
    required this.slideCount,
    required this.currentIndex,
    required this.isLast,
    required this.activeColor,
    required this.onNext,
  });

  final int slideCount;
  final int currentIndex;
  final bool isLast;
  final Color activeColor;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.md,
        AppSpacing.xl,
        AppSpacing.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              slideCount,
              (index) => AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                height: 8,
                width: currentIndex == index ? 24 : 8,
                decoration: BoxDecoration(
                  color: currentIndex == index ? activeColor : AppColors.border,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onNext,
              style: FilledButton.styleFrom(
                backgroundColor: activeColor,
                foregroundColor: AppColors.surface,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(isLast ? 'Mulai' : 'Lanjut'),
                  const SizedBox(width: AppSpacing.sm),
                  const Icon(Icons.arrow_forward_rounded, size: AppIconSize.md),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OnboardingSlidePage extends StatelessWidget {
  const _OnboardingSlidePage({required this.data, required this.animate});

  final OnboardingSlideData data;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    Widget illustration = _OnboardingIllustration(
      icon: data.icon,
      accentColor: data.accentColor,
    );

    if (animate) {
      illustration = illustration
          .animate()
          .fadeIn(duration: 350.ms, curve: Curves.easeOut)
          .scale(
            begin: const Offset(0.94, 0.94),
            end: const Offset(1, 1),
            duration: 350.ms,
            curve: Curves.easeOutBack,
          );
    }

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              illustration,
              const SizedBox(height: AppSpacing.xxl),
              Text(
                data.title,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 300),
                child: Text(
                  data.description,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.muted,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OnboardingIllustration extends StatelessWidget {
  const _OnboardingIllustration({
    required this.icon,
    required this.accentColor,
  });

  final IconData icon;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 112,
      height: 112,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [accentColor, AppColors.primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppRadius.xxxl),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: 0.28),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Icon(icon, size: AppIconSize.large, color: AppColors.surface),
    );
  }
}
