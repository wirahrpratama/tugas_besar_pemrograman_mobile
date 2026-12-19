import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/report_models.dart';
import '../../../services/report_repository.dart';
import '../../../services/report_service.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_icon_size.dart';
import '../../../theme/app_radius.dart';
import '../../../theme/app_spacing.dart';
import '../../../utils/date_formatting.dart';
import '../../../utils/error_messages.dart';
import '../../../widgets/app_button.dart';

/// Kartu read-only berisi rating dan komentar umpan balik pelapor untuk Admin.
class AdminReportFeedbackBox extends StatefulWidget {
  const AdminReportFeedbackBox({
    super.key,
    required this.report,
    required this.repository,
  });

  final Report report;
  final ReportRepository repository;

  @override
  State<AdminReportFeedbackBox> createState() => _AdminReportFeedbackBoxState();
}

class _AdminReportFeedbackBoxState extends State<AdminReportFeedbackBox> {
  late Stream<ReportFeedback?> _feedbackStream;

  @override
  void initState() {
    super.initState();
    _feedbackStream = widget.repository.watchReportFeedback(
      widget.report.id,
      widget.report.reporterUid,
    );
  }

  @override
  void didUpdateWidget(covariant AdminReportFeedbackBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.report.id != widget.report.id ||
        oldWidget.report.reporterUid != widget.report.reporterUid ||
        !identical(oldWidget.repository, widget.repository)) {
      _feedbackStream = widget.repository.watchReportFeedback(
        widget.report.id,
        widget.report.reporterUid,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StreamBuilder<ReportFeedback?>(
      stream: _feedbackStream,
      builder: (context, snapshot) {
        Widget content;
        if (snapshot.hasError) {
          content = Text(
            'Penilaian gagal dimuat. Periksa koneksi lalu buka tiket lagi.',
            style: theme.textTheme.bodySmall?.copyWith(color: AppColors.danger),
          );
        } else if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          content = const LinearProgressIndicator();
        } else {
          final feedback = snapshot.data;
          if (feedback == null) {
            content = Text(
              'Pelapor belum mengirim penilaian.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.muted,
              ),
            );
          } else {
            content = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ...List<Widget>.generate(
                      5,
                      (index) => Icon(
                        index < feedback.rating
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        color: AppColors.warning,
                        size: AppIconSize.button,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      '${feedback.rating}/5',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: AppColors.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  feedback.comment.isEmpty
                      ? 'Tidak ada komentar.'
                      : feedback.comment,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.ink,
                  ),
                ),
                if (feedback.createdAt case final createdAt?)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Text(
                      'Dikirim ${formatDateTimeShort(createdAt)}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.muted,
                      ),
                    ),
                  ),
              ],
            );
          }
        }

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.surfaceVariant,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Umpan balik Pelapor',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              content,
            ],
          ),
        );
      },
    );
  }
}

/// Tombol aksi Admin untuk memverifikasi, menugaskan teknisi, atau menolak tiket.
class AdminReportActions extends StatefulWidget {
  const AdminReportActions({
    super.key,
    required this.report,
    required this.actorUid,
  });

  final Report report;
  final String actorUid;

  @override
  State<AdminReportActions> createState() => _AdminReportActionsState();
}

class _AdminReportActionsState extends State<AdminReportActions> {
  static const _requestTimeout = Duration(seconds: 30);

  bool _busy = false;

  void _notify(ScaffoldMessengerState messenger, String message) {
    if (!messenger.mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _updateWith({
    required ReportService reportService,
    required ScaffoldMessengerState messenger,
    required ReportStatus status,
    String catatan = '',
    String? teknisiUid,
    String? successMessage,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await reportService
          .updateReportStatus(
            reportId: widget.report.id,
            actorUid: widget.actorUid,
            newStatus: status,
            catatan: catatan,
            assignedTeknisiUid: teknisiUid,
          )
          .timeout(_requestTimeout);
      _notify(
        messenger,
        successMessage ??
            'Status tiket ${widget.report.ticketNumber} diperbarui.',
      );
    } catch (error) {
      _notify(
        messenger,
        friendlyErrorMessage(error, fallback: 'Status tiket gagal diperbarui.'),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reject(BuildContext context) async {
    if (_busy) return;
    final reportService = context.read<ReportService>();
    final messenger = ScaffoldMessenger.of(context);
    final note = await showDialog<String>(
      context: context,
      builder: (_) => const _RejectReportDialog(),
    );
    if (!mounted) return;
    if (note != null && note.isNotEmpty) {
      await _updateWith(
        reportService: reportService,
        messenger: messenger,
        status: ReportStatus.rejected,
        catatan: note,
      );
    }
  }

  Future<void> _assign(BuildContext context, {bool isReassign = false}) async {
    if (_busy) return;
    final repository = context.read<ReportRepository>();
    final reportService = context.read<ReportService>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    List<AppUser> technicians;
    try {
      technicians = await repository.listTeknisi().timeout(_requestTimeout);
    } catch (error) {
      if (mounted) setState(() => _busy = false);
      _notify(
        messenger,
        friendlyErrorMessage(error, fallback: 'Daftar teknisi gagal dimuat.'),
      );
      return;
    }
    if (mounted) setState(() => _busy = false);
    if (!context.mounted) return;

    if (isReassign) {
      final currentUid = widget.report.assignedTeknisiUid?.trim();
      final candidates = technicians
          .where((tech) => tech.uid != currentUid)
          .toList();
      final result = await showDialog<({AppUser teknisi, String reason})>(
        context: context,
        builder: (_) => _ReassignTeknisiDialog(
          currentTeknisiNama: widget.report.assignedTeknisiNama,
          candidates: candidates,
        ),
      );
      if (!mounted || result == null) return;
      await _updateWith(
        reportService: reportService,
        messenger: messenger,
        status: ReportStatus.assigned,
        catatan: result.reason,
        teknisiUid: result.teknisi.uid,
        successMessage:
            'Tugas ${widget.report.ticketNumber} dipindahkan ke ${result.teknisi.nama}.',
      );
      return;
    }

    final selected = await showDialog<AppUser>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Pilih Teknisi'),
        children: technicians.isEmpty
            ? const [
                Padding(
                  padding: EdgeInsets.all(AppSpacing.xl),
                  child: Text('Belum ada akun teknisi.'),
                ),
              ]
            : technicians
                  .map(
                    (technician) => SimpleDialogOption(
                      onPressed: () => Navigator.pop(dialogContext, technician),
                      child: ListTile(
                        leading: const Icon(Icons.engineering_outlined),
                        title: Text(technician.nama),
                        subtitle: Text(technician.email),
                      ),
                    ),
                  )
                  .toList(),
      ),
    );
    if (!mounted || selected == null) return;
    await _updateWith(
      reportService: reportService,
      messenger: messenger,
      status: ReportStatus.assigned,
      teknisiUid: selected.uid,
    );
  }

  bool _canSet(ReportStatus status) => ReportService.canChangeStatus(
    role: UserRole.admin,
    actorUid: widget.actorUid,
    newStatus: status,
    currentAssignedUid: widget.report.assignedTeknisiUid,
  );

  @override
  Widget build(BuildContext context) {
    final status = widget.report.status;
    if (_busy) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    switch (status) {
      case ReportStatus.reported:
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            if (_canSet(ReportStatus.verified))
              AppButton(
                label: 'Verifikasi',
                icon: Icons.verified_outlined,
                fullWidth: false,
                onPressed: () => _updateWith(
                  reportService: context.read<ReportService>(),
                  messenger: ScaffoldMessenger.of(context),
                  status: ReportStatus.verified,
                ),
              ),
            if (_canSet(ReportStatus.rejected))
              AppButton(
                label: 'Tolak',
                variant: AppButtonVariant.outline,
                icon: Icons.close,
                fullWidth: false,
                onPressed: () => _reject(context),
              ),
          ],
        );
      case ReportStatus.verified:
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            if (_canSet(ReportStatus.assigned))
              AppButton(
                label: 'Tugaskan Teknisi',
                icon: Icons.assignment_ind_outlined,
                fullWidth: false,
                onPressed: () => _assign(context),
              ),
            if (_canSet(ReportStatus.rejected))
              AppButton(
                label: 'Tolak',
                variant: AppButtonVariant.outline,
                icon: Icons.close,
                fullWidth: false,
                onPressed: () => _reject(context),
              ),
          ],
        );
      case ReportStatus.assigned:
      case ReportStatus.inProgress:
        if (!_canSet(ReportStatus.assigned)) {
          return const SizedBox.shrink();
        }
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            AppButton(
              label: 'Pindahkan Teknisi',
              variant: AppButtonVariant.outline,
              icon: Icons.swap_horiz_rounded,
              fullWidth: false,
              onPressed: () => _assign(context, isReassign: true),
            ),
          ],
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

class _RejectReportDialog extends StatefulWidget {
  const _RejectReportDialog();

  @override
  State<_RejectReportDialog> createState() => _RejectReportDialogState();
}

class _RejectReportDialogState extends State<_RejectReportDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = _controller.text.trim().isNotEmpty;
    return AlertDialog(
      title: const Text('Tolak laporan'),
      content: SingleChildScrollView(
        child: TextField(
          controller: _controller,
          autofocus: true,
          maxLength: 500,
          maxLines: 3,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Alasan penolakan',
            hintText: 'Tuliskan alasan penolakan',
          ),
        ),
      ),
      actions: [
        AppButton(
          label: 'Batal',
          variant: AppButtonVariant.text,
          fullWidth: false,
          onPressed: () => Navigator.pop(context),
        ),
        AppButton(
          label: 'Tolak',
          variant: AppButtonVariant.danger,
          fullWidth: false,
          onPressed: canSubmit
              ? () => Navigator.pop(context, _controller.text.trim())
              : null,
        ),
      ],
    );
  }
}

class _ReassignTeknisiDialog extends StatefulWidget {
  const _ReassignTeknisiDialog({
    required this.currentTeknisiNama,
    required this.candidates,
  });

  final String? currentTeknisiNama;
  final List<AppUser> candidates;

  @override
  State<_ReassignTeknisiDialog> createState() => _ReassignTeknisiDialogState();
}

class _ReassignTeknisiDialogState extends State<_ReassignTeknisiDialog> {
  final _reasonController = TextEditingController();
  AppUser? _selected;

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currentNama = widget.currentTeknisiNama?.trim();
    final hasCurrent = currentNama != null && currentNama.isNotEmpty;

    return AlertDialog(
      title: const Text('Pindahkan Teknisi'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (hasCurrent) ...[
                Text(
                  'Teknisi saat ini: $currentNama',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              if (widget.candidates.isEmpty)
                Text(
                  'Tidak ada teknisi lain yang tersedia.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.muted,
                  ),
                )
              else ...[
                ...widget.candidates.map((tech) {
                  final selected = _selected?.uid == tech.uid;
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    selected: selected,
                    leading: Icon(
                      selected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                      color: selected
                          ? theme.colorScheme.primary
                          : AppColors.muted,
                    ),
                    title: Text(
                      tech.nama,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      tech.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => setState(() => _selected = tech),
                  );
                }),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _reasonController,
                  maxLength: 250,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Alasan pemindahan (opsional)',
                    hintText: 'Misalnya teknisi sedang padat atau belum merespons',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        AppButton(
          label: 'Batal',
          variant: AppButtonVariant.text,
          fullWidth: false,
          onPressed: () => Navigator.pop(context),
        ),
        AppButton(
          label: 'Pindahkan',
          icon: Icons.swap_horiz_rounded,
          fullWidth: false,
          onPressed: _selected == null
              ? null
              : () => Navigator.pop(context, (
                  teknisi: _selected!,
                  reason: _reasonController.text.trim(),
                )),
        ),
      ],
    );
  }
}
