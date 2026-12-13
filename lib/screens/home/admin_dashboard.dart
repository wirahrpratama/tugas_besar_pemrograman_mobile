import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/report_models.dart';
import '../../services/report_pdf_exporter.dart';
import '../../services/report_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_icon_size.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/empty_state_card.dart';
import '../../widgets/seed_master_data_button.dart';
import 'admin_master_data_screen.dart';
import 'widgets/admin_analytics_panel.dart';
import 'widgets/admin_filters.dart';
import 'widgets/admin_report_card.dart';
import 'widgets/role_dashboard_cards.dart';
import 'widgets/user_role_management_sheet.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key, required this.user});

  final AppUser user;

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  ReportRepository? _repository;
  Stream<List<Report>>? _reportsStream;
  bool _missingRepository = false;

  ReportStatus? _status;
  String? _priority;
  String? _categoryId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    ReportRepository? repo;
    var missing = false;
    try {
      repo = context.read<ReportRepository>();
    } on ProviderNotFoundException {
      repo = null;
      missing = true;
    }
    if (_missingRepository == missing &&
        identical(repo, _repository) &&
        (_reportsStream != null || missing)) {
      return;
    }
    _repository = repo;
    _missingRepository = missing;
    _reportsStream = repo?.watchReportsForAdmin();
  }

  void _retryStream() {
    final repo = _repository;
    if (repo == null) return;
    setState(() {
      _reportsStream = repo.watchReportsForAdmin();
    });
  }

  String? _activeFilterSummary() {
    final parts = <String>[
      if (_status != null) 'Status: ${_status!.label}',
      if (_priority != null) 'Prioritas: $_priority',
      if (_categoryId != null) 'Kategori: $_categoryId',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  void _openUserRoleSheet(BuildContext context, ReportRepository repository) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.xxxl),
        ),
      ),
      builder: (_) => UserRoleManagementSheet(
        currentAdminUid: widget.user.uid,
        repository: repository,
      ),
    );
  }

  List<Report> _filterReports(List<Report> allReports) {
    return allReports
        .where(
          (report) =>
              (_status == null || report.status == _status) &&
              (_priority == null ||
                  report.prioritas.toLowerCase() == _priority) &&
              (_categoryId == null ||
                  report.categoryId == _categoryId ||
                  report.namaObjek == _categoryId),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final repository = _repository;
    if (_missingRepository || repository == null || _reportsStream == null) {
      return _AdminWithoutDataView(user: widget.user);
    }

    return Scaffold(
      backgroundColor: AppColors.surfaceVariant,
      appBar: AppTopBar(
        title: 'Dashboard Admin',
        profileUid: widget.user.uid,
        userName: widget.user.nama,
        photoUrl: widget.user.photoUrl,
        extraActions: [
          IconButton(
            tooltip: 'Kelola ruangan dan kategori',
            icon: const Icon(Icons.qr_code_2_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AdminMasterDataScreen(user: widget.user),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Kelola peran pengguna',
            icon: const Icon(Icons.manage_accounts_outlined),
            onPressed: () => _openUserRoleSheet(context, repository),
          ),
        ],
      ),
      body: StreamBuilder<List<Report>>(
        stream: _reportsStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return EmptyStateCard(
              icon: Icons.cloud_off_outlined,
              title: 'Antrean gagal dimuat',
              message: 'Periksa koneksi internet lalu coba lagi nanti.',
              action: OutlinedButton.icon(
                onPressed: _retryStream,
                icon: const Icon(Icons.refresh_rounded, size: AppIconSize.md),
                label: const Text('Coba lagi'),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final allReports = snapshot.data!;
          final reports = _filterReports(allReports);
          return _AdminDashboardBody(
            user: widget.user,
            repository: repository,
            allReports: allReports,
            reports: reports,
            status: _status,
            priority: _priority,
            categoryId: _categoryId,
            filterSummary: _activeFilterSummary(),
            onClearFilters: () => setState(() {
              _status = null;
              _priority = null;
              _categoryId = null;
            }),
            onStatusChanged: (value) => setState(() => _status = value),
            onPriorityChanged: (value) => setState(() => _priority = value),
            onCategoryChanged: (value) => setState(() => _categoryId = value),
          );
        },
      ),
    );
  }
}

class _AdminDashboardBody extends StatelessWidget {
  const _AdminDashboardBody({
    required this.user,
    required this.repository,
    required this.allReports,
    required this.reports,
    required this.status,
    required this.priority,
    required this.categoryId,
    required this.filterSummary,
    required this.onClearFilters,
    required this.onStatusChanged,
    required this.onPriorityChanged,
    required this.onCategoryChanged,
  });

  final AppUser user;
  final ReportRepository repository;
  final List<Report> allReports;
  final List<Report> reports;
  final ReportStatus? status;
  final String? priority;
  final String? categoryId;
  final String? filterSummary;
  final VoidCallback onClearFilters;
  final ValueChanged<ReportStatus?> onStatusChanged;
  final ValueChanged<String?> onPriorityChanged;
  final ValueChanged<String?> onCategoryChanged;

  @override
  Widget build(BuildContext context) {
    final urgentCount = reports
        .where((report) => report.prioritas.toLowerCase() == 'darurat')
        .length;

    return Column(
      children: [
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: _AdminSummaryHeader(
                  user: user,
                  repository: repository,
                  allReports: allReports,
                  visibleCount: reports.length,
                  urgentCount: urgentCount,
                ),
              ),
              SliverToBoxAdapter(
                child: AdminFilters(
                  status: status,
                  priority: priority,
                  categoryId: categoryId,
                  reports: allReports,
                  onClear: onClearFilters,
                  onStatusChanged: onStatusChanged,
                  onPriorityChanged: onPriorityChanged,
                  onCategoryChanged: onCategoryChanged,
                ),
              ),
              SliverToBoxAdapter(
                child: _AdminQueueHeader(
                  reports: reports,
                  adminName: user.nama,
                  filterSummary: filterSummary,
                ),
              ),
              _AdminTicketListSliver(reports: reports, user: user),
            ],
          ),
        ),
        if (!kReleaseMode)
          const Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.xl,
            ),
            child: SeedMasterDataButton(),
          ),
      ],
    );
  }
}

class _AdminSummaryHeader extends StatelessWidget {
  const _AdminSummaryHeader({
    required this.user,
    required this.repository,
    required this.allReports,
    required this.visibleCount,
    required this.urgentCount,
  });

  final AppUser user;
  final ReportRepository repository;
  final List<Report> allReports;
  final int visibleCount;
  final int urgentCount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: Column(
        children: [
          RoleWelcomeBanner(
            user: user,
            roleBadge: 'Administrator',
            fallbackName: 'Admin',
            subtitle: 'Kelola laporan dan bantu percepat penanganan fasilitas.',
            icon: Icons.admin_panel_settings_outlined,
          ),
          const SizedBox(height: AppSpacing.md),
          AdminAnalyticsPanel(reports: allReports, repository: repository),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: RoleMetricCard(
                  icon: Icons.confirmation_number_outlined,
                  label: 'Tiket tampil',
                  count: visibleCount,
                  color: AppColors.primaryOnContainer,
                  background: AppColors.primaryContainer,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: RoleMetricCard(
                  icon: Icons.priority_high_rounded,
                  label: 'Darurat',
                  count: urgentCount,
                  color: AppColors.dangerOnContainer,
                  background: AppColors.dangerContainer,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AdminQueueHeader extends StatelessWidget {
  const _AdminQueueHeader({
    required this.reports,
    required this.adminName,
    this.filterSummary,
  });

  final List<Report> reports;
  final String adminName;
  final String? filterSummary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Antrean tiket',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              Text(
                '${reports.length} tiket',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: _AdminExportPdfButton(
            reports: reports,
            adminName: adminName,
            filterDescription: filterSummary,
          ),
        ),
      ],
    );
  }
}

class _AdminTicketListSliver extends StatelessWidget {
  const _AdminTicketListSliver({required this.reports, required this.user});

  final List<Report> reports;
  final AppUser user;

  @override
  Widget build(BuildContext context) {
    if (reports.isEmpty) {
      return const SliverToBoxAdapter(
        child: EmptyStateCard(
          icon: Icons.inbox_outlined,
          title: 'Tidak ada tiket pada filter ini',
          message:
              'Tiket yang sesuai akan muncul di sini saat laporan baru masuk.',
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      sliver: SliverList.builder(
        itemCount: reports.length,
        itemBuilder: (context, index) {
          final report = reports[index];
          return Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: AdminReportCard(
              key: ValueKey(report.id),
              report: report,
              actorUid: user.uid,
              user: user,
            ),
          );
        },
      ),
    );
  }
}

class _AdminExportPdfButton extends StatefulWidget {
  const _AdminExportPdfButton({
    required this.reports,
    required this.adminName,
    this.filterDescription,
  });

  final List<Report> reports;
  final String adminName;
  final String? filterDescription;

  @override
  State<_AdminExportPdfButton> createState() => _AdminExportPdfButtonState();
}

class _AdminExportPdfButtonState extends State<_AdminExportPdfButton> {
  bool _exporting = false;

  Future<void> _export() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ReportPdfExporter.printReportSummary(
        reports: widget.reports,
        adminName: widget.adminName.trim().isEmpty
            ? 'Admin'
            : widget.adminName.trim(),
        filterDescription: widget.filterDescription,
      );
    } catch (error) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(error, fallback: 'Rekap PDF gagal dibuat.'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: _exporting || widget.reports.isEmpty ? null : _export,
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.primaryOnContainer,
        side: const BorderSide(color: AppColors.highlightBorder),
        backgroundColor: AppColors.highlight,
      ),
      icon: _exporting
          ? const SizedBox.square(
              dimension: AppIconSize.sm,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.picture_as_pdf_outlined, size: AppIconSize.md),
      label: Text(_exporting ? 'Menyiapkan PDF…' : 'Cetak Rekap PDF'),
    );
  }
}

class _AdminWithoutDataView extends StatelessWidget {
  const _AdminWithoutDataView({required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceVariant,
      appBar: AppTopBar(
        title: 'Dashboard Admin',
        profileUid: user.uid,
        userName: user.nama,
        photoUrl: user.photoUrl,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: AppSpacing.paddingAllLg,
              child: RoleWelcomeBanner(
                user: user,
                roleBadge: 'Administrator',
                fallbackName: 'Admin',
                subtitle:
                    'Kelola laporan dan bantu percepat penanganan fasilitas.',
                icon: Icons.admin_panel_settings_outlined,
              ),
            ),
            const Expanded(
              child: EmptyStateCard(
                icon: Icons.admin_panel_settings_outlined,
                title: 'Antrean tiket belum tersedia',
                message: 'Hubungkan data untuk melihat laporan fasilitas.',
              ),
            ),
            if (!kReleaseMode)
              const Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.xl,
                ),
                child: SeedMasterDataButton(),
              ),
          ],
        ),
      ),
    );
  }
}
