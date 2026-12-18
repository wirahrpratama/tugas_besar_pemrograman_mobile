import 'package:flutter/material.dart';

import '../../../models/report_models.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_icon_size.dart';
import '../../../theme/app_radius.dart';
import '../../../theme/app_spacing.dart';
import '../../../utils/date_formatting.dart';
import '../../../widgets/report_location_box.dart';
import '../../../widgets/report_photo.dart';
import '../../home/widgets/pelapor_active_reports.dart';
import '../photo_preview_dialog.dart';

/// Kartu ringkasan informasi utama tiket, chip SLA/prioritas, dan foto bukti.
class TrackingSummaryCard extends StatelessWidget {
  const TrackingSummaryCard({
    super.key,
    required this.report,
    this.viewerRole = UserRole.pelapor,
    this.location,
  });

  final Report report;
  final UserRole viewerRole;
  final CampusLocation? location;

  bool get _isActiveStatus => switch (report.status) {
    ReportStatus.reported ||
    ReportStatus.verified ||
    ReportStatus.assigned ||
    ReportStatus.inProgress => true,
    ReportStatus.resolved ||
    ReportStatus.rejected ||
    ReportStatus.cancelled => false,
  };

  void _showPhotoPreview(BuildContext context, String title, String ref) {
    showTrackingPhotoPreview(context, title: title, ref: ref);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final beforePhotoRef = report.fotoSebelumUrl.trim();
    final afterPhotoRef = report.fotoSesudahUrl?.trim() ?? '';

    return Card(
      child: Padding(
        padding: AppSpacing.paddingAllLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _TrackingSummaryHeader(
              report: report,
              viewerRole: viewerRole,
              location: location,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              report.deskripsi,
              style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.ink),
            ),
            const SizedBox(height: AppSpacing.md),
            _TrackingMetadataChips(
              report: report,
              isActiveStatus: _isActiveStatus,
              viewerRole: viewerRole,
              location: location,
            ),
            _TrackingTimestamps(report: report),
            if (beforePhotoRef.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              _TrackingPhotoSection(
                title: 'Foto kerusakan awal',
                ref: beforePhotoRef,
                onTap: () => _showPhotoPreview(
                  context,
                  'Foto kerusakan awal',
                  beforePhotoRef,
                ),
              ),
            ],
            if (afterPhotoRef.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              _TrackingPhotoSection(
                title: 'Bukti foto setelah perbaikan',
                ref: afterPhotoRef,
                onTap: () => _showPhotoPreview(
                  context,
                  'Bukti foto setelah perbaikan',
                  afterPhotoRef,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TrackingSummaryHeader extends StatelessWidget {
  const _TrackingSummaryHeader({
    required this.report,
    required this.viewerRole,
    required this.location,
  });

  final Report report;
  final UserRole viewerRole;
  final CampusLocation? location;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusStyle = ReportStatusBadgeStyle.fromStatus(report.status);
    final ticketNumber = report.ticketNumber.isEmpty
        ? report.id
        : report.ticketNumber;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '#$ticketNumber',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: statusStyle.bgColor,
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    statusStyle.icon,
                    size: AppIconSize.compact,
                    color: statusStyle.color,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    statusStyle.label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: statusStyle.color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          report.namaObjek.isEmpty ? 'Laporan Fasilitas' : report.namaObjek,
          style: theme.textTheme.titleLarge?.copyWith(
            color: AppColors.ink,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (viewerRole == UserRole.pelapor)
          Row(
            children: [
              const Icon(
                Icons.location_on_outlined,
                size: AppIconSize.button,
                color: AppColors.primary,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  '${report.namaRuangan}, ${report.namaGedung}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.muted,
                  ),
                ),
              ),
            ],
          )
        else
          ReportLocationBox(
            namaGedung: report.namaGedung,
            namaRuangan: report.namaRuangan,
            kodeRuangan: report.kodeRuangan,
            lantai: location?.lantai,
            compact: true,
          ),
      ],
    );
  }
}

class _TrackingMetadataChips extends StatelessWidget {
  const _TrackingMetadataChips({
    required this.report,
    required this.isActiveStatus,
    required this.viewerRole,
    required this.location,
  });

  final Report report;
  final bool isActiveStatus;
  final UserRole viewerRole;
  final CampusLocation? location;

  @override
  Widget build(BuildContext context) {
    final deadline = report.slaDeadline;
    final isSlaOverdue =
        deadline != null && isActiveStatus && DateTime.now().isAfter(deadline);

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        _ReportInfoChip(
          icon: Icons.flag_outlined,
          label: 'Prioritas ${report.prioritas}',
        ),
        if (viewerRole == UserRole.pelapor &&
            report.kodeRuangan.trim().isNotEmpty)
          _ReportInfoChip(
            icon: Icons.qr_code_2_rounded,
            label: report.kodeRuangan.trim(),
          ),
        if (viewerRole == UserRole.pelapor && location != null)
          _ReportInfoChip(
            icon: Icons.layers_outlined,
            label: 'Lantai ${location!.lantai}',
          ),
        _ReportInfoChip(
          icon: Icons.schedule_rounded,
          label: 'Target SLA ${report.targetSlaJam} jam',
        ),
        if (deadline != null)
          _ReportInfoChip(
            icon: isSlaOverdue
                ? Icons.warning_amber_rounded
                : Icons.event_outlined,
            label: isSlaOverdue
                ? 'Melewati SLA ${formatDateTimeMedium(deadline)}'
                : 'Batas SLA ${formatDateTimeMedium(deadline)}',
            iconColor: isSlaOverdue ? AppColors.dangerOnContainer : null,
            backgroundColor: isSlaOverdue ? AppColors.dangerContainer : null,
            borderColor: isSlaOverdue ? AppColors.danger : null,
            textColor: isSlaOverdue ? AppColors.dangerOnContainer : null,
          ),
        if (viewerRole != UserRole.teknisi && report.upvotesCount > 0)
          _ReportInfoChip(
            icon: Icons.thumb_up_alt_outlined,
            label: '${report.upvotesCount} dukungan',
          ),
        if (viewerRole != UserRole.teknisi &&
            (report.assignedTeknisiNama?.trim().isNotEmpty ?? false))
          _ReportInfoChip(
            icon: Icons.engineering_outlined,
            label: report.assignedTeknisiNama!.trim(),
          ),
        if (report.status == ReportStatus.resolved &&
            report.confirmedByReporter)
          const _ReportInfoChip(
            icon: Icons.verified_rounded,
            label: 'Dikonfirmasi selesai',
            iconColor: AppColors.primaryOnContainer,
            backgroundColor: AppColors.successContainer,
            borderColor: AppColors.success,
            textColor: AppColors.primaryOnContainer,
          ),
      ],
    );
  }
}

class _TrackingTimestamps extends StatelessWidget {
  const _TrackingTimestamps({required this.report});

  final Report report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (report.createdAt case final createdAt?) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Dibuat ${formatDateTimeMedium(createdAt)}',
            style: theme.textTheme.labelSmall?.copyWith(color: AppColors.muted),
          ),
        ],
        if (report.resolvedAt case final resolvedAt?) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Diselesaikan ${formatDateTimeMedium(resolvedAt)}',
            style: theme.textTheme.labelSmall?.copyWith(color: AppColors.muted),
          ),
        ],
        if (report.status == ReportStatus.cancelled)
          if (report.cancelledAt case final cancelledAt?) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Dibatalkan ${formatDateTimeMedium(cancelledAt)}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppColors.muted,
              ),
            ),
          ],
        if (report.updatedAt case final updatedAt?) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Pembaruan terakhir ${formatDateTimeMedium(updatedAt)}',
            style: theme.textTheme.labelSmall?.copyWith(color: AppColors.muted),
          ),
        ],
      ],
    );
  }
}

class _TrackingPhotoSection extends StatelessWidget {
  const _TrackingPhotoSection({
    required this.title,
    required this.ref,
    required this.onTap,
  });

  final String title;
  final String ref;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            color: AppColors.ink,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Semantics(
          button: true,
          label: '$title. Ketuk untuk memperbesar',
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            child: ReportPhoto(
              ref: ref,
              width: double.infinity,
              height: 220,
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
          ),
        ),
      ],
    );
  }
}

class _ReportInfoChip extends StatelessWidget {
  const _ReportInfoChip({
    required this.icon,
    required this.label,
    this.iconColor,
    this.backgroundColor,
    this.borderColor,
    this.textColor,
  });

  final IconData icon;
  final String label;
  final Color? iconColor;
  final Color? backgroundColor;
  final Color? borderColor;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: backgroundColor ?? AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: borderColor ?? AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: AppIconSize.compact,
            color: iconColor ?? AppColors.primary,
          ),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: textColor ?? AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
