import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/report_models.dart';
import '../../services/report_repository.dart';
import '../../services/report_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/report_photo.dart';
import '../home/widgets/pelapor_active_reports.dart';
import 'photo_preview_dialog.dart';
import 'report_chat_screen.dart';

class ReportTrackingScreen extends StatefulWidget {
  const ReportTrackingScreen({
    super.key,
    this.report,
    this.reportId,
    required this.user,
  }) : assert(report != null || reportId != null);

  final Report? report;
  final String? reportId;
  final AppUser user;

  @override
  State<ReportTrackingScreen> createState() => _ReportTrackingScreenState();
}

class _ReportTrackingScreenState extends State<ReportTrackingScreen> {
  ReportRepository? _repository;
  String? _reportId;
  Stream<Report?>? _reportStream;
  Stream<List<ReportLog>>? _logsStream;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncStreams();
  }

  @override
  void didUpdateWidget(covariant ReportTrackingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncStreams();
  }

  void _syncStreams() {
    final repo = context.read<ReportRepository>();
    final id = widget.report?.id ?? widget.reportId!;
    if (!identical(repo, _repository) || id != _reportId) {
      _repository = repo;
      _reportId = id;
      _reportStream = repo.watchReport(id);
      _logsStream = repo.watchLogs(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repository = _repository!;

    return Scaffold(
      backgroundColor: AppColors.surfaceVariant,
      appBar: AppTopBar(
        title: 'Tracking Laporan',
        profileUid: widget.user.uid,
        userName: widget.user.nama,
        photoUrl: widget.user.photoUrl,
      ),
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                0,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: AppBackButton(),
              ),
            ),
            Expanded(
              child: StreamBuilder<Report?>(
                stream: _reportStream,
                initialData: widget.report,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const _TrackingMessage(
                      icon: Icons.cloud_off_rounded,
                      message:
                          'Status laporan gagal dimuat. Periksa koneksi lalu coba lagi.',
                    );
                  }

                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final currentReport =
                      snapshot.connectionState == ConnectionState.waiting
                      ? (snapshot.data ?? widget.report)
                      : snapshot.data;
                  if (currentReport == null) {
                    return const _TrackingMessage(
                      icon: Icons.search_off_rounded,
                      message: 'Laporan tidak ditemukan.',
                    );
                  }

                  final isOriginalReporter =
                      currentReport.reporterUid == widget.user.uid;
                  final showsCancellationCard =
                      currentReport.status == ReportStatus.reported &&
                      isOriginalReporter;
                  final canAccessChat =
                      widget.user.role == UserRole.admin ||
                      isOriginalReporter ||
                      currentReport.supporterUids.contains(widget.user.uid);

                  return StreamBuilder<List<ReportLog>>(
                    stream: _logsStream,
                    builder: (context, logsSnapshot) {
                      final logs = logsSnapshot.data ?? const <ReportLog>[];
                      final wasVerifiedBeforeReject =
                          currentReport.status == ReportStatus.rejected &&
                          logs.any(
                            (log) =>
                                log.statusBaru == ReportStatus.verified ||
                                log.statusLama == ReportStatus.verified,
                          );

                      return ListView(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        children: [
                          _TrackingReportSummary(report: currentReport),
                          const SizedBox(height: AppSpacing.md),
                          if (showsCancellationCard) ...[
                            _ReporterCancellationCard(
                              report: currentReport,
                              user: widget.user,
                            ),
                            const SizedBox(height: AppSpacing.md),
                          ],
                          if (currentReport.status == ReportStatus.resolved &&
                              !currentReport.confirmedByReporter &&
                              isOriginalReporter) ...[
                            _ResolutionConfirmationCard(
                              report: currentReport,
                              user: widget.user,
                            ),
                            const SizedBox(height: AppSpacing.md),
                          ],
                          if (currentReport.status == ReportStatus.resolved &&
                              currentReport.confirmedByReporter &&
                              isOriginalReporter) ...[
                            _ReporterFeedbackCard(
                              report: currentReport,
                              user: widget.user,
                              repository: repository,
                            ),
                            const SizedBox(height: AppSpacing.md),
                          ],
                          if (canAccessChat && !showsCancellationCard) ...[
                            _ReportConversationCard(
                              report: currentReport,
                              user: widget.user,
                            ),
                            const SizedBox(height: AppSpacing.md),
                          ],
                          _TrackingProgress(
                            status: currentReport.status,
                            confirmedByReporter:
                                currentReport.confirmedByReporter,
                            wasVerifiedBeforeReject: wasVerifiedBeforeReject,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          _ReportActivity(snapshot: logsSnapshot),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrackingReportSummary extends StatelessWidget {
  const _TrackingReportSummary({required this.report});

  final Report report;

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
    final statusStyle = ReportStatusBadgeStyle.fromStatus(report.status);
    final ticketNumber = report.ticketNumber.isEmpty
        ? report.id
        : report.ticketNumber;
    final beforePhotoRef = report.fotoSebelumUrl.trim();
    final afterPhotoRef = report.fotoSesudahUrl?.trim() ?? '';
    final deadline = report.slaDeadline;
    final isSlaOverdue =
        deadline != null &&
        _isActiveStatus &&
        DateTime.now().isAfter(deadline);

    return Card(
      child: Padding(
        padding: AppSpacing.paddingAllLg,
        child: Column(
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
                        size: 14,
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
            Row(
              children: [
                const Icon(
                  Icons.location_on_outlined,
                  size: 18,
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
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              report.deskripsi,
              style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.ink),
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                _ReportInfoChip(
                  icon: Icons.flag_outlined,
                  label: 'Prioritas ${report.prioritas}',
                ),
                if (report.kodeRuangan.trim().isNotEmpty)
                  _ReportInfoChip(
                    icon: Icons.qr_code_2_rounded,
                    label: report.kodeRuangan.trim(),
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
                        ? 'Melewati SLA ${_formatDateTime(deadline)}'
                        : 'Batas SLA ${_formatDateTime(deadline)}',
                    iconColor: isSlaOverdue ? AppColors.danger : null,
                    backgroundColor: isSlaOverdue
                        ? AppColors.dangerContainer
                        : null,
                    borderColor: isSlaOverdue ? AppColors.danger : null,
                    textColor: isSlaOverdue ? AppColors.danger : null,
                  ),
                if (report.upvotesCount > 0)
                  _ReportInfoChip(
                    icon: Icons.thumb_up_alt_outlined,
                    label: '${report.upvotesCount} dukungan',
                  ),
                if (report.assignedTeknisiNama?.trim().isNotEmpty ?? false)
                  _ReportInfoChip(
                    icon: Icons.engineering_outlined,
                    label: report.assignedTeknisiNama!.trim(),
                  ),
                if (report.status == ReportStatus.resolved &&
                    report.confirmedByReporter)
                  const _ReportInfoChip(
                    icon: Icons.verified_rounded,
                    label: 'Dikonfirmasi selesai',
                    iconColor: AppColors.success,
                    backgroundColor: AppColors.successContainer,
                    borderColor: AppColors.success,
                    textColor: AppColors.success,
                  ),
              ],
            ),
            if (report.createdAt case final createdAt?) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Dibuat ${_formatDateTime(createdAt)}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.muted,
                ),
              ),
            ],
            if (report.updatedAt case final updatedAt?) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Pembaruan terakhir ${_formatDateTime(updatedAt)}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.muted,
                ),
              ),
            ],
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

class _ReportConversationCard extends StatelessWidget {
  const _ReportConversationCard({required this.report, required this.user});

  final Report report;
  final AppUser user;

  void _openChat(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReportChatScreen(report: report, user: user),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isAdmin = user.role == UserRole.admin;
    return Card(
      child: Padding(
        padding: AppSpacing.paddingAllLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isAdmin ? 'Komunikasi dengan Pelapor' : 'Butuh informasi lanjut?',
              style: theme.textTheme.titleMedium?.copyWith(
                color: AppColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              isAdmin
                  ? 'Buka percakapan tiket untuk menyampaikan tindak lanjut atau meminta detail tambahan ke pelapor.'
                  : 'Kirim pesan atau foto tambahan langsung kepada Admin terkait perkembangan tiket ini.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: () => _openChat(context),
                icon: const Icon(Icons.chat_outlined),
                label: Text(isAdmin ? 'Chat Pelapor' : 'Chat Admin'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResolutionConfirmationCard extends StatefulWidget {
  const _ResolutionConfirmationCard({required this.report, required this.user});

  final Report report;
  final AppUser user;

  @override
  State<_ResolutionConfirmationCard> createState() =>
      _ResolutionConfirmationCardState();
}

class _ResolutionConfirmationCardState
    extends State<_ResolutionConfirmationCard> {
  bool _submitting = false;

  Future<String?> _askRejectionReason() {
    return showDialog<String>(
      context: context,
      builder: (context) => const _RejectionReasonDialog(),
    );
  }

  Future<void> _submitResolution({required bool accepted}) async {
    final note = accepted ? null : await _askRejectionReason();
    if (!accepted && (note == null || note.trim().isEmpty)) return;
    if (!mounted) return;

    final service = context.read<ReportService>();
    setState(() => _submitting = true);
    try {
      await service.confirmResolution(
        widget.report.id,
        widget.user.uid,
        diterima: accepted,
        catatan: note,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              accepted
                  ? 'Perbaikan berhasil dikonfirmasi.'
                  : 'Laporan dikembalikan untuk perbaikan lanjutan.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Konfirmasi gagal disimpan: ${_friendlyError(error)}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: AppSpacing.paddingAllLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Apakah perbaikan sudah sesuai?',
              style: theme.textTheme.titleMedium?.copyWith(
                color: AppColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Periksa bukti foto teknisi sebelum mengonfirmasi. Jika belum selesai, tuliskan alasannya agar teknisi dapat menindaklanjuti.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton.icon(
              onPressed: _submitting
                  ? null
                  : () => _submitResolution(accepted: true),
              icon: _submitting
                  ? SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: theme.colorScheme.onPrimary,
                      ),
                    )
                  : const Icon(Icons.check_circle_outline_rounded),
              label: const Text('Ya, perbaikan selesai'),
            ),
            const SizedBox(height: AppSpacing.xs),
            OutlinedButton.icon(
              onPressed: _submitting
                  ? null
                  : () => _submitResolution(accepted: false),
              icon: const Icon(Icons.report_gmailerrorred_outlined),
              label: const Text('Belum selesai'),
            ),
          ],
        ),
      ),
    );
  }
}

class _RejectionReasonDialog extends StatefulWidget {
  const _RejectionReasonDialog();

  @override
  State<_RejectionReasonDialog> createState() => _RejectionReasonDialogState();
}

class _RejectionReasonDialogState extends State<_RejectionReasonDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Jelaskan perbaikan yang belum selesai'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        minLines: 2,
        maxLines: 4,
        maxLength: 500,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(
          labelText: 'Alasan',
          hintText: 'Contoh: fasilitas masih belum dapat digunakan.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _controller.text.trim().isEmpty
              ? null
              : () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('Kirim alasan'),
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
          Icon(icon, size: 14, color: iconColor ?? AppColors.primary),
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

class _ReporterCancellationCard extends StatefulWidget {
  const _ReporterCancellationCard({required this.report, required this.user});

  final Report report;
  final AppUser user;

  @override
  State<_ReporterCancellationCard> createState() =>
      _ReporterCancellationCardState();
}

class _ReporterCancellationCardState extends State<_ReporterCancellationCard> {
  bool _submitting = false;

  Future<void> _cancelReport() async {
    var reasonText = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Batalkan laporan?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Tiket hanya dapat dibatalkan sebelum diverifikasi. '
              'Pembatalan tidak dapat dibatalkan kembali.',
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              maxLength: 500,
              maxLines: 3,
              onChanged: (value) => reasonText = value,
              decoration: const InputDecoration(
                labelText: 'Alasan (opsional)',
                hintText: 'Contoh: laporan terkirim pada lokasi yang salah',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Kembali'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: AppColors.surface,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Batalkan tiket'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _submitting = true);
    try {
      await context.read<ReportService>().cancelUnverifiedReport(
        reportId: widget.report.id,
        reporterUid: widget.user.uid,
        reason: reasonText.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Laporan berhasil dibatalkan.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Laporan gagal dibatalkan: ${_friendlyError(error)}'),
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _openAdminChat() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ReportChatScreen(report: widget.report, user: widget.user),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canCancel = ReportService.canReporterCancel(
      status: widget.report.status,
      reporterUid: widget.report.reporterUid,
      actorUid: widget.user.uid,
      supporterUids: widget.report.supporterUids,
      upvotesCount: widget.report.upvotesCount,
    );
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: AppSpacing.paddingAllLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Perlu koreksi?',
              style: theme.textTheme.titleMedium?.copyWith(
                color: AppColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              canCancel
                  ? 'Laporan yang belum diverifikasi dapat dibatalkan langsung.'
                  : 'Laporan sudah memiliki pendukung. Hubungi Admin untuk meminta koreksi atau pembatalan.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (canCancel)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _submitting ? null : _cancelReport,
                  icon: _submitting
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.cancel_outlined),
                  label: Text(
                    _submitting ? 'Membatalkan…' : 'Batalkan laporan',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: const BorderSide(color: AppColors.danger),
                  ),
                ),
              ),
            if (!canCancel)
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  onPressed: _openAdminChat,
                  icon: const Icon(Icons.chat_outlined),
                  label: const Text('Hubungi Admin'),
                ),
              )
            else
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _openAdminChat,
                  icon: const Icon(Icons.chat_outlined),
                  label: const Text('Hubungi Admin untuk koreksi'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ReporterFeedbackCard extends StatefulWidget {
  const _ReporterFeedbackCard({
    required this.report,
    required this.user,
    required this.repository,
  });

  final Report report;
  final AppUser user;
  final ReportRepository repository;

  @override
  State<_ReporterFeedbackCard> createState() => _ReporterFeedbackCardState();
}

class _ReporterFeedbackCardState extends State<_ReporterFeedbackCard> {
  final _commentController = TextEditingController();
  late Stream<ReportFeedback?> _feedbackStream;
  int _rating = 0;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _feedbackStream = widget.repository.watchReportFeedback(
      widget.report.id,
      widget.user.uid,
    );
  }

  @override
  void didUpdateWidget(covariant _ReporterFeedbackCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.repository, widget.repository) ||
        oldWidget.report.id != widget.report.id ||
        oldWidget.user.uid != widget.user.uid) {
      _feedbackStream = widget.repository.watchReportFeedback(
        widget.report.id,
        widget.user.uid,
      );
    }
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submitFeedback() async {
    if (_rating == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih rating 1 sampai 5 bintang.')),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      await widget.repository.submitReportFeedback(
        reportId: widget.report.id,
        reporterUid: widget.user.uid,
        rating: _rating,
        comment: _commentController.text.trim(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Penilaian berhasil dikirim. Terima kasih!'),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Umpan balik gagal dikirim: ${_friendlyError(error)}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StreamBuilder<ReportFeedback?>(
      stream: _feedbackStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Card(
            child: Padding(
              padding: AppSpacing.paddingAllLg,
              child: Text('Umpan balik gagal dimuat. Periksa koneksi Anda.'),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Card(
            child: Padding(
              padding: AppSpacing.paddingAllLg,
              child: LinearProgressIndicator(),
            ),
          );
        }

        final feedback = snapshot.data;
        if (feedback != null) {
          return Card(
            child: Padding(
              padding: AppSpacing.paddingAllLg,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Terima kasih atas penilaian Anda',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: AppColors.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _FeedbackStars(rating: feedback.rating),
                  if (feedback.comment.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(feedback.comment, style: theme.textTheme.bodyMedium),
                  ],
                ],
              ),
            ),
          );
        }

        return Card(
          child: Padding(
            padding: AppSpacing.paddingAllLg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Bagaimana hasil perbaikannya?',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Beri rating untuk layanan fasilitas ini. Penilaian hanya dapat dikirim sekali.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: List<Widget>.generate(5, (index) {
                    final value = index + 1;
                    return IconButton(
                      tooltip: '$value bintang',
                      onPressed: _submitting
                          ? null
                          : () => setState(() => _rating = value),
                      icon: Icon(
                        value <= _rating
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        color: AppColors.warning,
                      ),
                    );
                  }),
                ),
                TextField(
                  controller: _commentController,
                  maxLength: 500,
                  maxLines: 3,
                  enabled: !_submitting,
                  decoration: const InputDecoration(
                    labelText: 'Komentar (opsional)',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _submitting ? null : _submitFeedback,
                    child: _submitting
                        ? SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: theme.colorScheme.onPrimary,
                            ),
                          )
                        : const Text('Kirim penilaian'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FeedbackStars extends StatelessWidget {
  const _FeedbackStars({required this.rating});

  final int rating;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List<Widget>.generate(
        5,
        (index) => Icon(
          index < rating ? Icons.star_rounded : Icons.star_outline_rounded,
          color: AppColors.warning,
          size: 20,
        ),
      ),
    );
  }
}

class _TrackingProgress extends StatelessWidget {
  const _TrackingProgress({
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
        ? AppColors.success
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
                    size: 15,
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

class _ReportActivity extends StatelessWidget {
  const _ReportActivity({required this.snapshot});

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
                  color: AppColors.danger,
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
                  for (var index = 0; index < snapshot.data!.length; index++) ...[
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
    final status = ReportStatusBadgeStyle.fromStatus(log.statusBaru);

    final label = isReporterConfirmed
        ? 'Perbaikan Dikonfirmasi Pelapor'
        : isReporterReopened
        ? 'Perbaikan Ditolak Pelapor · Dikerjakan Ulang'
        : status.label;
    final icon = isReporterConfirmed
        ? Icons.verified_rounded
        : isReporterReopened
        ? Icons.replay_rounded
        : status.icon;
    final color = isReporterConfirmed
        ? AppColors.success
        : isReporterReopened
        ? AppColors.warning
        : status.color;

    final roleText = _roleLabel(log.actorRole);
    final actorText = log.actorNama.trim().isNotEmpty
        ? '${log.actorNama.trim()} ($roleText)'
        : roleText;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: color),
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
                  if (log.createdAt != null) _formatDateTime(log.createdAt!),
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

String _friendlyError(Object error) {
  final raw = error.toString().trim();
  for (final prefix in const [
    'Exception: ',
    'Bad state: ',
    'Invalid argument(s): ',
  ]) {
    if (raw.startsWith(prefix)) {
      return raw.substring(prefix.length).trim();
    }
  }
  return raw;
}

String _formatDateTime(DateTime dateTime) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  final local = dateTime.toLocal();
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '${local.day} ${months[local.month - 1]} ${local.year}, $hour:$minute';
}

class _TrackingMessage extends StatelessWidget {
  const _TrackingMessage({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: AppSpacing.paddingAllXl,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: AppColors.muted),
            const SizedBox(height: AppSpacing.md),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
