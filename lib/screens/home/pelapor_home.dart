import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/report_models.dart';
import '../../services/offline_report_queue.dart';
import '../../services/photo_store.dart';
import '../../services/report_repository.dart';
import '../../services/report_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_icon_size.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/pelapor_bottom_nav_bar.dart';
import '../profile/profile_screen.dart';
import '../report/create_report_screen.dart';
import '../report/scan_qr_screen.dart';
import '../report/select_location_screen.dart';
import '../tracking/report_chat_screen.dart';
import '../tracking/report_tracking_screen.dart';
import 'widgets/pelapor_active_reports.dart';
import 'widgets/pelapor_category_grid.dart';
import 'widgets/pelapor_header_strip.dart';
import 'widgets/pelapor_hero_carousel.dart';
import 'widgets/pelapor_trust_strip.dart';
import 'pelapor_updates_screen.dart';

/// Halaman utama peran Pelapor dengan [AppTopBar] dan [PelaporBottomNavBar]
/// standar serta tata letak beranda yang mengikuti referensi layanan cepat.
class PelaporHome extends StatefulWidget {
  const PelaporHome({
    super.key,
    required this.user,
    this.initialTab = PelaporTab.beranda,
  });

  final AppUser user;
  final PelaporTab initialTab;

  @override
  State<PelaporHome> createState() => _PelaporHomeState();
}

class _PelaporHomeState extends State<PelaporHome> {
  late PelaporTab _currentTab;
  late final TextEditingController _searchController;
  late final PageController _heroController;
  Stream<List<FacilityCategory>>? _categoriesStream;
  String _searchQuery = '';
  String? _priorityFilter;
  ReportStatus? _historyStatusFilter;
  DateTimeRange? _historyDateRange;
  int _heroPage = 0;
  int _queuedReportsCount = 0;
  bool _flushingQueue = false;

  @override
  void initState() {
    super.initState();
    _currentTab = widget.initialTab;
    _searchController = TextEditingController();
    _heroController = PageController();
    unawaited(_refreshAndFlushQueue());
  }

  Future<void> _refreshAndFlushQueue({bool notifyOnFailure = false}) async {
    const queue = OfflineReportQueue();
    final items = await queue.loadQueue(widget.user.uid);
    if (!mounted) return;
    setState(() => _queuedReportsCount = items.length);
    if (items.isEmpty || _flushingQueue) return;

    PhotoStore? photoStore;
    ReportService? reportService;
    try {
      photoStore = context.read<PhotoStore?>();
      reportService = context.read<ReportService?>();
    } catch (_) {
      photoStore = null;
      reportService = null;
    }
    if (photoStore == null || reportService == null) return;

    setState(() => _flushingQueue = true);
    final result = await queue.flushQueue(
      reporter: widget.user,
      photoStore: photoStore,
      reportService: reportService,
    );
    if (!mounted) return;
    setState(() {
      _flushingQueue = false;
      _queuedReportsCount = result.remaining;
    });
    final messenger = ScaffoldMessenger.of(context);
    if (result.sent > 0) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${result.sent} laporan dari antrean offline berhasil dikirim.',
          ),
        ),
      );
    } else if (notifyOnFailure && result.remaining > 0) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Koneksi belum stabil. Laporan tetap tersimpan di antrean offline.',
          ),
        ),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_categoriesStream != null) return;
    try {
      _categoriesStream = context.read<ReportRepository?>()?.watchCategories();
    } catch (_) {
      _categoriesStream = null;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _heroController.dispose();
    super.dispose();
  }

  Stream<List<Report>> _watchUserReports(BuildContext context, String uid) {
    try {
      final repo = context.read<ReportRepository?>();
      if (repo == null) return const Stream.empty();
      return repo.watchReportsForReporter(uid);
    } catch (_) {
      return const Stream.empty();
    }
  }

  void _onTabTapped(int index) {
    final selectedTab = PelaporTab.values[index];
    if (selectedTab == PelaporTab.pindai) {
      _openScanQr();
      return;
    }
    setState(() => _currentTab = selectedTab);
  }

  Future<void> _openScanQr({String? initialCategoryId}) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ScanQrScreen(
          user: widget.user,
          initialCategoryId: initialCategoryId,
        ),
      ),
    );
    if (mounted) unawaited(_refreshAndFlushQueue());
  }

  Future<void> _openManualLocation({String? initialCategoryId}) async {
    ReportRepository? repo;
    try {
      repo = context.read<ReportRepository?>();
    } catch (_) {
      repo = null;
    }

    if (repo == null) {
      _openScanQr();
      return;
    }

    DraftPhotoFileSystem? draftPhotoFileSystem;
    try {
      draftPhotoFileSystem = context.read<DraftPhotoFileSystem?>();
    } catch (_) {
      draftPhotoFileSystem = null;
    }

    final navigator = Navigator.of(context);
    while (mounted) {
      final location = await navigator.push<CampusLocation>(
        MaterialPageRoute(
          builder: (_) => SelectLocationScreen(user: widget.user),
        ),
      );
      if (!mounted || location == null) return;

      final shouldReselectLocation = await navigator.push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => CreateReportScreen(
            user: widget.user,
            location: location,
            initialCategoryId: initialCategoryId,
            draftPhotoFileSystem: draftPhotoFileSystem,
          ),
        ),
      );
      if (shouldReselectLocation != true) {
        unawaited(_refreshAndFlushQueue());
        return;
      }
    }
  }

  void _clearSearchAndFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _priorityFilter = null;
      _historyStatusFilter = null;
      _historyDateRange = null;
    });
  }

  List<FacilityCategoryData> _filterCategories(
    List<FacilityCategoryData> categories,
  ) {
    final query = _searchQuery.trim().toLowerCase();
    return categories.where((cat) {
      final matchesPriority =
          _priorityFilter == null ||
          cat.prioritas.toLowerCase() == _priorityFilter!.toLowerCase();
      if (!matchesPriority) return false;
      if (query.isEmpty) return true;
      return cat.label.toLowerCase().contains(query) ||
          (cat.fullLabel?.toLowerCase().contains(query) ?? false) ||
          cat.prioritas.toLowerCase().contains(query) ||
          cat.sla.toLowerCase().contains(query);
    }).toList();
  }

  List<Report> _filterReports(List<Report> reports) {
    final query = _searchQuery.trim().toLowerCase();
    return reports.where((report) {
      final matchesPriority =
          _priorityFilter == null ||
          report.prioritas.toLowerCase() == _priorityFilter!.toLowerCase();
      if (!matchesPriority) return false;
      if (query.isEmpty) return true;
      return report.namaObjek.toLowerCase().contains(query) ||
          report.namaRuangan.toLowerCase().contains(query) ||
          report.namaGedung.toLowerCase().contains(query) ||
          report.ticketNumber.toLowerCase().contains(query) ||
          report.deskripsi.toLowerCase().contains(query);
    }).toList();
  }

  List<Report> _filterHistoryReports(List<Report> reports) {
    final dateRange = _historyDateRange;
    return _filterReports(reports).where((report) {
      if (_historyStatusFilter != null &&
          report.status != _historyStatusFilter) {
        return false;
      }
      if (dateRange == null) return true;
      final date = report.createdAt ?? report.updatedAt;
      if (date == null) return false;
      final localDate = date.toLocal();
      final start = DateTime(
        dateRange.start.year,
        dateRange.start.month,
        dateRange.start.day,
      );
      final endExclusive = DateTime(
        dateRange.end.year,
        dateRange.end.month,
        dateRange.end.day + 1,
      );
      return !localDate.isBefore(start) && localDate.isBefore(endExclusive);
    }).toList();
  }

  Future<void> _selectHistoryDateRange() async {
    final now = DateTime.now();
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year, now.month, now.day),
      initialDateRange: _historyDateRange,
      helpText: 'Pilih rentang tanggal laporan',
      saveText: 'Terapkan',
    );
    if (!mounted || selected == null) return;
    setState(() => _historyDateRange = selected);
  }

  void _openUpdates() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PelaporUpdatesScreen(user: widget.user),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _currentTab == PelaporTab.beranda
          ? AppColors.surface
          : AppColors.surfaceVariant,
      appBar: AppTopBar(
        title: _currentTab == PelaporTab.beranda
            ? 'Beranda Pelapor'
            : _currentTab.label,
        profileUid: widget.user.uid,
        userName: widget.user.nama,
        photoUrl: widget.user.photoUrl,
        isProfileActive: _currentTab == PelaporTab.profil,
        extraActions:
            _currentTab == PelaporTab.beranda ||
                _currentTab == PelaporTab.riwayat
            ? [
                _UpdatesBellButton(
                  uid: widget.user.uid,
                  onPressed: _openUpdates,
                  onStatusChanged: (report) {
                    if (!mounted) return;
                    final label = ReportStatusBadgeStyle.fromStatus(
                      report.status,
                    ).label;
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text(
                            'Status ${report.namaObjek.isEmpty ? "laporan" : report.namaObjek}: $label',
                          ),
                          action: SnackBarAction(
                            label: 'Lihat',
                            onPressed: () =>
                                _openReportTracking(context, report),
                          ),
                        ),
                      );
                  },
                ),
              ]
            : const [],
      ),
      body: _buildBody(),
      bottomNavigationBar: PelaporBottomNavBar(
        currentIndex: _currentTab.index,
        onTap: _onTabTapped,
      ),
    );
  }

  Widget _buildBody() {
    switch (_currentTab) {
      case PelaporTab.beranda:
        return _buildBeranda();
      case PelaporTab.riwayat:
        return _buildRiwayat();
      case PelaporTab.pindai:
        return _buildBeranda();
      case PelaporTab.profil:
        return ProfileScreen(
          uid: widget.user.uid,
          userName: widget.user.nama,
          showAppBar: false,
        );
    }
  }

  Widget _buildBeranda() {
    final user = widget.user;

    return StreamBuilder<List<FacilityCategory>>(
      stream: _categoriesStream,
      builder: (context, snapshot) {
        final categories = _categoriesStream == null
            ? facilityCategories
            : snapshot.data?.map(FacilityCategoryData.fromCategory).toList() ??
                  const <FacilityCategoryData>[];
        final filteredCategories = _filterCategories(categories);

        return StreamBuilder<List<Report>>(
          stream: _watchUserReports(context, user.uid),
          builder: (context, reportSnapshot) {
            final isLoading =
                reportSnapshot.connectionState == ConnectionState.waiting &&
                !reportSnapshot.hasData;
            final reports = reportSnapshot.data ?? const <Report>[];
            final activeReports = reports.where((r) {
              return r.status != ReportStatus.resolved &&
                  r.status != ReportStatus.rejected &&
                  r.status != ReportStatus.cancelled;
            }).toList();
            final filteredActiveReports = _filterReports(activeReports);
            final hasActiveFilter =
                _searchQuery.trim().isNotEmpty || _priorityFilter != null;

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
                  // Bilah Pencarian & Filter Prioritas
                  PelaporSearchBar(
                    controller: _searchController,
                    query: _searchQuery,
                    hasPriorityFilter: _priorityFilter != null,
                    onChanged: (value) => setState(() => _searchQuery = value),
                    onClear: _clearSearchAndFilters,
                    onFilterTap: () => _showPriorityFilterSheet(context),
                  ),

                  if (hasActiveFilter) ...[
                    const SizedBox(height: AppSpacing.xs),
                    PelaporActiveFilterNotice(
                      query: _searchQuery.trim(),
                      priorityFilter: _priorityFilter,
                      onReset: _clearSearchAndFilters,
                    ),
                  ],

                  if (_queuedReportsCount > 0) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _OfflineQueueBanner(
                      count: _queuedReportsCount,
                      flushing: _flushingQueue,
                      onFlush: () =>
                          _refreshAndFlushQueue(notifyOnFailure: true),
                    ),
                  ],

                  const SizedBox(height: AppSpacing.md),

                  // Banner Hero Carousel & Indikator Halaman
                  PelaporHeroCarousel(
                    controller: _heroController,
                    currentPage: _heroPage,
                    onPageChanged: (index) => setState(() => _heroPage = index),
                    onScanQr: _openScanQr,
                    onSelectRoom: _openManualLocation,
                    onViewHistory: () =>
                        setState(() => _currentTab = PelaporTab.riwayat),
                    onShowAllCategories: () =>
                        _showAllCategoriesSheet(context, categories),
                  ),

                  const SizedBox(height: AppSpacing.lg),

                  // Kategori & Target Layanan
                  PelaporSectionHeader(
                    title: 'Kategori & Target Layanan',
                    trailingLabel: 'Lihat semua',
                    onTrailingTap: () =>
                        _showAllCategoriesSheet(context, categories),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (_categoriesStream != null &&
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
                      onCategoryTap: (cat) => _handleCategoryTap(context, cat),
                      onScanTap: _openScanQr,
                      onShowAllTap: () =>
                          _showAllCategoriesSheet(context, categories),
                      onResetFilter: _clearSearchAndFilters,
                    ),

                  const SizedBox(height: AppSpacing.lg),

                  // Status Aduan Aktif
                  PelaporSectionHeader(
                    title: 'Status Aduan Aktif',
                    trailingLabel: reports.isNotEmpty ? 'Lihat semua' : null,
                    onTrailingTap: reports.isNotEmpty
                        ? () => setState(() => _currentTab = PelaporTab.riwayat)
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  PelaporActiveReportsSection(
                    isLoading: isLoading,
                    hasError: reportSnapshot.hasError,
                    activeReports: filteredActiveReports,
                    totalUnfilteredActive: activeReports.length,
                    hasFilter: hasActiveFilter,
                    onScanQr: _openScanQr,
                    onViewHistory: () =>
                        setState(() => _currentTab = PelaporTab.riwayat),
                    onResetFilter: _clearSearchAndFilters,
                    onInspectReport: (report) =>
                        _openReportTracking(context, report),
                  ),

                  const SizedBox(height: AppSpacing.lg),

                  // Strip alur penanganan laporan
                  PelaporTrustStrip(
                    onTap: () => _showProcessGuideSheet(context),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _handleCategoryTap(BuildContext context, FacilityCategoryData category) {
    _openScanQr(initialCategoryId: category.id);
  }

  void _showAppBottomSheet(
    BuildContext context,
    Widget Function(BuildContext sheetContext) builder,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.xxxl),
        ),
      ),
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: AppSpacing.paddingAllLg,
          child: builder(sheetContext),
        ),
      ),
    );
  }

  void _showPriorityFilterSheet(BuildContext context) {
    const priorities = ['Darurat', 'Tinggi', 'Sedang', 'Rendah'];
    _showAppBottomSheet(context, (sheetContext) {
      final theme = Theme.of(sheetContext);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Filter Prioritas Layanan',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Tampilkan kategori dan aduan sesuai tingkat urgensi.',
            style: theme.textTheme.bodySmall?.copyWith(color: AppColors.muted),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              ChoiceChip(
                label: const Text('Semua'),
                selected: _priorityFilter == null,
                onSelected: (_) {
                  setState(() => _priorityFilter = null);
                  Navigator.of(sheetContext).pop();
                },
              ),
              for (final priority in priorities)
                ChoiceChip(
                  label: Text(priority),
                  selected: _priorityFilter == priority,
                  onSelected: (_) {
                    setState(() => _priorityFilter = priority);
                    Navigator.of(sheetContext).pop();
                  },
                ),
            ],
          ),
        ],
      );
    });
  }

  void _showAllCategoriesSheet(
    BuildContext context,
    List<FacilityCategoryData> categories,
  ) {
    _showAppBottomSheet(
      context,
      (sheetContext) => PelaporAllCategoriesSheetContent(
        categories: categories,
        onClose: () => Navigator.of(sheetContext).pop(),
        onSelectCategory: (category) {
          Navigator.of(sheetContext).pop();
          _handleCategoryTap(context, category);
        },
      ),
    );
  }

  void _openReportTracking(BuildContext context, Report report) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ReportTrackingScreen(report: report, user: widget.user),
      ),
    );
  }

  void _openReportChat(BuildContext context, Report report) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ReportChatScreen(report: report, user: widget.user),
      ),
    );
  }

  void _showReportQuickDetail(BuildContext context, Report report) {
    final statusStyle = ReportStatusBadgeStyle.fromStatus(report.status);
    _showAppBottomSheet(context, (sheetContext) {
      final theme = Theme.of(sheetContext);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: statusStyle.bgColor,
                  borderRadius: BorderRadius.circular(AppRadius.xxxl),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusStyle.icon, size: 14, color: statusStyle.color),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      statusStyle.label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: statusStyle.color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              if (report.ticketNumber.isNotEmpty)
                Text(
                  '#${report.ticketNumber}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            report.namaObjek.isNotEmpty
                ? report.namaObjek
                : 'Laporan Fasilitas',
            style: theme.textTheme.titleMedium?.copyWith(
              color: AppColors.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              const Icon(
                Icons.location_on_outlined,
                size: 16,
                color: AppColors.primaryDark,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  '${report.namaRuangan} (${report.namaGedung})',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.muted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            report.deskripsi,
            style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.ink),
          ),
          const SizedBox(height: AppSpacing.lg),
          FilledButton(
            onPressed: () {
              Navigator.of(sheetContext).pop();
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      ReportTrackingScreen(report: report, user: widget.user),
                ),
              );
            },
            child: const Text('Lihat Tracking'),
          ),
        ],
      );
    });
  }

  void _showProcessGuideSheet(BuildContext context) {
    _showAppBottomSheet(
      context,
      (sheetContext) => PelaporProcessGuideSheetContent(
        onStartScan: () {
          Navigator.of(sheetContext).pop();
          _openScanQr();
        },
      ),
    );
  }

  Widget _buildRiwayat() {
    return StreamBuilder<List<Report>>(
      stream: _watchUserReports(context, widget.user.uid),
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

        final filteredReports = _filterHistoryReports(reports);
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
                controller: _searchController,
                query: _searchQuery,
                hasPriorityFilter: _priorityFilter != null,
                onChanged: (value) => setState(() => _searchQuery = value),
                onClear: _clearSearchAndFilters,
                onFilterTap: () => _showPriorityFilterSheet(context),
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                scrollDirection: Axis.horizontal,
                children: [
                  ChoiceChip(
                    key: const ValueKey('history-filter-all'),
                    label: const Text('Semua status'),
                    selected: _historyStatusFilter == null,
                    onSelected: (_) =>
                        setState(() => _historyStatusFilter = null),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  for (final status in ReportStatus.values) ...[
                    ChoiceChip(
                      key: ValueKey('history-filter-${status.name}'),
                      label: Text(
                        ReportStatusBadgeStyle.fromStatus(status).label,
                      ),
                      selected: _historyStatusFilter == status,
                      onSelected: (_) =>
                          setState(() => _historyStatusFilter = status),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                  ],
                ],
              ),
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
                      onPressed: _selectHistoryDateRange,
                      icon: const Icon(Icons.calendar_month_outlined),
                      label: Text(
                        _historyDateRange == null
                            ? 'Rentang tanggal'
                            : '${_formatHistoryDate(_historyDateRange!.start)}'
                                  ' - '
                                  '${_formatHistoryDate(_historyDateRange!.end)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (_historyDateRange != null) ...[
                    const SizedBox(width: AppSpacing.xs),
                    IconButton(
                      tooltip: 'Hapus filter tanggal',
                      onPressed: () => setState(() => _historyDateRange = null),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: reports.isEmpty
                  ? _historyEmptyState(
                      theme,
                      title: 'Belum ada laporan',
                      message: 'Laporan yang Anda kirim akan muncul di sini.',
                    )
                  : filteredReports.isEmpty
                  ? _historyEmptyState(
                      theme,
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
                      separatorBuilder: (_, __) =>
                          const SizedBox(height: AppSpacing.sm),
                      itemBuilder: (context, index) {
                        final report = filteredReports[index];
                        Stream<int>? unreadStream;
                        try {
                          unreadStream = context
                              .read<ReportRepository?>()
                              ?.watchUnreadChatCount(
                                report.id,
                                widget.user.uid,
                              );
                        } catch (_) {
                          unreadStream = null;
                        }
                        return StreamBuilder<int>(
                          stream: unreadStream,
                          initialData: 0,
                          builder: (context, unreadSnapshot) =>
                              _ReporterHistoryCard(
                                report: report,
                                unreadCount: unreadSnapshot.data ?? 0,
                                unreadError: unreadSnapshot.hasError,
                                onTap: () =>
                                    _showReportQuickDetail(context, report),
                                onChat: () => _openReportChat(context, report),
                              ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _historyEmptyState(
    ThemeData theme, {
    required String title,
    required String message,
  }) {
    return Center(
      child: Padding(
        padding: AppSpacing.paddingAllXl,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.history_rounded,
              size: 48,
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

class _ReporterHistoryCard extends StatelessWidget {
  const _ReporterHistoryCard({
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
              child: Column(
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
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        size: 16,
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
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.muted,
                      ),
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

String _formatHistoryDate(DateTime dateTime) {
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
  return '${local.day} ${months[local.month - 1]} ${local.year}';
}

class _UpdatesBellButton extends StatefulWidget {
  const _UpdatesBellButton({
    required this.uid,
    required this.onPressed,
    this.onStatusChanged,
  });

  final String uid;
  final VoidCallback onPressed;
  final ValueChanged<Report>? onStatusChanged;

  @override
  State<_UpdatesBellButton> createState() => _UpdatesBellButtonState();
}

class _UpdatesBellButtonState extends State<_UpdatesBellButton> {
  StreamSubscription<List<Report>>? _reportsSub;
  final Map<String, StreamSubscription<int>> _unreadSubs = {};
  final Map<String, int> _unreadCounts = {};
  final Map<String, ReportStatus> _knownStatuses = {};
  bool _initializedStatuses = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reportsSub != null) return;
    ReportRepository? repo;
    try {
      repo = context.read<ReportRepository?>();
    } catch (_) {
      repo = null;
    }
    if (repo == null) return;
    try {
      _reportsSub = repo.watchReportsForReporter(widget.uid).listen(
        (reports) => _syncUnreadListeners(repo!, reports),
        onError: (_) {},
      );
    } catch (_) {
      _reportsSub = null;
    }
  }

  void _syncUnreadListeners(ReportRepository repo, List<Report> reports) {
    if (_initializedStatuses) {
      for (final report in reports) {
        final previous = _knownStatuses[report.id];
        if (previous != null && previous != report.status) {
          widget.onStatusChanged?.call(report);
        }
      }
    }
    _knownStatuses
      ..clear()
      ..addEntries(reports.map((r) => MapEntry(r.id, r.status)));
    _initializedStatuses = true;

    final activeIds = reports.map((r) => r.id).toSet();
    final removedIds = _unreadSubs.keys
        .where((id) => !activeIds.contains(id))
        .toList();
    for (final id in removedIds) {
      _unreadSubs.remove(id)?.cancel();
      _unreadCounts.remove(id);
    }
    for (final id in activeIds) {
      if (_unreadSubs.containsKey(id)) continue;
      try {
        _unreadSubs[id] = repo.watchUnreadChatCount(id, widget.uid).listen(
          (count) {
            if (!mounted || _unreadCounts[id] == count) return;
            setState(() => _unreadCounts[id] = count);
          },
          onError: (_) {},
        );
      } catch (_) {}
    }
    if (removedIds.isNotEmpty && mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _reportsSub?.cancel();
    for (final sub in _unreadSubs.values) {
      sub.cancel();
    }
    _unreadSubs.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final totalUnread = _unreadCounts.values.fold<int>(0, (a, b) => a + b);
    return IconButton(
      tooltip: 'Pusat pembaruan',
      onPressed: widget.onPressed,
      icon: Badge(
        isLabelVisible: totalUnread > 0,
        backgroundColor: AppColors.danger,
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }
}

class _OfflineQueueBanner extends StatelessWidget {
  const _OfflineQueueBanner({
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
