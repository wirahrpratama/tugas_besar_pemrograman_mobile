import 'package:flutter/material.dart';

import '../../../theme/app_colors.dart';
import '../../../theme/app_icon_size.dart';
import '../../../theme/app_radius.dart';
import '../../../theme/app_spacing.dart';

class ProcessStepData {
  const ProcessStepData({
    required this.icon,
    required this.shortLabel,
    required this.judul,
    required this.deskripsi,
    required this.accentColor,
    required this.accentBg,
  });

  final IconData icon;
  final String shortLabel;
  final String judul;
  final String deskripsi;
  final Color accentColor;
  final Color accentBg;
}

const List<ProcessStepData> processSteps = [
  ProcessStepData(
    icon: Icons.qr_code_scanner_rounded,
    shortLabel: 'Pindai QR\nRuangan',
    judul: 'Pindai Kode QR Ruangan',
    deskripsi:
        'Arahkan kamera ke stiker QR yang menempel di pintu atau meja fasilitas.',
    accentColor: AppColors.primary,
    accentBg: AppColors.primaryContainer,
  ),
  ProcessStepData(
    icon: Icons.auto_awesome_rounded,
    shortLabel: 'Foto &\nAnalisis AI',
    judul: 'Foto Kerusakan & Analisis AI',
    deskripsi:
        'Sistem AI otomatis mendeteksi kategori dan tingkat urgensi penanganan.',
    accentColor: AppColors.secondary,
    accentBg: AppColors.secondaryContainer,
  ),
  ProcessStepData(
    icon: Icons.engineering_rounded,
    shortLabel: 'Penanganan\nTeknisi',
    judul: 'Penanganan & Hasil Perbaikan',
    deskripsi:
        'Teknisi diterjunkan ke lokasi dan melampirkan foto hasil perbaikan.',
    accentColor: AppColors.info,
    accentBg: AppColors.infoContainer,
  ),
];

/// Strip 4 kolom di bagian bawah halaman, sesuai dengan blok trust badges pada referensi.
class PelaporTrustStrip extends StatelessWidget {
  const PelaporTrustStrip({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final items = [
      (icon: processSteps[0].icon, label: processSteps[0].shortLabel),
      (icon: processSteps[1].icon, label: processSteps[1].shortLabel),
      (icon: processSteps[2].icon, label: processSteps[2].shortLabel),
      (icon: Icons.verified_outlined, label: 'Pantau\nReal-Time'),
    ];

    return Material(
      color: AppColors.surfaceVariant,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: Container(
          padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.md,
            horizontal: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(color: AppColors.border.withValues(alpha: 0.7)),
          ),
          child: Row(
            children: [
              for (int i = 0; i < items.length; i++) ...[
                if (i > 0)
                  Container(width: 1, height: 36, color: AppColors.border),
                Expanded(
                  child: _TrustStripItem(
                    icon: items[i].icon,
                    label: items[i].label,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TrustStripItem extends StatelessWidget {
  const _TrustStripItem({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: AppIconSize.md, color: AppColors.primaryDark),
        const SizedBox(height: AppSpacing.xs),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            color: AppColors.ink,
            fontWeight: FontWeight.w600,
            height: 1.2,
          ),
        ),
      ],
    );
  }
}

/// Isi bottom sheet panduan 3 langkah alur penanganan laporan.
class PelaporProcessGuideSheetContent extends StatelessWidget {
  const PelaporProcessGuideSheetContent({super.key, required this.onStartScan});

  final VoidCallback onStartScan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Alur Penanganan Laporan',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        for (int i = 0; i < processSteps.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpacing.md),
          _StepRow(stepNumber: 'Langkah ${i + 1}', step: processSteps[i]),
        ],
        const SizedBox(height: AppSpacing.lg),
        FilledButton.icon(
          onPressed: onStartScan,
          icon: const Icon(Icons.qr_code_scanner_rounded),
          label: const Text('Mulai Pindai QR'),
        ),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.stepNumber, required this.step});

  final String stepNumber;
  final ProcessStepData step;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: step.accentBg,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: step.accentColor.withValues(alpha: 0.25)),
          ),
          child: Icon(
            step.icon,
            color: step.accentColor,
            size: AppIconSize.small,
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$stepNumber • ${step.judul}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                step.deskripsi,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
