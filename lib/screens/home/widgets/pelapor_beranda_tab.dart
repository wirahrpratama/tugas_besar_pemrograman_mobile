import 'package:flutter/material.dart';

import '../../../models/report_models.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_icon_size.dart';
import '../../../theme/app_radius.dart';
import '../../../theme/app_spacing.dart';
import '../../../widgets/section_header.dart';
import 'pelapor_active_reports.dart';
import 'pelapor_category_grid.dart';
import 'pelapor_header_strip.dart';
import 'pelapor_hero_carousel.dart';
import 'pelapor_trust_strip.dart';

/// Konten tab Beranda untuk peran Pelapor.
class PelaporBerandaTab extends StatelessWidget {
  const PelaporBerandaTab({
    super.key,
    required this.categoriesStream,
    required this.reportsStream,
    required this.searchController,
    required this.heroController,
    required this.heroPage,
    required this.searchQuery,
    required this.priorityFilter,
    required this.queuedReportsCount,
    required this.flushingQueue,
    required this.filterCategories,
    required this.filterReports,
    required this.onSearchChanged,
    required this.onClearFilters,
    required this.onOpenPriorityFilter,
    required this.onFlushQueue,
    required this.onHeroPageChanged,
    required this.onScanQr,
    required this.onSelectRoom,
    required this.onViewHistory,
    required this.onShowAllCategories,
    required this.onCategoryTap,
    required this.onInspectReport,
    required this.onShowProcessGuide,
  });

  final Stream<List<FacilityCategory>>? categoriesStream;
  final Stream<List<Report>> reportsStream;
  final TextEditingController searchController;
  final PageController heroController;
  final int heroPage;
  final String searchQuery;
  final String? priorityFilter;
  final int queuedReportsCount;
  final bool flushingQueue;
  final List<FacilityCategoryData> Function(List<FacilityCategoryData>)
  filterCategories;
  final List<Report> Function(List<Report>) filterReports;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearFilters;
  final VoidCallback onOpenPriorityFilter;
  final VoidCallback onFlushQueue;
  final ValueChanged<int> onHeroPageChanged;
  final VoidCallback onScanQr;
  final VoidCallback onSelectRoom;
  final VoidCallback onViewHistory;
  final ValueChanged<List<FacilityCategoryData>> onShowAllCategories;
  final ValueChanged<FacilityCategoryData> onCategoryTap;
  final ValueChanged<Report> onInspectReport;
  final VoidCallback onShowProcessGuide;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<FacilityCategory>>(
      stream: categoriesStream,
      builder: (context, snapshot) {
        final categories = categoriesStream == null
            ? facilityCategories
            : snapshot.data?.map(FacilityCategoryData.fromCategory).toList() ??
                  const <FacilityCategoryData>[];
        final filteredCategories = filterCategories(categories);

        return StreamBuilder<List<Report>>(
          stream: reportsStream,
          builder: (context, reportSnapshot) => _BerandaScrollContent(
            categoriesStream: categoriesStream,
            categorySnapshot: snapshot,
            reportSnapshot: reportSnapshot,
            categories: categories,
            filteredCategories: filteredCategories,
            searchController: searchController,
            heroController: heroController,
            heroPage: heroPage,
            searchQuery: searchQuery,
            priorityFilter: priorityFilter,
            queuedReportsCount: queuedReportsCount,
            flushingQueue: flushingQueue,
            filterReports: filterReports,
            onSearchChanged: onSearchChanged,
            onClearFilters: onClearFilters,
            onOpenPriorityFilter: onOpenPriorityFilter,
            onFlushQueue: onFlushQueue,
            onHeroPageChanged: onHeroPageChanged,
            onScanQr: onScanQr,
            onSelectRoom: onSelectRoom,
            onViewHistory: onViewHistory,
            onShowAllCategories: onShowAllCategories,
            onCategoryTap: onCategoryTap,
            onInspectReport: onInspectReport,
            onShowProcessGuide: onShowProcessGuide,
          ),
        );
      },
    );
  }
}

class _BerandaScrollContent extends StatelessWidget {
  const _BerandaScrollContent({
    required this.categoriesStream,
    required this.categorySnapshot,
    required this.reportSnapshot,
    required this.categories,
    required this.filteredCategories,
    required this.searchController,
    required this.heroController,
    required this.heroPage,
    required this.searchQuery,
    required this.priorityFilter,
    required this.queuedReportsCount,
    required this.flushingQueue,
    required this.filterReports,
    required this.onSearchChanged,
    required this.onClearFilters,
    required this.onOpenPriorityFilter,
    required this.onFlushQueue,
    required this.onHeroPageChanged,
    required this.onScanQr,
    required this.onSelectRoom,
    required this.onViewHistory,
    required this.onShowAllCategories,
    required this.onCategoryTap,
    required this.onInspectReport,
    required this.onShowProcessGuide,
  });

  final Stream<List<FacilityCategory>>? categoriesStream;
  final AsyncSnapshot<List<FacilityCategory>> categorySnapshot;
  final AsyncSnapshot<List<Report>> reportSnapshot;
  final List<FacilityCategoryData> categories;
  final List<FacilityCategoryData> filteredCategories;
  final TextEditingController searchController;
  final PageController heroController;
  final int heroPage;
  final String searchQuery;
  final String? priorityFilter;
  final int queuedReportsCount;
  final bool flushingQueue;
  final List<Report> Function(List<Report>) filterReports;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearFilters;
  final VoidCallback onOpenPriorityFilter;
  final VoidCallback onFlushQueue;
  final ValueChanged<int> onHeroPageChanged;
  final VoidCallback onScanQr;
  final VoidCallback onSelectRoom;
  final VoidCallback onViewHistory;
  final ValueChanged<List<FacilityCategoryData>> onShowAllCategories;
  final ValueChanged<FacilityCategoryData> onCategoryTap;
  final ValueChanged<Report> onInspectReport;
  final VoidCallback onShowProcessGuide;

  @override
  Widget build(BuildContext context) {
    final isLoading =
        reportSnapshot.connectionState == ConnectionState.waiting &&
        !reportSnapshot.hasData;
    final reports = reportSnapshot.data ?? const <Report>[];
    final activeReports = reports.where((r) {
      return r.status != ReportStatus.resolved &&
          r.status != ReportStatus.rejected &&
          r.status != ReportStatus.cancelled;
    }).toList();
    final filteredActiveReports = filterReports(activeReports);
    final hasActiveFilter =
        searchQuery.trim().isNotEmpty || priorityFilter != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PelaporSearchBar(
            controller: searchController,
            query: searchQuery,
            hasPriorityFilter: priorityFilter != null,
            onChanged: onSearchChanged,
            onClear: onClearFilters,
            onFilterTap: onOpenPriorityFilter,
          ),
          if (hasActiveFilter) ...[
            const SizedBox(height: AppSpacing.xs),
            PelaporActiveFilterNotice(
              query: searchQuery.trim(),
              priorityFilter: priorityFilter,
              onReset: onClearFilters,
            ),
          ],
          if (queuedReportsCount > 0) ...[
            const SizedBox(height: AppSpacing.sm),
            PelaporOfflineQueueBanner(
              count: queuedReportsCount,
              flushing: flushingQueue,
              onFlush: onFlushQueue,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          PelaporHeroCarousel(
            controller: heroController,
            currentPage: heroPage,
            onPageChanged: onHeroPageChanged,
            onScanQr: onScanQr,
            onSelectRoom: onSelectRoom,
            onViewHistory: onViewHistory,
            onShowAllCategories: () => onShowAllCategories(categories),
          ),
          const SizedBox(height: AppSpacing.lg),
          _BerandaCategorySection(
            categoriesStream: categoriesStream,
            snapshot: categorySnapshot,
            categories: categories,
            filteredCategories: filteredCategories,
            hasActiveFilter: hasActiveFilter,
            onShowAllCategories: () => onShowAllCategories(categories),
            onCategoryTap: onCategoryTap,
            onScanQr: onScanQr,
            onClearFilters: onClearFilters,
          ),
          const SizedBox(height: AppSpacing.lg),
          SectionHeader.action(
            title: 'Status Aduan Aktif',
            trailingLabel: reports.isNotEmpty ? 'Lihat semua' : null,
            onTrailingTap: reports.isNotEmpty ? onViewHistory : null,
          ),
          const SizedBox(height: AppSpacing.sm),
          PelaporActiveReportsSection(
            isLoading: isLoading,
            hasError: reportSnapshot.hasError,
            activeReports: filteredActiveReports,
            totalUnfilteredActive: activeReports.length,
            hasFilter: hasActiveFilter,
            onScanQr: onScanQr,
            onViewHistory: onViewHistory,
            onResetFilter: onClearFilters,
            onInspectReport: onInspectReport,
          ),
          const SizedBox(height: AppSpacing.lg),
          PelaporTrustStrip(onTap: onShowProcessGuide),
        ],
      ),
    );
  }
}

class _BerandaCategorySection extends StatelessWidget {
  const _BerandaCategorySection({
    required this.categoriesStream,
    required this.snapshot,
    required this.categories,
    required this.filteredCategories,
    required this.hasActiveFilter,
    required this.onShowAllCategories,
    required this.onCategoryTap,
    required this.onScanQr,
    required this.onClearFilters,
  });

  final Stream<List<FacilityCategory>>? categoriesStream;
  final AsyncSnapshot<List<FacilityCategory>> snapshot;
  final List<FacilityCategoryData> categories;
  final List<FacilityCategoryData> filteredCategories;
  final bool hasActiveFilter;
  final VoidCallback onShowAllCategories;
  final ValueChanged<FacilityCategoryData> onCategoryTap;
  final VoidCallback onScanQr;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader.action(
          title: 'Kategori & Target Layanan',
          trailingLabel: 'Lihat semua',
          onTrailingTap: onShowAllCategories,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (categoriesStream != null &&
            snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData)
          const Center(child: CircularProgressIndicator())
        else if (snapshot.hasError)
          Text(
            'Kategori fasilitas gagal dimuat. Periksa koneksi lalu coba lagi.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.danger),
          )
        else
          PelaporCategoryGrid(
            categories: filteredCategories,
            showShortcuts: !hasActiveFilter,
            onCategoryTap: onCategoryTap,
            onScanTap: onScanQr,
            onShowAllTap: onShowAllCategories,
            onResetFilter: onClearFilters,
          ),
      ],
    );
  }
}

class PelaporOfflineQueueBanner extends StatelessWidget {
  const PelaporOfflineQueueBanner({
    super.key,
    required this.count,
    required this.flushing,
    required this.onFlush,
  });

  final int count;
  final bool flushing;
  final VoidCallback onFlush;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.warningContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.cloud_off_rounded,
            size: AppIconSize.md,
            color: AppColors.warning,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              '$count laporan menunggu koneksi untuk dikirim.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.ink,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          TextButton(
            onPressed: flushing ? null : onFlush,
            child: Text(flushing ? 'Mengirim…' : 'Kirim'),
          ),
        ],
      ),
    );
  }
}
