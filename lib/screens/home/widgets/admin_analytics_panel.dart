import 'package:flutter/material.dart';

import '../../../models/report_models.dart';
import '../../../services/report_repository.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_icon_size.dart';
import '../../../theme/app_radius.dart';
import '../../../theme/app_spacing.dart';

/// Panel analitik Admin: kepatuhan SLA, rata-rata perbaikan, rating teknisi,
/// dan peringatan perawatan berulang dalam 30 hari terakhir.
class AdminAnalyticsPanel extends StatefulWidget {
  const AdminAnalyticsPanel({
    super.key,
    required this.reports,
    required this.repository,
  });

  final List<Report> reports;
  final ReportRepository repository;

  @override
  State<AdminAnalyticsPanel> createState() => _AdminAnalyticsPanelState();
}

class _AdminAnalyticsPanelState extends State<AdminAnalyticsPanel> {
  Future<Map<String, double>>? _ratingsFuture;
  String _ratingsKey = '';

  static List<Report> _eligibleForRating(List<Report> reports) => reports
      .where(
        (report) =>
            report.status == ReportStatus.resolved &&
            report.confirmedByReporter &&
            report.assignedTeknisiUid?.isNotEmpty == true,
      )
      .toList();

  static String _computeKey(List<Report> eligible) =>
      eligible.map((r) => '${r.id}:${r.assignedTeknisiUid ?? ''}').join('|');

  void _syncRatingsFuture({bool force = false}) {
    final eligible = _eligibleForRating(widget.reports);
    if (eligible.isEmpty) {
      _ratingsFuture = null;
      _ratingsKey = '';
      return;
    }
    final nextKey = _computeKey(eligible);
    if (!force && nextKey == _ratingsKey && _ratingsFuture != null) {
      return;
    }
    _ratingsKey = nextKey;
    _ratingsFuture = widget.repository
        .getTechnicianAverageRatings(eligible)
        .timeout(const Duration(seconds: 20));
  }

  @override
  void initState() {
    super.initState();
    _syncRatingsFuture();
  }

  @override
  void didUpdateWidget(covariant AdminAnalyticsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final repoChanged = !identical(oldWidget.repository, widget.repository);
    _syncRatingsFuture(force: repoChanged);
  }

  @override
  Widget build(BuildContext context) {
    final summary = _computeSlaSummary(widget.reports);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Analitik & evaluasi SLA',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            _AnalyticsMetricWrap(summary: summary),
            const SizedBox(height: AppSpacing.md),
            _TechnicianRatingsSection(
              ratingsFuture: _ratingsFuture,
              technicianNameOf: (uid) => _technicianName(uid, widget.reports),
            ),
            if (summary.recurringAlerts.isNotEmpty) ...[
              const Divider(height: AppSpacing.xl),
              _RecurringAlertsList(alerts: summary.recurringAlerts),
            ],
          ],
        ),
      ),
    );
  }

  _SlaAnalyticsSummary _computeSlaSummary(List<Report> reports) {
    final resolved = reports
        .where(
          (report) =>
              report.status == ReportStatus.resolved &&
              report.createdAt != null &&
              (report.resolvedAt ?? report.updatedAt) != null,
        )
        .toList();
    final slaEvaluated = resolved
        .where((report) => report.slaDeadline != null)
        .toList();
    final onTime = slaEvaluated
        .where(
          (report) => !(report.resolvedAt ?? report.updatedAt)!.isAfter(
            report.slaDeadline!,
          ),
        )
        .length;
    final slaPercent = slaEvaluated.isEmpty
        ? null
        : (onTime * 100 / slaEvaluated.length);
    final repairHours = resolved
        .map(
          (report) =>
              (report.resolvedAt ?? report.updatedAt)!
                  .difference(report.createdAt!)
                  .inMinutes /
              60,
        )
        .where((hours) => hours >= 0)
        .toList();
    final averageHours = repairHours.isEmpty
        ? null
        : repairHours.reduce((a, b) => a + b) / repairHours.length;

    final cutoff = DateTime.now().subtract(const Duration(days: 30));
    final recent = reports.where(
      (report) =>
          report.createdAt != null &&
          report.createdAt!.isAfter(cutoff) &&
          report.status != ReportStatus.cancelled &&
          report.status != ReportStatus.rejected,
    );
    final repeated = <(String, String), List<Report>>{};
    for (final report in recent) {
      repeated
          .putIfAbsent((report.locationId, report.categoryId), () => [])
          .add(report);
    }
    final recurringAlerts =
        repeated.values.where((group) => group.length >= 3).toList()
          ..sort((a, b) => b.length.compareTo(a.length));

    return _SlaAnalyticsSummary(
      slaPercent: slaPercent,
      slaCount: slaEvaluated.length,
      averageHours: averageHours,
      recurringAlerts: recurringAlerts,
    );
  }

  String _technicianName(String uid, List<Report> reports) {
    for (final report in reports) {
      if (report.assignedTeknisiUid == uid) {
        final name = report.assignedTeknisiNama?.trim();
        if (name != null && name.isNotEmpty) return name;
      }
    }
    return 'Teknisi';
  }
}

class _SlaAnalyticsSummary {
  const _SlaAnalyticsSummary({
    required this.slaPercent,
    required this.slaCount,
    required this.averageHours,
    required this.recurringAlerts,
  });

  final double? slaPercent;
  final int slaCount;
  final double? averageHours;
  final List<List<Report>> recurringAlerts;
}

class _AnalyticsMetricWrap extends StatelessWidget {
  const _AnalyticsMetricWrap({required this.summary});

  final _SlaAnalyticsSummary summary;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        _AnalyticsMetric(
          label: 'Tepat SLA',
          value: summary.slaPercent == null
              ? '—'
              : '${summary.slaPercent!.toStringAsFixed(0)}%',
          detail: '${summary.slaCount} tiket selesai',
        ),
        _AnalyticsMetric(
          label: 'Rata-rata perbaikan',
          value: summary.averageHours == null
              ? '—'
              : '${summary.averageHours!.toStringAsFixed(1)} jam',
          detail: 'dari tiket selesai',
        ),
      ],
    );
  }
}

class _TechnicianRatingsSection extends StatelessWidget {
  const _TechnicianRatingsSection({
    required this.ratingsFuture,
    required this.technicianNameOf,
  });

  final Future<Map<String, double>>? ratingsFuture;
  final String Function(String uid) technicianNameOf;

  @override
  Widget build(BuildContext context) {
    if (ratingsFuture == null) {
      return Text(
        'Belum ada rating teknisi.',
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    return FutureBuilder<Map<String, double>>(
      future: ratingsFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text('Rating teknisi belum dapat dihitung.');
        }
        if (!snapshot.hasData) {
          return const LinearProgressIndicator();
        }
        if (snapshot.data!.isEmpty) {
          return Text(
            'Belum ada rating teknisi.',
            style: Theme.of(context).textTheme.bodySmall,
          );
        }
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: snapshot.data!.entries
              .map(
                (entry) => Chip(
                  avatar: const Icon(Icons.star, size: AppIconSize.sm),
                  label: Text(
                    '${technicianNameOf(entry.key)} · ${entry.value.toStringAsFixed(1)}/5',
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _RecurringAlertsList extends StatelessWidget {
  const _RecurringAlertsList({required this.alerts});

  final List<List<Report>> alerts;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Peringatan perawatan berulang · 30 hari',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        for (final group in alerts.take(3))
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.build_circle_outlined),
            title: Text(
              '${group.first.namaObjek} · ${group.first.namaRuangan}',
            ),
            subtitle: Text(
              'Dilaporkan ${group.length} kali dalam 30 hari terakhir. '
              'Sinyal untuk pemeriksaan lanjutan oleh tim fasilitas.',
            ),
          ),
      ],
    );
  }
}

class _AnalyticsMetric extends StatelessWidget {
  const _AnalyticsMetric({
    required this.label,
    required this.value,
    required this.detail,
  });

  final String label;
  final String value;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 130),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: AppColors.muted),
          ),
          Text(
            value,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: AppColors.ink),
          ),
          Text(
            detail,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}
