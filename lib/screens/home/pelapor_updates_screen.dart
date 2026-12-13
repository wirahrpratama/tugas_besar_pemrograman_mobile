import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/report_models.dart';
import '../../services/report_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_icon_size.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../utils/date_formatting.dart';
import '../../widgets/app_top_bar.dart';
import 'widgets/pelapor_active_reports.dart';
import '../tracking/report_chat_screen.dart';
import '../tracking/report_tracking_screen.dart';

class PelaporUpdatesScreen extends StatefulWidget {
  const PelaporUpdatesScreen({super.key, required this.user});

  final AppUser user;

  @override
  State<PelaporUpdatesScreen> createState() => _PelaporUpdatesScreenState();
}

class _PelaporUpdatesScreenState extends State<PelaporUpdatesScreen> {
  ReportRepository? _repository;
  Stream<List<Report>>? _reportsStream;

  void _syncStream({bool force = false}) {
    final repo = context.read<ReportRepository>();
    if (!force && identical(repo, _repository) && _reportsStream != null) {
      return;
    }
    _repository = repo;
    _reportsStream = repo.watchReportsForReporter(widget.user.uid);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncStream();
  }

  void _retryStream() {
    setState(() => _syncStream(force: true));
  }

  @override
  void didUpdateWidget(covariant PelaporUpdatesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user.uid != widget.user.uid) {
      _syncStream(force: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repository = _repository!;
    final user = widget.user;
    return Scaffold(
      backgroundColor: AppColors.surfaceVariant,
      appBar: AppTopBar(
        title: 'Pusat Pembaruan',
        profileUid: user.uid,
        userName: user.nama,
        photoUrl: user.photoUrl,
      ),
      body: SafeArea(
        child: Column(
          children: [
            const AppBackHeader(),
            Expanded(
              child: StreamBuilder<List<Report>>(
                stream: _reportsStream,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return _UpdatesState(
                      icon: Icons.cloud_off_outlined,
                      message:
                          'Pembaruan gagal dimuat. Periksa koneksi lalu coba lagi.',
                      onRetry: _retryStream,
                    );
                  }
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final reports =
                      List<Report>.of(snapshot.data ?? const <Report>[])
                        ..sort((a, b) {
                          final dateA = a.updatedAt ?? a.createdAt;
                          final dateB = b.updatedAt ?? b.createdAt;
                          if (dateA == null) return dateB == null ? 0 : 1;
                          if (dateB == null) return -1;
                          return dateB.compareTo(dateA);
                        });

                  if (reports.isEmpty) {
                    return const _UpdatesState(
                      icon: Icons.notifications_none_rounded,
                      message:
                          'Pembaruan status laporan dan pesan Admin akan muncul di sini.',
                    );
                  }

                  return ListView.separated(
                    padding: AppSpacing.paddingAllLg,
                    itemCount: reports.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (context, index) => _UpdateCard(
                      key: ValueKey(reports[index].id),
                      report: reports[index],
                      user: user,
                      repository: repository,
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

class _UpdateCard extends StatefulWidget {
  const _UpdateCard({
    super.key,
    required this.report,
    required this.user,
    required this.repository,
  });

  final Report report;
  final AppUser user;
  final ReportRepository repository;

  @override
  State<_UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends State<_UpdateCard> {
  late Stream<ReportLog?> _latestLogStream;
  late Stream<int> _unreadStream;

  @override
  void initState() {
    super.initState();
    _initStreams();
  }

  void _initStreams() {
    _latestLogStream = widget.repository.watchLatestLog(widget.report.id);
    _unreadStream = widget.repository.watchUnreadChatCount(
      widget.report.id,
      widget.user.uid,
    );
  }

  @override
  void didUpdateWidget(covariant _UpdateCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.report.id != widget.report.id ||
        oldWidget.user.uid != widget.user.uid ||
        !identical(oldWidget.repository, widget.repository)) {
      _initStreams();
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final user = widget.user;

    return Card(
      child: Padding(
        padding: AppSpacing.paddingAllLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _UpdateCardHeader(report: report),
            const SizedBox(height: AppSpacing.sm),
            _UpdateLatestLogBox(latestLogStream: _latestLogStream),
            const SizedBox(height: AppSpacing.sm),
            _UpdateCardActions(
              report: report,
              user: user,
              unreadStream: _unreadStream,
            ),
          ],
        ),
      ),
    );
  }
}

class _UpdateCardHeader extends StatelessWidget {
  const _UpdateCardHeader({required this.report});

  final Report report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = ReportStatusBadgeStyle.fromStatus(report.status);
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
                report.namaObjek.isEmpty
                    ? 'Laporan Fasilitas'
                    : report.namaObjek,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: status.bgColor,
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Text(
                status.label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: status.color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '#$ticketNumber · ${report.namaRuangan}, ${report.namaGedung}',
          style: theme.textTheme.bodySmall?.copyWith(color: AppColors.muted),
        ),
        if ((report.updatedAt ?? report.createdAt) case final updatedAt?)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              'Diperbarui ${formatDateTimeShort(updatedAt)}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppColors.muted,
              ),
            ),
          ),
      ],
    );
  }
}

class _UpdateLatestLogBox extends StatelessWidget {
  const _UpdateLatestLogBox({required this.latestLogStream});

  final Stream<ReportLog?> latestLogStream;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StreamBuilder<ReportLog?>(
      stream: latestLogStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text(
            'Aktivitas terakhir gagal dimuat.',
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.danger,
            ),
          );
        }
        final log = snapshot.data;
        if (log == null) return const SizedBox.shrink();
        final activityStatus = ReportStatusBadgeStyle.fromStatus(
          log.statusBaru,
        );
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.sm),
          decoration: BoxDecoration(
            color: AppColors.surfaceVariant,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    activityStatus.icon,
                    size: AppIconSize.sm,
                    color: activityStatus.color,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      'Aktivitas: ${activityStatus.label} · ${log.actorRole.name}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: activityStatus.color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              if (log.catatan.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  log.catatan,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.ink,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _UpdateCardActions extends StatelessWidget {
  const _UpdateCardActions({
    required this.report,
    required this.user,
    required this.unreadStream,
  });

  final Report report;
  final AppUser user;
  final Stream<int> unreadStream;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<int>(
      stream: unreadStream,
      initialData: 0,
      builder: (context, snapshot) {
        final unreadCount = snapshot.data ?? 0;
        return Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        ReportTrackingScreen(report: report, user: user),
                  ),
                ),
                icon: const Icon(Icons.track_changes_rounded),
                label: const Text('Lihat tracking'),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        ReportChatScreen(report: report, user: user),
                  ),
                ),
                icon: const Icon(Icons.chat_bubble_outline_rounded),
                label: Text(
                  unreadCount > 0 ? 'Chat · $unreadCount baru' : 'Chat Admin',
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _UpdatesState extends StatelessWidget {
  const _UpdatesState({
    required this.icon,
    required this.message,
    this.onRetry,
  });

  final IconData icon;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: AppSpacing.paddingAllXl,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: AppIconSize.medium, color: AppColors.primary),
            const SizedBox(height: AppSpacing.md),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.muted),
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
