import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/report_models.dart';
import '../../services/report_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_icon_size.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_top_bar.dart';
import '../home/widgets/admin_report_actions.dart';
import 'widgets/tracking_action_cards.dart';
import 'widgets/tracking_progress_section.dart';
import 'widgets/tracking_role_cards.dart';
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
  static const _locationTimeout = Duration(seconds: 15);

  ReportRepository? _repository;
  String? _reportId;
  UserRole? _syncedRole;
  Stream<Report?>? _reportStream;
  Stream<List<ReportLog>>? _logsStream;
  ReportRepository? _locationRepo;
  String? _loadedLocationId;
  Future<CampusLocation?>? _locationFuture;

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
    final role = widget.user.role;
    if (force ||
        !identical(repo, _repository) ||
        id != _reportId ||
        role != _syncedRole) {
      _repository = repo;
      _reportId = id;
      _syncedRole = role;
      _reportStream = repo.watchReport(id);
      // firestore.rules hanya mengizinkan admin, pelapor, dan pendukung membaca logs.
      _logsStream = role == UserRole.teknisi ? null : repo.watchLogs(id);
    }
  }

  Future<CampusLocation?> _ensureLocationFuture(
    ReportRepository repo,
    String locationId,
  ) {
    final normalized = locationId.trim();
    if (normalized.isEmpty) {
      return Future<CampusLocation?>.value(null);
    }
    if (_locationFuture != null &&
        identical(repo, _locationRepo) &&
        _loadedLocationId == normalized) {
      return _locationFuture!;
    }
    _locationRepo = repo;
    _loadedLocationId = normalized;
    _locationFuture = _loadLocationSafely(repo, normalized);
    return _locationFuture!;
  }

  Future<CampusLocation?> _loadLocationSafely(
    ReportRepository repo,
    String locationId,
  ) async {
    try {
      return await repo.getLocationById(locationId).timeout(_locationTimeout);
    } catch (_) {
      return null;
    }
  }

  void _retryStreams() {
    setState(() {
      _loadedLocationId = null;
      _locationFuture = null;
      _syncStreams(force: true);
    });
  }

  String _titleForRole(UserRole role) => switch (role) {
    UserRole.admin => 'Detail Tiket',
    UserRole.teknisi => 'Detail Tugas',
    UserRole.pelapor => 'Tracking Laporan',
  };

  @override
  Widget build(BuildContext context) {
    final repository = _repository!;

    return Scaffold(
      backgroundColor: AppColors.surfaceVariant,
      appBar: AppTopBar(
        title: _titleForRole(widget.user.role),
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

                  return FutureBuilder<CampusLocation?>(
                    future: _ensureLocationFuture(
                      repository,
                      currentReport.locationId,
                    ),
                    builder: (context, locationSnapshot) => _TrackingReportBody(
                      currentReport: currentReport,
                      user: widget.user,
                      repository: repository,
                      logsStream: _logsStream,
                      location: locationSnapshot.data,
                    ),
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
    required this.location,
  });

  final Report currentReport;
  final AppUser user;
  final ReportRepository repository;
  final Stream<List<ReportLog>>? logsStream;
  final CampusLocation? location;

  @override
  Widget build(BuildContext context) {
    if (user.role == UserRole.teknisi) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          TrackingSummaryCard(
            report: currentReport,
            viewerRole: UserRole.teknisi,
            location: location,
          ),
          const SizedBox(height: AppSpacing.md),
          TechnicianTaskNoteCard(report: currentReport),
          const SizedBox(height: AppSpacing.md),
          TrackingProgress(
            status: currentReport.status,
            confirmedByReporter: currentReport.confirmedByReporter,
            wasVerifiedBeforeReject: false,
          ),
        ],
      );
    }

    final isAdmin = user.role == UserRole.admin;
    final isOriginalReporter = currentReport.reporterUid == user.uid;
    final showsCancellationCard =
        !isAdmin &&
        currentReport.status == ReportStatus.reported &&
        isOriginalReporter;
    final canAccessChat =
        isAdmin ||
        isOriginalReporter ||
        currentReport.supporterUids.contains(user.uid);
    final showsAdminActions =
        isAdmin &&
        (currentReport.status == ReportStatus.reported ||
            currentReport.status == ReportStatus.verified ||
            currentReport.status == ReportStatus.assigned ||
            currentReport.status == ReportStatus.inProgress);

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

        if (isAdmin) {
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              TrackingSummaryCard(
                report: currentReport,
                viewerRole: UserRole.admin,
                location: location,
              ),
              const SizedBox(height: AppSpacing.md),
              ReportConversationCard(report: currentReport, user: user),
              const SizedBox(height: AppSpacing.md),
              if (showsAdminActions) ...[
                AdminReportActionsCard(
                  report: currentReport,
                  actorUid: user.uid,
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              AdminTicketInfoCard(
                report: currentReport,
                repository: repository,
              ),
              const SizedBox(height: AppSpacing.md),
              if (currentReport.status == ReportStatus.resolved &&
                  currentReport.confirmedByReporter) ...[
                Card(
                  child: Padding(
                    padding: AppSpacing.paddingAllLg,
                    child: AdminReportFeedbackBox(
                      report: currentReport,
                      repository: repository,
                    ),
                  ),
                ),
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
        }

        return ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            TrackingSummaryCard(
              report: currentReport,
              viewerRole: UserRole.pelapor,
              location: location,
            ),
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
