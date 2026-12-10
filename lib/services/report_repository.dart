import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/report_models.dart';
import 'photo_store.dart';

/// Lapisan baca data Firestore untuk seluruh modul UI tanpa akses query langsung.
class ReportRepository {
  ReportRepository({FirebaseFirestore? firestore}) : _dbOverride = firestore;

  final FirebaseFirestore? _dbOverride;

  FirebaseFirestore get _db => _dbOverride ?? FirebaseFirestore.instance;

  /// Mencari lokasi kampus berdasarkan isi QR Code (`kode_ruangan`).
  Future<CampusLocation?> getLocationByQr(String kodeRuangan) async {
    final normalized = kodeRuangan.trim();
    if (normalized.isEmpty) return null;
    final snap = await _db
        .collection('locations')
        .where('kode_ruangan', isEqualTo: normalized)
        .limit(1)
        .get();
    if (snap.docs.isEmpty) return null;
    return CampusLocation.fromDoc(snap.docs.first);
  }

  /// Mencari satu tiket aktif untuk fasilitas terpilih sebelum pelapor mengisi
  /// deskripsi atau mengambil foto.
  Future<Report?> getActiveReport(String locationId, String categoryId) async {
    final lock = await _db
        .collection('active_tickets')
        .doc('${locationId}_$categoryId')
        .get();
    final reportId = lock.data()?['report_id'];
    if (!lock.exists || reportId is! String || reportId.isEmpty) return null;
    final doc = await _db.collection('reports').doc(reportId).get();
    if (!doc.exists || doc.data() == null) return null;
    final report = Report.fromDoc(doc);
    if (!const {
      ReportStatus.reported,
      ReportStatus.verified,
      ReportStatus.assigned,
      ReportStatus.inProgress,
    }.contains(report.status)) {
      return null;
    }
    return report;
  }

  /// Daftar seluruh tiket aktif pada ruangan untuk paspor kesehatan QR.
  Stream<List<Report>> watchActiveReportsForLocation(String locationId) {
    const activeStatuses = {
      ReportStatus.reported,
      ReportStatus.verified,
      ReportStatus.assigned,
      ReportStatus.inProgress,
    };
    return _db
        .collection('reports')
        .where('location_id', isEqualTo: locationId)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map(Report.fromDoc)
              .where((report) => activeStatuses.contains(report.status))
              .toList(),
        );
  }

  /// Aliran daftar master kategori fasilitas, diurutkan menurut target SLA.
  Stream<List<FacilityCategory>> watchCategories() {
    return _db
        .collection('categories')
        .orderBy('target_sla_jam')
        .snapshots()
        .map((snap) => snap.docs.map(FacilityCategory.fromDoc).toList());
  }

  /// Aliran daftar master lokasi ruangan, diurutkan gedung lalu nama ruangan.
  Stream<List<CampusLocation>> watchLocations() {
    return _db.collection('locations').orderBy('nama_gedung').snapshots().map((
      snap,
    ) {
      final list = snap.docs.map(CampusLocation.fromDoc).toList();
      list.sort((a, b) {
        final gedung = a.namaGedung.compareTo(b.namaGedung);
        if (gedung != 0) return gedung;
        return a.namaRuangan.compareTo(b.namaRuangan);
      });
      return list;
    });
  }

  Future<String> createLocation({
    required String kodeRuangan,
    required String namaGedung,
    required String namaRuangan,
    required int lantai,
  }) async {
    final ref = _db.collection('locations').doc();
    final location = CampusLocation(
      id: ref.id,
      kodeRuangan: kodeRuangan.trim(),
      namaGedung: namaGedung.trim(),
      namaRuangan: namaRuangan.trim(),
      lantai: lantai,
    );
    await ref.set(location.toMap());
    return ref.id;
  }

  Future<void> updateLocation(CampusLocation location) async {
    await _db.collection('locations').doc(location.id).update(location.toMap());
  }

  Future<String> createCategory({
    required String namaObjek,
    required String prioritasDefault,
    required int targetSlaJam,
  }) async {
    final ref = _db.collection('categories').doc();
    final category = FacilityCategory(
      id: ref.id,
      namaObjek: namaObjek.trim(),
      prioritasDefault: prioritasDefault,
      targetSlaJam: targetSlaJam,
    );
    await ref.set(category.toMap());
    return ref.id;
  }

  Future<void> updateCategory(FacilityCategory category) async {
    await _db
        .collection('categories')
        .doc(category.id)
        .update(category.toMap());
  }

  Future<Map<String, double>> getTechnicianAverageRatings(
    Iterable<Report> reports,
  ) async {
    final eligible = reports
        .where(
          (report) =>
              report.status == ReportStatus.resolved &&
              report.confirmedByReporter &&
              report.assignedTeknisiUid != null &&
              report.assignedTeknisiUid!.isNotEmpty,
        )
        .toList();
    final ratings = await Future.wait(
      eligible.map((report) async {
        final snapshot = await _db
            .collection('reports')
            .doc(report.id)
            .collection('feedback')
            .doc(report.reporterUid)
            .get();
        final rating = snapshot.data()?['rating'];
        return (
          uid: report.assignedTeknisiUid!,
          rating: rating is num ? rating.toDouble() : null,
        );
      }),
    );
    final totals = <String, double>{};
    final counts = <String, int>{};
    for (final entry in ratings) {
      final rating = entry.rating;
      if (rating == null) continue;
      totals.update(
        entry.uid,
        (total) => total + rating,
        ifAbsent: () => rating,
      );
      counts.update(
        entry.uid,
        (previousCount) => previousCount + 1,
        ifAbsent: () => 1,
      );
    }
    return {for (final uid in totals.keys) uid: totals[uid]! / counts[uid]!};
  }

  /// Aliran laporan yang dibuat oleh [uid] DAN laporan yang didukungnya
  /// (`uid` ada di `supporter_uids`), diurutkan `prioritas_rank` lalu `created_at`.
  Stream<List<Report>> watchReportsForReporter(String uid) {
    return _db
        .collection('reports')
        .where(
          Filter.or(
            Filter('reporter_uid', isEqualTo: uid),
            Filter('supporter_uids', arrayContains: uid),
          ),
        )
        .orderBy('prioritas_rank')
        .orderBy('created_at')
        .snapshots()
        .map((snap) => snap.docs.map(Report.fromDoc).toList());
  }

  /// Aliran antrean laporan untuk Admin dengan filter opsional [status] dan
  /// [prioritas], diurutkan `prioritas_rank` lalu `created_at`.
  Stream<List<Report>> watchReportsForAdmin({
    ReportStatus? status,
    String? prioritas,
  }) {
    Query<Map<String, dynamic>> query = _db.collection('reports');
    if (status != null) {
      query = query.where('status', isEqualTo: status.value);
    }
    final normalizedPrioritas = prioritas?.trim().toLowerCase();
    if (normalizedPrioritas != null && normalizedPrioritas.isNotEmpty) {
      query = query.where('prioritas', isEqualTo: normalizedPrioritas);
    }
    return query
        .orderBy('prioritas_rank')
        .orderBy('created_at')
        .snapshots()
        .map((snap) => snap.docs.map(Report.fromDoc).toList());
  }

  /// Aliran tugas laporan yang ditugaskan kepada teknisi [uid],
  /// diurutkan `prioritas_rank` lalu `created_at`.
  Stream<List<Report>> watchReportsForTeknisi(String uid) {
    return _db
        .collection('reports')
        .where('assigned_teknisi_uid', isEqualTo: uid)
        .orderBy('prioritas_rank')
        .orderBy('created_at')
        .snapshots()
        .map((snap) => snap.docs.map(Report.fromDoc).toList());
  }

  /// Aliran detail satu laporan; memancarkan `null` bila dokumen tidak ada.
  Stream<Report?> watchReport(String id) {
    return _db.collection('reports').doc(id).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return Report.fromDoc(doc);
    });
  }

  /// Aliran audit trail log laporan secara kronologis (`created_at` ASC).
  Stream<List<ReportLog>> watchLogs(String reportId) {
    return _db
        .collection('reports')
        .doc(reportId)
        .collection('logs')
        .orderBy('created_at')
        .snapshots()
        .map((snap) => snap.docs.map(ReportLog.fromDoc).toList());
  }

  /// Aliran aktivitas terbaru untuk ringkasan pusat pembaruan.
  Stream<ReportLog?> watchLatestLog(String reportId) {
    return _db
        .collection('reports')
        .doc(reportId)
        .collection('logs')
        .orderBy('created_at', descending: true)
        .limit(1)
        .snapshots()
        .map(
          (snap) =>
              snap.docs.isEmpty ? null : ReportLog.fromDoc(snap.docs.first),
        );
  }

  /// Aliran umpan balik pribadi milik pelapor untuk laporan.
  Stream<ReportFeedback?> watchReportFeedback(
    String reportId,
    String reporterUid,
  ) {
    return _db
        .collection('reports')
        .doc(reportId)
        .collection('feedback')
        .doc(reporterUid)
        .snapshots()
        .map((doc) => doc.exists ? ReportFeedback.fromDoc(doc) : null);
  }

  /// Menyimpan umpan balik satu kali setelah pelapor mengonfirmasi perbaikan.
  Future<void> submitReportFeedback({
    required String reportId,
    required String reporterUid,
    required int rating,
    String comment = '',
  }) async {
    if (rating < 1 || rating > 5) {
      throw ArgumentError.value(rating, 'rating', 'Rating harus 1 sampai 5.');
    }
    final trimmedComment = comment.trim();
    if (trimmedComment.length > 500) {
      throw ArgumentError.value(
        comment,
        'comment',
        'Komentar maksimal 500 karakter.',
      );
    }

    final reportRef = _db.collection('reports').doc(reportId);
    final feedbackRef = reportRef.collection('feedback').doc(reporterUid);
    await _db.runTransaction((transaction) async {
      final reportSnap = await transaction.get(reportRef);
      final feedbackSnap = await transaction.get(feedbackRef);
      final report = reportSnap.data();
      if (!reportSnap.exists ||
          report == null ||
          report['reporter_uid'] != reporterUid ||
          report['status'] != ReportStatus.resolved.value ||
          report['confirmed_by_reporter'] != true) {
        throw StateError(
          'Umpan balik hanya dapat dikirim oleh pelapor setelah mengonfirmasi perbaikan.',
        );
      }
      if (feedbackSnap.exists) {
        throw StateError('Umpan balik untuk laporan ini sudah pernah dikirim.');
      }
      transaction.set(feedbackRef, {
        'reporter_uid': reporterUid,
        'rating': rating,
        'comment': trimmedComment,
        'created_at': FieldValue.serverTimestamp(),
      });
    });
  }

  /// Aliran pesan untuk percakapan pelapor dan admin pada satu laporan.
  Stream<List<ReportChatMessage>> watchChatMessages(String reportId) {
    return _db
        .collection('reports')
        .doc(reportId)
        .collection('messages')
        .orderBy('created_at')
        .snapshots()
        .map((snap) => snap.docs.map(ReportChatMessage.fromDoc).toList());
  }

  /// Jumlah pesan dari lawan bicara yang dikirim setelah pengguna terakhir
  /// membuka percakapan laporan tersebut.
  Stream<int> watchUnreadChatCount(String reportId, String readerUid) {
    return Stream<int>.multi((controller) {
      List<ReportChatMessage>? messages;
      DateTime? readAt;
      var hasReadMarker = false;

      void emitCount() {
        final currentMessages = messages;
        if (currentMessages == null || !hasReadMarker) return;
        controller.add(
          currentMessages.where((message) {
            final createdAt = message.createdAt;
            return message.senderUid != readerUid &&
                createdAt != null &&
                (readAt == null || createdAt.isAfter(readAt!));
          }).length,
        );
      }

      final messageSubscription = watchChatMessages(reportId).listen((value) {
        messages = value;
        emitCount();
      }, onError: controller.addError);
      final readSubscription = _db
          .collection('reports')
          .doc(reportId)
          .collection('chat_reads')
          .doc(readerUid)
          .snapshots()
          .listen((snapshot) {
            final value = snapshot.data()?['read_at'];
            readAt = switch (value) {
              Timestamp timestamp => timestamp.toDate(),
              DateTime dateTime => dateTime,
              _ => null,
            };
            hasReadMarker = true;
            emitCount();
          }, onError: controller.addError);

      controller.onCancel = () {
        messageSubscription.cancel();
        readSubscription.cancel();
      };
    });
  }

  /// Menandai percakapan telah dibaca sampai waktu server saat ini.
  Future<void> markChatRead({
    required String reportId,
    required String readerUid,
  }) async {
    await _db
        .collection('reports')
        .doc(reportId)
        .collection('chat_reads')
        .doc(readerUid)
        .set({'read_at': FieldValue.serverTimestamp()});
  }

  /// Mengirim pesan teks dan/atau foto ke percakapan laporan. Firestore Rules
  /// memverifikasi identitas, peran, akses laporan, dan kepemilikan foto.
  Future<void> sendChatMessage({
    required String reportId,
    required AppUser sender,
    required String text,
    String? photoRef,
  }) async {
    final trimmedText = text.trim();
    final trimmedPhotoRef = photoRef?.trim();
    if (trimmedText.isEmpty &&
        (trimmedPhotoRef == null || trimmedPhotoRef.isEmpty)) {
      throw ArgumentError.value(text, 'text', 'Pesan tidak boleh kosong.');
    }
    if (trimmedText.length > 2000) {
      throw ArgumentError.value(
        text,
        'text',
        'Pesan tidak boleh lebih dari 2000 karakter.',
      );
    }
    if (trimmedPhotoRef != null && trimmedPhotoRef.isNotEmpty) {
      final photoId = PhotoStore.photoIdFromRef(trimmedPhotoRef);
      if (photoId == null || !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(photoId)) {
        throw ArgumentError.value(
          photoRef,
          'photoRef',
          'Referensi foto chat tidak valid.',
        );
      }
    }
    if (sender.role != UserRole.pelapor && sender.role != UserRole.admin) {
      throw StateError('Hanya pelapor dan admin yang dapat mengirim pesan.');
    }

    await _db.collection('reports').doc(reportId).collection('messages').add({
      'sender_uid': sender.uid,
      'sender_name': sender.nama,
      'sender_role': sender.role.name,
      'text': trimmedText,
      if (trimmedPhotoRef != null && trimmedPhotoRef.isNotEmpty)
        'photo_ref': trimmedPhotoRef,
      'created_at': FieldValue.serverTimestamp(),
    });
  }

  /// Daftar akun berperan `teknisi` (hanya diizinkan dibaca oleh admin).
  Future<List<AppUser>> listTeknisi() async {
    final snap = await _db
        .collection('users')
        .where('role', isEqualTo: UserRole.teknisi.name)
        .get();
    final users = snap.docs
        .map((doc) => AppUser.fromMap(doc.id, doc.data()))
        .toList();
    users.sort((a, b) => a.nama.compareTo(b.nama));
    return users;
  }

  /// Stream seluruh pengguna terdaftar untuk manajemen peran oleh Admin.
  Stream<List<AppUser>> watchAllUsers() {
    return _db.collection('users').snapshots().map((snap) {
      final users = snap.docs
          .map((doc) => AppUser.fromMap(doc.id, doc.data()))
          .toList();
      users.sort((a, b) => a.nama.compareTo(b.nama));
      return users;
    });
  }

  /// Mengubah peran akun pengguna lain oleh Admin (sesuai firestore.rules).
  Future<void> updateUserRole({
    required String uid,
    required UserRole role,
    required String subRole,
  }) async {
    await _db.collection('users').doc(uid).update({
      'role': role.name,
      'sub_role': subRole,
    });
  }
}
