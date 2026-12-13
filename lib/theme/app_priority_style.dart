import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Gaya visual standar (label, warna, ikon) untuk tingkat prioritas laporan.
class AppPriorityStyle {
  const AppPriorityStyle({
    required this.label,
    required this.background,
    required this.foreground,
    required this.icon,
  });

  final String label;
  final Color background;
  final Color foreground;
  final IconData icon;

  static const AppPriorityStyle darurat = AppPriorityStyle(
    label: 'Darurat',
    background: AppColors.dangerContainer,
    foreground: AppColors.dangerOnContainer,
    icon: Icons.priority_high,
  );

  static const AppPriorityStyle tinggi = AppPriorityStyle(
    label: 'Tinggi',
    background: AppColors.warningContainer,
    foreground: AppColors.warningOnContainer,
    icon: Icons.keyboard_double_arrow_up,
  );

  static const AppPriorityStyle sedang = AppPriorityStyle(
    label: 'Sedang',
    background: AppColors.infoContainer,
    foreground: AppColors.info,
    icon: Icons.drag_handle,
  );

  static const AppPriorityStyle rendah = AppPriorityStyle(
    label: 'Rendah',
    background: AppColors.successContainer,
    foreground: AppColors.primaryOnContainer,
    icon: Icons.keyboard_arrow_down,
  );

  /// Mengembalikan gaya visual standar untuk kode prioritas laporan.
  static AppPriorityStyle of(String priority) {
    final trimmed = priority.trim();
    return switch (trimmed.toLowerCase()) {
      'darurat' => darurat,
      'tinggi' => tinggi,
      'sedang' => sedang,
      'rendah' => rendah,
      '' => const AppPriorityStyle(
        label: '-',
        background: AppColors.successContainer,
        foreground: AppColors.primaryOnContainer,
        icon: Icons.keyboard_arrow_down,
      ),
      _ => AppPriorityStyle(
        label: trimmed,
        background: AppColors.successContainer,
        foreground: AppColors.primaryOnContainer,
        icon: Icons.keyboard_arrow_down,
      ),
    };
  }
}
