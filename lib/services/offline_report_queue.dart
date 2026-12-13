import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/report_models.dart';
import '../utils/error_messages.dart';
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
    this.uploadedPhotoRef,
    this.lastError,
    required this.createdAt,
  });

  final String id;
  final CampusLocation location;
  final FacilityCategory category;
  final String deskripsi;
  final String fotoPath;
  final String? aiSuggestedPriority;
  final String? uploadedPhotoRef;
  final String? lastError;
  final DateTime createdAt;

  QueuedReport copyWith({
    String? uploadedPhotoRef,
    String? lastError,
    bool clearLastError = false,
  }) {
    return QueuedReport(
      id: id,
      location: location,
      category: category,
      deskripsi: deskripsi,
      fotoPath: fotoPath,
      aiSuggestedPriority: aiSuggestedPriority,
      uploadedPhotoRef: uploadedPhotoRef ?? this.uploadedPhotoRef,
      lastError: clearLastError ? null : (lastError ?? this.lastError),
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'location': location.toMap(),
    'category': category.toMap(),
    'deskripsi': deskripsi,
    'foto_path': fotoPath,
    if (aiSuggestedPriority != null)
      'ai_suggested_priority': aiSuggestedPriority,
    if (uploadedPhotoRef != null) 'uploaded_photo_ref': uploadedPhotoRef,
    if (lastError != null) 'last_error': lastError,
    'created_at': createdAt.toIso8601String(),
  };

  factory QueuedReport.fromJson(Map<String, dynamic> json) {
    final rawLoc = json['location'];
    final rawCat = json['category'];
    if (rawLoc is! Map || rawCat is! Map) {
      throw const FormatException('Data lokasi/kategori antrean tidak valid.');
    }
    final locMap = Map<String, dynamic>.from(rawLoc);
    final catMap = Map<String, dynamic>.from(rawCat);
    return QueuedReport(
      id: (json['id'] ?? '').toString(),
      location: CampusLocation.fromMap((locMap['id'] ?? '').toString(), locMap),
      category: FacilityCategory.fromMap(
        (catMap['id'] ?? '').toString(),
        catMap,
      ),
      deskripsi: (json['deskripsi'] ?? '').toString(),
      fotoPath: (json['foto_path'] ?? '').toString(),
      aiSuggestedPriority: json['ai_suggested_priority']?.toString(),
      uploadedPhotoRef: json['uploaded_photo_ref']?.toString(),
      lastError: json['last_error']?.toString(),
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

  static final Map<
    String,
    Future<
      ({int sent, int remaining, int droppedMissingPhoto, String? lastError})
    >
  >
  _inFlight = {};
  static final Map<String, Future<void>> _storageLocks = {};

  static Future<T> _withStorageLock<T>(
    String uid,
    Future<T> Function() action,
  ) async {
    final previous = _storageLocks[uid] ?? Future<void>.value();
    final completer = Completer<void>();
    final current = previous.whenComplete(() => completer.future);
    _storageLocks[uid] = current;
    try {
      await previous;
    } catch (_) {}
    try {
      return await action();
    } finally {
      completer.complete();
      if (identical(_storageLocks[uid], current)) {
        _storageLocks.remove(uid);
      }
    }
  }

  Future<List<QueuedReport>> loadQueue(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(uid));
    if (raw == null || raw.isEmpty) return const <QueuedReport>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <QueuedReport>[];
      final items = <QueuedReport>[];
      for (final entry in decoded) {
        if (entry is! Map) continue;
        try {
          final item = QueuedReport.fromJson(Map<String, dynamic>.from(entry));
          if (item.id.isNotEmpty) {
            items.add(item);
          }
        } catch (_) {
          // Lewati item korup tanpa menghapus item valid lain di antrean.
        }
      }
      return items;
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

  Future<void> enqueue(String uid, QueuedReport item) =>
      _withStorageLock(uid, () async {
        final current = await loadQueue(uid);
        final updated = <QueuedReport>[];
        var replaced = false;
        for (final existing in current) {
          if (existing.id == item.id) {
            if (!replaced) {
              updated.add(item);
              replaced = true;
            }
          } else {
            updated.add(existing);
          }
        }
        if (!replaced) updated.add(item);
        await _saveQueue(uid, updated);
      });

  Future<void> remove(String uid, String id) => _removeItem(uid, id);

  Future<void> _updateItem(String uid, QueuedReport updated) =>
      _withStorageLock(uid, () async {
        final current = await loadQueue(uid);
        var changed = false;
        final next = [
          for (final existing in current)
            if (existing.id == updated.id)
              () {
                changed = true;
                return updated;
              }()
            else
              existing,
        ];
        if (changed) {
          await _saveQueue(uid, next);
        }
      });

  Future<void> _removeItem(String uid, String id) =>
      _withStorageLock(uid, () async {
        final current = await loadQueue(uid);
        final next = current.where((item) => item.id != id).toList();
        if (next.length != current.length) {
          await _saveQueue(uid, next);
        }
      });

  static bool _isPermanentError(Object error) {
    if (error is ArgumentError || error is FormatException) {
      return true;
    }
    if (error is FirebaseException) {
      return const {
        'permission-denied',
        'unauthenticated',
        'invalid-argument',
        'not-found',
      }.contains(error.code);
    }
    final msg = error.toString().toLowerCase();
    return msg.contains('403 forbidden') ||
        msg.contains('422 validasi gagal') ||
        msg.contains('401 unauthorized') ||
        msg.contains('404 not found') ||
        msg.contains('melebihi batas maksimal 200 kb');
  }

  static void _deleteManagedDraftFile(String fotoPath) {
    try {
      final normalized = fotoPath.replaceAll('\\', '/');
      if (!normalized.contains('/report_drafts/') &&
          !normalized.startsWith('report_drafts/')) {
        return;
      }
      final file = File(fotoPath);
      if (file.existsSync()) {
        file.deleteSync();
      }
    } catch (_) {}
  }

  /// Mencoba mengirim ulang seluruh laporan dalam antrean secara berurutan,
  /// dilindungi lock konkurensi per pengguna agar tidak mengirim ganda.
  Future<
    ({int sent, int remaining, int droppedMissingPhoto, String? lastError})
  >
  flushQueue({
    required AppUser reporter,
    required PhotoStore photoStore,
    required ReportService reportService,
  }) {
    final existing = _inFlight[reporter.uid];
    if (existing != null) return existing;

    final future = _runFlushQueue(
      reporter: reporter,
      photoStore: photoStore,
      reportService: reportService,
    );
    _inFlight[reporter.uid] = future;
    return future.whenComplete(() {
      if (identical(_inFlight[reporter.uid], future)) {
        _inFlight.remove(reporter.uid);
      }
    });
  }

  Future<
    ({int sent, int remaining, int droppedMissingPhoto, String? lastError})
  >
  _runFlushQueue({
    required AppUser reporter,
    required PhotoStore photoStore,
    required ReportService reportService,
  }) async {
    final items = await _withStorageLock(
      reporter.uid,
      () => loadQueue(reporter.uid),
    );
    if (items.isEmpty) {
      return (sent: 0, remaining: 0, droppedMissingPhoto: 0, lastError: null);
    }

    var sent = 0;
    var droppedMissingPhoto = 0;
    String? lastError;

    for (final initialItem in items) {
      final current = await _withStorageLock(reporter.uid, () async {
        final latest = await loadQueue(reporter.uid);
        for (final item in latest) {
          if (item.id == initialItem.id) return item;
        }
        return null;
      });
      if (current == null) continue;
      final itemId = current.id;
      var activeItem = current;

      final existingPhotoRef = activeItem.uploadedPhotoRef?.trim();
      final hasUploadedRef =
          existingPhotoRef != null && existingPhotoRef.isNotEmpty;
      final file = File(activeItem.fotoPath);
      if (!hasUploadedRef && !file.existsSync()) {
        droppedMissingPhoto++;
        await _removeItem(reporter.uid, itemId);
        continue;
      }

      try {
        var photoRef = existingPhotoRef;
        if (photoRef == null || photoRef.isEmpty) {
          photoRef = await photoStore.uploadPhoto(file).timeout(_timeout);
          activeItem = activeItem.copyWith(
            uploadedPhotoRef: photoRef,
            clearLastError: true,
          );
          await _updateItem(reporter.uid, activeItem);
        }

        await reportService
            .submitReport(
              reporter: reporter,
              location: activeItem.location,
              category: activeItem.category,
              deskripsi: activeItem.deskripsi,
              fotoSebelumUrl: photoRef,
              aiSuggestedPriority: activeItem.aiSuggestedPriority,
            )
            .timeout(_timeout);

        sent++;
        await _removeItem(reporter.uid, itemId);
        _deleteManagedDraftFile(activeItem.fotoPath);
      } catch (error) {
        final friendly = friendlyErrorMessage(
          error,
          fallback: 'Gagal mengirim laporan dari antrean.',
        );
        lastError = friendly;
        await _updateItem(
          reporter.uid,
          activeItem.copyWith(lastError: friendly),
        );

        if (!_isPermanentError(error)) {
          // Gangguan sementara (offline/timeout): hentikan sisa batch untuk retry nanti.
          break;
        }
        // Error permanen pada item ini: lanjutkan item lain agar tidak memblokir antrean.
      }
    }

    final remaining = (await _withStorageLock(
      reporter.uid,
      () => loadQueue(reporter.uid),
    )).length;
    return (
      sent: sent,
      remaining: remaining,
      droppedMissingPhoto: droppedMissingPhoto,
      lastError: lastError,
    );
  }
}
