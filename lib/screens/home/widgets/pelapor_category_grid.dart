import 'package:flutter/material.dart';

import '../../../models/report_models.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_radius.dart';
import '../../../theme/app_spacing.dart';

class FacilityCategoryData {
  const FacilityCategoryData({
    required this.id,
    required this.icon,
    required this.label,
    required this.sla,
    required this.prioritas,
    required this.iconBg,
    required this.iconColor,
    required this.priorityBg,
    required this.priorityColor,
    this.fullLabel,
  });

  final String id;
  final IconData icon;
  final String label;
  final String? fullLabel;
  final String sla;
  final String prioritas;
  final Color iconBg;
  final Color iconColor;
  final Color priorityBg;
  final Color priorityColor;

  factory FacilityCategoryData.fromCategory(FacilityCategory category) {
    final style = facilityCategories.where((item) => item.id == category.id);
    final matchedStyle = style.isEmpty ? null : style.first;
    final priority = category.prioritasDefault.trim().toLowerCase();
    final (priorityLabel, priorityBg, priorityColor) = switch (priority) {
      'darurat' => (
        'Darurat',
        AppColors.dangerContainer,
        AppColors.dangerOnContainer,
      ),
      'tinggi' => (
        'Tinggi',
        AppColors.warningContainer,
        AppColors.warningOnContainer,
      ),
      'sedang' => ('Sedang', AppColors.infoContainer, AppColors.info),
      'rendah' => ('Rendah', AppColors.surfaceVariant, AppColors.muted),
      _ => (
        category.prioritasDefault,
        AppColors.surfaceVariant,
        AppColors.muted,
      ),
    };
    final shortLabel = switch (category.id) {
      'cat_lampu' => 'Kelistrikan',
      'cat_ac' => 'AC / Ruangan',
      'cat_proyektor' => 'Proyektor',
      'cat_jaringan' => 'Wi-Fi & Net',
      'cat_toilet' => 'Sanitasi & Air',
      'cat_ruang_kelas' => 'Mebel Kelas',
      _ => category.namaObjek,
    };

    return FacilityCategoryData(
      id: category.id,
      icon: matchedStyle?.icon ?? Icons.home_repair_service_outlined,
      label: shortLabel,
      fullLabel: category.namaObjek,
      sla: '${category.targetSlaJam} Jam',
      prioritas: priorityLabel,
      iconBg: matchedStyle?.iconBg ?? AppColors.primaryContainer,
      iconColor: matchedStyle?.iconColor ?? AppColors.primary,
      priorityBg: priorityBg,
      priorityColor: priorityColor,
    );
  }
}

const List<FacilityCategoryData> facilityCategories = [
  FacilityCategoryData(
    id: 'cat_lampu',
    icon: Icons.bolt_rounded,
    label: 'Kelistrikan',
    sla: '2 Jam',
    prioritas: 'Darurat',
    iconBg: AppColors.warningContainer,
    iconColor: AppColors.primary,
    priorityBg: AppColors.dangerContainer,
    priorityColor: AppColors.dangerOnContainer,
    fullLabel: 'Lampu & Kelistrikan Ruangan',
  ),
  FacilityCategoryData(
    id: 'cat_ac',
    icon: Icons.ac_unit_rounded,
    label: 'AC / Ruangan',
    sla: '6 Jam',
    prioritas: 'Tinggi',
    iconBg: AppColors.secondaryContainer,
    iconColor: AppColors.primary,
    priorityBg: AppColors.warningContainer,
    priorityColor: AppColors.warningOnContainer,
    fullLabel: 'AC & Pendingin Ruangan',
  ),
  FacilityCategoryData(
    id: 'cat_proyektor',
    icon: Icons.videocam_rounded,
    label: 'Proyektor',
    sla: '4 Jam',
    prioritas: 'Tinggi',
    iconBg: AppColors.infoContainer,
    iconColor: AppColors.primary,
    priorityBg: AppColors.warningContainer,
    priorityColor: AppColors.warningOnContainer,
    fullLabel: 'Proyektor & Layar Presentasi',
  ),
  FacilityCategoryData(
    id: 'cat_jaringan',
    icon: Icons.wifi_rounded,
    label: 'Wi-Fi & Net',
    sla: '4 Jam',
    prioritas: 'Tinggi',
    iconBg: AppColors.primaryContainer,
    iconColor: AppColors.primary,
    priorityBg: AppColors.warningContainer,
    priorityColor: AppColors.warningOnContainer,
    fullLabel: 'Jaringan Wi-Fi & Kabel LAN',
  ),
  FacilityCategoryData(
    id: 'cat_toilet',
    icon: Icons.water_drop_rounded,
    label: 'Sanitasi & Air',
    sla: '8 Jam',
    prioritas: 'Sedang',
    iconBg: AppColors.infoContainer,
    iconColor: AppColors.primary,
    priorityBg: AppColors.infoContainer,
    priorityColor: AppColors.info,
    fullLabel: 'Toilet & Sanitasi Air',
  ),
  FacilityCategoryData(
    id: 'cat_ruang_kelas',
    icon: Icons.chair_alt_rounded,
    label: 'Mebel Kelas',
    sla: '24 Jam',
    prioritas: 'Rendah',
    iconBg: AppColors.surfaceVariant,
    iconColor: AppColors.primary,
    priorityBg: AppColors.surfaceVariant,
    priorityColor: AppColors.muted,
    fullLabel: 'Ruang Kelas (Kursi, Meja, Pintu, Papan Tulis)',
  ),
];

/// Grid 4 kolom x 2 baris sesuai tata letak "Popular Services" pada referensi,
/// dengan 6 kategori fasilitas + 2 pintasan cepat (Pindai & Semua Layanan).
class PelaporCategoryGrid extends StatelessWidget {
  const PelaporCategoryGrid({
    super.key,
    required this.categories,
    required this.showShortcuts,
    required this.onCategoryTap,
    required this.onScanTap,
    required this.onShowAllTap,
    required this.onResetFilter,
  });

  final List<FacilityCategoryData> categories;
  final bool showShortcuts;
  final ValueChanged<FacilityCategoryData> onCategoryTap;
  final VoidCallback onScanTap;
  final VoidCallback onShowAllTap;
  final VoidCallback onResetFilter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (categories.isEmpty) {
      return Container(
        padding: AppSpacing.paddingAllLg,
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            const Icon(Icons.search_off_rounded, color: AppColors.muted),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                'Tidak ada kategori fasilitas yang cocok.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.muted,
                ),
              ),
            ),
            TextButton(onPressed: onResetFilter, child: const Text('Reset')),
          ],
        ),
      );
    }

    final tiles = <Widget>[
      for (final category in categories)
        _ServiceTile(
          icon: category.icon,
          iconColor: category.iconColor,
          label: category.label,
          subtitle: 'SLA ${category.sla}',
          onTap: () => onCategoryTap(category),
        ),
      if (showShortcuts) ...[
        _ServiceTile(
          icon: Icons.qr_code_scanner_rounded,
          iconColor: AppColors.primary,
          label: 'Pindai QR',
          subtitle: 'Lapor cepat',
          onTap: onScanTap,
        ),
        _ServiceTile(
          icon: Icons.grid_view_rounded,
          iconColor: AppColors.primary,
          label: 'Semua Layanan',
          subtitle: 'Target SLA',
          onTap: onShowAllTap,
        ),
      ],
    ];

    final rows = <Widget>[];
    for (int start = 0; start < tiles.length; start += 4) {
      if (start > 0) rows.add(const SizedBox(height: AppSpacing.sm));
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (int col = 0; col < 4; col++) ...[
              if (col > 0) const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: start + col < tiles.length
                    ? tiles[start + col]
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
    }

    return Column(children: rows);
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: AppColors.surfaceVariant,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: Container(
          constraints: const BoxConstraints(minHeight: 86),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: AppSpacing.sm,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: iconColor, size: 26),
              const SizedBox(height: AppSpacing.xs),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                  height: 1.15,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                subtitle,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w500,
                  height: 1.1,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Isi bottom sheet daftar lengkap kategori dan target SLA.
class PelaporAllCategoriesSheetContent extends StatelessWidget {
  const PelaporAllCategoriesSheetContent({
    this.categories = facilityCategories,
    super.key,
    required this.onSelectCategory,
    required this.onClose,
  });

  final List<FacilityCategoryData> categories;
  final ValueChanged<FacilityCategoryData> onSelectCategory;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Semua Kategori & Target SLA',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
            ),
            IconButton(
              onPressed: onClose,
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final category in categories)
          _CategorySheetItem(
            category: category,
            onTap: () => onSelectCategory(category),
          ),
      ],
    );
  }
}

class _CategorySheetItem extends StatelessWidget {
  const _CategorySheetItem({required this.category, required this.onTap});

  final FacilityCategoryData category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.surfaceVariant,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: category.iconBg,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(category.icon, color: category.iconColor, size: 22),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.fullLabel ?? category.label,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: AppColors.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Prioritas ${category.prioritas}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: category.priorityBg,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Text(
                  'SLA ${category.sla}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: category.priorityColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
