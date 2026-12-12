import 'package:flutter/material.dart';

import '../../../models/report_models.dart';
import '../../../services/report_repository.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_radius.dart';
import '../../../theme/app_spacing.dart';
import '../../../utils/error_messages.dart';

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
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Ya, Ubah'),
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
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                e,
                fallback: 'Gagal mengubah peran pengguna.',
              ),
            ),
          ),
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
                  stream: _usersStream,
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
