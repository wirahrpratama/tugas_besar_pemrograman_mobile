import 'package:flutter/material.dart';

import '../../../theme/app_colors.dart';
import '../../../theme/app_icon_size.dart';
import '../../../theme/app_radius.dart';
import '../../../theme/app_spacing.dart';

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
      constraints: const BoxConstraints(minHeight: 48),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.7)),
      ),
      child: Row(
        children: [
          const SizedBox(width: AppSpacing.md),
          const Icon(
            Icons.search_rounded,
            size: AppIconSize.md,
            color: AppColors.muted,
          ),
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
                size: AppIconSize.button,
                color: AppColors.muted,
              ),
            ),
          IconButton(
            onPressed: onFilterTap,
            tooltip: 'Filter prioritas',
            icon: Icon(
              Icons.tune_rounded,
              size: AppIconSize.button,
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
