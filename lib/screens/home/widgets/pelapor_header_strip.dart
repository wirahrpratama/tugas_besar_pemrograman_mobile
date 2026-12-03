import 'package:flutter/material.dart';

import '../../../models/report_models.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_icon_size.dart';
import '../../../theme/app_radius.dart';
import '../../../theme/app_spacing.dart';

/// Baris header identitas pelapor yang ringkas dengan badge statistik di kanan,
/// mengikuti tata letak bar lokasi pada referensi.
class PelaporHeaderStrip extends StatelessWidget {
  const PelaporHeaderStrip({
    super.key,
    required this.user,
    required this.isLoading,
    required this.activeCount,
    required this.resolvedCount,
    required this.totalCount,
  });

  final AppUser user;
  final bool isLoading;
  final int activeCount;
  final int resolvedCount;
  final int totalCount;

  static String _capitalize(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  static IconData _subRoleIcon(String subRole) {
    switch (subRole) {
      case 'dosen':
        return Icons.cast_for_education_outlined;
      case 'staf':
        return Icons.badge_outlined;
      default:
        return Icons.school_outlined;
    }
  }

  String _subtitleText() {
    if (user.identityNumber.isEmpty) {
      return 'Layanan Pelaporan Kampus';
    }
    final prefix = user.subRole == 'mahasiswa' ? 'NIM' : 'NIP';
    return '$prefix ${user.identityNumber}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(
          _subRoleIcon(user.subRole),
          size: AppIconSize.md,
          color: AppColors.primary,
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Halo, ${user.nama}',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Wrap(
                spacing: 6,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    _subtitleText(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.muted,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.highlight,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: AppColors.highlightBorder),
                    ),
                    child: Text(
                      _capitalize(user.subRole),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.primaryDark,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        _CompactStatBadge(
          label: 'Aktif',
          value: isLoading ? '-' : '$activeCount',
          valueColor: activeCount > 0 ? AppColors.warning : AppColors.primary,
        ),
        const SizedBox(width: AppSpacing.xs),
        _CompactStatBadge(
          label: 'Selesai',
          value: isLoading ? '-' : '$resolvedCount',
          valueColor: AppColors.success,
        ),
        const SizedBox(width: AppSpacing.xs),
        _CompactStatBadge(
          label: 'Total',
          value: isLoading ? '-' : '$totalCount',
          valueColor: AppColors.ink,
        ),
      ],
    );
  }
}

class _CompactStatBadge extends StatelessWidget {
  const _CompactStatBadge({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      constraints: const BoxConstraints(minWidth: 38),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: valueColor,
              height: 1.1,
            ),
          ),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.muted,
              fontWeight: FontWeight.w500,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Bilah pencarian fasilitas, ruangan, atau aduan lengkap dengan tombol filter.
class PelaporSearchBar extends StatelessWidget {
  const PelaporSearchBar({
    super.key,
    required this.controller,
    required this.query,
    required this.hasPriorityFilter,
    required this.onChanged,
    required this.onClear,
    required this.onFilterTap,
  });

  final TextEditingController controller;
  final String query;
  final bool hasPriorityFilter;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final VoidCallback onFilterTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.7)),
      ),
      child: Row(
        children: [
          const SizedBox(width: AppSpacing.md),
          const Icon(Icons.search_rounded, size: 19, color: AppColors.muted),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.ink),
              decoration: InputDecoration(
                hintText: 'Cari fasilitas, ruangan, atau aduan',
                hintStyle: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.muted,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (query.isNotEmpty)
            IconButton(
              onPressed: onClear,
              tooltip: 'Hapus pencarian',
              icon: const Icon(
                Icons.close_rounded,
                size: 18,
                color: AppColors.muted,
              ),
            ),
          IconButton(
            onPressed: onFilterTap,
            tooltip: 'Filter prioritas',
            icon: Icon(
              Icons.tune_rounded,
              size: 18,
              color: hasPriorityFilter
                  ? AppColors.primaryDark
                  : AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }
}

/// Indikator filter aktif dengan tombol reset cepat.
class PelaporActiveFilterNotice extends StatelessWidget {
  const PelaporActiveFilterNotice({
    super.key,
    required this.query,
    required this.priorityFilter,
    required this.onReset,
  });

  final String query;
  final String? priorityFilter;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parts = <String>[
      if (query.isNotEmpty) '"$query"',
      if (priorityFilter != null) 'Prioritas $priorityFilter',
    ];
    return Row(
      children: [
        Expanded(
          child: Text(
            'Filter aktif: ${parts.join(' • ')}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.primaryDark,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        TextButton(
          onPressed: onReset,
          style: TextButton.styleFrom(
            minimumSize: Size.zero,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
              vertical: AppSpacing.xs,
            ),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: const Text('Reset'),
        ),
      ],
    );
  }
}

/// Header bagian halaman dengan judul bold di kiri dan tautan opsional di kanan.
class PelaporSectionHeader extends StatelessWidget {
  const PelaporSectionHeader({
    super.key,
    required this.title,
    this.trailingLabel,
    this.onTrailingTap,
  });

  final String title;
  final String? trailingLabel;
  final VoidCallback? onTrailingTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              color: AppColors.ink,
              fontWeight: FontWeight.w700,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (trailingLabel != null && onTrailingTap != null)
          InkWell(
            onTap: onTrailingTap,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: AppSpacing.xs,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    trailingLabel!,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: AppColors.muted,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
