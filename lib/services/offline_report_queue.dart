import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/report_models.dart';
import 'photo_store.dart';
import 'report_service.dart';

class QueuedReport {
  const QueuedReport({
    required this.id,
    required this.location,
    required this.category,
    required this.deskripsi,
    required this.fotoPath,
    this.aiSuggestedPriority,
    required this.createdAt,
  });

  final String id;
  final CampusLocation location;
  final FacilityCategory category;
  final String deskripsi;
  final String fotoPath;
  final String? aiSuggestedPriority;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'location': location.toMap(),
    'category': category.toMap(),
    'deskripsi': deskripsi,
    'foto_path': fotoPath,
    if (aiSuggestedPriority != null)
      'ai_suggested_priority': aiSuggestedPriority,
    'created_at': createdAt.toIso8601String(),
  };

  factory QueuedReport.fromJson(Map<String, dynamic> json) {
    final locMap = Map<String, dynamic>.from(json['location'] as Map);
    final catMap = Map<String, dynamic>.from(json['category'] as Map);
    return QueuedReport(
      id: (json['id'] ?? '').toString(),
      location: CampusLocation.fromMap(
        (locMap['id'] ?? '').toString(),
        locMap,
      ),
      category: FacilityCategory.fromMap(
        (catMap['id'] ?? '').toString(),
        catMap,
      ),
      deskripsi: (json['deskripsi'] ?? '').toString(),
      fotoPath: (json['foto_path'] ?? '').toString(),
      aiSuggestedPriority: json['ai_suggested_priority']?.toString(),
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

/// Antrean pengiriman laporan lokal saat perangkat offline (100% sisi klien /
/// Spark Plan, disimpan di SharedPreferences).
class OfflineReportQueue {
  const OfflineReportQueue();

  static String _key(String uid) => 'offline_report_queue_$uid';
  static const _timeout = Duration(seconds: 30);

  Future<List<QueuedReport>> loadQueue(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(uid));
    if (raw == null || raw.isEmpty) return const <QueuedReport>[];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map>()
          .map((e) => QueuedReport.fromJson(Map<String, dynamic>.from(e)))
          .where((item) => item.id.isNotEmpty)
          .toList();
    } catch (_) {
      return const <QueuedReport>[];
    }
  }

  Future<void> _saveQueue(String uid, List<QueuedReport> items) async {
    final prefs = await SharedPreferences.getInstance();
    if (items.isEmpty) {
      await prefs.remove(_key(uid));
      return;
    }
    await prefs.setString(
      _key(uid),
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> enqueue(String uid, QueuedReport item) async {
    final current = await loadQueue(uid);
    await _saveQueue(uid, [...current, item]);
  }

  Future<void> remove(String uid, String id) async {
    final current = await loadQueue(uid);
    await _saveQueue(
      uid,
      current.where((item) => item.id != id).toList(),
    );
  }

  /// Mencoba mengirim ulang seluruh laporan dalam antrean secara berurutan.
  Future<({int sent, int remaining})> flushQueue({
    required AppUser reporter,
    required PhotoStore photoStore,
    required ReportService reportService,
  }) async {
    final items = await loadQueue(reporter.uid);
    if (items.isEmpty) return (sent: 0, remaining: 0);

    var sent = 0;
    final remaining = <QueuedReport>[];
    var stoppedOnError = false;

    for (final item in items) {
      if (stoppedOnError) {
        remaining.add(item);
        continue;
      }
      final file = File(item.fotoPath);
      if (!file.existsSync()) {
        // File foto sudah tidak ada; lewati item agar tidak macet selamanya.
        continue;
      }
      try {
        final ref = await photoStore.uploadPhoto(file).timeout(_timeout);
        await reportService
            .submitReport(
              reporter: reporter,
              location: item.location,
              category: item.category,
              deskripsi: item.deskripsi,
              fotoSebelumUrl: ref,
              aiSuggestedPriority: item.aiSuggestedPriority,
            )
            .timeout(_timeout);
        sent++;
      } catch (_) {
        stoppedOnError = true;
        remaining.add(item);
      }
    }

    await _saveQueue(reporter.uid, remaining);
    return (sent: sent, remaining: remaining.length);
  }
}
