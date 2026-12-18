import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/report_models.dart';
import '../../services/auth_service.dart';
import '../../services/photo_store.dart';
import '../../services/report_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_icon_size.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/section_header.dart';
import 'reporter_privacy_screen.dart';
import 'widgets/profile_dialogs.dart';
import 'widgets/profile_widgets.dart';

enum _PhotoAction { camera, gallery, remove }

/// Halaman profil pengguna yang menyesuaikan informasi & statistik berdasarkan
/// peran aktif (Pelapor, Teknisi, atau Admin) serta mengikuti token desain sistem.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.uid,
    this.userName,
    this.showAppBar = true,
    this.pickImage,
  });

  final String uid;
  final String? userName;
  final bool showAppBar;
  final Future<File?> Function(ImageSource source)? pickImage;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const _requestTimeout = Duration(seconds: 30);

  bool _uploadingPhoto = false;
  bool _sheetOpen = false;
  bool _syncingEmail = false;
  bool _changingPassword = false;
  bool _signingOut = false;

  AuthService? _auth;
  Stream<AppUser?>? _userStream;
  String? _userUid;

  ReportRepository? _reportRepo;
  Stream<List<Report>>? _reportsStream;
  String? _reportsUid;
  UserRole? _reportsRole;

  static const _roleLabels = {
    UserRole.pelapor: 'Pelapor Fasilitas',
    UserRole.admin: 'Admin Fasilitas',
    UserRole.teknisi: 'Teknisi Lapangan',
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncUserStream();
    _syncReportRepo();
  }

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid) {
      _syncUserStream(force: true);
      _reportsStream = null;
    }
  }

  void _syncUserStream({bool force = false}) {
    final auth = context.read<AuthService>();
    if (!force &&
        identical(auth, _auth) &&
        _userUid == widget.uid &&
        _userStream != null) {
      return;
    }
    _auth = auth;
    _userUid = widget.uid;
    _userStream = auth.watchAppUser(widget.uid);
  }

  void _syncReportRepo() {
    ReportRepository? repo;
    try {
      repo = context.read<ReportRepository?>();
    } catch (_) {
      repo = null;
    }
    if (!identical(repo, _reportRepo)) {
      _reportRepo = repo;
      _reportsStream = null;
    }
  }

  Stream<List<Report>> _ensureReportsStream(AppUser user) {
    if (_reportsStream != null &&
        _reportsUid == user.uid &&
        _reportsRole == user.role) {
      return _reportsStream!;
    }
    _reportsUid = user.uid;
    _reportsRole = user.role;
    final repo = _reportRepo;
    if (repo == null) {
      _reportsStream = const Stream.empty();
      return _reportsStream!;
    }
    switch (user.role) {
      case UserRole.admin:
        _reportsStream = repo.watchReportsForAdmin();
      case UserRole.teknisi:
        _reportsStream = repo.watchReportsForTeknisi(user.uid);
      case UserRole.pelapor:
        _reportsStream = repo.watchReportsForReporter(user.uid);
    }
    return _reportsStream!;
  }

  static String _capitalize(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  static String _getInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts[0].isEmpty) return '?';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  static String _chipLabel(AppUser user) {
    if (user.role == UserRole.pelapor && user.subRole.trim().isNotEmpty) {
      return _capitalize(user.subRole.trim());
    }
    return _roleLabels[user.role] ?? 'Pengguna';
  }

  static ({String total, String active, String done}) _metricLabels(
    UserRole role,
  ) {
    switch (role) {
      case UserRole.admin:
        return (total: 'Total Tiket', active: 'Antrean', done: 'Selesai');
      case UserRole.teknisi:
        return (total: 'Total Tugas', active: 'Dikerjakan', done: 'Selesai');
      case UserRole.pelapor:
        return (total: 'Total Aduan', active: 'Diproses', done: 'Selesai');
    }
  }

  PhotoStore _resolvePhotoStore() {
    try {
      return context.read<PhotoStore>();
    } on ProviderNotFoundException {
      return FirestorePhotoStore.shared;
    }
  }

  Future<File?> _pickImageFile(ImageSource source) async {
    if (widget.pickImage != null) {
      return widget.pickImage!(source);
    }
    final picked = await ImagePicker().pickImage(
      source: source,
      imageQuality: 100,
      requestFullMetadata: false,
    );
    return picked == null ? null : File(picked.path);
  }

  void _showSnack(ScaffoldMessengerState messenger, String message) {
    if (!messenger.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _editFotoProfil(AppUser user) async {
    if (_uploadingPhoto || _sheetOpen) return;
    final hasPhoto = user.photoUrl != null && user.photoUrl!.trim().isNotEmpty;

    _sheetOpen = true;
    _PhotoAction? action;
    try {
      action = await showModalBottomSheet<_PhotoAction>(
        context: context,
        builder: (sheetContext) => SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Ambil dari kamera'),
                onTap: () => Navigator.pop(sheetContext, _PhotoAction.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Pilih dari galeri'),
                onTap: () => Navigator.pop(sheetContext, _PhotoAction.gallery),
              ),
              if (hasPhoto)
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: AppColors.danger,
                  ),
                  title: Text(
                    'Hapus foto profil',
                    style: Theme.of(
                      sheetContext,
                    ).textTheme.bodyMedium?.copyWith(color: AppColors.danger),
                  ),
                  onTap: () => Navigator.pop(sheetContext, _PhotoAction.remove),
                ),
            ],
          ),
        ),
      );
    } finally {
      _sheetOpen = false;
    }
    if (action == null || !mounted) return;

    final auth = context.read<AuthService>();
    final messenger = ScaffoldMessenger.of(context);
    final photoStore = _resolvePhotoStore();

    setState(() => _uploadingPhoto = true);
    try {
      if (action == _PhotoAction.remove) {
        await auth.updatePhotoUrl(widget.uid, null).timeout(_requestTimeout);
        _showSnack(messenger, 'Foto profil berhasil dihapus.');
        return;
      }

      final source = action == _PhotoAction.camera
          ? ImageSource.camera
          : ImageSource.gallery;
      final file = await _pickImageFile(source);
      if (file == null || !mounted) return;

      final photoRef = await photoStore
          .uploadPhoto(file, scope: 'avatar')
          .timeout(_requestTimeout);
      await auth.updatePhotoUrl(widget.uid, photoRef).timeout(_requestTimeout);
      _showSnack(messenger, 'Foto profil berhasil diperbarui.');
    } on AuthException catch (e) {
      _showSnack(messenger, e.message);
    } catch (e) {
      _showSnack(
        messenger,
        friendlyErrorMessage(
          e,
          fallback: 'Gagal memperbarui foto profil. Silakan coba lagi.',
        ),
      );
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  Future<void> _editNama(AppUser user) async {
    final auth = context.read<AuthService>();
    final messenger = ScaffoldMessenger.of(context);
    final newNama = await showDialog<String>(
      context: context,
      builder: (_) => EditNamaDialog(initialNama: user.nama),
    );
    if (!mounted || newNama == null || newNama.trim() == user.nama) return;
    try {
      await auth.updateNama(widget.uid, newNama).timeout(_requestTimeout);
      _showSnack(messenger, 'Nama berhasil diperbarui.');
    } on AuthException catch (e) {
      _showSnack(messenger, e.message);
    } catch (e) {
      _showSnack(
        messenger,
        friendlyErrorMessage(e, fallback: 'Gagal memperbarui nama.'),
      );
    }
  }

  Future<void> _editEmail(AppUser user) async {
    final auth = context.read<AuthService>();
    final messenger = ScaffoldMessenger.of(context);
    final result = await showDialog<({String email, String password})>(
      context: context,
      builder: (_) => EditEmailDialog(currentEmail: user.email),
    );
    if (!mounted || result == null) return;
    try {
      await auth
          .requestEmailChange(
            uid: widget.uid,
            newEmail: result.email,
            currentPassword: result.password,
          )
          .timeout(_requestTimeout);
      _showSnack(
        messenger,
        'Tautan verifikasi dikirim ke ${result.email}. '
        'Buka tautan tersebut untuk menyelesaikan perubahan email.',
      );
    } on AuthException catch (e) {
      _showSnack(messenger, e.message);
    } catch (e) {
      _showSnack(
        messenger,
        friendlyErrorMessage(e, fallback: 'Gagal memproses perubahan email.'),
      );
    }
  }

  Future<void> _changePassword() async {
    if (_changingPassword) return;
    final auth = context.read<AuthService>();
    final messenger = ScaffoldMessenger.of(context);
    final result =
        await showDialog<({String currentPassword, String newPassword})>(
          context: context,
          builder: (_) => const ChangePasswordDialog(),
        );
    if (!mounted || result == null) return;
    setState(() => _changingPassword = true);
    try {
      await auth
          .changePassword(
            currentPassword: result.currentPassword,
            newPassword: result.newPassword,
          )
          .timeout(_requestTimeout);
      _showSnack(messenger, 'Password berhasil diperbarui.');
    } on AuthException catch (e) {
      _showSnack(messenger, e.message);
    } catch (e) {
      _showSnack(
        messenger,
        friendlyErrorMessage(e, fallback: 'Gagal memperbarui password.'),
      );
    } finally {
      if (mounted) setState(() => _changingPassword = false);
    }
  }

  Future<void> _syncEmailVerification() async {
    if (_syncingEmail) return;
    final auth = context.read<AuthService>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _syncingEmail = true);
    try {
      final updated = await auth
          .syncEmailChange(widget.uid)
          .timeout(_requestTimeout);
      if (!mounted) return;
      _showSnack(
        messenger,
        updated
            ? 'Email berhasil diperbarui.'
            : 'Email baru belum terverifikasi. Buka tautan di kotak masuk email baru Anda.',
      );
    } on AuthException catch (e) {
      _showSnack(messenger, e.message);
    } catch (e) {
      _showSnack(
        messenger,
        friendlyErrorMessage(e, fallback: 'Gagal memeriksa status email baru.'),
      );
    } finally {
      if (mounted) setState(() => _syncingEmail = false);
    }
  }

  Future<void> _logout(BuildContext context) async {
    if (_signingOut) return;
    final auth = context.read<AuthService>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    _signingOut = true;
    try {
      await auth.signOut().timeout(_requestTimeout);
      if (mounted) {
        navigator.popUntil((route) => route.isFirst);
      }
    } on AuthException catch (e) {
      _showSnack(messenger, e.message);
    } catch (e) {
      _showSnack(
        messenger,
        friendlyErrorMessage(e, fallback: 'Gagal keluar dari akun. Coba lagi.'),
      );
    } finally {
      _signingOut = false;
    }
  }

  Future<void> _openHelpdeskEmail() async {
    final uri = Uri(
      scheme: 'mailto',
      path: 'sarpras@usu.ac.id',
      queryParameters: {'subject': 'Bantuan SiFasilitas'},
    );
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        _showSnack(
          ScaffoldMessenger.of(context),
          'Aplikasi email tidak ditemukan di perangkat ini.',
        );
      }
    } on PlatformException {
      if (mounted) {
        _showSnack(
          ScaffoldMessenger.of(context),
          'Aplikasi email gagal dibuka.',
        );
      }
    } catch (e) {
      if (mounted) {
        _showSnack(
          ScaffoldMessenger.of(context),
          friendlyErrorMessage(
            e,
            fallback:
                'Email bantuan tidak dapat dibuka. Silakan salin alamat email.',
          ),
        );
      }
    }
  }

  Future<void> _copyHelpdeskEmail() async {
    await Clipboard.setData(const ClipboardData(text: 'sarpras@usu.ac.id'));
    if (mounted) {
      _showSnack(
        ScaffoldMessenger.of(context),
        'Alamat email helpdesk disalin.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AppUser?>(
      stream: _userStream,
      builder: (context, snap) {
        final user = snap.data;
        final resolvedName = user?.nama ?? widget.userName;
        final identityLabel = user == null
            ? ''
            : (user.role == UserRole.pelapor
                  ? (user.subRole == 'mahasiswa'
                        ? 'Nomor Induk Mahasiswa (NIM)'
                        : 'Nomor Induk Pegawai (NIP)')
                  : 'NIP / ID Pegawai');
        final roleDisplay = user == null
            ? ''
            : (user.role == UserRole.pelapor
                  ? '${_roleLabels[user.role]} (${_capitalize(user.subRole)})'
                  : _roleLabels[user.role]!);
        final body = _ProfileBody(
          snap: snap,
          user: user,
          reportsStream: user == null ? null : _ensureReportsStream(user),
          uploadingPhoto: _uploadingPhoto,
          syncingEmail: _syncingEmail,
          changingPassword: _changingPassword,
          identityLabel: identityLabel,
          roleDisplay: roleDisplay,
          chipLabel: user == null ? '' : _chipLabel(user),
          initials: user == null ? '' : _getInitials(user.nama),
          metricLabels: user == null ? null : _metricLabels(user.role),
          onRetryReports: () => setState(() => _reportsStream = null),
          onEditPhoto: user == null ? null : () => _editFotoProfil(user),
          onEditNama: user == null ? null : () => _editNama(user),
          onEditEmail: user == null ? null : () => _editEmail(user),
          onChangePassword: user == null ? null : _changePassword,
          onCheckEmailStatus: _syncEmailVerification,
          onOpenHelpdeskEmail: _openHelpdeskEmail,
          onCopyHelpdeskEmail: _copyHelpdeskEmail,
          onLogout: () => _logout(context),
        );
        final showSubBack =
            widget.showAppBar && (ModalRoute.of(context)?.canPop ?? false);

        return Scaffold(
          backgroundColor: AppColors.surfaceVariant,
          appBar: widget.showAppBar
              ? AppTopBar(
                  title: 'Profil Akun',
                  profileUid: widget.uid,
                  userName: resolvedName,
                  photoUrl: user?.photoUrl,
                  isProfileActive: true,
                )
              : null,
          body: showSubBack
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const AppBackHeader(),
                    Expanded(child: body),
                  ],
                )
              : body,
        );
      },
    );
  }
}

class _ProfileBody extends StatelessWidget {
  const _ProfileBody({
    required this.snap,
    required this.user,
    required this.reportsStream,
    required this.uploadingPhoto,
    required this.syncingEmail,
    required this.changingPassword,
    required this.identityLabel,
    required this.roleDisplay,
    required this.chipLabel,
    required this.initials,
    required this.metricLabels,
    required this.onRetryReports,
    required this.onEditPhoto,
    required this.onEditNama,
    required this.onEditEmail,
    required this.onChangePassword,
    required this.onCheckEmailStatus,
    required this.onOpenHelpdeskEmail,
    required this.onCopyHelpdeskEmail,
    required this.onLogout,
  });

  final AsyncSnapshot<AppUser?> snap;
  final AppUser? user;
  final Stream<List<Report>>? reportsStream;
  final bool uploadingPhoto;
  final bool syncingEmail;
  final bool changingPassword;
  final String identityLabel;
  final String roleDisplay;
  final String chipLabel;
  final String initials;
  final ({String total, String active, String done})? metricLabels;
  final VoidCallback onRetryReports;
  final VoidCallback? onEditPhoto;
  final VoidCallback? onEditNama;
  final VoidCallback? onEditEmail;
  final VoidCallback? onChangePassword;
  final VoidCallback onCheckEmailStatus;
  final Future<void> Function() onOpenHelpdeskEmail;
  final Future<void> Function() onCopyHelpdeskEmail;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    if (snap.hasError) {
      return ProfileStatusState(
        icon: Icons.cloud_off_rounded,
        iconColor: AppColors.danger,
        title: 'Gagal memuat profil',
        subtitle: 'Periksa koneksi internet Anda lalu coba lagi.',
        onLogout: onLogout,
      );
    }
    final activeUser = user;
    if (activeUser == null) {
      if (snap.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      return ProfileStatusState(
        icon: Icons.person_off_outlined,
        iconColor: AppColors.muted,
        title: 'Profil tidak ditemukan',
        subtitle: 'Silakan masuk ulang atau hubungi admin fasilitas.',
        onLogout: onLogout,
      );
    }

    return _ProfileContent(
      user: activeUser,
      reportsStream: reportsStream!,
      uploadingPhoto: uploadingPhoto,
      syncingEmail: syncingEmail,
      changingPassword: changingPassword,
      identityLabel: identityLabel,
      roleDisplay: roleDisplay,
      chipLabel: chipLabel,
      initials: initials,
      metricLabels: metricLabels!,
      onRetryReports: onRetryReports,
      onEditPhoto: onEditPhoto!,
      onEditNama: onEditNama!,
      onEditEmail: onEditEmail!,
      onChangePassword: onChangePassword!,
      onCheckEmailStatus: onCheckEmailStatus,
      onOpenHelpdeskEmail: onOpenHelpdeskEmail,
      onCopyHelpdeskEmail: onCopyHelpdeskEmail,
      onLogout: onLogout,
    );
  }
}

class _ProfileContent extends StatelessWidget {
  const _ProfileContent({
    required this.user,
    required this.reportsStream,
    required this.uploadingPhoto,
    required this.syncingEmail,
    required this.changingPassword,
    required this.identityLabel,
    required this.roleDisplay,
    required this.chipLabel,
    required this.initials,
    required this.metricLabels,
    required this.onRetryReports,
    required this.onEditPhoto,
    required this.onEditNama,
    required this.onEditEmail,
    required this.onChangePassword,
    required this.onCheckEmailStatus,
    required this.onOpenHelpdeskEmail,
    required this.onCopyHelpdeskEmail,
    required this.onLogout,
  });

  final AppUser user;
  final Stream<List<Report>> reportsStream;
  final bool uploadingPhoto;
  final bool syncingEmail;
  final bool changingPassword;
  final String identityLabel;
  final String roleDisplay;
  final String chipLabel;
  final String initials;
  final ({String total, String active, String done}) metricLabels;
  final VoidCallback onRetryReports;
  final VoidCallback onEditPhoto;
  final VoidCallback onEditNama;
  final VoidCallback onEditEmail;
  final VoidCallback onChangePassword;
  final VoidCallback onCheckEmailStatus;
  final Future<void> Function() onOpenHelpdeskEmail;
  final Future<void> Function() onCopyHelpdeskEmail;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Report>>(
      stream: reportsStream,
      builder: (context, reportSnap) {
        return ListView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.lg,
          ),
          children: [
            _ProfileHeaderCard(
              user: user,
              initials: initials,
              chipLabel: chipLabel,
              uploadingPhoto: uploadingPhoto,
              onEditPhoto: onEditPhoto,
            ),
            const SizedBox(height: AppSpacing.lg),
            _ProfileMetricsCard(
              reportSnap: reportSnap,
              metricLabels: metricLabels,
              onRetry: onRetryReports,
            ),
            const SizedBox(height: AppSpacing.xl),
            _ProfileAccountSection(
              user: user,
              identityLabel: identityLabel,
              roleDisplay: roleDisplay,
              syncingEmail: syncingEmail,
              changingPassword: changingPassword,
              onEditNama: onEditNama,
              onEditEmail: onEditEmail,
              onChangePassword: onChangePassword,
              onCheckEmailStatus: onCheckEmailStatus,
            ),
            const SizedBox(height: AppSpacing.xl),
            _ProfileHelpSection(
              user: user,
              onOpenHelpdeskEmail: onOpenHelpdeskEmail,
              onCopyHelpdeskEmail: onCopyHelpdeskEmail,
            ),
            const SizedBox(height: AppSpacing.xl),
            _ProfileLogoutButton(onLogout: onLogout),
            const SizedBox(height: AppSpacing.lg),
          ],
        );
      },
    );
  }
}

class _ProfileHeaderCard extends StatelessWidget {
  const _ProfileHeaderCard({
    required this.user,
    required this.initials,
    required this.chipLabel,
    required this.uploadingPhoto,
    required this.onEditPhoto,
  });

  final AppUser user;
  final String initials;
  final String chipLabel;
  final bool uploadingPhoto;
  final VoidCallback onEditPhoto;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xl,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          ProfileAvatar(
            user: user,
            initials: initials,
            uploading: uploadingPhoto,
            onTap: onEditPhoto,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            user.nama,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            user.email,
            style: theme.textTheme.bodySmall?.copyWith(color: AppColors.muted),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: AppColors.highlight,
              borderRadius: BorderRadius.circular(AppRadius.xxxl),
              border: Border.all(color: AppColors.highlightBorder),
            ),
            child: Text(
              chipLabel,
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppColors.primaryOnContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileMetricsCard extends StatelessWidget {
  const _ProfileMetricsCard({
    required this.reportSnap,
    required this.metricLabels,
    required this.onRetry,
  });

  final AsyncSnapshot<List<Report>> reportSnap;
  final ({String total, String active, String done}) metricLabels;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        border: Border.all(color: AppColors.border),
      ),
      child: _ProfileMetricsBody(
        reportSnap: reportSnap,
        metricLabels: metricLabels,
        onRetry: onRetry,
      ),
    );
  }
}

class _ProfileMetricsBody extends StatelessWidget {
  const _ProfileMetricsBody({
    required this.reportSnap,
    required this.metricLabels,
    required this.onRetry,
  });

  final AsyncSnapshot<List<Report>> reportSnap;
  final ({String total, String active, String done}) metricLabels;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (reportSnap.hasError) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            const Icon(Icons.cloud_off_outlined, color: AppColors.danger),
            const SizedBox(width: AppSpacing.sm),
            const Expanded(child: Text('Statistik laporan gagal dimuat.')),
            TextButton(onPressed: onRetry, child: const Text('Coba lagi')),
          ],
        ),
      );
    }
    if (reportSnap.connectionState == ConnectionState.waiting &&
        !reportSnap.hasData) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.xl),
        child: Center(
          child: SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    final reports = reportSnap.data ?? const <Report>[];
    final inProgressCount = reports.where((r) {
      return r.status == ReportStatus.reported ||
          r.status == ReportStatus.verified ||
          r.status == ReportStatus.assigned ||
          r.status == ReportStatus.inProgress;
    }).length;
    final resolvedCount = reports
        .where((r) => r.status == ReportStatus.resolved)
        .length;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.lg,
      ),
      child: Row(
        children: [
          Expanded(
            child: ProfileMetricColumn(
              icon: Icons.receipt_long_rounded,
              iconColor: AppColors.primary,
              nilai: '${reports.length}',
              label: metricLabels.total,
            ),
          ),
          Container(width: 1, height: 44, color: AppColors.border),
          Expanded(
            child: ProfileMetricColumn(
              icon: Icons.pending_actions_rounded,
              iconColor: AppColors.warningOnContainer,
              nilai: '$inProgressCount',
              label: metricLabels.active,
            ),
          ),
          Container(width: 1, height: 44, color: AppColors.border),
          Expanded(
            child: ProfileMetricColumn(
              icon: Icons.task_alt_rounded,
              iconColor: AppColors.primaryOnContainer,
              nilai: '$resolvedCount',
              label: metricLabels.done,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileAccountSection extends StatelessWidget {
  const _ProfileAccountSection({
    required this.user,
    required this.identityLabel,
    required this.roleDisplay,
    required this.syncingEmail,
    required this.changingPassword,
    required this.onEditNama,
    required this.onEditEmail,
    required this.onChangePassword,
    required this.onCheckEmailStatus,
  });

  final AppUser user;
  final String identityLabel;
  final String roleDisplay;
  final bool syncingEmail;
  final bool changingPassword;
  final VoidCallback onEditNama;
  final VoidCallback onEditEmail;
  final VoidCallback onChangePassword;
  final VoidCallback onCheckEmailStatus;

  ButtonStyle _compactTextButtonStyle() => TextButton.styleFrom(
    visualDensity: VisualDensity.compact,
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.md,
      vertical: AppSpacing.xs,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: AppSpacing.sm),
          child: SectionHeader(
            icon: Icons.person_outline_rounded,
            title: 'INFORMASI AKUN',
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.xxl),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              ProfileInfoRow(
                icon: Icons.badge_outlined,
                label: 'Nama Lengkap',
                value: user.nama,
                action: TextButton(
                  onPressed: onEditNama,
                  style: _compactTextButtonStyle(),
                  child: const Text('Ubah'),
                ),
              ),
              const Divider(height: 1),
              ProfileInfoRow(
                icon: Icons.credit_card_rounded,
                label: identityLabel,
                value: user.identityNumber.isEmpty ? '-' : user.identityNumber,
              ),
              const Divider(height: 1),
              ProfileInfoRow(
                icon: Icons.alternate_email_rounded,
                label: 'Email',
                value: user.email,
                action: TextButton(
                  onPressed: onEditEmail,
                  style: _compactTextButtonStyle(),
                  child: const Text('Ubah'),
                ),
              ),
              if (user.pendingEmail != null &&
                  user.pendingEmail!.toLowerCase() != user.email.toLowerCase())
                PendingEmailNotice(
                  pendingEmail: user.pendingEmail!,
                  syncing: syncingEmail,
                  onCheckStatus: onCheckEmailStatus,
                ),
              const Divider(height: 1),
              ProfileInfoRow(
                icon: Icons.lock_outline_rounded,
                label: 'Password',
                value: '••••••••',
                action: TextButton(
                  onPressed: changingPassword ? null : onChangePassword,
                  style: _compactTextButtonStyle(),
                  child: changingPassword
                      ? const SizedBox.square(
                          dimension: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Ubah'),
                ),
              ),
              const Divider(height: 1),
              ProfileInfoRow(
                icon: Icons.shield_outlined,
                label: 'Peran Sistem',
                value: roleDisplay,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProfileHelpSection extends StatelessWidget {
  const _ProfileHelpSection({
    required this.user,
    required this.onOpenHelpdeskEmail,
    required this.onCopyHelpdeskEmail,
  });

  final AppUser user;
  final Future<void> Function() onOpenHelpdeskEmail;
  final Future<void> Function() onCopyHelpdeskEmail;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: AppSpacing.sm),
          child: SectionHeader(
            icon: Icons.help_outline_rounded,
            title: 'BANTUAN & INFORMASI',
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.xxl),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              if (user.role == UserRole.pelapor) ...[
                ProfileNavRow(
                  icon: Icons.privacy_tip_outlined,
                  label: 'Privasi & Data',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ReporterPrivacyScreen(user: user),
                    ),
                  ),
                ),
                const Divider(height: 1),
              ],
              ProfileNavRow(
                icon: Icons.menu_book_rounded,
                label: 'Panduan Pelaporan Fasilitas',
                onTap: () => showProfilePanduanDialog(context),
              ),
              const Divider(height: 1),
              ProfileNavRow(
                icon: Icons.headset_mic_rounded,
                label: 'Layanan Pengaduan Sarana Prasarana',
                onTap: () => showProfileHelpdeskDialog(
                  context,
                  onOpenEmail: onOpenHelpdeskEmail,
                  onCopyEmail: onCopyHelpdeskEmail,
                ),
              ),
              const Divider(height: 1),
              ProfileNavRow(
                icon: Icons.info_outline_rounded,
                label: 'Tentang Aplikasi SiFasilitas',
                onTap: () => showProfileTentangDialog(context),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProfileLogoutButton extends StatelessWidget {
  const _ProfileLogoutButton({required this.onLogout});

  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: onLogout,
        icon: const Icon(Icons.logout_rounded, size: AppIconSize.md),
        label: Text(
          'Keluar dari Akun',
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.dangerOnContainer,
          side: BorderSide(color: AppColors.danger.withValues(alpha: 0.35)),
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
        ),
      ),
    );
  }
}
