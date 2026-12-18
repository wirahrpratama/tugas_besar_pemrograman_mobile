import 'dart:async';

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';

import '../../../theme/app_colors.dart';
import '../../../theme/app_spacing.dart';
import '../../../utils/validators.dart';

/// Menampilkan dialog panduan ringkas alur pelaporan fasilitas.
void showProfilePanduanDialog(BuildContext context) {
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Panduan Pelaporan'),
      content: const SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _PanduanStep(
              nomor: '1',
              judul: 'Pindai Kode QR',
              deskripsi:
                  'Pindai stiker QR Code yang tertera pada pintu ruangan fasilitas.',
            ),
            _PanduanStep(
              nomor: '2',
              judul: 'Foto Bukti Kerusakan',
              deskripsi:
                  'Ambil foto kerusakan fisik fasilitas yang bermasalah secara jelas.',
            ),
            _PanduanStep(
              nomor: '3',
              judul: 'Analisis Otomatis AI',
              deskripsi:
                  'Sistem AI Gemini otomatis mendeteksi kategori dan tingkat urgensi penanganan.',
            ),
            _PanduanStep(
              nomor: '4',
              judul: 'Penugasan Teknisi',
              deskripsi:
                  'Admin memverifikasi laporan dan mendisposisikan ke teknisi bertugas.',
            ),
            _PanduanStep(
              nomor: '5',
              judul: 'Konfirmasi Penyelesaian',
              deskripsi:
                  'Teknisi mengunggah foto bukti perbaikan dan pelapor mengonfirmasi hasilnya.',
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Mengerti'),
        ),
      ],
    ),
  );
}

/// Menampilkan dialog info layanan pengaduan sarana prasarana kampus.
void showProfileHelpdeskDialog(
  BuildContext context, {
  required Future<void> Function() onOpenEmail,
  required Future<void> Function() onCopyEmail,
}) {
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Layanan Fasilitas Kampus'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Biro Pengelolaan Fasilitas & Prasarana',
              style: Theme.of(
                ctx,
              ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: AppSpacing.xs),
            const Text('Gedung Pusat Administrasi Lt. 2'),
            const SizedBox(height: AppSpacing.sm),
            const Text('Jam Operasional:'),
            const Text('Senin – Jumat : 08.00 – 16.00 WIB'),
            const SizedBox(height: AppSpacing.sm),
            const Text('Email Resmi:'),
            Text(
              'sarpras@usu.ac.id',
              style: Theme.of(
                ctx,
              ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () {
            Navigator.of(ctx).pop();
            unawaited(onOpenEmail());
          },
          icon: const Icon(Icons.email_outlined),
          label: const Text('Kirim email'),
        ),
        TextButton(
          onPressed: () {
            Navigator.of(ctx).pop();
            unawaited(onCopyEmail());
          },
          child: const Text('Salin email'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Tutup'),
        ),
      ],
    ),
  );
}

/// Menampilkan dialog informasi versi dan deskripsi aplikasi SiFasilitas.
void showProfileTentangDialog(BuildContext context) {
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Tentang SiFasilitas'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'SiFasilitas Kampus',
              style: Theme.of(ctx).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            const Text(kReleaseMode ? 'Versi 1.0.0' : 'Versi 1.0.0 (Debug)'),
            const SizedBox(height: AppSpacing.md),
            const Text(
              'Sistem terpadu pelaporan sarana prasarana kampus berbasis AI Gemini dan pemindai QR ruangan.',
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Dikembangkan untuk Tugas Besar Pemrograman Mobile.',
              style: Theme.of(
                ctx,
              ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Tutup'),
        ),
      ],
    ),
  );
}

class _PanduanStep extends StatelessWidget {
  const _PanduanStep({
    required this.nomor,
    required this.judul,
    required this.deskripsi,
  });

  final String nomor;
  final String judul;
  final String deskripsi;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: const BoxDecoration(
              color: AppColors.primaryContainer,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              nomor,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.primaryOnContainer,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  judul,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  deskripsi,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.muted,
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

/// Dialog ubah nama lengkap pengguna.
class EditNamaDialog extends StatefulWidget {
  const EditNamaDialog({super.key, required this.initialNama});

  final String initialNama;

  @override
  State<EditNamaDialog> createState() => _EditNamaDialogState();
}

class _EditNamaDialogState extends State<EditNamaDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _controller = TextEditingController(text: widget.initialNama);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    if (_formKey.currentState!.validate()) {
      Navigator.of(context).pop(_controller.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Ubah Nama'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: TextFormField(
            controller: _controller,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nama Lengkap'),
            validator: Validators.nama,
            onFieldSubmitted: (_) => _save(),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(onPressed: _save, child: const Text('Simpan')),
      ],
    );
  }
}

/// Dialog ubah email akun beserta verifikasi ulang password saat ini.
class EditEmailDialog extends StatefulWidget {
  const EditEmailDialog({super.key, required this.currentEmail});

  final String currentEmail;

  @override
  State<EditEmailDialog> createState() => _EditEmailDialogState();
}

class _EditEmailDialogState extends State<EditEmailDialog> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _save() {
    if (_formKey.currentState!.validate()) {
      Navigator.of(context).pop((
        email: _emailController.text.trim().toLowerCase(),
        password: _passwordController.text,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Ubah Email'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Email saat ini: ${widget.currentEmail}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _emailController,
                autofocus: true,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Email Baru',
                  hintText: 'nama@email.com',
                ),
                validator: (value) {
                  final formatError = Validators.registrationEmail(value);
                  if (formatError != null) return formatError;
                  if (value!.trim().toLowerCase() ==
                      widget.currentEmail.trim().toLowerCase()) {
                    return 'Email baru harus berbeda dari email saat ini.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _save(),
                decoration: InputDecoration(
                  labelText: 'Password Saat Ini',
                  suffixIcon: IconButton(
                    tooltip: _obscurePassword
                        ? 'Tampilkan password'
                        : 'Sembunyikan password',
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
                validator: (v) => Validators.required(v, 'Password saat ini'),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Tautan verifikasi akan dikirim ke email baru untuk konfirmasi.',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(onPressed: _save, child: const Text('Simpan')),
      ],
    );
  }
}

/// Dialog ubah password akun dengan verifikasi ulang password saat ini.
class ChangePasswordDialog extends StatefulWidget {
  const ChangePasswordDialog({super.key});

  @override
  State<ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<ChangePasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _save() {
    if (_formKey.currentState!.validate()) {
      Navigator.of(context).pop((
        currentPassword: _currentController.text,
        newPassword: _newController.text,
      ));
    }
  }

  Widget _buildPasswordField({
    required TextEditingController controller,
    required String labelText,
    required bool obscure,
    required VoidCallback onToggleObscure,
    required String? Function(String?) validator,
    bool autofocus = false,
    String? helperText,
    TextInputAction textInputAction = TextInputAction.next,
    ValueChanged<String>? onFieldSubmitted,
  }) {
    return TextFormField(
      controller: controller,
      autofocus: autofocus,
      obscureText: obscure,
      textInputAction: textInputAction,
      onFieldSubmitted: onFieldSubmitted,
      decoration: InputDecoration(
        labelText: labelText,
        helperText: helperText,
        helperMaxLines: 2,
        suffixIcon: IconButton(
          tooltip: obscure ? 'Tampilkan password' : 'Sembunyikan password',
          icon: Icon(
            obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          ),
          onPressed: onToggleObscure,
        ),
      ),
      validator: validator,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Ubah Password'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildPasswordField(
                controller: _currentController,
                labelText: 'Password Saat Ini',
                autofocus: true,
                obscure: _obscureCurrent,
                onToggleObscure: () =>
                    setState(() => _obscureCurrent = !_obscureCurrent),
                validator: (v) => (v == null || v.isEmpty)
                    ? 'Password saat ini wajib diisi.'
                    : null,
              ),
              const SizedBox(height: AppSpacing.md),
              _buildPasswordField(
                controller: _newController,
                labelText: 'Password Baru',
                helperText: 'Minimal 8 karakter, kombinasi huruf dan angka.',
                obscure: _obscureNew,
                onToggleObscure: () =>
                    setState(() => _obscureNew = !_obscureNew),
                validator: (value) {
                  final formatError = Validators.password(value);
                  if (formatError != null) return formatError;
                  if (value == _currentController.text) {
                    return 'Password baru harus berbeda dari password saat ini.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              _buildPasswordField(
                controller: _confirmController,
                labelText: 'Konfirmasi Password Baru',
                obscure: _obscureConfirm,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _save(),
                onToggleObscure: () =>
                    setState(() => _obscureConfirm = !_obscureConfirm),
                validator: (v) =>
                    Validators.confirmPassword(v, _newController.text),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(onPressed: _save, child: const Text('Simpan')),
      ],
    );
  }
}
