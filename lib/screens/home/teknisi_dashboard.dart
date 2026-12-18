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
import '../../theme/app_icon_size.dart';
import '../../theme/app_priority_style.dart';
import '../../theme/app_spacing.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/empty_state_card.dart';
import '../../widgets/report_location_box.dart';
import '../tracking/photo_preview_dialog.dart';
import '../tracking/report_tracking_screen.dart';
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

  void _retryStream() {
    setState(() => _syncStream(force: true));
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
      body: _TechnicianTaskList(
        user: widget.user,
        reports: _reportsStream!,
        onRetry: _retryStream,
      ),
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
  const _TechnicianTaskList({
    required this.user,
    required this.reports,
    required this.onRetry,
  });

  final AppUser user;
  final Stream<List<Report>> reports;
  final VoidCallback onRetry;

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
                  child: _TechnicianTaskHeader(
                    user: widget.user,
                    assignedCount: assignedCount,
                    inProgressCount: inProgressCount,
                    hasData: snapshot.hasData,
                    visibleCount: visibleReports.length,
                    statusFilter: _statusFilter,
                    onFilterChanged: (status) =>
                        setState(() => _statusFilter = status),
                  ),
                ),
              ),
              _TechnicianTaskContentSliver(
                snapshot: snapshot,
                visibleReports: visibleReports,
                statusFilter: _statusFilter,
                user: widget.user,
                onRetry: widget.onRetry,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TechnicianTaskHeader extends StatelessWidget {
  const _TechnicianTaskHeader({
    required this.user,
    required this.assignedCount,
    required this.inProgressCount,
    required this.hasData,
    required this.visibleCount,
    required this.statusFilter,
    required this.onFilterChanged,
  });

  final AppUser user;
  final int assignedCount;
  final int inProgressCount;
  final bool hasData;
  final int visibleCount;
  final ReportStatus? statusFilter;
  final ValueChanged<ReportStatus?> onFilterChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RoleWelcomeBanner(
          user: user,
          roleBadge: 'Teknisi Lapangan',
          fallbackName: 'Teknisi',
          subtitle: 'Siap membantu fasilitas kampus tetap nyaman.',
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
            if (hasData)
              Text(
                '$visibleCount tiket',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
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
                selected: statusFilter == null,
                onSelected: () => onFilterChanged(null),
              ),
              const SizedBox(width: AppSpacing.sm),
              _StatusFilterChip(
                label: 'Ditugaskan',
                selected: statusFilter == ReportStatus.assigned,
                onSelected: () => onFilterChanged(ReportStatus.assigned),
              ),
              const SizedBox(width: AppSpacing.sm),
              _StatusFilterChip(
                label: 'Dikerjakan',
                selected: statusFilter == ReportStatus.inProgress,
                onSelected: () => onFilterChanged(ReportStatus.inProgress),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TechnicianTaskContentSliver extends StatelessWidget {
  const _TechnicianTaskContentSliver({
    required this.snapshot,
    required this.visibleReports,
    required this.statusFilter,
    required this.user,
    required this.onRetry,
  });

  final AsyncSnapshot<List<Report>> snapshot;
  final List<Report> visibleReports;
  final ReportStatus? statusFilter;
  final AppUser user;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (snapshot.hasError) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: EmptyStateCard(
          icon: Icons.cloud_off_outlined,
          title: 'Tugas gagal dimuat',
          message: 'Periksa koneksi internet lalu coba lagi nanti.',
          action: OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: AppIconSize.md),
            label: const Text('Coba lagi'),
          ),
        ),
      );
    }
    if (!snapshot.hasData) {
      return const SliverFillRemaining(
        hasScrollBody: false,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (visibleReports.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: EmptyStateCard(
          icon: Icons.inbox_outlined,
          title: statusFilter == null
              ? 'Belum ada tugas'
              : 'Tidak ada tugas pada status ini',
          message: statusFilter == null
              ? 'Tugas baru akan muncul di sini setelah admin menugaskan tiket kepada Anda.'
              : 'Tiket dengan status ini akan muncul di sini.',
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.xl,
      ),
      sliver: SliverList.separated(
        itemCount: visibleReports.length,
        separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
        itemBuilder: (_, index) => _TechnicianReportCard(
          key: ValueKey(visibleReports[index].id),
          report: visibleReports[index],
          user: user,
        ),
      ),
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

class _TechnicianUnavailable extends StatelessWidget {
  const _TechnicianUnavailable();

  @override
  Widget build(BuildContext context) {
    return const EmptyStateCard(
      icon: Icons.assignment_outlined,
      title: 'Tugas belum tersedia',
      message: 'Daftar tugas perbaikan akan ditampilkan di sini.',
    );
  }
}

enum _PhotoVerificationDecision { approve, retryAi, cancel }

class _TechnicianReportCard extends StatefulWidget {
  const _TechnicianReportCard({
    super.key,
    required this.report,
    required this.user,
  });

  final Report report;
  final AppUser user;

  @override
  State<_TechnicianReportCard> createState() => _TechnicianReportCardState();
}

class _TechnicianReportCardState extends State<_TechnicianReportCard> {
  static const _requestTimeout = Duration(seconds: 30);
  static const _aiVerificationTimeout = Duration(seconds: 60);

  String get _actorUid => widget.user.uid;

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
            actorUid: _actorUid,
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
        final hasInternalBeforePhoto = PhotoStore.isPhotoRef(
          widget.report.fotoSebelumUrl,
        );
        Uint8List? beforeBytes;
        while (mounted) {
          RepairPhotoAssessment? assessment;
          String? failureMessage;
          if (hasInternalBeforePhoto) {
            try {
              beforeBytes ??= await photoStore
                  .loadPhoto(widget.report.fotoSebelumUrl)
                  .timeout(_requestTimeout);
              final verification = await ai
                  .verifyRepairPhotos(before: beforeBytes, after: afterBytes)
                  .timeout(_aiVerificationTimeout);
              assessment = verification.assessment;
              failureMessage = verification.errorMessage;
            } catch (error) {
              failureMessage = friendlyErrorMessage(
                error,
                fallback:
                    'AI belum dapat membandingkan foto. Periksa bukti secara manual sebelum melanjutkan.',
              );
            }
          } else {
            failureMessage =
                'Foto awal berbentuk tautan eksternal; periksa bukti perbaikan secara manual sebelum menutup tiket.';
          }
          if (!mounted) return;
          final decision = await _confirmPhotoAssessment(
            assessment,
            errorMessage: failureMessage,
            canRetry: hasInternalBeforePhoto,
          );
          if (decision == _PhotoVerificationDecision.retryAi) continue;
          if (decision != _PhotoVerificationDecision.approve || !mounted) {
            return;
          }
          break;
        }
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
            actorUid: _actorUid,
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

  Future<_PhotoVerificationDecision> _confirmPhotoAssessment(
    RepairPhotoAssessment? assessment, {
    String? errorMessage,
    bool canRetry = false,
  }) async {
    final verified =
        assessment != null && assessment.sameFacility && assessment.repaired;
    final title = verified
        ? 'Bukti terlihat sesuai'
        : assessment == null
        ? 'Verifikasi AI tidak tersedia'
        : 'Bukti perlu diperiksa ulang';
    final unavailableBody = (errorMessage != null && errorMessage.isNotEmpty)
        ? '$errorMessage\n\n'
              'Periksa sendiri apakah foto sesudah menunjukkan fasilitas yang sama dan hasil perbaikannya jelas.'
        : 'Periksa sendiri apakah foto sesudah menunjukkan fasilitas yang sama dan hasil perbaikannya jelas.';
    final message = assessment?.summary ?? unavailableBody;
    return await showDialog<_PhotoVerificationDecision>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            icon: Icon(
              verified ? Icons.verified_outlined : Icons.warning_amber_rounded,
            ),
            title: Text(title),
            content: SingleChildScrollView(child: Text(message)),
            actions: [
              if (assessment == null && canRetry)
                OutlinedButton(
                  onPressed: () => Navigator.pop(
                    dialogContext,
                    _PhotoVerificationDecision.retryAi,
                  ),
                  child: const Text('Coba verifikasi lagi'),
                ),
              if (assessment != null && !verified) ...[
                TextButton(
                  onPressed: () => Navigator.pop(
                    dialogContext,
                    _PhotoVerificationDecision.approve,
                  ),
                  child: const Text('Tetap tutup tiket'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(
                    dialogContext,
                    _PhotoVerificationDecision.cancel,
                  ),
                  child: const Text('Pilih foto lain'),
                ),
              ] else ...[
                TextButton(
                  onPressed: () => Navigator.pop(
                    dialogContext,
                    _PhotoVerificationDecision.cancel,
                  ),
                  child: const Text('Periksa lagi'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(
                    dialogContext,
                    _PhotoVerificationDecision.approve,
                  ),
                  child: const Text('Tutup tiket'),
                ),
              ],
            ],
          ),
        ) ??
        _PhotoVerificationDecision.cancel;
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
          maxLines: 3,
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
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                Chip(
                  avatar: const Icon(Icons.info_outline, size: AppIconSize.sm),
                  label: Text(report.status.label),
                ),
                Chip(
                  label: Text(
                    'Prioritas: ${report.prioritas}',
                    style: TextStyle(
                      color: AppPriorityStyle.of(report.prioritas).foreground,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  backgroundColor: AppPriorityStyle.of(
                    report.prioritas,
                  ).background,
                ),
                Chip(
                  avatar: const Icon(
                    Icons.schedule_rounded,
                    size: AppIconSize.sm,
                  ),
                  label: Text('SLA ${report.targetSlaJam} jam'),
                ),
              ],
            ),
          ),
          _TechnicianReportBody(report: report),
          const SizedBox(height: AppSpacing.md),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      ReportTrackingScreen(report: report, user: widget.user),
                ),
              ),
              icon: const Icon(Icons.description_outlined),
              label: const Text('Detail Tugas'),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          _TechnicianReportActionFooter(
            report: report,
            loading: _loading,
            onStartWork: _startWork,
            onResolveWithPhoto: _resolveWithPhoto,
          ),
        ],
      ),
    );
  }
}

class _TechnicianReportBody extends StatelessWidget {
  const _TechnicianReportBody({required this.report});

  final Report report;

  @override
  Widget build(BuildContext context) {
    final beforeUrl = report.fotoSebelumUrl.trim();
    final afterUrl = report.fotoSesudahUrl?.trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.sm),
        ReportLocationBox(
          namaGedung: report.namaGedung,
          namaRuangan: report.namaRuangan,
          kodeRuangan: report.kodeRuangan,
          compact: true,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (beforeUrl.isNotEmpty) ...[
          Text(
            'Foto kerusakan awal',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: AppSpacing.xs),
          ExpandableReportPhoto(ref: beforeUrl, title: 'Foto kerusakan awal'),
        ],
        const SizedBox(height: AppSpacing.sm),
        Text(report.deskripsi),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Pelapor (${report.reporterSubRole.isEmpty ? 'pelapor' : report.reporterSubRole})',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (afterUrl.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Text(
            'Foto hasil perbaikan',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: AppSpacing.xs),
          ExpandableReportPhoto(ref: afterUrl, title: 'Foto hasil perbaikan'),
        ],
      ],
    );
  }
}

class _TechnicianReportActionFooter extends StatelessWidget {
  const _TechnicianReportActionFooter({
    required this.report,
    required this.loading,
    required this.onStartWork,
    required this.onResolveWithPhoto,
  });

  final Report report;
  final bool loading;
  final VoidCallback onStartWork;
  final VoidCallback onResolveWithPhoto;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (report.status == ReportStatus.assigned) {
      return AppButton(
        label: 'Mulai Kerjakan',
        icon: Icons.play_arrow,
        onPressed: onStartWork,
      );
    }
    if (report.status == ReportStatus.inProgress) {
      return AppButton(
        label: 'Selesaikan dengan Foto',
        icon: Icons.check_circle_outline,
        onPressed: onResolveWithPhoto,
      );
    }
    return Text(
      report.confirmedByReporter
          ? 'Sudah dikonfirmasi selesai oleh pelapor.'
          : 'Menunggu konfirmasi pelapor.',
    );
  }
}
