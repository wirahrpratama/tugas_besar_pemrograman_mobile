import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/report_models.dart';
import '../../services/report_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_icon_size.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_top_bar.dart';
import 'widgets/tracking_action_cards.dart';
import 'widgets/tracking_progress_section.dart';
import 'widgets/tracking_summary_card.dart';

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

  void _syncStreams({bool force = false}) {
    final repo = context.read<ReportRepository>();
    final id = widget.report?.id ?? widget.reportId!;
    if (force || !identical(repo, _repository) || id != _reportId) {
      _repository = repo;
      _reportId = id;
      _reportStream = repo.watchReport(id);
      _logsStream = repo.watchLogs(id);
    }
  }

  void _retryStreams() {
    setState(() => _syncStreams(force: true));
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
            const AppBackHeader(),
            Expanded(
              child: StreamBuilder<Report?>(
                stream: _reportStream,
                initialData: widget.report,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return _TrackingMessage(
                      icon: Icons.cloud_off_rounded,
                      message:
                          'Status laporan gagal dimuat. Periksa koneksi lalu coba lagi.',
                      onRetry: _retryStreams,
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

                  return _TrackingReportBody(
                    currentReport: currentReport,
                    user: widget.user,
                    repository: repository,
                    logsStream: _logsStream,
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

class _TrackingReportBody extends StatelessWidget {
  const _TrackingReportBody({
    required this.currentReport,
    required this.user,
    required this.repository,
    required this.logsStream,
  });

  final Report currentReport;
  final AppUser user;
  final ReportRepository repository;
  final Stream<List<ReportLog>>? logsStream;

  @override
  Widget build(BuildContext context) {
    final isOriginalReporter = currentReport.reporterUid == user.uid;
    final showsCancellationCard =
        currentReport.status == ReportStatus.reported && isOriginalReporter;
    final canAccessChat =
        user.role == UserRole.admin ||
        isOriginalReporter ||
        currentReport.supporterUids.contains(user.uid);

    return StreamBuilder<List<ReportLog>>(
      stream: logsStream,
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
            TrackingSummaryCard(report: currentReport),
            const SizedBox(height: AppSpacing.md),
            if (showsCancellationCard) ...[
              ReporterCancellationCard(report: currentReport, user: user),
              const SizedBox(height: AppSpacing.md),
            ],
            if (currentReport.status == ReportStatus.resolved &&
                !currentReport.confirmedByReporter &&
                isOriginalReporter) ...[
              ResolutionConfirmationCard(report: currentReport, user: user),
              const SizedBox(height: AppSpacing.md),
            ],
            if (currentReport.status == ReportStatus.resolved &&
                currentReport.confirmedByReporter &&
                isOriginalReporter) ...[
              ReporterFeedbackCard(
                report: currentReport,
                user: user,
                repository: repository,
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            if (canAccessChat && !showsCancellationCard) ...[
              ReportConversationCard(report: currentReport, user: user),
              const SizedBox(height: AppSpacing.md),
            ],
            TrackingProgress(
              status: currentReport.status,
              confirmedByReporter: currentReport.confirmedByReporter,
              wasVerifiedBeforeReject: wasVerifiedBeforeReject,
            ),
            const SizedBox(height: AppSpacing.md),
            ReportActivity(snapshot: logsSnapshot),
          ],
        );
      },
    );
  }
}

class _TrackingMessage extends StatelessWidget {
  const _TrackingMessage({
    required this.icon,
    required this.message,
    this.onRetry,
  });

  final IconData icon;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: AppSpacing.paddingAllXl,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: AppIconSize.medium, color: AppColors.muted),
            const SizedBox(height: AppSpacing.md),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.muted,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: AppSpacing.lg),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: AppIconSize.md),
                label: const Text('Coba lagi'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
