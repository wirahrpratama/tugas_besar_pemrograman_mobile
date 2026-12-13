import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_icon_size.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';

enum _SectionHeaderVariant { badged, compact, action }

/// Judul seksi standar yang dapat menyesuaikan kebutuhan lintas modul.
///
/// - Konstruktor bawaan: ikon di kotak aksen hijau + opsional [trailing].
/// - [SectionHeader.compact]: judul huruf besar berjarak rapat dengan ikon
///   muted di sisi kiri (layar formulir & hasil laporan).
/// - [SectionHeader.action]: judul tebal + tombol tautan opsional di sisi kanan.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.icon,
    this.trailing,
  }) : _variant = _SectionHeaderVariant.badged,
       trailingLabel = null,
       onTrailingTap = null;

  const SectionHeader.compact({
    super.key,
    required this.title,
    required this.icon,
    this.trailing,
  }) : _variant = _SectionHeaderVariant.compact,
       trailingLabel = null,
       onTrailingTap = null;

  const SectionHeader.action({
    super.key,
    required this.title,
    this.trailingLabel,
    this.onTrailingTap,
  }) : _variant = _SectionHeaderVariant.action,
       icon = null,
       trailing = null;

  final String title;
  final IconData? icon;
  final Widget? trailing;
  final String? trailingLabel;
  final VoidCallback? onTrailingTap;
  final _SectionHeaderVariant _variant;

  @override
  Widget build(BuildContext context) {
    return switch (_variant) {
      _SectionHeaderVariant.badged => _BadgedSectionHeader(
        title: title,
        icon: icon,
        trailing: trailing,
      ),
      _SectionHeaderVariant.compact => _CompactSectionHeader(
        title: title,
        icon: icon!,
        trailing: trailing,
      ),
      _SectionHeaderVariant.action => _ActionSectionHeader(
        title: title,
        trailingLabel: trailingLabel,
        onTrailingTap: onTrailingTap,
      ),
    };
  }
}

class _BadgedSectionHeader extends StatelessWidget {
  const _BadgedSectionHeader({required this.title, this.icon, this.trailing});

  final String title;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        if (icon != null) ...[
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: AppColors.primaryContainer,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(
              icon,
              size: AppIconSize.sm,
              color: AppColors.primaryDark,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              color: AppColors.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class _CompactSectionHeader extends StatelessWidget {
  const _CompactSectionHeader({
    required this.title,
    required this.icon,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(
        left: AppSpacing.xs,
        bottom: AppSpacing.sm,
      ),
      child: Row(
        children: [
          Icon(icon, size: AppIconSize.sm, color: AppColors.muted),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              title.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppColors.muted,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.8,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class _ActionSectionHeader extends StatelessWidget {
  const _ActionSectionHeader({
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
                vertical: AppSpacing.sm,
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
                    size: AppIconSize.sm,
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
