import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../models/report_models.dart';
import '../../services/ai_classifier_service.dart';
import '../../services/photo_store.dart';
import '../../services/report_repository.dart';
import '../../services/report_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_top_bar.dart';
import '../tracking/photo_preview_dialog.dart';
import 'widgets/role_dashboard_cards.dart';

class TeknisiDashboard extends StatefulWidget {
  const TeknisiDashboard({super.key, required this.user});

  final AppUser user;

  @override
  State<TeknisiDashboard> createState() => _TeknisiDashboardState();
}

class _TeknisiDashboardState extends State<TeknisiDashboard> {
  ReportRepository? _repository;
  Stream<List<Report>>? _reportsStream;
  String? _trackedUid;
  bool _missingRepository = false;

  void _syncStream({bool force = false}) {
    ReportRepository? repo;
    var missing = false;
    try {
      repo = context.read<ReportRepository>();
    } on ProviderNotFoundException {
      repo = null;
      missing = true;
    }

    if (!force &&
        _missingRepository == missing &&
        identical(repo, _repository) &&
        _trackedUid == widget.user.uid) {
      return;
    }

    _repository = repo;
    _missingRepository = missing;
    _trackedUid = widget.user.uid;
    _reportsStream = repo?.watchReportsForTeknisi(widget.user.uid);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncStream();
  }

  @override
  void didUpdateWidget(covariant TeknisiDashboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user.uid != widget.user.uid) {
      _syncStream(force: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_missingRepository || _reportsStream == null) {
      return _TechnicianScaffold(
        user: widget.user,
        body: const _TechnicianUnavailable(),
      );
    }

    return _TechnicianScaffold(
      user: widget.user,
      body: _TechnicianTaskList(user: widget.user, reports: _reportsStream!),
    );
  }
}

class _TechnicianScaffold extends StatelessWidget {
  const _TechnicianScaffold({required this.user, required this.body});

  final AppUser user;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceVariant,
      appBar: AppTopBar(
        title: 'Tugas Teknisi',
        profileUid: user.uid,
        userName: user.nama,
        photoUrl: user.photoUrl,
      ),
      body: body,
    );
  }
}

class _TechnicianTaskList extends StatefulWidget {
  const _TechnicianTaskList({required this.user, required this.reports});

  final AppUser user;
  final Stream<List<Report>> reports;

  @override
  State<_TechnicianTaskList> createState() => _TechnicianTaskListState();
}

class _TechnicianTaskListState extends State<_TechnicianTaskList> {
  ReportStatus? _statusFilter;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Report>>(
      stream: widget.reports,
      builder: (context, snapshot) {
        final reports = snapshot.data ?? const <Report>[];
        final assignedCount = reports
            .where((report) => report.status == ReportStatus.assigned)
            .length;
        final inProgressCount = reports
            .where((report) => report.status == ReportStatus.inProgress)
            .length;
        final visibleReports = _statusFilter == null
            ? reports
            : reports
                  .where((report) => report.status == _statusFilter)
                  .toList();

        return SafeArea(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      RoleWelcomeBanner(
                        user: widget.user,
                        roleBadge: 'Teknisi Lapangan',
                        fallbackName: 'Teknisi',
                        subtitle:
                            'Siap membantu fasilitas kampus tetap nyaman.',
                        icon: Icons.engineering_outlined,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        children: [
                          Expanded(
                            child: RoleMetricCard(
                              icon: Icons.assignment_outlined,
                              label: 'Ditugaskan',
                              count: assignedCount,
                              color: AppColors.warning,
                              background: AppColors.warningContainer,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: RoleMetricCard(
                              icon: Icons.handyman_outlined,
                              label: 'Dikerjakan',
                              count: inProgressCount,
                              color: AppColors.info,
                              background: AppColors.infoContainer,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Daftar tugas',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          if (snapshot.hasData)
                            Text(
                              '${visibleReports.length} tiket',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: AppColors.muted),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _StatusFilterChip(
                              label: 'Semua',
                              selected: _statusFilter == null,
                              onSelected: () =>
                                  setState(() => _statusFilter = null),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            _StatusFilterChip(
                              label: 'Ditugaskan',
                              selected: _statusFilter == ReportStatus.assigned,
                              onSelected: () => setState(
                                () => _statusFilter = ReportStatus.assigned,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            _StatusFilterChip(
                              label: 'Dikerjakan',
                              selected:
                                  _statusFilter == ReportStatus.inProgress,
                              onSelected: () => setState(
                                () => _statusFilter = ReportStatus.inProgress,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (snapshot.hasError)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: _TechnicianEmptyState(
                    icon: Icons.cloud_off_outlined,
                    title: 'Tugas gagal dimuat',
                    message: 'Periksa koneksi internet lalu coba lagi nanti.',
                  ),
                )
              else if (!snapshot.hasData)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (visibleReports.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _TechnicianEmptyState(
                    icon: Icons.inbox_outlined,
                    title: _statusFilter == null
                        ? 'Belum ada tugas'
                        : 'Tidak ada tugas pada status ini',
                    message: _statusFilter == null
                        ? 'Tugas baru akan muncul di sini setelah admin menugaskan tiket kepada Anda.'
                        : 'Tiket dengan status ini akan muncul di sini.',
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.xs,
                    AppSpacing.lg,
                    AppSpacing.xl,
                  ),
                  sliver: SliverList.separated(
                    itemCount: visibleReports.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (_, index) => _TechnicianReportCard(
                      key: ValueKey(visibleReports[index].id),
                      report: visibleReports[index],
                      actorUid: widget.user.uid,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _StatusFilterChip extends StatelessWidget {
  const _StatusFilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      showCheckmark: false,
      selectedColor: AppColors.primaryContainer,
      labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: selected ? AppColors.primary : AppColors.muted,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
      ),
      side: BorderSide(
        color: selected
            ? AppColors.primary.withValues(alpha: 0.35)
            : AppColors.border,
      ),
    );
  }
}

class _TechnicianEmptyState extends StatelessWidget {
  const _TechnicianEmptyState({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
                style: theme.textTheme.titleMedium,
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
      ),
    );
  }
}

class _TechnicianUnavailable extends StatelessWidget {
  const _TechnicianUnavailable();

  @override
  Widget build(BuildContext context) {
    return const _TechnicianEmptyState(
      icon: Icons.assignment_outlined,
      title: 'Tugas belum tersedia',
      message: 'Daftar tugas perbaikan akan ditampilkan di sini.',
    );
  }
}

class _TechnicianReportCard extends StatefulWidget {
  const _TechnicianReportCard({
    super.key,
    required this.report,
    required this.actorUid,
  });

  final Report report;
  final String actorUid;

  @override
  State<_TechnicianReportCard> createState() => _TechnicianReportCardState();
}

class _TechnicianReportCardState extends State<_TechnicianReportCard> {
  static const _requestTimeout = Duration(seconds: 30);

  bool _loading = false;
  bool _choosingSource = false;

  void _notify(ScaffoldMessengerState messenger, String message) {
    if (!messenger.mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _startWork() async {
    if (_loading || _choosingSource) return;
    final messenger = ScaffoldMessenger.of(context);
    final reportService = context.read<ReportService>();
    setState(() => _loading = true);
    try {
      await reportService
          .updateReportStatus(
            reportId: widget.report.id,
            actorUid: widget.actorUid,
            newStatus: ReportStatus.inProgress,
            catatan: 'Teknisi mulai mengerjakan tiket.',
          )
          .timeout(_requestTimeout);
      _notify(messenger, 'Pengerjaan dimulai.');
    } catch (error) {
      _notify(
        messenger,
        friendlyErrorMessage(error, fallback: 'Gagal memulai pengerjaan.'),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resolveWithPhoto() async {
    if (_loading || _choosingSource) return;
    _choosingSource = true;
    ImageSource? source;
    try {
      source = await showModalBottomSheet<ImageSource>(
        context: context,
        builder: (sheetContext) => SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Ambil dari kamera'),
                onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Pilih dari galeri'),
                onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
              ),
            ],
          ),
        ),
      );
    } finally {
      _choosingSource = false;
    }
    if (source == null || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    PhotoStore photoStore;
    try {
      photoStore = context.read<PhotoStore>();
    } on ProviderNotFoundException {
      photoStore = FirestorePhotoStore.shared;
    }
    ImagePicker picker;
    try {
      picker = context.read<ImagePicker?>() ?? ImagePicker();
    } catch (_) {
      picker = ImagePicker();
    }
    final reportService = context.read<ReportService>();
    final ai = context.read<AiClassifierService?>();

    setState(() => _loading = true);
    try {
      final picked = await picker.pickImage(
        source: source,
        imageQuality: 100,
        requestFullMetadata: false,
      );
      if (picked == null) {
        _notify(messenger, 'Foto bukti belum dipilih.');
        return;
      }

      final file = File(picked.path);
      final Uint8List afterBytes = await photoStore.compressForAnalysis(file);

      if (ai != null) {
        RepairPhotoAssessment? assessment;
        if (PhotoStore.isPhotoRef(widget.report.fotoSebelumUrl)) {
          try {
            final before = await photoStore
                .loadPhoto(widget.report.fotoSebelumUrl)
                .timeout(_requestTimeout);
            assessment = await ai
                .compareRepairPhotos(before: before, after: afterBytes)
                .timeout(_requestTimeout);
          } catch (_) {
            _notify(
              messenger,
              'AI belum dapat membandingkan foto. Periksa bukti secara manual sebelum melanjutkan.',
            );
          }
        } else {
          _notify(
            messenger,
            'Foto awal berbentuk tautan eksternal; periksa bukti perbaikan secara manual sebelum menutup tiket.',
          );
        }
        if (!mounted) return;
        final approved = await _confirmPhotoAssessment(assessment);
        if (!approved || !mounted) return;
      }

      final photoRef = await photoStore
          .uploadCompressedBytes(
            afterBytes,
            scope: 'report',
            reportId: widget.report.id,
          )
          .timeout(_requestTimeout);
      await reportService
          .updateReportStatus(
            reportId: widget.report.id,
            actorUid: widget.actorUid,
            newStatus: ReportStatus.resolved,
            catatan: 'Perbaikan selesai dan bukti foto dilampirkan.',
            fotoSesudahUrl: photoRef,
          )
          .timeout(_requestTimeout);
      _notify(messenger, 'Tiket berhasil diselesaikan.');
    } catch (error) {
      _notify(
        messenger,
        friendlyErrorMessage(error, fallback: 'Gagal menyelesaikan tiket.'),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _confirmPhotoAssessment(
    RepairPhotoAssessment? assessment,
  ) async {
    final verified =
        assessment != null && assessment.sameFacility && assessment.repaired;
    final title = verified
        ? 'Bukti terlihat sesuai'
        : assessment == null
        ? 'Verifikasi AI tidak tersedia'
        : 'Bukti perlu diperiksa ulang';
    final message =
        assessment?.summary ??
        'Periksa sendiri apakah foto sesudah menunjukkan fasilitas yang sama dan hasil perbaikannya jelas.';
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            icon: Icon(
              verified ? Icons.verified_outlined : Icons.warning_amber_rounded,
            ),
            title: Text(title),
            content: SingleChildScrollView(child: Text(message)),
            actions: [
              if (assessment != null && !verified) ...[
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Tetap tutup tiket'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Pilih foto lain'),
                ),
              ] else ...[
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Periksa lagi'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Tutup tiket'),
                ),
              ],
            ],
          ),
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    return Card(
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.xs,
        ),
        leading: const CircleAvatar(
          backgroundColor: AppColors.infoContainer,
          foregroundColor: AppColors.info,
          child: Icon(Icons.build_outlined),
        ),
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
          Align(
            alignment: Alignment.centerLeft,
            child: Chip(
              avatar: const Icon(Icons.info_outline, size: 16),
              label: Text(report.status.label),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (report.fotoSebelumUrl.trim().isNotEmpty) ...[
            Text(
              'Foto kerusakan awal',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            ExpandableReportPhoto(
              ref: report.fotoSebelumUrl.trim(),
              title: 'Foto kerusakan awal',
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Text(report.deskripsi),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Pelapor (${report.reporterSubRole.isEmpty ? 'pelapor' : report.reporterSubRole})',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (report.fotoSesudahUrl != null &&
              report.fotoSesudahUrl!.trim().isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              'Foto hasil perbaikan',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            ExpandableReportPhoto(
              ref: report.fotoSesudahUrl!.trim(),
              title: 'Foto hasil perbaikan',
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          if (_loading)
            const Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (report.status == ReportStatus.assigned)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _startWork,
                icon: const Icon(Icons.play_arrow),
                label: const Text('Mulai Kerjakan'),
              ),
            )
          else if (report.status == ReportStatus.inProgress)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _resolveWithPhoto,
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('Selesaikan dengan Foto'),
              ),
            )
          else
            Text(
              report.confirmedByReporter
                  ? 'Sudah dikonfirmasi selesai oleh pelapor.'
                  : 'Menunggu konfirmasi pelapor.',
            ),
        ],
      ),
    );
  }
}
