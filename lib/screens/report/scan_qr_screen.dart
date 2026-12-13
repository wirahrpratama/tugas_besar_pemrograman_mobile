import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../../models/report_models.dart';
import '../../services/report_repository.dart';
import '../../services/report_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_icon_size.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_top_bar.dart';
import 'create_report_screen.dart';
import 'select_location_screen.dart';

/// Layar pindai QR ruangan.
///
/// Kamera + bingkai bidik + senter + penanganan izin kamera. Isi QR dicocokkan
/// ke master `locations` lewat [ReportRepository.getLocationByQr]; bila cocok,
/// panel ruangan tampil dengan tombol "Lanjut buat laporan". Bila QR tidak
/// terbaca atau kamera tidak bisa dipakai, pengguna bisa memilih ruangan
/// manual lewat [SelectLocationScreen].
class ScanQrScreen extends StatefulWidget {
  const ScanQrScreen({super.key, required this.user, this.initialCategoryId});

  final AppUser user;
  final String? initialCategoryId;

  @override
  State<ScanQrScreen> createState() => _ScanQrScreenState();
}

class _ScanQrScreenState extends State<ScanQrScreen>
    with WidgetsBindingObserver {
  /// Lama QR yang ditolak diabaikan, supaya QR asing yang masih di depan
  /// kamera tidak memicu SnackBar dan query Firestore berulang-ulang.
  static const _rejectCooldown = Duration(seconds: 3);

  // Controller memegang sesi kamera native, jadi dibuat sekali di initState
  // dan wajib dibebaskan di dispose (sama seperti TextEditingController).
  late final MobileScannerController _controller;

  /// Kunci agar satu QR tidak diproses berkali-kali: `onDetect` bisa
  /// terpanggil beruntun selama QR yang sama masih di depan kamera, dan
  /// kunci ini menahan deteksi baru selama `await getLocationByQr` berjalan.
  bool _isProcessing = false;

  /// Ruangan hasil pencocokan QR. Selama tidak null, panel ruangan tampil dan
  /// deteksi baru diabaikan sampai pengguna menekan "Pindai lagi".
  CampusLocation? _foundLocation;

  /// Isi QR yang baru saja ditolak (tidak dikenal atau gagal diperiksa).
  /// Diabaikan selama [_rejectCooldown], lalu dihapus oleh [_rejectTimer].
  String? _rejectedValue;
  Timer? _rejectTimer;

  /// True saat layar lain (form laporan) sedang di atas layar ini, supaya
  /// kamera tidak dinyalakan lagi ketika app kembali dari background.
  bool _isCoveredByOtherRoute = false;

  @override
  void initState() {
    super.initState();
    // autoStart: false. Bila true, MobileScanner memanggil start() di tengah
    // fase build dan mengubah `value` controller, padahal tombol senter di
    // AppBar ikut mendengarkan controller -> assert "setState() called during
    // build". start() manual di bawah menunggu widget terpasang dulu.
    _controller = MobileScannerController(
      autoStart: false,
      formats: const [BarcodeFormat.qrCode],
      detectionSpeed: DetectionSpeed.normal,
    );
    // Karena controller kita berikan sendiri, widget MobileScanner TIDAK
    // memantau lifecycle app; layar ini yang menyalakan/mematikan kamera.
    WidgetsBinding.instance.addObserver(this);
    unawaited(_startCamera());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Belum ada izin (atau dialog izin sedang tampil): jangan ikut campur.
    if (!_controller.value.hasCameraPermission || _isCoveredByOtherRoute) {
      return;
    }
    switch (state) {
      case AppLifecycleState.resumed:
        unawaited(_startCamera());
      case AppLifecycleState.inactive:
        unawaited(_controller.stop());
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _rejectTimer?.cancel();
    unawaited(_controller.dispose());
    super.dispose();
  }

  Future<void> _startCamera() async {
    try {
      await _controller.start();
    } on MobileScannerException {
      // Kegagalan start (mis. izin ditolak) sudah tercatat di
      // `_controller.value.error` dan ditampilkan oleh `_buildCameraError`.
    }
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_isProcessing || _foundLocation != null) return;

    final raw = capture.barcodes
        .map((b) => b.rawValue?.trim() ?? '')
        .firstWhere((v) => v.isNotEmpty, orElse: () => '');
    if (raw.isEmpty || raw == _rejectedValue) return;

    // Ambil service SEBELUM await: setelah await, context belum tentu masih
    // terpasang (lint use_build_context_synchronously).
    final repo = context.read<ReportRepository>();
    setState(() => _isProcessing = true);

    CampusLocation? location;
    String? errorMessage;
    try {
      location = await repo
          .getLocationByQr(raw)
          .timeout(const Duration(seconds: 20));
      if (location == null) {
        errorMessage = 'QR tidak dikenali sebagai ruangan kampus.';
      }
    } catch (_) {
      // Jaringan putus, izin Firestore ditolak, dsb. Jangan tampilkan detail
      // teknis ke pengguna.
      errorMessage =
          'Gagal memeriksa QR. Periksa koneksi internet lalu coba lagi.';
    }
    if (!mounted) return;

    setState(() {
      _isProcessing = false;
      _foundLocation = location;
    });
    final messenger = ScaffoldMessenger.of(context);
    // SnackBar penolakan sebelumnya ditutup agar tidak menutupi tombol panel.
    messenger.hideCurrentSnackBar();
    if (errorMessage != null) {
      _rejectTemporarily(raw);
      messenger.showSnackBar(SnackBar(content: Text(errorMessage)));
    }
  }

  void _rejectTemporarily(String value) {
    _rejectTimer?.cancel();
    _rejectedValue = value;
    // Tidak perlu setState: nilai ini tidak ditampilkan, hanya dipakai filter.
    _rejectTimer = Timer(_rejectCooldown, () => _rejectedValue = null);
  }

  void _scanAgain() {
    setState(() => _foundLocation = null);
  }

  Future<void> _confirmLocation(CampusLocation location) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Pastikan lokasi laporan'),
        content: Text(
          'Laporan akan dicatat di:\n\n'
          '${location.namaRuangan} (${location.kodeRuangan})\n'
          '${location.namaGedung} · Lantai ${location.lantai}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Pindai ulang'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Ya, lokasi ini'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _bukaFormLaporan(location);
    }
  }

  Future<void> _bukaFormLaporan(CampusLocation location) async {
    final draftPhotoFileSystem = context.read<DraftPhotoFileSystem?>();
    final navigator = Navigator.of(context);
    // Matikan kamera selama form terbuka agar tidak menyala di belakang layar.
    _isCoveredByOtherRoute = true;
    await _controller.stop();
    if (!mounted) return;

    final result = await navigator.push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => CreateReportScreen(
          user: widget.user,
          location: location,
          initialCategoryId: widget.initialCategoryId,
          draftPhotoFileSystem: draftPhotoFileSystem,
        ),
      ),
    );
    if (!mounted) return;
    if (result == false && navigator.canPop()) {
      navigator.pop();
      return;
    }

    // Kembali dari form (mis. tombol "Ubah" lokasi) berarti pengguna ingin
    // memilih ruangan lain, jadi panel lama ditutup dan pemindaian dimulai lagi.
    _isCoveredByOtherRoute = false;
    setState(() => _foundLocation = null);
    await _startCamera();
  }

  Future<void> _pilihManual() async {
    // Sama seperti membuka form: kamera dimatikan selama layar lain di atas.
    _isCoveredByOtherRoute = true;
    await _controller.stop();
    if (!mounted) return;

    final location = await Navigator.of(context).push<CampusLocation>(
      MaterialPageRoute(
        builder: (_) => SelectLocationScreen(user: widget.user),
      ),
    );
    if (!mounted) return;

    if (location != null) {
      // Ruangan dipilih: lanjut ke form lewat jalur yang sama dengan QR,
      // jadi kembali dari form juga mendarat di pemindai.
      await _bukaFormLaporan(location);
      return;
    }
    // Kembali tanpa memilih: lanjut memindai.
    _isCoveredByOtherRoute = false;
    await _startCamera();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppTopBar(
        title: 'Pindai QR ruangan',
        profileUid: widget.user.uid,
        userName: widget.user.nama,
        photoUrl: widget.user.photoUrl,
        extraActions: [_TorchButton(controller: _controller)],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                _QrScannerView(
                  controller: _controller,
                  onDetect: (capture) => unawaited(_onDetect(capture)),
                  onRetryCamera: _startCamera,
                ),
                const Positioned(
                  top: AppSpacing.sm,
                  left: AppSpacing.md,
                  child: AppBackButton(color: AppColors.surface),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: AppSpacing.paddingAllXl,
              child: switch (_foundLocation) {
                final location? => _LocationPanel(
                  location: location,
                  user: widget.user,
                  onContinue: () => _confirmLocation(location),
                  onScanAgain: _scanAgain,
                ),
                null => _QrScannerHint(
                  isProcessing: _isProcessing,
                  onSelectManual: _pilihManual,
                ),
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _QrScannerView extends StatelessWidget {
  const _QrScannerView({
    required this.controller,
    required this.onDetect,
    required this.onRetryCamera,
  });

  final MobileScannerController controller;
  final void Function(BarcodeCapture capture) onDetect;
  final VoidCallback onRetryCamera;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = constraints.biggest.shortestSide * 0.7;
        final scanWindow = Rect.fromCenter(
          center: constraints.biggest.center(Offset.zero),
          width: side,
          height: side,
        );
        return MobileScanner(
          controller: controller,
          scanWindow: scanWindow,
          onDetect: onDetect,
          placeholderBuilder: (context) => const ColoredBox(
            color: AppColors.surfaceVariant,
            child: Center(child: CircularProgressIndicator()),
          ),
          errorBuilder: (context, error) =>
              _QrCameraErrorView(error: error, onRetry: onRetryCamera),
          overlayBuilder: (context, _) => ScanWindowOverlay(
            controller: controller,
            scanWindow: scanWindow,
            borderColor: AppColors.primary,
            borderWidth: 4,
            borderRadius: BorderRadius.circular(AppRadius.xxl),
            color: AppColors.ink.withValues(alpha: 0.5),
          ),
        );
      },
    );
  }
}

class _QrCameraErrorView extends StatelessWidget {
  const _QrCameraErrorView({required this.error, required this.onRetry});

  final MobileScannerException error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final isPermission =
        error.errorCode == MobileScannerErrorCode.permissionDenied;
    final message = switch (error.errorCode) {
      MobileScannerErrorCode.permissionDenied =>
        'Izin kamera ditolak. Izinkan kamera di Pengaturan > Aplikasi > '
            'SiFasilitas > Izin, lalu tekan "Coba lagi", atau pilih '
            'ruangan manual di bawah.',
      MobileScannerErrorCode.unsupported =>
        'Perangkat ini tidak memiliki kamera yang bisa dipakai untuk '
            'memindai. Pilih ruangan manual di bawah.',
      _ =>
        'Kamera tidak dapat dibuka. Silakan coba lagi, atau pilih ruangan '
            'manual di bawah.',
    };
    return ColoredBox(
      color: AppColors.surfaceVariant,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isPermission ? Icons.no_photography_outlined : Icons.error,
                size: AppIconSize.xl,
                color: AppColors.danger,
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: AppColors.ink),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppButton(
                icon: Icons.refresh,
                label: 'Coba lagi',
                onPressed: onRetry,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QrScannerHint extends StatelessWidget {
  const _QrScannerHint({
    required this.isProcessing,
    required this.onSelectManual,
  });

  final bool isProcessing;
  final VoidCallback onSelectManual;

  @override
  Widget build(BuildContext context) {
    final status = isProcessing
        ? const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: AppSpacing.md),
              Text('Memeriksa QR…'),
            ],
          )
        : const Text(
            'Arahkan kamera ke QR Code di pintu ruangan atau stiker aset.',
            textAlign: TextAlign.center,
          );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        status,
        const SizedBox(height: AppSpacing.sm),
        TextButton.icon(
          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: isProcessing ? null : onSelectManual,
          icon: const Icon(Icons.list_alt_outlined),
          label: const Text('QR tidak terbaca? Pilih ruangan manual'),
        ),
      ],
    );
  }
}

/// Panel bawah setelah QR cocok dengan ruangan kampus.
class _LocationPanel extends StatefulWidget {
  const _LocationPanel({
    required this.location,
    required this.user,
    required this.onContinue,
    required this.onScanAgain,
  });

  final CampusLocation location;
  final AppUser user;
  final VoidCallback onContinue;
  final VoidCallback onScanAgain;

  @override
  State<_LocationPanel> createState() => _LocationPanelState();
}

class _LocationPanelState extends State<_LocationPanel> {
  ReportRepository? _repository;
  Stream<List<Report>>? _activeReportsStream;
  String? _locationId;
  final Set<String> _supportingIds = <String>{};

  void _syncStream({bool force = false}) {
    final repo = context.read<ReportRepository>();
    if (!force &&
        identical(repo, _repository) &&
        _locationId == widget.location.id &&
        _activeReportsStream != null) {
      return;
    }
    _repository = repo;
    _locationId = widget.location.id;
    _activeReportsStream = repo.watchActiveReportsForLocation(
      widget.location.id,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncStream();
  }

  @override
  void didUpdateWidget(covariant _LocationPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.location.id != widget.location.id) {
      _syncStream(force: true);
    }
  }

  Future<void> _supportReport(Report report) async {
    if (_supportingIds.contains(report.id)) return;
    setState(() => _supportingIds.add(report.id));
    final service = context.read<ReportService>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await service
          .addSupport(reportId: report.id, reporter: widget.user)
          .timeout(const Duration(seconds: 30));
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Dukungan Anda berhasil ditambahkan.')),
      );
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(
              error,
              fallback: 'Dukungan gagal ditambahkan.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _supportingIds.remove(report.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final location = widget.location;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.65;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.meeting_room_outlined,
                  color: AppColors.primary,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    location.namaRuangan,
                    style: textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '${location.kodeRuangan} · ${location.namaGedung} · '
              'Lantai ${location.lantai}',
              style: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
            ),
            const SizedBox(height: AppSpacing.md),
            _ScannedRoomActiveReports(
              reportsStream: _activeReportsStream,
              userUid: widget.user.uid,
              supportingIds: _supportingIds,
              onSupport: _supportReport,
            ),
            const SizedBox(height: AppSpacing.lg),
            AppButton(
              label: 'Lanjut buat laporan',
              onPressed: widget.onContinue,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppButton(
              variant: AppButtonVariant.outline,
              icon: Icons.qr_code_scanner,
              label: 'Pindai lagi',
              onPressed: widget.onScanAgain,
            ),
          ],
        ),
      ),
    );
  }
}

class _ScannedRoomActiveReports extends StatelessWidget {
  const _ScannedRoomActiveReports({
    required this.reportsStream,
    required this.userUid,
    required this.supportingIds,
    required this.onSupport,
  });

  final Stream<List<Report>>? reportsStream;
  final String userUid;
  final Set<String> supportingIds;
  final ValueChanged<Report> onSupport;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return StreamBuilder<List<Report>>(
      stream: reportsStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text('Status kerusakan ruangan belum dapat dimuat.');
        }
        final reports = snapshot.data ?? const <Report>[];
        if (reports.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Kondisi ruangan · ${reports.length} tiket aktif',
              style: textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            SizedBox(
              height: reports.length > 2 ? 112 : reports.length * 56,
              child: ListView.builder(
                itemCount: reports.length,
                itemBuilder: (context, index) {
                  final report = reports[index];
                  final alreadySupported = report.supporterUids.contains(
                    userUid,
                  );
                  final busy = supportingIds.contains(report.id);
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${report.namaObjek} · ${report.status.label}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${report.ticketNumber} · ${report.upvotesCount} dukungan',
                    ),
                    trailing: alreadySupported
                        ? const Icon(Icons.check_circle_outline)
                        : IconButton(
                            tooltip: '+1 dukung',
                            icon: busy
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.add_circle_outline),
                            onPressed: busy ? null : () => onSupport(report),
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
}

/// Tombol senter di AppBar. Membaca `torchState` langsung dari controller
/// (ValueNotifier milik paket), jadi tidak perlu disalin ke setState.
class _TorchButton extends StatelessWidget {
  const _TorchButton({required this.controller});

  final MobileScannerController controller;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<MobileScannerState>(
      valueListenable: controller,
      builder: (context, state, _) {
        final isOn = state.torchState == TorchState.on;
        final available =
            state.isRunning && state.torchState != TorchState.unavailable;
        return IconButton(
          tooltip: isOn ? 'Matikan senter' : 'Nyalakan senter',
          icon: Icon(isOn ? Icons.flash_on : Icons.flash_off),
          onPressed: available ? controller.toggleTorch : null,
        );
      },
    );
  }
}
