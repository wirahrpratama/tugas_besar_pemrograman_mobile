import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/report_models.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_top_bar.dart';

class ReporterPrivacyScreen extends StatelessWidget {
  const ReporterPrivacyScreen({super.key, required this.user});

  final AppUser user;

  Future<void> _requestAccountDeletion(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final uri = Uri(
      scheme: 'mailto',
      path: 'sarpras@usu.ac.id',
      queryParameters: {
        'subject': 'Permintaan penghapusan akun SiFasilitas',
        'body':
            'Saya mengajukan permintaan penghapusan akun SiFasilitas.\n\n'
            'Nama: ${user.nama}\n'
            'Email: ${user.email}\n'
            'UID: ${user.uid}\n\n'
            'Mohon verifikasi dan proses permintaan ini. Saya memahami '
            'permintaan diproses oleh Admin dan tidak langsung menghapus data.',
      },
    );
    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!opened) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Aplikasi email tidak ditemukan. Kirim permintaan ke sarpras@usu.ac.id.',
            ),
          ),
        );
      }
    } on PlatformException {
      messenger.showSnackBar(
        const SnackBar(content: Text('Aplikasi email gagal dibuka.')),
      );
    } on Exception {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Permintaan email gagal dibuka. Coba lagi nanti.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppColors.surfaceVariant,
      appBar: AppTopBar(
        title: 'Privasi & Data',
        profileUid: user.uid,
        userName: user.nama,
        photoUrl: user.photoUrl,
      ),
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                0,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: AppBackButton(),
              ),
            ),
            Expanded(
              child: ListView(
                padding: AppSpacing.paddingAllLg,
                children: [
                  Text(
                    'Informasi penggunaan data',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: AppColors.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Berikut ringkasan data yang digunakan untuk menjalankan '
                    'akun dan menangani laporan Anda.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  const _PrivacyInfoCard(
                    icon: Icons.person_outline_rounded,
                    title: 'Data akun',
                    description:
                        'Nama, email, nomor identitas, peran, dan foto profil '
                        'digunakan untuk mengenali akun dan mengelola akses.',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  const _PrivacyInfoCard(
                    icon: Icons.assignment_outlined,
                    title: 'Laporan dan percakapan',
                    description:
                        'Deskripsi, lokasi, kategori, foto bukti, status, '
                        'riwayat penanganan, pesan, dan penilaian disimpan '
                        'untuk memproses serta mengaudit laporan fasilitas.',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  const _PrivacyInfoCard(
                    icon: Icons.auto_awesome_outlined,
                    title: 'Klasifikasi AI',
                    description:
                        'Jika kunci Gemini diaktifkan, teks deskripsi laporan '
                        'dapat dikirim ke Google Gemini untuk saran kategori '
                        'dan prioritas. Foto laporan tidak dikirim untuk '
                        'klasifikasi AI.',
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Card(
                    child: Padding(
                      padding: AppSpacing.paddingAllLg,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Permintaan penghapusan akun',
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: AppColors.ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Penghapusan tidak dilakukan otomatis dari aplikasi. '
                            'Kirim permintaan ke helpdesk untuk diverifikasi '
                            'dan diproses Admin. Akun dan data terkait tidak '
                            'langsung terhapus saat email dikirim.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.muted,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: () =>
                                  _requestAccountDeletion(context),
                              icon: const Icon(Icons.email_outlined),
                              label: const Text('Minta penghapusan akun'),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Helpdesk: sarpras@usu.ac.id',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PrivacyInfoCard extends StatelessWidget {
  const _PrivacyInfoCard({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: AppSpacing.paddingAllLg,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: AppColors.primary),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: AppColors.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    description,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
