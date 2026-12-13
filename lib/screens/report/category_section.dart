import 'package:flutter/material.dart';

import '../../models/report_models.dart';
import '../../services/ai_classifier_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_icon_size.dart';
import '../../theme/app_priority_style.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_button.dart';
import 'report_form_logic.dart';

/// Bagian "Fasilitas & prioritas": kartu saran AI, tombol minta saran,
/// dropdown fasilitas (master `categories`, bisa diubah pelapor), lalu chip
/// prioritas + target SLA. Di UI disebut "fasilitas" karena isi master adalah
/// objek fasilitas (mis. "Proyektor & Layar Presentasi"), bukan jenis rusak.
///
/// Hanya tampilan. Memanggil classifier, memuat kategori, dan aturan
/// prioritas ada di layar form / `report_form_logic.dart`.
class CategorySection extends StatelessWidget {
  const CategorySection({
    super.key,
    required this.fieldKey,
    required this.hasPhoto,
    required this.kategoriList,
    required this.gagalMemuatKategori,
    required this.onMuatUlangKategori,
    required this.kategoriId,
    required this.onKategoriChanged,
    required this.saran,
    required this.memintaSaran,
    required this.pesanSaranGagal,
    required this.onMintaSaran,
  });

  /// Kunci FormField dropdown, agar layar bisa memvalidasi ulang field ini.
  final GlobalKey<FormFieldState<String>> fieldKey;
  final bool hasPhoto;

  /// Null = masih memuat.
  final List<FacilityCategory>? kategoriList;
  final bool gagalMemuatKategori;
  final VoidCallback onMuatUlangKategori;

  /// Id kategori terpilih; null bila belum ada atau tidak ada di daftar.
  final String? kategoriId;
  final ValueChanged<String?> onKategoriChanged;

  final DamageClassificationResult? saran;
  final bool memintaSaran;
  final String? pesanSaranGagal;
  final VoidCallback onMintaSaran;

  @override
  Widget build(BuildContext context) {
    final list = kategoriList ?? const <FacilityCategory>[];
    final terpilih = list.where((c) => c.id == kategoriId).firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CategoryAiControls(
          hasPhoto: hasPhoto,
          kategoriList: kategoriList,
          saran: saran,
          memintaSaran: memintaSaran,
          pesanSaranGagal: pesanSaranGagal,
          onMintaSaran: onMintaSaran,
        ),
        const SizedBox(height: AppSpacing.lg),
        _CategoryDropdownSection(
          fieldKey: fieldKey,
          kategoriList: kategoriList,
          list: list,
          terpilih: terpilih,
          saran: saran,
          gagalMemuatKategori: gagalMemuatKategori,
          onMuatUlangKategori: onMuatUlangKategori,
          onKategoriChanged: onKategoriChanged,
        ),
      ],
    );
  }
}

class _CategoryAiControls extends StatelessWidget {
  const _CategoryAiControls({
    required this.hasPhoto,
    required this.kategoriList,
    required this.saran,
    required this.memintaSaran,
    required this.pesanSaranGagal,
    required this.onMintaSaran,
  });

  final bool hasPhoto;
  final List<FacilityCategory>? kategoriList;
  final DamageClassificationResult? saran;
  final bool memintaSaran;
  final String? pesanSaranGagal;
  final VoidCallback onMintaSaran;

  @override
  Widget build(BuildContext context) {
    final currentSaran = saran;
    final pesanGagal = pesanSaranGagal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (currentSaran != null) ...[
          _SaranCard(saran: currentSaran, kategoriList: kategoriList),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (memintaSaran)
          const Padding(
            padding: EdgeInsets.only(bottom: AppSpacing.sm),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: AppSpacing.sm),
                Text('Meminta saran AI…'),
              ],
            ),
          ),
        if (pesanGagal != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: _InfoText(icon: Icons.info_outline, text: pesanGagal),
          ),
        AppButton(
          variant: AppButtonVariant.outline,
          icon: Icons.auto_awesome_outlined,
          label: hasPhoto
              ? currentSaran == null
                    ? 'Saran foto'
                    : 'Ulangi saran foto'
              : currentSaran == null
              ? 'Minta saran AI'
              : 'Minta saran ulang',
          onPressed: memintaSaran ? null : onMintaSaran,
        ),
      ],
    );
  }
}

class _CategoryDropdownSection extends StatelessWidget {
  const _CategoryDropdownSection({
    required this.fieldKey,
    required this.kategoriList,
    required this.list,
    required this.terpilih,
    required this.saran,
    required this.gagalMemuatKategori,
    required this.onMuatUlangKategori,
    required this.onKategoriChanged,
  });

  final GlobalKey<FormFieldState<String>> fieldKey;
  final List<FacilityCategory>? kategoriList;
  final List<FacilityCategory> list;
  final FacilityCategory? terpilih;
  final DamageClassificationResult? saran;
  final bool gagalMemuatKategori;
  final VoidCallback onMuatUlangKategori;
  final ValueChanged<String?> onKategoriChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selected = terpilih;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Nilai = id kategori (String), bukan objek FacilityCategory: model
        // tidak meng-override ==, jadi objek baru dari stream tidak akan
        // "sama" dengan pilihan lama (pelajaran dari langkah 4).
        DropdownButtonFormField<String>(
          key: fieldKey,
          initialValue: selected?.id,
          isExpanded: true,
          // Bawaan DropdownButton memakai titleMedium (w600) sehingga nilai
          // terpilih tampak lebih tebal dari teks input; samakan ke bodyLarge
          // seperti TextFormField.
          style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.ink),
          decoration: const InputDecoration(labelText: 'Fasilitas yang rusak'),
          hint: const Text('Pilih fasilitas'),
          disabledHint: Text(
            kategoriList == null && !gagalMemuatKategori
                ? 'Memuat daftar fasilitas…'
                : 'Daftar fasilitas tidak tersedia',
          ),
          items: [
            for (final c in list)
              DropdownMenuItem(value: c.id, child: Text(c.namaObjek)),
          ],
          onChanged: onKategoriChanged,
          validator: (value) =>
              value == null ? 'Pilih fasilitas yang rusak.' : null,
        ),
        if (gagalMemuatKategori) ...[
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              const Expanded(
                child: _InfoText(
                  icon: Icons.cloud_off_outlined,
                  text: 'Gagal memuat daftar fasilitas. Periksa koneksi.',
                ),
              ),
              TextButton(
                onPressed: onMuatUlangKategori,
                child: const Text('Coba lagi'),
              ),
            ],
          ),
        ] else if (kategoriList != null && list.isEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          const _InfoText(
            icon: Icons.inventory_2_outlined,
            text:
                'Daftar fasilitas belum tersedia. Minta admin mengisi data '
                'master kategori.',
          ),
        ],
        if (selected != null) ...[
          const SizedBox(height: AppSpacing.md),
          _PrioritasRow(saran: saran, kategori: selected),
        ],
        if (selected == null && kategoriList != null && list.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              'Prioritas dan target penanganan tampil setelah fasilitas '
              'dipilih.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.muted,
              ),
            ),
          ),
      ],
    );
  }
}

class _SaranCard extends StatelessWidget {
  const _SaranCard({required this.saran, required this.kategoriList});

  final DamageClassificationResult saran;
  final List<FacilityCategory>? kategoriList;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = kategoriList;
    final kategori = list?.where((c) => c.id == saran.categoryId).firstOrNull;
    // Daftar sudah dimuat tapi id saran tidak ada: saran tidak bisa dipakai.
    final tidakDitemukan = list != null && kategori == null;

    return DecoratedBox(
      decoration: BoxDecoration(
        // secondaryContainer = teal muda; AppColors menandainya untuk elemen AI.
        color: AppColors.secondaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Padding(
        padding: AppSpacing.paddingAllLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.auto_awesome,
                  size: AppIconSize.button,
                  color: AppColors.secondary,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Saran AI: ${kategori?.namaObjek ?? saran.categoryId}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: AppColors.ink,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              tidakDitemukan
                  ? 'Fasilitas saran tidak ada di daftar. Pilih fasilitas '
                        'secara manual.'
                  : saran.alasanSingkat,
              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.ink),
            ),
          ],
        ),
      ),
    );
  }
}

class _PrioritasRow extends StatelessWidget {
  const _PrioritasRow({required this.saran, required this.kategori});

  final DamageClassificationResult? saran;
  final FacilityCategory kategori;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasil = prioritasTampil(saran, kategori);
    return Row(
      children: [
        PriorityChip(prioritas: hasil.prioritas),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            'Target penanganan ${kategori.targetSlaJam} jam · '
            '${hasil.dariAi ? 'disarankan AI' : 'bawaan fasilitas'}',
            style: theme.textTheme.bodySmall?.copyWith(color: AppColors.muted),
          ),
        ),
      ],
    );
  }
}

/// Chip prioritas. Warna mengikuti pemetaan tim di `admin_dashboard.dart`
/// (danger/warning/info/success) supaya sama di semua layar; label teks dan
/// ikon tetap ada sehingga makna tidak hanya dari warna.
class PriorityChip extends StatelessWidget {
  const PriorityChip({super.key, required this.prioritas});

  final String prioritas;

  @override
  Widget build(BuildContext context) {
    final style = AppPriorityStyle.of(prioritas);
    return Semantics(
      label: 'Prioritas ${style.label}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: style.background,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(style.icon, size: AppIconSize.sm, color: style.foreground),
            const SizedBox(width: AppSpacing.xs),
            Text(
              style.label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: style.foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoText extends StatelessWidget {
  const _InfoText({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const color = AppColors.muted;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: AppIconSize.sm, color: color),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}
