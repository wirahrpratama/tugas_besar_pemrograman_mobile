import 'package:flutter/material.dart';

import '../../../models/report_models.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_icon_size.dart';
import '../../../theme/app_spacing.dart';
import '../../../utils/date_formatting.dart';
import '../../home/widgets/pelapor_active_reports.dart';

/// Stepper progres status laporan dari pelaporan hingga selesai/ditolak/dibatalkan.
class TrackingProgress extends StatelessWidget {
  const TrackingProgress({
    super.key,
    required this.status,
    required this.confirmedByReporter,
    required this.wasVerifiedBeforeReject,
  });

  final ReportStatus status;
  final bool confirmedByReporter;
  final bool wasVerifiedBeforeReject;

  @override
  Widget build(BuildContext context) {
    final statuses = switch (status) {
      ReportStatus.rejected when wasVerifiedBeforeReject => const [
        ReportStatus.reported,
        ReportStatus.verified,
        ReportStatus.rejected,
      ],
      ReportStatus.rejected => const [
        ReportStatus.reported,
        ReportStatus.rejected,
      ],
      ReportStatus.cancelled => const [
        ReportStatus.reported,
        ReportStatus.cancelled,
      ],
      _ => const [
        ReportStatus.reported,
        ReportStatus.verified,
        ReportStatus.assigned,
        ReportStatus.inProgress,
        ReportStatus.resolved,
      ],
    };
    final currentIndex = statuses.indexOf(status);
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: AppSpacing.paddingAllLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Progres Penanganan',
              style: theme.textTheme.titleMedium?.copyWith(
                color: AppColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            for (var index = 0; index < statuses.length; index++)
              _TrackingProgressStep(
                status: statuses[index],
                confirmedByReporter: confirmedByReporter,
                isComplete: index < currentIndex,
                isCurrent: index == currentIndex,
                isLast: index == statuses.length - 1,
              ),
          ],
        ),
      ),
    );
  }
}

class _TrackingProgressStep extends StatelessWidget {
  const _TrackingProgressStep({
    required this.status,
    required this.confirmedByReporter,
    required this.isComplete,
    required this.isCurrent,
    required this.isLast,
  });

  final ReportStatus status;
  final bool confirmedByReporter;
  final bool isComplete;
  final bool isCurrent;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final badge = ReportStatusBadgeStyle.fromStatus(status);
    final color = isComplete
        ? AppColors.primaryOnContainer
        : isCurrent
        ? badge.color
        : AppColors.muted;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: isComplete
                        ? AppColors.successContainer
                        : isCurrent
                        ? badge.bgColor
                        : AppColors.surfaceVariant,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isComplete ? Icons.check_rounded : badge.icon,
                    size: AppIconSize.compact,
                    color: color,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      color: isComplete ? AppColors.success : AppColors.border,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(
                top: AppSpacing.xs,
                bottom: AppSpacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    badge.label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isCurrent || isComplete
                          ? AppColors.ink
                          : AppColors.muted,
                      fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  if (isCurrent) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      _statusDescription(
                        status,
                        confirmedByReporter: confirmedByReporter,
                      ),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _statusDescription(
  ReportStatus status, {
  bool confirmedByReporter = false,
}) {
  return switch (status) {
    ReportStatus.reported => 'Laporan diterima dan menunggu verifikasi.',
    ReportStatus.verified => 'Laporan sudah diverifikasi oleh admin.',
    ReportStatus.assigned => 'Teknisi sudah ditugaskan ke laporan ini.',
    ReportStatus.inProgress => 'Teknisi sedang menangani perbaikan.',
    ReportStatus.resolved =>
      confirmedByReporter
          ? 'Perbaikan telah dikonfirmasi selesai oleh pelapor.'
          : 'Teknisi menyelesaikan perbaikan. Menunggu konfirmasi pelapor.',
    ReportStatus.rejected => 'Laporan ini tidak dapat diproses.',
    ReportStatus.cancelled => 'Laporan dibatalkan oleh pelapor.',
  };
}

/// Kartu audit trail riwayat pembaruan status tiket.
class ReportActivity extends StatelessWidget {
  const ReportActivity({super.key, required this.snapshot});

  final AsyncSnapshot<List<ReportLog>> snapshot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: AppSpacing.paddingAllLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Riwayat Pembaruan',
              style: theme.textTheme.titleMedium?.copyWith(
                color: AppColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (snapshot.hasError)
              Text(
                'Riwayat pembaruan gagal dimuat.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.dangerOnContainer,
                ),
              )
            else if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData)
              const LinearProgressIndicator()
            else if ((snapshot.data ?? const <ReportLog>[]).isEmpty)
              Text(
                'Belum ada pembaruan status tambahan.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.muted,
                ),
              )
            else
              Column(
                children: [
                  for (
                    var index = 0;
                    index < snapshot.data!.length;
                    index++
                  ) ...[
                    if (index > 0) const Divider(height: AppSpacing.lg),
                    _ReportActivityItem(log: snapshot.data![index]),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _ReportActivityItem extends StatelessWidget {
  const _ReportActivityItem({required this.log});

  final ReportLog log;

  String _roleLabel(UserRole role) => switch (role) {
    UserRole.admin => 'Admin',
    UserRole.teknisi => 'Teknisi',
    UserRole.pelapor => 'Pelapor',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isReporterConfirmed =
        log.statusLama == ReportStatus.resolved &&
        log.statusBaru == ReportStatus.resolved;
    final isReporterReopened =
        log.statusLama == ReportStatus.resolved &&
        log.statusBaru == ReportStatus.inProgress;
    final isTeknisiReassigned =
        log.statusBaru == ReportStatus.assigned &&
        (log.statusLama == ReportStatus.assigned ||
            log.statusLama == ReportStatus.inProgress);
    final status = ReportStatusBadgeStyle.fromStatus(log.statusBaru);

    final label = isReporterConfirmed
        ? 'Perbaikan Dikonfirmasi Pelapor'
        : isReporterReopened
        ? 'Perbaikan Ditolak Pelapor · Dikerjakan Ulang'
        : isTeknisiReassigned
        ? 'Teknisi Dipindahkan'
        : status.label;
    final icon = isReporterConfirmed
        ? Icons.verified_rounded
        : isReporterReopened
        ? Icons.replay_rounded
        : isTeknisiReassigned
        ? Icons.swap_horiz_rounded
        : status.icon;
    final color = isReporterConfirmed
        ? AppColors.primaryOnContainer
        : isReporterReopened
        ? AppColors.warningOnContainer
        : isTeknisiReassigned
        ? AppColors.warningOnContainer
        : status.color;

    final roleText = _roleLabel(log.actorRole);
    final actorText = log.actorNama.trim().isNotEmpty
        ? '${log.actorNama.trim()} ($roleText)'
        : roleText;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: AppIconSize.button, color: color),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (log.catatan.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  log.catatan.trim(),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.muted,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.xs),
              Text(
                [
                  actorText,
                  if (log.createdAt != null)
                    formatDateTimeMedium(log.createdAt!),
                ].join(' • '),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
