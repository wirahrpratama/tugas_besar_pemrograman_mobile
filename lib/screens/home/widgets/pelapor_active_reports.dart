import 'package:flutter/material.dart';

import '../../../models/report_models.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_icon_size.dart';
import '../../../theme/app_radius.dart';
import '../../../theme/app_spacing.dart';
import '../../../widgets/report_photo.dart';

/// Gaya visual semantik untuk status tiket laporan.
class ReportStatusBadgeStyle {
  const ReportStatusBadgeStyle({
    required this.label,
    required this.icon,
    required this.color,
    required this.bgColor,
  });

  final String label;
  final IconData icon;
  final Color color;
  final Color bgColor;

  factory ReportStatusBadgeStyle.fromStatus(ReportStatus status) {
    switch (status) {
      case ReportStatus.reported:
        return const ReportStatusBadgeStyle(
          label: 'Menunggu Verifikasi',
          icon: Icons.hourglass_top_rounded,
          color: AppColors.warningOnContainer,
          bgColor: AppColors.warningContainer,
        );
      case ReportStatus.verified:
        return const ReportStatusBadgeStyle(
          label: 'Terverifikasi',
          icon: Icons.verified_outlined,
          color: AppColors.info,
          bgColor: AppColors.infoContainer,
        );
      case ReportStatus.assigned:
        return const ReportStatusBadgeStyle(
          label: 'Teknisi Ditugaskan',
          icon: Icons.engineering_outlined,
          color: AppColors.secondary,
          bgColor: AppColors.secondaryContainer,
        );
      case ReportStatus.inProgress:
        return const ReportStatusBadgeStyle(
          label: 'Sedang Dikerjakan',
          icon: Icons.sync_rounded,
          color: AppColors.primaryOnContainer,
          bgColor: AppColors.primaryContainer,
        );
      case ReportStatus.resolved:
        return const ReportStatusBadgeStyle(
          label: 'Selesai',
          icon: Icons.check_circle_outline_rounded,
          color: AppColors.primaryOnContainer,
          bgColor: AppColors.successContainer,
        );
      case ReportStatus.rejected:
        return const ReportStatusBadgeStyle(
          label: 'Ditolak',
          icon: Icons.cancel_outlined,
          color: AppColors.dangerOnContainer,
          bgColor: AppColors.dangerContainer,
        );
      case ReportStatus.cancelled:
        return const ReportStatusBadgeStyle(
          label: 'Dibatalkan',
          icon: Icons.do_not_disturb_on_outlined,
          color: AppColors.muted,
          bgColor: AppColors.surfaceVariant,
        );
    }
  }
}

/// Bagian status aduan aktif dengan carousel 2 kartu berdampingan seperti
/// blok "Recommended for you" pada referensi.
class PelaporActiveReportsSection extends StatelessWidget {
  const PelaporActiveReportsSection({
    super.key,
    required this.isLoading,
    required this.hasError,
    required this.activeReports,
    required this.totalUnfilteredActive,
    required this.hasFilter,
    required this.onScanQr,
    required this.onViewHistory,
    required this.onResetFilter,
    required this.onInspectReport,
  });

  final bool isLoading;
  final bool hasError;
  final List<Report> activeReports;
  final int totalUnfilteredActive;
  final bool hasFilter;
  final VoidCallback onScanQr;
  final VoidCallback onViewHistory;
  final VoidCallback onResetFilter;
  final ValueChanged<Report> onInspectReport;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (isLoading) {
      return _StateBox(
        color: AppColors.surfaceVariant,
        borderColor: AppColors.border,
        child: Row(
          children: [
            const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                'Memuat status aduan aktif…',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.muted,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (hasError) {
      return _StateBox(
        color: AppColors.dangerContainer,
        borderColor: AppColors.danger.withValues(alpha: 0.3),
        child: Row(
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              color: AppColors.danger,
              size: 24,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                'Gagal memuat aduan aktif. Periksa koneksi internet Anda.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.ink,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (activeReports.isNotEmpty) {
      final extraCount = activeReports.length - 1;
      final textScale = MediaQuery.textScalerOf(
        context,
      ).scale(1.0).clamp(1.0, 1.35);
      final carouselHeight = 238 + (textScale - 1.0) * 56;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: carouselHeight,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: activeReports.length,
              separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.sm),
              itemBuilder: (context, index) => _ActiveReportCarouselCard(
                report: activeReports[index],
                onTap: () => onInspectReport(activeReports[index]),
              ),
            ),
          ),
          if (extraCount > 0) ...[
            const SizedBox(height: AppSpacing.sm),
            InkWell(
              onTap: onViewHistory,
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: AppColors.highlight,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: AppColors.highlightBorder),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '+$extraCount aduan aktif lainnya',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.primaryDark,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: AppIconSize.xs,
                      color: AppColors.primaryDark,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      );
    }

    if (hasFilter && totalUnfilteredActive > 0) {
      return _StateBox(
        color: AppColors.surfaceVariant,
        borderColor: AppColors.border,
        child: Row(
          children: [
            const Icon(Icons.filter_list_off_rounded, color: AppColors.muted),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                'Tidak ada aduan aktif yang cocok dengan pencarian.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.muted,
                ),
              ),
            ),
            TextButton(onPressed: onResetFilter, child: const Text('Reset')),
          ],
        ),
      );
    }

    return _StateBox(
      color: AppColors.highlight,
      borderColor: AppColors.highlightBorder,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.surface,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.highlightBorder),
            ),
            child: const Icon(
              Icons.check_circle_rounded,
              color: AppColors.primary,
              size: 24,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Semua Fasilitas Terpantau Aman',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryDark,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Tidak ada aduan aktif saat ini. Laporkan segera bila menemukan kerusakan.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          FilledButton(
            onPressed: onScanQr,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
            ),
            child: const Text('Lapor'),
          ),
        ],
      ),
    );
  }
}

class _StateBox extends StatelessWidget {
  const _StateBox({
    required this.color,
    required this.borderColor,
    required this.child,
  });

  final Color color;
  final Color borderColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: AppSpacing.paddingAllLg,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        border: Border.all(color: borderColor),
      ),
      child: child,
    );
  }
}

class _ActiveReportCarouselCard extends StatelessWidget {
  const _ActiveReportCarouselCard({required this.report, required this.onTap});

  final Report report;
  final VoidCallback onTap;

  static String _capitalize(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusStyle = ReportStatusBadgeStyle.fromStatus(report.status);
    final hasPhoto = report.fotoSebelumUrl.trim().isNotEmpty;

    return SizedBox(
      width: 186,
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(color: AppColors.border),
              boxShadow: [
                BoxShadow(
                  color: AppColors.ink.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(AppRadius.xl),
                  ),
                  child: SizedBox(
                    height: 82,
                    width: double.infinity,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (hasPhoto)
                          ReportPhoto(
                            ref: report.fotoSebelumUrl,
                            fit: BoxFit.cover,
                            errorWidget: _FallbackReportHeader(
                              statusStyle: statusStyle,
                            ),
                          )
                        else
                          _FallbackReportHeader(statusStyle: statusStyle),
                        Positioned(
                          top: AppSpacing.sm,
                          left: AppSpacing.sm,
                          right: AppSpacing.sm,
                          child: Align(
                            alignment: Alignment.topLeft,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.sm,
                                vertical: AppSpacing.xs,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.xxxl,
                                ),
                              ),
                              child: Text(
                                statusStyle.label,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: statusStyle.color,
                                  fontWeight: FontWeight.w700,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          report.namaObjek.isNotEmpty
                              ? report.namaObjek
                              : 'Laporan Fasilitas',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Row(
                          children: [
                            const Icon(
                              Icons.flag_rounded,
                              size: AppIconSize.xs,
                              color: AppColors.accent,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Text(
                              _capitalize(report.prioritas),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: AppColors.ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            const Icon(
                              Icons.schedule_rounded,
                              size: AppIconSize.xs,
                              color: AppColors.muted,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Expanded(
                              child: Text(
                                '${report.targetSlaJam} Jam',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: AppColors.muted,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: AppSpacing.xs,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.highlight,
                            borderRadius: BorderRadius.circular(AppRadius.lg),
                            border: Border.all(
                              color: AppColors.highlightBorder,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.verified_user_outlined,
                                size: 11,
                                color: AppColors.primaryDark,
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              Flexible(
                                child: Text(
                                  '${report.namaRuangan} (${report.namaGedung})',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: AppColors.primaryDark,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                report.ticketNumber.isNotEmpty
                                    ? '#${report.ticketNumber}'
                                    : 'Tiket',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: AppColors.ink,
                                  fontWeight: FontWeight.w700,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            SizedBox(
                              width: 98,
                              child: FilledButton(
                                onPressed: onTap,
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 28),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.sm,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.sm,
                                    ),
                                  ),
                                  textStyle: theme.textTheme.labelSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                child: const FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text('Lihat Tracking'),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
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
}

class _FallbackReportHeader extends StatelessWidget {
  const _FallbackReportHeader({required this.statusStyle});

  final ReportStatusBadgeStyle statusStyle;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: statusStyle.bgColor,
      child: Stack(
        children: [
          Positioned(
            right: -6,
            bottom: -8,
            child: Icon(
              statusStyle.icon,
              size: 64,
              color: statusStyle.color.withValues(alpha: 0.16),
            ),
          ),
          Center(
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.surface.withValues(alpha: 0.85),
                shape: BoxShape.circle,
              ),
              child: Icon(statusStyle.icon, color: statusStyle.color, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}
