import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/report_models.dart';
import '../../services/report_repository.dart';
import '../../theme/app_colors.dart';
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
            const AppBackHeader(),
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
                          TrackingSummaryCard(report: currentReport),
                          const SizedBox(height: AppSpacing.md),
                          if (showsCancellationCard) ...[
                            ReporterCancellationCard(
                              report: currentReport,
                              user: widget.user,
                            ),
                            const SizedBox(height: AppSpacing.md),
                          ],
                          if (currentReport.status == ReportStatus.resolved &&
                              !currentReport.confirmedByReporter &&
                              isOriginalReporter) ...[
                            ResolutionConfirmationCard(
                              report: currentReport,
                              user: widget.user,
                            ),
                            const SizedBox(height: AppSpacing.md),
                          ],
                          if (currentReport.status == ReportStatus.resolved &&
                              currentReport.confirmedByReporter &&
                              isOriginalReporter) ...[
                            ReporterFeedbackCard(
                              report: currentReport,
                              user: widget.user,
                              repository: repository,
                            ),
                            const SizedBox(height: AppSpacing.md),
                          ],
                          if (canAccessChat && !showsCancellationCard) ...[
                            ReportConversationCard(
                              report: currentReport,
                              user: widget.user,
                            ),
                            const SizedBox(height: AppSpacing.md),
                          ],
                          TrackingProgress(
                            status: currentReport.status,
                            confirmedByReporter:
                                currentReport.confirmedByReporter,
                            wasVerifiedBeforeReject: wasVerifiedBeforeReject,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          ReportActivity(snapshot: logsSnapshot),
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
