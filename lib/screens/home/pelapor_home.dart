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
import '../../utils/error_messages.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/pelapor_bottom_nav_bar.dart';
import '../profile/profile_screen.dart';
import '../report/create_report_screen.dart';
import '../report/scan_qr_screen.dart';
import '../report/select_location_screen.dart';
import '../tracking/report_chat_screen.dart';
import '../tracking/report_tracking_screen.dart';
import 'widgets/pelapor_active_reports.dart';
import 'widgets/pelapor_beranda_tab.dart';
import 'widgets/pelapor_category_grid.dart';
import 'widgets/pelapor_history_tab.dart';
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

class _PelaporHomeState extends State<PelaporHome> with WidgetsBindingObserver {
  late PelaporTab _currentTab;
  late final TextEditingController _searchController;
  late final PageController _heroController;
  _ReplayStreamHolder<List<FacilityCategory>>? _categoriesHolder;
  _ReplayStreamHolder<List<Report>>? _reportsHolder;
  StreamSubscription<List<Report>>? _queueAutoFlushSub;
  ReportRepository? _reportRepo;
  String? _trackedUid;
  bool _syncedOnce = false;
  String _searchQuery = '';
  String? _priorityFilter;
  ReportStatus? _historyStatusFilter;
  DateTimeRange? _historyDateRange;
  int _heroPage = 0;
  int _queuedReportsCount = 0;
  bool _checkingQueue = false;
  bool _flushingQueue = false;
  DateTime? _lastAutoFlushAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _currentTab = widget.initialTab;
    _searchController = TextEditingController();
    _heroController = PageController();
    unawaited(_refreshAndFlushQueue());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(_refreshAndFlushQueue());
    }
  }

  Future<void> _refreshAndFlushQueue({bool notifyOnFailure = false}) async {
    if (_checkingQueue || _flushingQueue) return;
    _checkingQueue = true;
    try {
      const queue = OfflineReportQueue();
      final items = await queue.loadQueue(widget.user.uid);
      if (!mounted) return;
      setState(() => _queuedReportsCount = items.length);
      if (items.isEmpty) return;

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
      _lastAutoFlushAt = DateTime.now();
      final result = await queue.flushQueue(
        reporter: widget.user,
        photoStore: photoStore,
        reportService: reportService,
      );
      if (!mounted) return;
      setState(() => _queuedReportsCount = result.remaining);

      final messenger = ScaffoldMessenger.of(context);
      if (result.sent > 0) {
        final dropNote = result.droppedMissingPhoto > 0
            ? ' (${result.droppedMissingPhoto} draf tanpa foto dilewati.)'
            : '';
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              '${result.sent} laporan dari antrean offline berhasil dikirim.$dropNote',
            ),
          ),
        );
      } else if (result.droppedMissingPhoto > 0) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              '${result.droppedMissingPhoto} draf offline dilewati karena file foto sudah hilang.',
            ),
          ),
        );
      } else if (notifyOnFailure && result.remaining > 0) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              result.lastError ??
                  'Koneksi belum stabil. Laporan tetap tersimpan di antrean offline.',
            ),
          ),
        );
      }
    } catch (error) {
      if (notifyOnFailure && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                error,
                fallback: 'Gagal memproses antrean laporan offline.',
              ),
            ),
          ),
        );
      }
    } finally {
      _checkingQueue = false;
      if (mounted && _flushingQueue) {
        setState(() => _flushingQueue = false);
      }
    }
  }

  void _syncDependencies({bool force = false}) {
    ReportRepository? repo;
    try {
      repo = context.read<ReportRepository?>();
    } catch (_) {
      repo = null;
    }
    if (!force &&
        _syncedOnce &&
        identical(repo, _reportRepo) &&
        _trackedUid == widget.user.uid) {
      return;
    }
    _syncedOnce = true;
    _reportRepo = repo;
    _trackedUid = widget.user.uid;

    Stream<List<FacilityCategory>>? categoriesStream;
    try {
      categoriesStream = repo?.watchCategories();
    } catch (_) {
      categoriesStream = null;
    }

    Stream<List<Report>>? reportsStream;
    try {
      reportsStream = repo?.watchReportsForReporter(widget.user.uid);
    } catch (_) {
      reportsStream = null;
    }

    _queueAutoFlushSub?.cancel();
    _categoriesHolder?.dispose();
    _reportsHolder?.dispose();
    _categoriesHolder = categoriesStream == null
        ? null
        : _ReplayStreamHolder<List<FacilityCategory>>(categoriesStream);
    _reportsHolder = reportsStream == null
        ? null
        : _ReplayStreamHolder<List<Report>>(reportsStream);
    _queueAutoFlushSub = _reportsHolder?.stream.listen((_) {
      if (!mounted || _queuedReportsCount == 0 || _flushingQueue) return;
      final last = _lastAutoFlushAt;
      if (last != null &&
          DateTime.now().difference(last) < const Duration(seconds: 5)) {
        return;
      }
      unawaited(_refreshAndFlushQueue());
    }, onError: (_) {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncDependencies();
  }

  @override
  void didUpdateWidget(covariant PelaporHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user.uid != widget.user.uid) {
      _syncDependencies(force: true);
      unawaited(_refreshAndFlushQueue());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _queueAutoFlushSub?.cancel();
    _categoriesHolder?.dispose();
    _reportsHolder?.dispose();
    _searchController.dispose();
    _heroController.dispose();
    super.dispose();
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
      _openScanQr(initialCategoryId: initialCategoryId);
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

  List<Widget> _buildAppBarActions(BuildContext context) {
    if (_currentTab != PelaporTab.beranda &&
        _currentTab != PelaporTab.riwayat) {
      return const [];
    }
    return [
      _UpdatesBellButton(
        uid: widget.user.uid,
        onPressed: _openUpdates,
        onStatusChanged: (report) {
          if (!mounted) return;
          final label = ReportStatusBadgeStyle.fromStatus(report.status).label;
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  'Status ${report.namaObjek.isEmpty ? "laporan" : report.namaObjek}: $label',
                ),
                action: SnackBarAction(
                  label: 'Lihat',
                  onPressed: () => _openReportTracking(context, report),
                ),
              ),
            );
        },
      ),
    ];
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
        extraActions: _buildAppBarActions(context),
      ),
      body: _PelaporTabContent(
        currentTab: _currentTab,
        user: widget.user,
        categoriesStream: _categoriesHolder?.stream,
        reportsStream: _reportsHolder?.stream ?? const Stream.empty(),
        searchController: _searchController,
        heroController: _heroController,
        heroPage: _heroPage,
        searchQuery: _searchQuery,
        priorityFilter: _priorityFilter,
        queuedReportsCount: _queuedReportsCount,
        flushingQueue: _flushingQueue,
        historyStatusFilter: _historyStatusFilter,
        historyDateRange: _historyDateRange,
        filterCategories: _filterCategories,
        filterReports: _filterReports,
        filterHistoryReports: _filterHistoryReports,
        onSearchChanged: (value) => setState(() => _searchQuery = value),
        onClearFilters: _clearSearchAndFilters,
        onOpenPriorityFilter: () => _showPriorityFilterSheet(context),
        onFlushQueue: () => _refreshAndFlushQueue(notifyOnFailure: true),
        onHeroPageChanged: (index) => setState(() => _heroPage = index),
        onScanQr: _openScanQr,
        onSelectRoom: _openManualLocation,
        onViewHistory: () => setState(() => _currentTab = PelaporTab.riwayat),
        onShowAllCategories: (categories) =>
            _showAllCategoriesSheet(context, categories),
        onCategoryTap: (cat) => _handleCategoryTap(context, cat),
        onInspectReport: (report) => _openReportTracking(context, report),
        onShowProcessGuide: () => _showProcessGuideSheet(context),
        onStatusFilterChanged: (status) =>
            setState(() => _historyStatusFilter = status),
        onSelectDateRange: _selectHistoryDateRange,
        onClearDateRange: () => setState(() => _historyDateRange = null),
        onInspectHistoryReport: (report) =>
            _showReportQuickDetail(context, report),
        onOpenChat: (report) => _openReportChat(context, report),
      ),
      bottomNavigationBar: PelaporBottomNavBar(
        currentIndex: _currentTab.index,
        onTap: _onTabTapped,
      ),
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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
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
                      Icon(
                        statusStyle.icon,
                        size: AppIconSize.compact,
                        color: statusStyle.color,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Flexible(
                        child: Text(
                          statusStyle.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: statusStyle.color,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (report.ticketNumber.isNotEmpty) ...[
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Text(
                    '#${report.ticketNumber}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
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
                size: AppIconSize.sm,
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
}

class _PelaporTabContent extends StatelessWidget {
  const _PelaporTabContent({
    required this.currentTab,
    required this.user,
    required this.categoriesStream,
    required this.reportsStream,
    required this.searchController,
    required this.heroController,
    required this.heroPage,
    required this.searchQuery,
    required this.priorityFilter,
    required this.queuedReportsCount,
    required this.flushingQueue,
    required this.historyStatusFilter,
    required this.historyDateRange,
    required this.filterCategories,
    required this.filterReports,
    required this.filterHistoryReports,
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
    required this.onStatusFilterChanged,
    required this.onSelectDateRange,
    required this.onClearDateRange,
    required this.onInspectHistoryReport,
    required this.onOpenChat,
  });

  final PelaporTab currentTab;
  final AppUser user;
  final Stream<List<FacilityCategory>>? categoriesStream;
  final Stream<List<Report>> reportsStream;
  final TextEditingController searchController;
  final PageController heroController;
  final int heroPage;
  final String searchQuery;
  final String? priorityFilter;
  final int queuedReportsCount;
  final bool flushingQueue;
  final ReportStatus? historyStatusFilter;
  final DateTimeRange? historyDateRange;
  final List<FacilityCategoryData> Function(List<FacilityCategoryData>)
  filterCategories;
  final List<Report> Function(List<Report>) filterReports;
  final List<Report> Function(List<Report>) filterHistoryReports;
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
  final ValueChanged<ReportStatus?> onStatusFilterChanged;
  final VoidCallback onSelectDateRange;
  final VoidCallback onClearDateRange;
  final ValueChanged<Report> onInspectHistoryReport;
  final ValueChanged<Report> onOpenChat;

  @override
  Widget build(BuildContext context) {
    return switch (currentTab) {
      PelaporTab.beranda || PelaporTab.pindai => PelaporBerandaTab(
        categoriesStream: categoriesStream,
        reportsStream: reportsStream,
        searchController: searchController,
        heroController: heroController,
        heroPage: heroPage,
        searchQuery: searchQuery,
        priorityFilter: priorityFilter,
        queuedReportsCount: queuedReportsCount,
        flushingQueue: flushingQueue,
        filterCategories: filterCategories,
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
      PelaporTab.riwayat => PelaporHistoryTab(
        userUid: user.uid,
        reportsStream: reportsStream,
        searchController: searchController,
        searchQuery: searchQuery,
        hasPriorityFilter: priorityFilter != null,
        statusFilter: historyStatusFilter,
        dateRange: historyDateRange,
        filterReports: filterHistoryReports,
        onSearchChanged: onSearchChanged,
        onClearFilters: onClearFilters,
        onOpenPriorityFilter: onOpenPriorityFilter,
        onStatusFilterChanged: onStatusFilterChanged,
        onSelectDateRange: onSelectDateRange,
        onClearDateRange: onClearDateRange,
        onInspectReport: onInspectHistoryReport,
        onOpenChat: onOpenChat,
      ),
      PelaporTab.profil => ProfileScreen(
        uid: user.uid,
        userName: user.nama,
        showAppBar: false,
      ),
    };
  }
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
  static const int _maxTrackedHistoryUnread = 20;
  static const Set<ReportStatus> _activeStatuses = {
    ReportStatus.reported,
    ReportStatus.verified,
    ReportStatus.assigned,
    ReportStatus.inProgress,
  };

  ReportRepository? _repo;
  StreamSubscription<List<Report>>? _reportsSub;
  final Map<String, StreamSubscription<int>> _unreadSubs = {};
  final Map<String, int> _unreadCounts = {};
  final Map<String, ReportStatus> _knownStatuses = {};
  bool _initializedStatuses = false;

  void _subscribeReports(ReportRepository? repo) {
    _reportsSub?.cancel();
    _reportsSub = null;
    for (final sub in _unreadSubs.values) {
      sub.cancel();
    }
    _unreadSubs.clear();
    _unreadCounts.clear();
    _knownStatuses.clear();
    _initializedStatuses = false;

    if (repo == null) return;
    try {
      _reportsSub = repo
          .watchReportsForReporter(widget.uid)
          .listen(
            (reports) => _syncUnreadListeners(repo, reports),
            onError: (_) {},
          );
    } catch (_) {
      _reportsSub = null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    ReportRepository? repo;
    try {
      repo = context.read<ReportRepository?>();
    } catch (_) {
      repo = null;
    }
    if (identical(repo, _repo) && _reportsSub != null) return;
    _repo = repo;
    _subscribeReports(repo);
  }

  @override
  void didUpdateWidget(covariant _UpdatesBellButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid) {
      _subscribeReports(_repo);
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

    final sorted = List<Report>.of(reports)
      ..sort((a, b) {
        final dateA = a.updatedAt ?? a.createdAt;
        final dateB = b.updatedAt ?? b.createdAt;
        if (dateA == null) return dateB == null ? 0 : 1;
        if (dateB == null) return -1;
        return dateB.compareTo(dateA);
      });
    final activeIds = <String>{
      for (final report in sorted)
        if (_activeStatuses.contains(report.status)) report.id,
      for (final report in sorted.take(_maxTrackedHistoryUnread)) report.id,
    };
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
        _unreadSubs[id] = repo.watchUnreadChatCount(id, widget.uid).listen((
          count,
        ) {
          if (!mounted || _unreadCounts[id] == count) return;
          setState(() => _unreadCounts[id] = count);
        }, onError: (_) {});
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

class _ReplayStreamHolder<T> {
  _ReplayStreamHolder(Stream<T> source) {
    _sub = source.listen(
      (event) {
        _hasValue = true;
        _hasError = false;
        _lastValue = event;
        for (final controller in List.of(_controllers)) {
          if (!controller.isClosed) {
            controller.add(event);
          }
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        _hasError = true;
        _lastError = error;
        _lastStack = stackTrace;
        for (final controller in List.of(_controllers)) {
          if (!controller.isClosed) {
            controller.addError(error, stackTrace);
          }
        }
      },
      onDone: () {
        _done = true;
        for (final controller in List.of(_controllers)) {
          if (!controller.isClosed) {
            controller.close();
          }
        }
      },
    );
  }

  late final StreamSubscription<T> _sub;
  final Set<MultiStreamController<T>> _controllers = {};
  bool _hasValue = false;
  late T _lastValue;
  bool _hasError = false;
  Object? _lastError;
  StackTrace? _lastStack;
  bool _done = false;
  bool _disposed = false;

  late final Stream<T> stream = Stream<T>.multi((controller) {
    if (_disposed) {
      controller.close();
      return;
    }
    if (_hasError && _lastError != null) {
      controller.addError(_lastError!, _lastStack ?? StackTrace.empty);
    } else if (_hasValue) {
      controller.add(_lastValue);
    }
    if (_done) {
      controller.close();
      return;
    }
    _controllers.add(controller);
    controller.onCancel = () {
      _controllers.remove(controller);
    };
  });

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _sub.cancel();
    for (final controller in List.of(_controllers)) {
      if (!controller.isClosed) {
        controller.close();
      }
    }
    _controllers.clear();
  }
}
