import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/report_models.dart';
import '../../../services/report_repository.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_icon_size.dart';
import '../../../theme/app_radius.dart';
import '../../../theme/app_spacing.dart';
import '../../../utils/date_formatting.dart';
import 'pelapor_active_reports.dart';
import 'pelapor_header_strip.dart';

/// Konten tab Riwayat untuk peran Pelapor.
class PelaporHistoryTab extends StatelessWidget {
  const PelaporHistoryTab({
    super.key,
    required this.userUid,
    required this.reportsStream,
    required this.searchController,
    required this.searchQuery,
    required this.hasPriorityFilter,
    required this.statusFilter,
    required this.dateRange,
    required this.filterReports,
    required this.onSearchChanged,
    required this.onClearFilters,
    required this.onOpenPriorityFilter,
    required this.onStatusFilterChanged,
    required this.onSelectDateRange,
    required this.onClearDateRange,
    required this.onInspectReport,
    required this.onOpenChat,
  });

  final String userUid;
  final Stream<List<Report>> reportsStream;
  final TextEditingController searchController;
  final String searchQuery;
  final bool hasPriorityFilter;
  final ReportStatus? statusFilter;
  final DateTimeRange? dateRange;
  final List<Report> Function(List<Report> reports) filterReports;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearFilters;
  final VoidCallback onOpenPriorityFilter;
  final ValueChanged<ReportStatus?> onStatusFilterChanged;
  final VoidCallback onSelectDateRange;
  final VoidCallback onClearDateRange;
  final ValueChanged<Report> onInspectReport;
  final ValueChanged<Report> onOpenChat;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Report>>(
      stream: reportsStream,
      builder: (context, snapshot) {
        final theme = Theme.of(context);
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: AppSpacing.paddingAllXl,
              child: Text(
                'Riwayat laporan gagal dimuat. Periksa koneksi lalu coba lagi.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.danger,
                ),
              ),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final reports = List<Report>.of(snapshot.data ?? const <Report>[])
          ..sort((a, b) {
            final dateA = a.createdAt ?? a.updatedAt;
            final dateB = b.createdAt ?? b.updatedAt;
            if (dateA == null) return dateB == null ? 0 : 1;
            if (dateB == null) return -1;
            return dateB.compareTo(dateA);
          });

        final filteredReports = filterReports(reports);
        return Column(
          children: [
            _HistoryFiltersHeader(
              searchController: searchController,
              searchQuery: searchQuery,
              hasPriorityFilter: hasPriorityFilter,
              statusFilter: statusFilter,
              dateRange: dateRange,
              onSearchChanged: onSearchChanged,
              onClearFilters: onClearFilters,
              onOpenPriorityFilter: onOpenPriorityFilter,
              onStatusFilterChanged: onStatusFilterChanged,
              onSelectDateRange: onSelectDateRange,
              onClearDateRange: onClearDateRange,
            ),
            Expanded(
              child: reports.isEmpty
                  ? const _HistoryEmptyState(
                      title: 'Belum ada laporan',
                      message: 'Laporan yang Anda kirim akan muncul di sini.',
                    )
                  : filteredReports.isEmpty
                  ? const _HistoryEmptyState(
                      title: 'Laporan tidak ditemukan',
                      message:
                          'Coba ubah kata kunci, status, tanggal, atau prioritas.',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.sm,
                        AppSpacing.lg,
                        AppSpacing.lg,
                      ),
                      itemCount: filteredReports.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.sm),
                      itemBuilder: (context, index) {
                        final report = filteredReports[index];
                        return _PelaporHistoryListItem(
                          key: ValueKey(report.id),
                          report: report,
                          userUid: userUid,
                          onInspectReport: onInspectReport,
                          onOpenChat: onOpenChat,
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _PelaporHistoryListItem extends StatefulWidget {
  const _PelaporHistoryListItem({
    super.key,
    required this.report,
    required this.userUid,
    required this.onInspectReport,
    required this.onOpenChat,
  });

  final Report report;
  final String userUid;
  final ValueChanged<Report> onInspectReport;
  final ValueChanged<Report> onOpenChat;

  @override
  State<_PelaporHistoryListItem> createState() =>
      _PelaporHistoryListItemState();
}

class _PelaporHistoryListItemState extends State<_PelaporHistoryListItem> {
  ReportRepository? _repo;
  Stream<int>? _unreadStream;

  void _syncStream({bool force = false}) {
    ReportRepository? repo;
    try {
      repo = context.read<ReportRepository?>();
    } catch (_) {
      repo = null;
    }
    if (!force && identical(repo, _repo)) return;
    _repo = repo;
    _unreadStream = repo?.watchUnreadChatCount(
      widget.report.id,
      widget.userUid,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncStream();
  }

  @override
  void didUpdateWidget(covariant _PelaporHistoryListItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.report.id != widget.report.id ||
        oldWidget.userUid != widget.userUid) {
      _syncStream(force: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<int>(
      stream: _unreadStream,
      initialData: 0,
      builder: (context, unreadSnapshot) => PelaporHistoryCard(
        report: widget.report,
        unreadCount: unreadSnapshot.data ?? 0,
        unreadError: unreadSnapshot.hasError,
        onTap: () => widget.onInspectReport(widget.report),
        onChat: () => widget.onOpenChat(widget.report),
      ),
    );
  }
}

class _HistoryFiltersHeader extends StatelessWidget {
  const _HistoryFiltersHeader({
    required this.searchController,
    required this.searchQuery,
    required this.hasPriorityFilter,
    required this.statusFilter,
    required this.dateRange,
    required this.onSearchChanged,
    required this.onClearFilters,
    required this.onOpenPriorityFilter,
    required this.onStatusFilterChanged,
    required this.onSelectDateRange,
    required this.onClearDateRange,
  });

  final TextEditingController searchController;
  final String searchQuery;
  final bool hasPriorityFilter;
  final ReportStatus? statusFilter;
  final DateTimeRange? dateRange;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearFilters;
  final VoidCallback onOpenPriorityFilter;
  final ValueChanged<ReportStatus?> onStatusFilterChanged;
  final VoidCallback onSelectDateRange;
  final VoidCallback onClearDateRange;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: PelaporSearchBar(
            controller: searchController,
            query: searchQuery,
            hasPriorityFilter: hasPriorityFilter,
            onChanged: onSearchChanged,
            onClear: onClearFilters,
            onFilterTap: onOpenPriorityFilter,
          ),
        ),
        Builder(
          builder: (context) {
            final scale = MediaQuery.textScalerOf(
              context,
            ).scale(1.0).clamp(1.0, 2.0);
            return SizedBox(
              height: 48 * scale,
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                scrollDirection: Axis.horizontal,
                children: [
                  ChoiceChip(
                    key: const ValueKey('history-filter-all'),
                    label: const Text('Semua status'),
                    selected: statusFilter == null,
                    onSelected: (_) => onStatusFilterChanged(null),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  for (final status in ReportStatus.values) ...[
                    ChoiceChip(
                      key: ValueKey('history-filter-${status.name}'),
                      label: Text(
                        ReportStatusBadgeStyle.fromStatus(status).label,
                      ),
                      selected: statusFilter == status,
                      onSelected: (_) => onStatusFilterChanged(status),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                  ],
                ],
              ),
            );
          },
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.xs,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: Row(
            children: [
              Flexible(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: onSelectDateRange,
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: Text(
                    dateRange == null
                        ? 'Rentang tanggal'
                        : '${formatDateMedium(dateRange!.start)}'
                              ' - '
                              '${formatDateMedium(dateRange!.end)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (dateRange != null) ...[
                const SizedBox(width: AppSpacing.xs),
                IconButton(
                  tooltip: 'Hapus filter tanggal',
                  onPressed: onClearDateRange,
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _HistoryEmptyState extends StatelessWidget {
  const _HistoryEmptyState({required this.title, required this.message});

  final String title;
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
            const Icon(
              Icons.history_rounded,
              size: AppIconSize.xl,
              color: AppColors.primary,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PelaporHistoryCard extends StatelessWidget {
  const PelaporHistoryCard({
    super.key,
    required this.report,
    required this.unreadCount,
    required this.unreadError,
    required this.onTap,
    required this.onChat,
  });

  final Report report;
  final int unreadCount;
  final bool unreadError;
  final VoidCallback onTap;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusStyle = ReportStatusBadgeStyle.fromStatus(report.status);
    final title = report.namaObjek.isEmpty
        ? 'Laporan Fasilitas'
        : report.namaObjek;
    final ticketNumber = report.ticketNumber.isEmpty
        ? report.id
        : report.ticketNumber;

    return Card(
      child: Padding(
        padding: AppSpacing.paddingAllLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(AppRadius.xl),
              child: _HistoryCardBody(
                report: report,
                title: title,
                ticketNumber: ticketNumber,
                statusStyle: statusStyle,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            if (unreadError)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Text(
                  'Status pesan baru tidak tersedia.',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.danger,
                  ),
                ),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: onChat,
                icon: const Icon(Icons.chat_bubble_outline_rounded),
                label: Text(
                  unreadCount > 0
                      ? 'Chat Admin · $unreadCount baru'
                      : 'Chat Admin',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryCardBody extends StatelessWidget {
  const _HistoryCardBody({
    required this.report,
    required this.title,
    required this.ticketNumber,
    required this.statusStyle,
  });

  final Report report;
  final String title;
  final String ticketNumber;
  final ReportStatusBadgeStyle statusStyle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: statusStyle.bgColor,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: Text(
                  statusStyle.label,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: statusStyle.color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '#$ticketNumber',
          style: theme.textTheme.labelSmall?.copyWith(color: AppColors.muted),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            const Icon(
              Icons.location_on_outlined,
              size: AppIconSize.sm,
              color: AppColors.primary,
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                '${report.namaRuangan}, ${report.namaGedung}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.ink,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        if (report.deskripsi.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            report.deskripsi,
            style: theme.textTheme.bodySmall?.copyWith(color: AppColors.muted),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Prioritas ${report.prioritas} • Target SLA ${report.targetSlaJam} jam',
          style: theme.textTheme.labelSmall?.copyWith(
            color: AppColors.primaryDark,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
