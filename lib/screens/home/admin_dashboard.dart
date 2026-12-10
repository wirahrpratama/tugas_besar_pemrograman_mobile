import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/report_models.dart';
import '../../services/report_repository.dart';
import '../../services/report_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/report_photo.dart';
import '../../widgets/seed_master_data_button.dart';
import 'admin_master_data_screen.dart';
import '../tracking/report_chat_screen.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key, required this.user});

  final AppUser user;

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  ReportStatus? _status;
  String? _priority;
  String? _categoryId;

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
      builder: (_) => _UserRoleManagementSheet(
        currentAdminUid: widget.user.uid,
        repository: repository,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ReportRepository? repository;
    try {
      repository = context.read<ReportRepository>();
    } on ProviderNotFoundException {
      return _buildWithoutData(context);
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
                builder: (_) => const AdminMasterDataScreen(),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Kelola peran pengguna',
            icon: const Icon(Icons.manage_accounts_outlined),
            onPressed: () => _openUserRoleSheet(context, repository!),
          ),
        ],
      ),
      body: StreamBuilder<List<Report>>(
        stream: repository.watchReportsForAdmin(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const _EmptyMessage(
              icon: Icons.cloud_off_outlined,
              title: 'Antrean gagal dimuat',
              message: 'Periksa koneksi internet lalu coba lagi nanti.',
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final allReports = snapshot.data!;
          final reports = allReports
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
          final urgentCount = reports
              .where((report) => report.prioritas.toLowerCase() == 'darurat')
              .length;

          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.lg,
                        AppSpacing.lg,
                        AppSpacing.md,
                      ),
                      child: Column(
                        children: [
                          _AdminWelcomeCard(user: widget.user),
                          const SizedBox(height: AppSpacing.md),
                          _AdminAnalyticsPanel(
                            reports: allReports,
                            repository: repository!,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Row(
                            children: [
                              Expanded(
                                child: _AdminMetricCard(
                                  icon: Icons.confirmation_number_outlined,
                                  label: 'Tiket tampil',
                                  count: reports.length,
                                  color: AppColors.primary,
                                  background: AppColors.primaryContainer,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: _AdminMetricCard(
                                  icon: Icons.priority_high_rounded,
                                  label: 'Darurat',
                                  count: urgentCount,
                                  color: AppColors.danger,
                                  background: AppColors.dangerContainer,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    _AdminFilters(
                      status: _status,
                      priority: _priority,
                      categoryId: _categoryId,
                      reports: allReports,
                      onClear: () => setState(() {
                        _status = null;
                        _priority = null;
                        _categoryId = null;
                      }),
                      onStatusChanged: (value) =>
                          setState(() => _status = value),
                      onPriorityChanged: (value) =>
                          setState(() => _priority = value),
                      onCategoryChanged: (value) =>
                          setState(() => _categoryId = value),
                    ),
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
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          Text(
                            '${reports.length} tiket',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                    if (reports.isEmpty)
                      const _EmptyMessage(
                        icon: Icons.inbox_outlined,
                        title: 'Tidak ada tiket pada filter ini',
                        message:
                            'Tiket yang sesuai akan muncul di sini saat laporan baru masuk.',
                      )
                    else
                      for (final report in reports)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.lg,
                            0,
                            AppSpacing.lg,
                            AppSpacing.sm,
                          ),
                          child: _AdminReportCard(
                            report: report,
                            actorUid: widget.user.uid,
                            user: widget.user,
                          ),
                        ),
                  ],
                ),
              ),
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
        },
      ),
    );
  }

  Widget _buildWithoutData(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceVariant,
      appBar: AppTopBar(
        title: 'Dashboard Admin',
        profileUid: widget.user.uid,
        userName: widget.user.nama,
        photoUrl: widget.user.photoUrl,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: AppSpacing.paddingAllLg,
              child: _AdminWelcomeCard(user: widget.user),
            ),
            const Expanded(
              child: _EmptyMessage(
                icon: Icons.admin_panel_settings_outlined,
                title: 'Antrean tiket belum tersedia',
                message: 'Hubungkan data untuk melihat laporan fasilitas.',
              ),
            ),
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

class _AdminWelcomeCard extends StatelessWidget {
  const _AdminWelcomeCard({required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = user.nama.trim().isEmpty ? 'Admin' : user.nama.trim();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(AppRadius.xxxl),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.25),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryDark,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    'Administrator',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.surface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Halo, $name',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: AppColors.surface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Kelola laporan dan bantu percepat penanganan fasilitas.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.surface.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          const CircleAvatar(
            radius: 25,
            backgroundColor: AppColors.surface,
            foregroundColor: AppColors.primaryDark,
            child: Icon(Icons.admin_panel_settings_outlined, size: 28),
          ),
        ],
      ),
    );
  }
}

class _AdminMetricCard extends StatelessWidget {
  const _AdminMetricCard({
    required this.icon,
    required this.label,
    required this.count,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final String label;
  final int count;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 19,
            backgroundColor: background,
            foregroundColor: color,
            child: Icon(icon, size: 20),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$count',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: AppColors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminAnalyticsPanel extends StatelessWidget {
  const _AdminAnalyticsPanel({required this.reports, required this.repository});

  final List<Report> reports;
  final ReportRepository repository;

  @override
  Widget build(BuildContext context) {
    final resolved = reports
        .where(
          (report) =>
              report.status == ReportStatus.resolved &&
              report.createdAt != null &&
              (report.resolvedAt ?? report.updatedAt) != null,
        )
        .toList();
    final slaEvaluated = resolved
        .where((report) => report.slaDeadline != null)
        .toList();
    final onTime = slaEvaluated
        .where(
          (report) => !(report.resolvedAt ?? report.updatedAt)!.isAfter(
            report.slaDeadline!,
          ),
        )
        .length;
    final slaPercent = slaEvaluated.isEmpty
        ? null
        : (onTime * 100 / slaEvaluated.length);
    final repairHours = resolved
        .map(
          (report) =>
              (report.resolvedAt ?? report.updatedAt)!
                  .difference(report.createdAt!)
                  .inMinutes /
              60,
        )
        .where((hours) => hours >= 0)
        .toList();
    final averageHours = repairHours.isEmpty
        ? null
        : repairHours.reduce((a, b) => a + b) / repairHours.length;

    final cutoff = DateTime.now().subtract(const Duration(days: 30));
    final recent = reports.where(
      (report) =>
          report.createdAt != null &&
          report.createdAt!.isAfter(cutoff) &&
          report.status != ReportStatus.cancelled &&
          report.status != ReportStatus.rejected,
    );
    final repeated = <(String, String), List<Report>>{};
    for (final report in recent) {
      repeated
          .putIfAbsent((report.locationId, report.categoryId), () => [])
          .add(report);
    }
    final recurringAlerts =
        repeated.values.where((group) => group.length >= 3).toList()
          ..sort((a, b) => b.length.compareTo(a.length));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Analitik & evaluasi SLA',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                _AnalyticsMetric(
                  label: 'Tepat SLA',
                  value: slaPercent == null
                      ? '—'
                      : '${slaPercent.toStringAsFixed(0)}%',
                  detail: '${slaEvaluated.length} tiket selesai',
                ),
                _AnalyticsMetric(
                  label: 'Rata-rata perbaikan',
                  value: averageHours == null
                      ? '—'
                      : '${averageHours.toStringAsFixed(1)} jam',
                  detail: 'dari tiket selesai',
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (!reports.any(
              (report) =>
                  report.status == ReportStatus.resolved &&
                  report.confirmedByReporter &&
                  report.assignedTeknisiUid?.isNotEmpty == true,
            ))
              Text(
                'Belum ada rating teknisi.',
                style: Theme.of(context).textTheme.bodySmall,
              )
            else
              FutureBuilder<Map<String, double>>(
                future: repository.getTechnicianAverageRatings(reports),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const Text('Rating teknisi belum dapat dihitung.');
                  }
                  if (!snapshot.hasData) {
                    return const LinearProgressIndicator();
                  }
                  if (snapshot.data!.isEmpty) {
                    return Text(
                      'Belum ada rating teknisi.',
                      style: Theme.of(context).textTheme.bodySmall,
                    );
                  }
                  return Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: snapshot.data!.entries
                        .map(
                          (entry) => Chip(
                            avatar: const Icon(Icons.star, size: 16),
                            label: Text(
                              '${_technicianName(entry.key, reports)} · ${entry.value.toStringAsFixed(1)}/5',
                            ),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
            if (recurringAlerts.isNotEmpty) ...[
              const Divider(height: AppSpacing.xl),
              Text(
                'Peringatan perawatan berulang · 30 hari',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              for (final group in recurringAlerts.take(3))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.build_circle_outlined),
                  title: Text(
                    '${group.first.namaObjek} · ${group.first.namaRuangan}',
                  ),
                  subtitle: Text(
                    'Dilaporkan ${group.length} kali. Rekomendasi: audit menyeluruh atau evaluasi penggantian unit.',
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  String _technicianName(String uid, List<Report> reports) {
    for (final report in reports) {
      if (report.assignedTeknisiUid == uid) {
        final name = report.assignedTeknisiNama?.trim();
        if (name != null && name.isNotEmpty) return name;
      }
    }
    return 'Teknisi';
  }
}

class _AnalyticsMetric extends StatelessWidget {
  const _AnalyticsMetric({
    required this.label,
    required this.value,
    required this.detail,
  });

  final String label;
  final String value;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 130),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          Text(value, style: Theme.of(context).textTheme.titleMedium),
          Text(detail, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _AdminFilters extends StatelessWidget {
  const _AdminFilters({
    required this.status,
    required this.priority,
    required this.categoryId,
    required this.reports,
    required this.onClear,
    required this.onStatusChanged,
    required this.onPriorityChanged,
    required this.onCategoryChanged,
  });

  final ReportStatus? status;
  final String? priority;
  final String? categoryId;
  final List<Report> reports;
  final VoidCallback onClear;
  final ValueChanged<ReportStatus?> onStatusChanged;
  final ValueChanged<String?> onPriorityChanged;
  final ValueChanged<String?> onCategoryChanged;

  @override
  Widget build(BuildContext context) {
    final categories = <String, String>{};
    for (final report in reports) {
      categories.putIfAbsent(report.categoryId, () => report.namaObjek);
    }
    final hasFilters = status != null || priority != null || categoryId != null;

    return Container(
      width: double.infinity,
      margin: AppSpacing.paddingHorizontalLg,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.tune_rounded,
                size: 18,
                color: AppColors.primary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Filter antrean',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              if (hasFilters)
                TextButton(onPressed: onClear, child: const Text('Atur ulang')),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              _FilterDropdown<ReportStatus?>(
                label: 'Status',
                value: status,
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('Semua status'),
                  ),
                  ...ReportStatus.values.map(
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text(value.label),
                    ),
                  ),
                ],
                onChanged: onStatusChanged,
              ),
              _FilterDropdown<String?>(
                label: 'Urgensi',
                value: priority,
                items: const [
                  DropdownMenuItem(value: null, child: Text('Semua urgensi')),
                  DropdownMenuItem(value: 'darurat', child: Text('Darurat')),
                  DropdownMenuItem(value: 'tinggi', child: Text('Tinggi')),
                  DropdownMenuItem(value: 'sedang', child: Text('Sedang')),
                  DropdownMenuItem(value: 'rendah', child: Text('Rendah')),
                ],
                onChanged: onPriorityChanged,
              ),
              _FilterDropdown<String?>(
                label: 'Kategori',
                value: categoryId,
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('Semua kategori'),
                  ),
                  ...categories.entries.map(
                    (entry) => DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                  ),
                ],
                onChanged: onCategoryChanged,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FilterDropdown<T> extends StatelessWidget {
  const _FilterDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 150),
      child: DropdownButtonFormField<T>(
        initialValue: value,
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
        ),
        items: items,
        onChanged: onChanged,
      ),
    );
  }
}

class _AdminReportCard extends StatelessWidget {
  const _AdminReportCard({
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
          if (report.fotoSebelumUrl.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            ReportPhoto(
              ref: report.fotoSebelumUrl,
              width: double.infinity,
              height: 160,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Text(report.deskripsi),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Pelapor: ${report.reporterName} · ${report.upvotesCount} upvote',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (report.status == ReportStatus.resolved &&
              report.confirmedByReporter) ...[
            const SizedBox(height: AppSpacing.md),
            _AdminReportFeedback(
              report: report,
              repository: context.read<ReportRepository>(),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ReportChatScreen(report: report, user: user),
              ),
            ),
            icon: const Icon(Icons.chat_bubble_outline_rounded),
            label: const Text('Chat Pelapor'),
          ),
          const SizedBox(height: AppSpacing.sm),
          _AdminActions(report: report, actorUid: actorUid),
        ],
      ),
    );
  }
}

class _AdminReportFeedback extends StatelessWidget {
  const _AdminReportFeedback({required this.report, required this.repository});

  final Report report;
  final ReportRepository repository;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StreamBuilder<ReportFeedback?>(
      stream: repository.watchReportFeedback(report.id, report.reporterUid),
      builder: (context, snapshot) {
        Widget content;
        if (snapshot.hasError) {
          content = Text(
            'Penilaian gagal dimuat. Periksa koneksi lalu buka tiket lagi.',
            style: theme.textTheme.bodySmall?.copyWith(color: AppColors.danger),
          );
        } else if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          content = const LinearProgressIndicator();
        } else {
          final feedback = snapshot.data;
          if (feedback == null) {
            content = Text(
              'Pelapor belum mengirim penilaian.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.muted,
              ),
            );
          } else {
            content = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ...List<Widget>.generate(
                      5,
                      (index) => Icon(
                        index < feedback.rating
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        color: AppColors.warning,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      '${feedback.rating}/5',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: AppColors.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  feedback.comment.isEmpty
                      ? 'Tidak ada komentar.'
                      : feedback.comment,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.ink,
                  ),
                ),
                if (feedback.createdAt case final createdAt?)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Text(
                      'Dikirim ${_formatFeedbackDate(createdAt)}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.muted,
                      ),
                    ),
                  ),
              ],
            );
          }
        }

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.surfaceVariant,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Umpan balik Pelapor',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              content,
            ],
          ),
        );
      },
    );
  }
}

String _formatFeedbackDate(DateTime dateTime) {
  final local = dateTime.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$day/$month/${local.year} $hour:$minute';
}

class _StatusAndPriority extends StatelessWidget {
  const _StatusAndPriority({required this.report});

  final Report report;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        Chip(
          avatar: const Icon(Icons.info_outline, size: 16),
          label: Text(report.status.label),
        ),
        Chip(
          label: Text('Prioritas: ${report.prioritas}'),
          backgroundColor: _priorityContainer(report.prioritas),
        ),
        if (report.assignedTeknisiNama != null &&
            report.assignedTeknisiNama!.isNotEmpty)
          Chip(
            avatar: const Icon(Icons.engineering_outlined, size: 16),
            label: Text(report.assignedTeknisiNama!),
          ),
      ],
    );
  }

  static Color _priorityContainer(String priority) {
    switch (priority.toLowerCase()) {
      case 'darurat':
        return AppColors.dangerContainer;
      case 'tinggi':
        return AppColors.warningContainer;
      case 'sedang':
        return AppColors.infoContainer;
      default:
        return AppColors.successContainer;
    }
  }
}

class _AdminActions extends StatelessWidget {
  const _AdminActions({required this.report, required this.actorUid});

  final Report report;
  final String actorUid;

  Future<void> _update(
    BuildContext context,
    ReportStatus status, {
    String catatan = '',
    String? teknisiUid,
  }) async {
    try {
      await context.read<ReportService>().updateReportStatus(
        reportId: report.id,
        actorUid: actorUid,
        newStatus: status,
        catatan: catatan,
        assignedTeknisiUid: teknisiUid,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Status tiket ${report.ticketNumber} diperbarui.'),
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Future<void> _reject(BuildContext context) async {
    final controller = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Tolak laporan'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Alasan penolakan',
            hintText: 'Tuliskan alasan penolakan',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Tolak'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (note != null && note.isNotEmpty && context.mounted) {
      await _update(context, ReportStatus.rejected, catatan: note);
    }
  }

  Future<void> _assign(BuildContext context) async {
    try {
      final technicians = await context.read<ReportRepository>().listTeknisi();
      if (!context.mounted) return;
      final selected = await showDialog<AppUser>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: const Text('Pilih Teknisi'),
          children: technicians.isEmpty
              ? const [
                  Padding(
                    padding: EdgeInsets.all(AppSpacing.xl),
                    child: Text('Belum ada akun teknisi.'),
                  ),
                ]
              : technicians
                    .map(
                      (technician) => SimpleDialogOption(
                        onPressed: () =>
                            Navigator.pop(dialogContext, technician),
                        child: ListTile(
                          leading: const Icon(Icons.engineering_outlined),
                          title: Text(technician.nama),
                          subtitle: Text(technician.email),
                        ),
                      ),
                    )
                    .toList(),
        ),
      );
      if (selected != null && context.mounted) {
        await _update(context, ReportStatus.assigned, teknisiUid: selected.uid);
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    switch (report.status) {
      case ReportStatus.reported:
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            FilledButton.icon(
              onPressed: () => _update(context, ReportStatus.verified),
              icon: const Icon(Icons.verified_outlined),
              label: const Text('Verifikasi'),
            ),
            OutlinedButton.icon(
              onPressed: () => _reject(context),
              icon: const Icon(Icons.close),
              label: const Text('Tolak'),
            ),
          ],
        );
      case ReportStatus.verified:
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            FilledButton.icon(
              onPressed: () => _assign(context),
              icon: const Icon(Icons.assignment_ind_outlined),
              label: const Text('Tugaskan Teknisi'),
            ),
            OutlinedButton.icon(
              onPressed: () => _reject(context),
              icon: const Icon(Icons.close),
              label: const Text('Tolak'),
            ),
          ],
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

class _PriorityIcon extends StatelessWidget {
  const _PriorityIcon({required this.priority});

  final String priority;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (priority.toLowerCase()) {
      'darurat' => (AppColors.dangerContainer, AppColors.danger),
      'tinggi' => (AppColors.warningContainer, AppColors.warning),
      'sedang' => (AppColors.infoContainer, AppColors.info),
      _ => (AppColors.successContainer, AppColors.success),
    };
    return CircleAvatar(
      backgroundColor: background,
      foregroundColor: foreground,
      child: Text(
        priority.isNotEmpty ? priority.substring(0, 1).toUpperCase() : '-',
      ),
    );
  }
}

class _EmptyMessage extends StatelessWidget {
  const _EmptyMessage({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: AppSpacing.paddingAllXl,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.xl),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.xxl),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  color: AppColors.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 36, color: AppColors.primary),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UserRoleManagementSheet extends StatefulWidget {
  const _UserRoleManagementSheet({
    required this.currentAdminUid,
    required this.repository,
  });

  final String currentAdminUid;
  final ReportRepository repository;

  @override
  State<_UserRoleManagementSheet> createState() =>
      _UserRoleManagementSheetState();
}

class _UserRoleManagementSheetState extends State<_UserRoleManagementSheet> {
  String _search = '';
  final Set<String> _updatingUids = {};

  Future<void> _changeRole(AppUser target, UserRole newRole) async {
    if (_updatingUids.contains(target.uid)) return;
    final newSubRole = switch (newRole) {
      UserRole.admin => 'admin',
      UserRole.teknisi => 'teknisi',
      UserRole.pelapor =>
        (target.subRole == 'dosen' || target.subRole == 'staf')
            ? target.subRole
            : 'mahasiswa',
    };
    setState(() => _updatingUids.add(target.uid));
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.repository.updateUserRole(
        uid: target.uid,
        role: newRole,
        subRole: newSubRole,
      );
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Peran ${target.nama} diubah ke ${newRole.name.toUpperCase()}.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Gagal mengubah peran: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingUids.remove(target.uid));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (context, scrollController) => Padding(
          padding: AppSpacing.paddingAllLg,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Kelola Peran Pengguna',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Ubah peran akun terdaftar menjadi Pelapor, Teknisi, atau Admin.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                decoration: const InputDecoration(
                  hintText: 'Cari nama atau email…',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
                onChanged: (value) =>
                    setState(() => _search = value.trim().toLowerCase()),
              ),
              const SizedBox(height: AppSpacing.md),
              Expanded(
                child: StreamBuilder<List<AppUser>>(
                  stream: widget.repository.watchAllUsers(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Center(
                        child: Text(
                          'Daftar pengguna gagal dimuat.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.danger,
                          ),
                        ),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final users = snapshot.data!
                        .where((u) => u.uid != widget.currentAdminUid)
                        .where((u) {
                          if (_search.isEmpty) return true;
                          return u.nama.toLowerCase().contains(_search) ||
                              u.email.toLowerCase().contains(_search);
                        })
                        .toList();
                    if (users.isEmpty) {
                      return Center(
                        child: Text(
                          'Tidak ada pengguna yang cocok.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.muted,
                          ),
                        ),
                      );
                    }
                    return ListView.separated(
                      controller: scrollController,
                      itemCount: users.length,
                      separatorBuilder: (_, __) =>
                          const SizedBox(height: AppSpacing.sm),
                      itemBuilder: (context, index) {
                        final item = users[index];
                        final busy = _updatingUids.contains(item.uid);
                        return Container(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceVariant,
                            borderRadius: BorderRadius.circular(AppRadius.lg),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.nama.isEmpty
                                          ? '(Tanpa nama)'
                                          : item.nama,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(color: AppColors.ink),
                                    ),
                                    Text(
                                      item.email,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(color: AppColors.muted),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              if (busy)
                                const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              else
                                DropdownButton<UserRole>(
                                  value: item.role,
                                  underline: const SizedBox.shrink(),
                                  items: const [
                                    DropdownMenuItem(
                                      value: UserRole.pelapor,
                                      child: Text('Pelapor'),
                                    ),
                                    DropdownMenuItem(
                                      value: UserRole.teknisi,
                                      child: Text('Teknisi'),
                                    ),
                                    DropdownMenuItem(
                                      value: UserRole.admin,
                                      child: Text('Admin'),
                                    ),
                                  ],
                                  onChanged: (role) {
                                    if (role != null && role != item.role) {
                                      _changeRole(item, role);
                                    }
                                  },
                                ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
