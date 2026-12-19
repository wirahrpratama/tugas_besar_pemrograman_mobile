import 'package:flutter/material.dart';

import '../../../models/report_models.dart';
import '../../../services/report_repository.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_spacing.dart';
import '../../home/widgets/admin_report_actions.dart';

/// Kartu informasi lengkap pelapor, dukungan, teknisi, dan status konfirmasi
/// khusus untuk tampilan Detail Tiket Admin.
class AdminTicketInfoCard extends StatefulWidget {
  const AdminTicketInfoCard({
    super.key,
    required this.report,
    required this.repository,
  });

  final Report report;
  final ReportRepository repository;

  @override
  State<AdminTicketInfoCard> createState() => _AdminTicketInfoCardState();
}

class _AdminTicketInfoCardState extends State<AdminTicketInfoCard> {
  static const _lookupTimeout = Duration(seconds: 15);

  ReportRepository? _repository;
  String? _loadedReportId;
  String? _loadedReporterUid;
  String? _resolvedName;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadIfNeeded();
  }

  @override
  void didUpdateWidget(covariant AdminTicketInfoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _loadIfNeeded();
  }

  void _loadIfNeeded() {
    final inline = widget.report.reporterName.trim();
    if (inline.isNotEmpty) {
      _resolvedName = inline;
      _repository = widget.repository;
      _loadedReportId = widget.report.id;
      _loadedReporterUid = widget.report.reporterUid;
      return;
    }
    if (identical(widget.repository, _repository) &&
        _loadedReportId == widget.report.id &&
        _loadedReporterUid == widget.report.reporterUid) {
      return;
    }
    final targetId = widget.report.id;
    final targetUid = widget.report.reporterUid;
    _repository = widget.repository;
    _loadedReportId = targetId;
    _loadedReporterUid = targetUid;
    _resolvedName = null;
    _fetchReporterName(widget.repository, widget.report, targetId, targetUid);
  }

  Future<void> _fetchReporterName(
    ReportRepository repo,
    Report report,
    String targetId,
    String targetUid,
  ) async {
    try {
      final name = await repo.getReporterName(report).timeout(_lookupTimeout);
      if (!mounted ||
          !identical(_repository, repo) ||
          widget.report.id != targetId ||
          widget.report.reporterUid != targetUid) {
        return;
      }
      final trimmed = name?.trim() ?? '';
      if (trimmed.isNotEmpty && trimmed != _resolvedName) {
        setState(() => _resolvedName = trimmed);
      }
    } catch (_) {}
  }

  static String _capitalize(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Pelapor';
    return '${trimmed[0].toUpperCase()}${trimmed.substring(1)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final report = widget.report;
    final inline = report.reporterName.trim();
    final resolved = inline.isNotEmpty ? inline : (_resolvedName ?? '').trim();
    final subRole = report.reporterSubRole.trim().isEmpty
        ? 'pelapor'
        : report.reporterSubRole.trim();
    final reporterLabel = resolved.isNotEmpty
        ? resolved
        : 'Pelapor ($subRole)';
    final assignedTeknisi = report.assignedTeknisiNama?.trim() ?? '';

    return Card(
      child: Padding(
        padding: AppSpacing.paddingAllLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Informasi Pelapor & Penanganan',
              style: theme.textTheme.titleMedium?.copyWith(
                color: AppColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _DetailInfoRow(label: 'Pelapor', value: reporterLabel),
            const SizedBox(height: AppSpacing.xs),
            _DetailInfoRow(
              label: 'Status Pelapor',
              value: _capitalize(report.reporterSubRole),
            ),
            const SizedBox(height: AppSpacing.xs),
            _DetailInfoRow(
              label: 'Jumlah Dukungan',
              value: '${report.upvotesCount} pelapor',
            ),
            const SizedBox(height: AppSpacing.xs),
            _DetailInfoRow(
              label: 'Teknisi Ditugaskan',
              value: assignedTeknisi.isNotEmpty
                  ? assignedTeknisi
                  : 'Belum ditugaskan',
            ),
            if (report.status == ReportStatus.resolved) ...[
              const SizedBox(height: AppSpacing.xs),
              _DetailInfoRow(
                label: 'Konfirmasi Selesai',
                value: report.confirmedByReporter
                    ? 'Sudah dikonfirmasi selesai oleh pelapor'
                    : 'Menunggu konfirmasi pelapor',
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Kartu tindak lanjut Admin (Verifikasi, Tugaskan/Pindahkan Teknisi, Tolak)
/// pada Detail Tiket.
class AdminReportActionsCard extends StatelessWidget {
  const AdminReportActionsCard({
    super.key,
    required this.report,
    required this.actorUid,
  });

  final Report report;
  final String actorUid;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isReassignable =
        report.status == ReportStatus.assigned ||
        report.status == ReportStatus.inProgress;
    final subtitle = isReassignable
        ? 'Pindahkan penugasan tiket ini ke teknisi lain bila diperlukan.'
        : 'Verifikasi laporan masuk atau tugaskan teknisi untuk penanganan.';
    return Card(
      child: Padding(
        padding: AppSpacing.paddingAllLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tindak Lanjut Admin',
              style: theme.textTheme.titleMedium?.copyWith(
                color: AppColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            AdminReportActions(report: report, actorUid: actorUid),
          ],
        ),
      ),
    );
  }
}

/// Kartu informasi tugas operasional untuk Teknisi tanpa membuka PII pelapor.
class TechnicianTaskNoteCard extends StatelessWidget {
  const TechnicianTaskNoteCard({super.key, required this.report});

  final Report report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subRole = report.reporterSubRole.trim().isEmpty
        ? 'pelapor'
        : report.reporterSubRole.trim();

    return Card(
      child: Padding(
        padding: AppSpacing.paddingAllLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Informasi Tugas',
              style: theme.textTheme.titleMedium?.copyWith(
                color: AppColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _DetailInfoRow(label: 'Pelapor', value: 'Pelapor ($subRole)'),
            if (report.status == ReportStatus.resolved) ...[
              const SizedBox(height: AppSpacing.xs),
              _DetailInfoRow(
                label: 'Konfirmasi',
                value: report.confirmedByReporter
                    ? 'Sudah dikonfirmasi selesai oleh pelapor.'
                    : 'Menunggu konfirmasi pelapor.',
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DetailInfoRow extends StatelessWidget {
  const _DetailInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 132,
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(color: AppColors.muted),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            value,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
