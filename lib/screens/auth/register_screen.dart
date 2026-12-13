import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../services/auth_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_icon_size.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../utils/error_messages.dart';
import '../../utils/validators.dart';
import '../../widgets/loading_button.dart';
import '../../widgets/app_top_bar.dart';
import 'auth_scaffold.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  static const _subRoleLabels = {
    'mahasiswa': 'Mahasiswa',
    'dosen': 'Dosen',
    'staf': 'Staf',
  };

  static const _subRoleIcons = {
    'mahasiswa': Icons.school_outlined,
    'dosen': Icons.cast_for_education_outlined,
    'staf': Icons.work_outline,
  };

  static const _subRoleDesc = {
    'mahasiswa': 'Sivitas akademika – mahasiswa aktif',
    'dosen': 'Tenaga pengajar & peneliti',
    'staf': 'Tenaga kependidikan & staf kampus',
  };

  static const _requestTimeout = Duration(seconds: 30);

  final _formKey = GlobalKey<FormState>();
  final _namaController = TextEditingController();
  final _identityController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  String _subRole = AuthService.pelaporSubRoles.first;
  bool _obscurePassword = true;
  bool _loading = false;

  @override
  void dispose() {
    _namaController.dispose();
    _identityController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await context
          .read<AuthService>()
          .register(
            nama: _namaController.text,
            identityNumber: _identityController.text,
            email: _emailController.text,
            password: _passwordController.text,
            subRole: _subRole,
          )
          .timeout(_requestTimeout);
      if (!mounted) return;
      navigator.popUntil((route) => route.isFirst);
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Akun berhasil dibuat. Cek email Anda untuk verifikasi.',
          ),
        ),
      );
    } on AuthException catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                e,
                fallback: 'Gagal membuat akun. Silakan coba lagi.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _selectSubRole(String role) {
    setState(() {
      _subRole = role;
      final maxLen = Validators.identityLength(role);
      if (_identityController.text.length > maxLen) {
        _identityController.text = _identityController.text.substring(
          0,
          maxLen,
        );
        _identityController.selection = TextSelection.collapsed(offset: maxLen);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      appBar: const AppTopBar(title: 'Daftar Akun'),
      child: Form(
        key: _formKey,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _RegisterBanner(),
              const SizedBox(height: AppSpacing.lg),
              _RegisterSubRoleSelector(
                subRole: _subRole,
                subRoleLabels: _subRoleLabels,
                subRoleIcons: _subRoleIcons,
                subRoleDesc: _subRoleDesc,
                enabled: !_loading,
                onSelect: _selectSubRole,
              ),
              const SizedBox(height: AppSpacing.lg),
              _RegisterFormFields(
                subRole: _subRole,
                obscurePassword: _obscurePassword,
                namaController: _namaController,
                identityController: _identityController,
                emailController: _emailController,
                passwordController: _passwordController,
                confirmController: _confirmController,
                onToggleObscure: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
                onSubmit: _submit,
              ),
              const SizedBox(height: AppSpacing.xl),
              LoadingButton(
                label: 'Daftar',
                loading: _loading,
                onPressed: _submit,
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
          ),
        ),
      ),
    );
  }
}

class _RegisterBanner extends StatelessWidget {
  const _RegisterBanner();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.lg,
      ),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(AppRadius.xxl),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppColors.surface.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppRadius.xl),
            ),
            child: const Icon(
              Icons.person_add_alt_1_rounded,
              color: AppColors.surface,
              size: AppIconSize.lg,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Buat Akun Baru',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.surface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Daftarkan diri sebagai pelapor fasilitas kampus',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.surface.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RegisterSubRoleSelector extends StatelessWidget {
  const _RegisterSubRoleSelector({
    required this.subRole,
    required this.subRoleLabels,
    required this.subRoleIcons,
    required this.subRoleDesc,
    required this.enabled,
    required this.onSelect,
  });

  final String subRole;
  final Map<String, String> subRoleLabels;
  final Map<String, IconData> subRoleIcons;
  final Map<String, String> subRoleDesc;
  final bool enabled;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Status Keanggotaan',
          style: theme.textTheme.labelLarge?.copyWith(
            color: AppColors.ink,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            for (final role in AuthService.pelaporSubRoles)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right: role != AuthService.pelaporSubRoles.last
                        ? AppSpacing.xs
                        : 0,
                  ),
                  child: _RoleChip(
                    label: subRoleLabels[role] ?? role,
                    icon: subRoleIcons[role] ?? Icons.person_outline,
                    selected: subRole == role,
                    onTap: enabled ? () => onSelect(role) : null,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: Padding(
            key: ValueKey(subRole),
            padding: const EdgeInsets.only(left: AppSpacing.xs),
            child: Row(
              children: [
                const Icon(
                  Icons.info_outline,
                  size: AppIconSize.compact,
                  color: AppColors.primary,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    subRoleDesc[subRole] ?? '',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RegisterFormFields extends StatelessWidget {
  const _RegisterFormFields({
    required this.subRole,
    required this.obscurePassword,
    required this.namaController,
    required this.identityController,
    required this.emailController,
    required this.passwordController,
    required this.confirmController,
    required this.onToggleObscure,
    required this.onSubmit,
  });

  final String subRole;
  final bool obscurePassword;
  final TextEditingController namaController;
  final TextEditingController identityController;
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final TextEditingController confirmController;
  final VoidCallback onToggleObscure;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return AuthFormCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _RegisterIdentityFields(
            subRole: subRole,
            namaController: namaController,
            identityController: identityController,
          ),
          const SizedBox(height: AppSpacing.lg),
          _RegisterCredentialsFields(
            obscurePassword: obscurePassword,
            emailController: emailController,
            passwordController: passwordController,
            confirmController: confirmController,
            onToggleObscure: onToggleObscure,
            onSubmit: onSubmit,
          ),
        ],
      ),
    );
  }
}

class _RegisterIdentityFields extends StatelessWidget {
  const _RegisterIdentityFields({
    required this.subRole,
    required this.namaController,
    required this.identityController,
  });

  final String subRole;
  final TextEditingController namaController;
  final TextEditingController identityController;

  @override
  Widget build(BuildContext context) {
    final identityLabel = Validators.identityLabel(subRole);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionLabel(
          icon: Icons.badge_outlined,
          label: 'Data Diri',
          color: AppColors.primary,
        ),
        const SizedBox(height: AppSpacing.md),
        TextFormField(
          controller: namaController,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.name],
          decoration: const InputDecoration(
            labelText: 'Nama Lengkap',
            prefixIcon: Icon(Icons.person_outline),
          ),
          validator: Validators.nama,
        ),
        const SizedBox(height: AppSpacing.md),
        TextFormField(
          controller: identityController,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(
              Validators.identityLength(subRole),
            ),
          ],
          decoration: InputDecoration(
            labelText: identityLabel,
            helperText: '${Validators.identityLength(subRole)} digit angka',
            prefixIcon: const Icon(Icons.numbers),
          ),
          validator: (v) => Validators.identityNumber(v, subRole),
        ),
      ],
    );
  }
}

class _RegisterCredentialsFields extends StatelessWidget {
  const _RegisterCredentialsFields({
    required this.obscurePassword,
    required this.emailController,
    required this.passwordController,
    required this.confirmController,
    required this.onToggleObscure,
    required this.onSubmit,
  });

  final bool obscurePassword;
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final TextEditingController confirmController;
  final VoidCallback onToggleObscure;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final passwordToggle = IconButton(
      tooltip: obscurePassword ? 'Tampilkan password' : 'Sembunyikan password',
      icon: Icon(
        obscurePassword
            ? Icons.visibility_outlined
            : Icons.visibility_off_outlined,
      ),
      onPressed: onToggleObscure,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionLabel(
          icon: Icons.lock_person_outlined,
          label: 'Akun & Keamanan',
          color: AppColors.secondary,
        ),
        const SizedBox(height: AppSpacing.md),
        TextFormField(
          controller: emailController,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.email],
          decoration: InputDecoration(
            labelText: 'Email',
            hintText: Validators.requireCampusEmail
                ? 'nama@students.usu.ac.id'
                : 'nama@email.com',
            helperText: Validators.requireCampusEmail
                ? 'Gunakan email kampus (@students.usu.ac.id atau @usu.ac.id)'
                : 'Gunakan email aktif untuk verifikasi akun',
            prefixIcon: const Icon(Icons.email_outlined),
          ),
          validator: Validators.registrationEmail,
        ),
        const SizedBox(height: AppSpacing.md),
        TextFormField(
          controller: passwordController,
          obscureText: obscurePassword,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.newPassword],
          decoration: InputDecoration(
            labelText: 'Password',
            helperText:
                'Minimal ${Validators.minPasswordLength} karakter, kombinasi huruf dan angka',
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: passwordToggle,
          ),
          validator: Validators.password,
        ),
        const SizedBox(height: AppSpacing.md),
        TextFormField(
          controller: confirmController,
          obscureText: obscurePassword,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => onSubmit(),
          decoration: const InputDecoration(
            labelText: 'Konfirmasi Password',
            prefixIcon: Icon(Icons.lock_reset_outlined),
          ),
          validator: (v) =>
              Validators.confirmPassword(v, passwordController.text),
        ),
      ],
    );
  }
}

// ── Helper widgets ─────────────────────────────────────────────────────────

class _RoleChip extends StatelessWidget {
  const _RoleChip({
    required this.label,
    required this.icon,
    required this.selected,
    this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(
              vertical: AppSpacing.sm,
              horizontal: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: selected ? AppColors.primaryContainer : AppColors.surface,
              border: Border.all(
                color: selected ? AppColors.primary : AppColors.border,
                width: selected ? 1.5 : 1,
              ),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: AppIconSize.md,
                  color: selected ? AppColors.primary : AppColors.muted,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? AppColors.primary : AppColors.muted,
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Icon(icon, size: AppIconSize.sm, color: color),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: color,
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Container(height: 1, color: color.withValues(alpha: 0.16)),
        ),
      ],
    );
  }
}
