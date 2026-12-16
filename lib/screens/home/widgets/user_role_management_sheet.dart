import 'package:flutter/material.dart';

import '../../../models/report_models.dart';
import '../../../services/report_repository.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_icon_size.dart';
import '../../../theme/app_radius.dart';
import '../../../theme/app_spacing.dart';
import '../../../utils/error_messages.dart';
import '../../../widgets/app_button.dart';

/// Bottom sheet manajemen peran akun pengguna untuk Admin.
class UserRoleManagementSheet extends StatefulWidget {
  const UserRoleManagementSheet({
    super.key,
    required this.currentAdminUid,
    required this.repository,
  });

  final String currentAdminUid;
  final ReportRepository repository;

  @override
  State<UserRoleManagementSheet> createState() =>
      _UserRoleManagementSheetState();
}

class _UserRoleManagementSheetState extends State<UserRoleManagementSheet> {
  late Stream<List<AppUser>> _usersStream;
  String _search = '';
  final Set<String> _updatingUids = {};
  String? _statusMessage;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    _usersStream = widget.repository.watchAllUsers();
  }

  @override
  void didUpdateWidget(covariant UserRoleManagementSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.repository, widget.repository)) {
      _usersStream = widget.repository.watchAllUsers();
    }
  }

  Future<void> _changeRole(AppUser target, UserRole newRole) async {
    if (_updatingUids.contains(target.uid)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Konfirmasi ubah peran'),
        content: SingleChildScrollView(
          child: Text(
            newRole == UserRole.admin
                ? 'Promosikan ${target.nama} (${target.email}) menjadi ADMIN? '
                      'Peran Admin memiliki hak penuh atas data master, '
                      'laporan, dan peran pengguna lain.'
                : 'Ubah peran ${target.nama} (${target.email}) dari '
                      '${target.role.name.toUpperCase()} menjadi '
                      '${newRole.name.toUpperCase()}?',
          ),
        ),
        actions: [
          AppButton(
            label: 'Batal',
            variant: AppButtonVariant.text,
            fullWidth: false,
            onPressed: () => Navigator.pop(dialogContext, false),
          ),
          AppButton(
            label: 'Ya, Ubah',
            fullWidth: false,
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final newSubRole = switch (newRole) {
      UserRole.admin => 'admin',
      UserRole.teknisi => 'teknisi',
      UserRole.pelapor =>
        (target.subRole == 'dosen' || target.subRole == 'staf')
            ? target.subRole
            : 'mahasiswa',
    };
    setState(() {
      _updatingUids.add(target.uid);
      _statusMessage = null;
      _statusIsError = false;
    });
    try {
      await widget.repository
          .updateUserRole(uid: target.uid, role: newRole, subRole: newSubRole)
          .timeout(const Duration(seconds: 30));
      if (mounted) {
        setState(() {
          _statusMessage =
              'Peran ${target.nama} diubah ke ${newRole.name.toUpperCase()}.';
          _statusIsError = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusMessage = friendlyErrorMessage(
            e,
            fallback: 'Gagal mengubah peran pengguna.',
          );
          _statusIsError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _updatingUids.remove(target.uid));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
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
                if (_statusMessage case final statusMsg?) ...[
                  const SizedBox(height: AppSpacing.sm),
                  _UserRoleStatusBanner(
                    message: statusMsg,
                    isError: _statusIsError,
                    onDismiss: () => setState(() => _statusMessage = null),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                Expanded(
                  child: _UserRoleListStream(
                    usersStream: _usersStream,
                    scrollController: scrollController,
                    currentAdminUid: widget.currentAdminUid,
                    search: _search,
                    updatingUids: _updatingUids,
                    onChangeRole: _changeRole,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UserRoleStatusBanner extends StatelessWidget {
  const _UserRoleStatusBanner({
    required this.message,
    required this.isError,
    required this.onDismiss,
  });

  final String message;
  final bool isError;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = isError
        ? AppColors.dangerOnContainer
        : AppColors.primaryOnContainer;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: isError ? AppColors.dangerContainer : AppColors.successContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          Icon(
            isError
                ? Icons.error_outline_rounded
                : Icons.check_circle_outline_rounded,
            size: AppIconSize.button,
            color: fg,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: fg,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Tutup pesan',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            onPressed: onDismiss,
            icon: Icon(Icons.close_rounded, size: AppIconSize.sm, color: fg),
          ),
        ],
      ),
    );
  }
}

class _UserRoleListStream extends StatelessWidget {
  const _UserRoleListStream({
    required this.usersStream,
    required this.scrollController,
    required this.currentAdminUid,
    required this.search,
    required this.updatingUids,
    required this.onChangeRole,
  });

  final Stream<List<AppUser>> usersStream;
  final ScrollController scrollController;
  final String currentAdminUid;
  final String search;
  final Set<String> updatingUids;
  final void Function(AppUser user, UserRole newRole) onChangeRole;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StreamBuilder<List<AppUser>>(
      stream: usersStream,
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
            .where((u) => u.uid != currentAdminUid)
            .where((u) {
              if (search.isEmpty) return true;
              return u.nama.toLowerCase().contains(search) ||
                  u.email.toLowerCase().contains(search);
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
          separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
          itemBuilder: (context, index) => _UserRoleRow(
            item: users[index],
            busy: updatingUids.contains(users[index].uid),
            onChanged: (role) => onChangeRole(users[index], role),
          ),
        );
      },
    );
  }
}

class _UserRoleRow extends StatelessWidget {
  const _UserRoleRow({
    required this.item,
    required this.busy,
    required this.onChanged,
  });

  final AppUser item;
  final bool busy;
  final ValueChanged<UserRole> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
                  item.nama.isEmpty ? '(Tanpa nama)' : item.nama,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: AppColors.ink,
                  ),
                ),
                Text(
                  item.email,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.muted,
                  ),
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
              child: CircularProgressIndicator(strokeWidth: 2),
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
                DropdownMenuItem(value: UserRole.admin, child: Text('Admin')),
              ],
              onChanged: (role) {
                if (role != null && role != item.role) onChanged(role);
              },
            ),
        ],
      ),
    );
  }
}
