import 'package:flutter/material.dart';

import '../../../models/report_models.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_radius.dart';
import '../../../theme/app_spacing.dart';

/// Filter antrean laporan Admin menurut status, urgensi, dan kategori.
class AdminFilters extends StatelessWidget {
  const AdminFilters({
    super.key,
    required this.status,
    required this.priority,
    required this.categoryId,
    required this.reports,
    required this.onClear,
    required this.onStatusChanged,
    required this.onPriorityChanged,
    required this.onCategoryChanged,
  });

  final ReportStatus? status;
  final String? priority;
  final String? categoryId;
  final List<Report> reports;
  final VoidCallback onClear;
  final ValueChanged<ReportStatus?> onStatusChanged;
  final ValueChanged<String?> onPriorityChanged;
  final ValueChanged<String?> onCategoryChanged;

  @override
  Widget build(BuildContext context) {
    final categories = <String, String>{};
    for (final report in reports) {
      categories.putIfAbsent(report.categoryId, () => report.namaObjek);
    }
    final selectedCategoryId =
        categoryId != null && categories.containsKey(categoryId)
        ? categoryId
        : null;
    final hasFilters =
        status != null || priority != null || selectedCategoryId != null;

    return Container(
      width: double.infinity,
      margin: AppSpacing.paddingHorizontalLg,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.tune_rounded,
                size: 18,
                color: AppColors.primary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Filter antrean',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              if (hasFilters)
                TextButton(onPressed: onClear, child: const Text('Atur ulang')),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _FilterDropdown<ReportStatus?>(
                label: 'Status',
                value: status,
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text(
                      'Semua status',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ...ReportStatus.values.map(
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text(
                        value.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
                onChanged: onStatusChanged,
              ),
              const SizedBox(height: AppSpacing.sm),
              _FilterDropdown<String?>(
                label: 'Urgensi',
                value: priority,
                items: const [
                  DropdownMenuItem(
                    value: null,
                    child: Text(
                      'Semua urgensi',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'darurat',
                    child: Text(
                      'Darurat',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'tinggi',
                    child: Text(
                      'Tinggi',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'sedang',
                    child: Text(
                      'Sedang',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'rendah',
                    child: Text(
                      'Rendah',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                onChanged: onPriorityChanged,
              ),
              const SizedBox(height: AppSpacing.sm),
              _FilterDropdown<String?>(
                label: 'Kategori',
                value: selectedCategoryId,
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text(
                      'Semua kategori',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ...categories.entries.map(
                    (entry) => DropdownMenuItem(
                      value: entry.key,
                      child: Text(
                        entry.value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
                onChanged: onCategoryChanged,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FilterDropdown<T> extends StatelessWidget {
  const _FilterDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<T>(
      key: ValueKey<T>(value),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
      ),
      items: items,
      onChanged: onChanged,
    );
  }
}
