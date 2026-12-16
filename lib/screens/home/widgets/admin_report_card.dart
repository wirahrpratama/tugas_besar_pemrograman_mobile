import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/report_models.dart';
import '../../../services/report_repository.dart';
import '../../../services/report_service.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_icon_size.dart';
import '../../../theme/app_priority_style.dart';
import '../../../theme/app_radius.dart';
import '../../../theme/app_spacing.dart';
import '../../../utils/date_formatting.dart';
import '../../../utils/error_messages.dart';
import '../../../widgets/app_button.dart';
import '../../tracking/photo_preview_dialog.dart';
import '../../tracking/report_chat_screen.dart';

/// Kartu tiket laporan untuk Admin beserta umpan balik pelapor & aksi verifikasi/penugasan.
class AdminReportCard extends StatelessWidget {
  const AdminReportCard({
    super.key,
    required this.report,
    required this.actorUid,
    required this.user,
  });

  final Report report;
  final String actorUid;
  final AppUser user;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.xs,
        ),
        leading: _PriorityIcon(priority: report.prioritas),
        title: Text(report.ticketNumber),
        subtitle: Text(
          '${report.namaObjek}\n'
          '${report.namaGedung} · ${report.namaRuangan}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        childrenPadding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        children: [
          _StatusAndPriority(report: report),
          if (report.fotoSebelumUrl.trim().isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Foto kerusakan awal',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            ExpandableReportPhoto(
              ref: report.fotoSebelumUrl.trim(),
              title: 'Foto kerusakan awal',
            ),
          ],
          if (report.fotoSesudahUrl != null &&
              report.fotoSesudahUrl!.trim().isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              'Foto hasil perbaikan',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            ExpandableReportPhoto(
              ref: report.fotoSesudahUrl!.trim(),
              title: 'Foto hasil perbaikan',
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Text(report.deskripsi),
          const SizedBox(height: AppSpacing.xs),
          _AdminReporterLine(report: report),
          if (report.status == ReportStatus.resolved &&
              report.confirmedByReporter) ...[
            const SizedBox(height: AppSpacing.md),
            _AdminReportFeedback(
              report: report,
              repository: context.read<ReportRepository>(),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ReportChatScreen(report: report, user: user),
              ),
            ),
            icon: const Icon(Icons.chat_bubble_outline_rounded),
            label: const Text('Chat Pelapor'),
          ),
          const SizedBox(height: AppSpacing.sm),
          _AdminActions(report: report, actorUid: actorUid),
        ],
      ),
    );
  }
}

class _AdminReportFeedback extends StatefulWidget {
  const _AdminReportFeedback({required this.report, required this.repository});

  final Report report;
  final ReportRepository repository;

  @override
  State<_AdminReportFeedback> createState() => _AdminReportFeedbackState();
}

class _AdminReportFeedbackState extends State<_AdminReportFeedback> {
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
  void didUpdateWidget(covariant _AdminReportFeedback oldWidget) {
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

class _StatusAndPriority extends StatelessWidget {
  const _StatusAndPriority({required this.report});

  final Report report;

  @override
  Widget build(BuildContext context) {
    final priorityStyle = AppPriorityStyle.of(report.prioritas);
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        Chip(
          avatar: const Icon(Icons.info_outline, size: AppIconSize.sm),
          label: Text(report.status.label),
        ),
        Chip(
          label: Text(
            'Prioritas: ${report.prioritas}',
            style: TextStyle(
              color: priorityStyle.foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
          backgroundColor: priorityStyle.background,
        ),
        if (report.assignedTeknisiNama != null &&
            report.assignedTeknisiNama!.isNotEmpty)
          Chip(
            avatar: const Icon(
              Icons.engineering_outlined,
              size: AppIconSize.sm,
            ),
            label: Text(report.assignedTeknisiNama!),
          ),
      ],
    );
  }
}

class _AdminActions extends StatefulWidget {
  const _AdminActions({required this.report, required this.actorUid});

  final Report report;
  final String actorUid;

  @override
  State<_AdminActions> createState() => _AdminActionsState();
}

class _AdminActionsState extends State<_AdminActions> {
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

  Future<void> _assign(BuildContext context) async {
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

class _AdminReporterLine extends StatefulWidget {
  const _AdminReporterLine({required this.report});

  final Report report;

  @override
  State<_AdminReporterLine> createState() => _AdminReporterLineState();
}

class _AdminReporterLineState extends State<_AdminReporterLine> {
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
  void didUpdateWidget(covariant _AdminReporterLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    _loadIfNeeded();
  }

  void _loadIfNeeded() {
    final inline = widget.report.reporterName.trim();
    if (inline.isNotEmpty) {
      _resolvedName = inline;
      _loadedReportId = widget.report.id;
      _loadedReporterUid = widget.report.reporterUid;
      return;
    }
    ReportRepository? repo;
    try {
      repo = context.read<ReportRepository>();
    } on ProviderNotFoundException {
      repo = null;
    }
    if (repo == null) return;
    if (identical(repo, _repository) &&
        _loadedReportId == widget.report.id &&
        _loadedReporterUid == widget.report.reporterUid) {
      return;
    }
    final targetId = widget.report.id;
    final targetUid = widget.report.reporterUid;
    _repository = repo;
    _loadedReportId = targetId;
    _loadedReporterUid = targetUid;
    _resolvedName = null;
    _fetchReporterName(repo, widget.report, targetId, targetUid);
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

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final inline = report.reporterName.trim();
    final resolved = inline.isNotEmpty ? inline : (_resolvedName ?? '').trim();
    final label = resolved.isNotEmpty
        ? 'Pelapor: $resolved'
        : 'Pelapor (${report.reporterSubRole})';
    return Text(
      '$label · ${report.upvotesCount} upvote',
      style: Theme.of(context).textTheme.bodySmall,
    );
  }
}

class _PriorityIcon extends StatelessWidget {
  const _PriorityIcon({required this.priority});

  final String priority;

  @override
  Widget build(BuildContext context) {
    final style = AppPriorityStyle.of(priority);
    return CircleAvatar(
      backgroundColor: style.background,
      foregroundColor: style.foreground,
      child: Text(
        priority.isNotEmpty ? priority.substring(0, 1).toUpperCase() : '-',
      ),
    );
  }
}
