import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_icon_size.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';

/// Kotak informasi lokasi lengkap (Gedung, Ruangan, Lantai, dan Kode Ruangan)
/// yang selalu membungkus teks secara penuh tanpa pemotongan (`ellipsis`).
class ReportLocationBox extends StatelessWidget {
  const ReportLocationBox({
    super.key,
    required this.namaGedung,
    required this.namaRuangan,
    this.kodeRuangan = '',
    this.lantai,
    this.compact = false,
  });

  final String namaGedung;
  final String namaRuangan;
  final String kodeRuangan;
  final int? lantai;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gedung = namaGedung.trim().isEmpty ? '-' : namaGedung.trim();
    final ruangan = namaRuangan.trim().isEmpty ? '-' : namaRuangan.trim();
    final kode = kodeRuangan.trim();

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(compact ? AppSpacing.md : AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.location_on_outlined,
                size: AppIconSize.button,
                color: AppColors.primary,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  'Lokasi Lengkap',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          _LocationDetailRow(label: 'Gedung', value: gedung),
          const SizedBox(height: AppSpacing.xs),
          _LocationDetailRow(label: 'Ruangan', value: ruangan),
          if (lantai != null) ...[
            const SizedBox(height: AppSpacing.xs),
            _LocationDetailRow(label: 'Lantai', value: 'Lantai $lantai'),
          ],
          if (kode.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            _LocationDetailRow(label: 'Kode Ruangan', value: kode),
          ],
        ],
      ),
    );
  }
}

class _LocationDetailRow extends StatelessWidget {
  const _LocationDetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 96,
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(color: AppColors.muted),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            value,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
