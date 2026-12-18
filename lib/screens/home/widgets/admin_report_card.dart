import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/report_models.dart';
import '../../../services/report_repository.dart';
import '../../../theme/app_icon_size.dart';
import '../../../theme/app_priority_style.dart';
import '../../../theme/app_spacing.dart';
import '../../../widgets/report_location_box.dart';
import '../../tracking/photo_preview_dialog.dart';
import '../../tracking/report_chat_screen.dart';
import '../../tracking/report_tracking_screen.dart';
import 'admin_report_actions.dart';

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
          const SizedBox(height: AppSpacing.sm),
          ReportLocationBox(
            namaGedung: report.namaGedung,
            namaRuangan: report.namaRuangan,
            kodeRuangan: report.kodeRuangan,
            compact: true,
          ),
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
            AdminReportFeedbackBox(
              report: report,
              repository: context.read<ReportRepository>(),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              FilledButton.tonalIcon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        ReportTrackingScreen(report: report, user: user),
                  ),
                ),
                icon: const Icon(Icons.description_outlined),
                label: const Text('Detail Tiket'),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        ReportChatScreen(report: report, user: user),
                  ),
                ),
                icon: const Icon(Icons.chat_bubble_outline_rounded),
                label: const Text('Chat Pelapor'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          AdminReportActions(report: report, actorUid: actorUid),
        ],
      ),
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
