import 'package:flutter/material.dart';

import '../../../theme/app_colors.dart';
import '../../../theme/app_icon_size.dart';
import '../../../theme/app_radius.dart';
import '../../../theme/app_spacing.dart';

/// Carousel layanan dengan artwork yang sesuai isi setiap slide.
class PelaporHeroCarousel extends StatelessWidget {
  const PelaporHeroCarousel({
    super.key,
    required this.controller,
    required this.currentPage,
    required this.onPageChanged,
    required this.onScanQr,
    required this.onSelectRoom,
    required this.onViewHistory,
    required this.onShowAllCategories,
  });

  final PageController controller;
  final int currentPage;
  final ValueChanged<int> onPageChanged;
  final VoidCallback onScanQr;
  final VoidCallback onSelectRoom;
  final VoidCallback onViewHistory;
  final VoidCallback onShowAllCategories;

  @override
  Widget build(BuildContext context) {
    final slides = [
      _HeroSlideConfig(
        bannerAsset: 'assets/images/technician_banner.png',
        bannerDescription: 'Teknisi memperbaiki unit AC',
        eyebrow: 'AC tidak dingin?',
        headline: 'Kami bantu cepat.',
        bulletOneText: 'Respons mulai 30 menit',
        bulletTwoText: 'Teknisi ahli • suku cadang',
        primaryLabel: 'Pindai QR ruangan',
        onPrimaryTap: onScanQr,
        secondaryLabel: 'Pilih Ruangan',
        onSecondaryTap: onSelectRoom,
      ),
      _HeroSlideConfig(
        bannerAsset: 'assets/images/ai_classification_input_banner.jpg',
        bannerDescription: 'Unit AC rusak untuk contoh klasifikasi AI',
        eyebrow: 'Klasifikasi AI otomatis',
        headline: 'Prioritas terdeteksi.',
        bulletOneText: 'Foto kerusakan dikenali AI',
        bulletTwoText: 'Target SLA sesuai prioritas',
        primaryLabel: 'Lihat Target SLA',
        onPrimaryTap: onShowAllCategories,
        secondaryLabel: 'Pilih Ruangan',
        onSecondaryTap: onSelectRoom,
      ),
      _HeroSlideConfig(
        bannerAsset: 'assets/images/repair_progress_banner.jpg',
        bannerDescription: 'Teknisi sedang memperbaiki unit AC',
        eyebrow: 'Teknisi terpercaya',
        headline: 'Pantau perbaikan.',
        bulletOneText: 'Progres teknisi terpantau',
        bulletTwoText: 'Foto bukti perbaikan tersedia',
        primaryLabel: 'Lihat Riwayat',
        onPrimaryTap: onViewHistory,
        secondaryLabel: 'Pindai QR',
        onSecondaryTap: onScanQr,
      ),
    ];

    final textScale = MediaQuery.textScalerOf(
      context,
    ).scale(1.0).clamp(1.0, 1.35);
    final cardHeight = 194 + (textScale - 1.0) * 70;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: cardHeight,
          child: PageView.builder(
            controller: controller,
            itemCount: slides.length,
            onPageChanged: onPageChanged,
            itemBuilder: (context, index) =>
                _HeroBannerCard(config: slides[index]),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var index = 0; index < slides.length; index++)
              Semantics(
                button: true,
                selected: currentPage == index,
                label: 'Slide ${index + 1} dari ${slides.length}',
                child: GestureDetector(
                  onTap: () => controller.animateToPage(
                    index,
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOut,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.md,
                    ),
                    child: AnimatedContainer(
                      key: ValueKey('hero-carousel-dot-$index'),
                      duration: const Duration(milliseconds: 200),
                      width: currentPage == index ? 18 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: currentPage == index
                            ? AppColors.primary
                            : AppColors.border,
                        borderRadius: BorderRadius.circular(AppRadius.xs),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _HeroSlideConfig {
  const _HeroSlideConfig({
    required this.bannerAsset,
    required this.bannerDescription,
    required this.eyebrow,
    required this.headline,
    required this.bulletOneText,
    required this.bulletTwoText,
    required this.primaryLabel,
    required this.onPrimaryTap,
    required this.secondaryLabel,
    required this.onSecondaryTap,
  });

  final String bannerAsset;
  final String bannerDescription;
  final String eyebrow;
  final String headline;
  final String bulletOneText;
  final String bulletTwoText;
  final String primaryLabel;
  final VoidCallback onPrimaryTap;
  final String secondaryLabel;
  final VoidCallback onSecondaryTap;
}

class _HeroBannerCard extends StatelessWidget {
  const _HeroBannerCard({required this.config});

  final _HeroSlideConfig config;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: AppColors.primaryDark,
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: const BoxDecoration(gradient: AppColors.heroGradient),
          ),
          Image.asset(
            config.bannerAsset,
            semanticLabel: config.bannerDescription,
            fit: BoxFit.cover,
            alignment: Alignment.centerRight,
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.primaryDark,
                  AppColors.primaryDark.withValues(alpha: 0.88),
                  AppColors.primaryDark.withValues(alpha: 0.48),
                ],
                stops: const [0, 0.55, 1],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        flex: 7,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              config.eyebrow,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.surface,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              config.headline,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                color: AppColors.surface,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            _HeroBulletLine(text: config.bulletOneText),
                            _HeroBulletLine(text: config.bulletTwoText),
                          ],
                        ),
                      ),
                      const Spacer(flex: 3),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: config.onPrimaryTap,
                        icon: const Icon(Icons.bolt_rounded),
                        label: Text(
                          config.primaryLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                          ),
                          textStyle: theme.textTheme.labelSmall,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: config.onSecondaryTap,
                        icon: const Icon(Icons.calendar_month_outlined),
                        label: Text(
                          config.secondaryLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.surface,
                          side: const BorderSide(color: AppColors.surface),
                          minimumSize: const Size(0, 44),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                          ),
                          textStyle: theme.textTheme.labelSmall,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroBulletLine extends StatelessWidget {
  const _HeroBulletLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        const Icon(
          Icons.check_circle_outline_rounded,
          size: AppIconSize.sm,
          color: AppColors.surface,
        ),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.surface,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
