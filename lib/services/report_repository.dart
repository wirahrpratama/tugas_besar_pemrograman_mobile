import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/report_models.dart';
import 'photo_store.dart';

/// Lapisan akses data Firestore untuk seluruh modul UI (query real-time dan
/// operasi CRUD pendukung di luar state machine tiket).
class ReportRepository {
  ReportRepository({
    FirebaseFirestore? firestore,
    int reportsLimit = 200,
    int logsLimit = 100,
    int messagesLimit = 200,
    int usersLimit = 300,
  }) : _dbOverride = firestore,
       _reportsLimit = reportsLimit,
       _logsLimit = logsLimit,
       _messagesLimit = messagesLimit,
       _usersLimit = usersLimit;

  final FirebaseFirestore? _dbOverride;
  final int _reportsLimit;
  final int _logsLimit;
  final int _messagesLimit;
  final int _usersLimit;
  final Map<String, String> _reporterNameCache = {};
  final Map<String, CampusLocation> _locationCache = {};

  static const Set<String> _validPriorities = {
    'rendah',
    'sedang',
    'tinggi',
    'darurat',
  };

  static const Set<String> _activeStatusValues = {
    'reported',
    'verified',
    'assigned',
    'in_progress',
  };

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

  /// Mengambil detail lokasi kampus berdasarkan [locationId] dengan cache memori.
  Future<CampusLocation?> getLocationById(String locationId) async {
    final normalized = locationId.trim();
    if (normalized.isEmpty) return null;
    final cached = _locationCache[normalized];
    if (cached != null) return cached;
    final doc = await _db.collection('locations').doc(normalized).get();
    if (!doc.exists || doc.data() == null) return null;
    final location = CampusLocation.fromDoc(doc);
    _locationCache[normalized] = location;
    return location;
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
    final DocumentSnapshot<Map<String, dynamic>> doc;
    try {
      doc = await _db.collection('reports').doc(reportId).get();
    } on FirebaseException catch (e) {
      // Kunci basi menunjuk ke laporan terminal milik pelapor lain ditolak
      // firestore.rules saat read, artinya tiket tersebut sudah tidak aktif.
      if (e.code == 'permission-denied') return null;
      rethrow;
    }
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
        .where(
          'status',
          whereIn: activeStatuses.map((status) => status.value).toList(),
        )
        .limit(_reportsLimit)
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

  static void _validateLocationArgs({
    required String kodeRuangan,
    required String namaGedung,
    required String namaRuangan,
    required int lantai,
  }) {
    if (kodeRuangan.trim().isEmpty || kodeRuangan.trim().length > 150) {
      throw ArgumentError.value(
        kodeRuangan,
        'kodeRuangan',
        'Kode ruangan harus 1 sampai 150 karakter.',
      );
    }
    if (namaGedung.trim().isEmpty || namaGedung.trim().length > 150) {
      throw ArgumentError.value(
        namaGedung,
        'namaGedung',
        'Nama gedung harus 1 sampai 150 karakter.',
      );
    }
    if (namaRuangan.trim().isEmpty || namaRuangan.trim().length > 150) {
      throw ArgumentError.value(
        namaRuangan,
        'namaRuangan',
        'Nama ruangan harus 1 sampai 150 karakter.',
      );
    }
    if (lantai < 0 || lantai > 200) {
      throw ArgumentError.value(
        lantai,
        'lantai',
        'Lantai harus antara 0 sampai 200.',
      );
    }
  }

  static void _validateCategoryArgs({
    required String namaObjek,
    required String prioritasDefault,
    required int targetSlaJam,
  }) {
    if (namaObjek.trim().isEmpty || namaObjek.trim().length > 150) {
      throw ArgumentError.value(
        namaObjek,
        'namaObjek',
        'Nama objek kategori harus 1 sampai 150 karakter.',
      );
    }
    if (!_validPriorities.contains(prioritasDefault.trim().toLowerCase())) {
      throw ArgumentError.value(
        prioritasDefault,
        'prioritasDefault',
        'Prioritas tidak valid.',
      );
    }
    if (targetSlaJam < 1 || targetSlaJam > 720) {
      throw ArgumentError.value(
        targetSlaJam,
        'targetSlaJam',
        'Target SLA harus antara 1 sampai 720 jam.',
      );
    }
  }

  Future<String> createLocation({
    required String kodeRuangan,
    required String namaGedung,
    required String namaRuangan,
    required int lantai,
  }) async {
    _validateLocationArgs(
      kodeRuangan: kodeRuangan,
      namaGedung: namaGedung,
      namaRuangan: namaRuangan,
      lantai: lantai,
    );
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
    if (location.id.trim().isEmpty) {
      throw ArgumentError.value(location.id, 'id', 'ID lokasi wajib diisi.');
    }
    _validateLocationArgs(
      kodeRuangan: location.kodeRuangan,
      namaGedung: location.namaGedung,
      namaRuangan: location.namaRuangan,
      lantai: location.lantai,
    );
    final normalized = CampusLocation(
      id: location.id.trim(),
      kodeRuangan: location.kodeRuangan.trim(),
      namaGedung: location.namaGedung.trim(),
      namaRuangan: location.namaRuangan.trim(),
      lantai: location.lantai,
    );
    await _db
        .collection('locations')
        .doc(normalized.id)
        .update(normalized.toMap());
  }

  Future<void> _ensureNoActiveReports({
    required String field,
    required String value,
    required String activeErrorMessage,
  }) async {
    final snap = await _db
        .collection('reports')
        .where(field, isEqualTo: value)
        .get();
    final hasActive = snap.docs.any((doc) {
      final rawStatus = (doc.data()['status'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
      return _activeStatusValues.contains(rawStatus);
    });
    if (hasActive) {
      throw StateError(activeErrorMessage);
    }
  }

  /// Menghapus ruangan master bila tidak memiliki laporan aktif.
  Future<void> deleteLocation(String locationId) async {
    final normalized = locationId.trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(
        locationId,
        'locationId',
        'ID lokasi wajib diisi.',
      );
    }
    await _ensureNoActiveReports(
      field: 'location_id',
      value: normalized,
      activeErrorMessage:
          'Ruangan tidak dapat dihapus karena masih memiliki tiket aktif.',
    );
    await _db.collection('locations').doc(normalized).delete();
  }

  Future<String> createCategory({
    required String namaObjek,
    required String prioritasDefault,
    required int targetSlaJam,
  }) async {
    _validateCategoryArgs(
      namaObjek: namaObjek,
      prioritasDefault: prioritasDefault,
      targetSlaJam: targetSlaJam,
    );
    final ref = _db.collection('categories').doc();
    final category = FacilityCategory(
      id: ref.id,
      namaObjek: namaObjek.trim(),
      prioritasDefault: prioritasDefault.trim().toLowerCase(),
      targetSlaJam: targetSlaJam,
    );
    await ref.set(category.toMap());
    return ref.id;
  }

  Future<void> updateCategory(FacilityCategory category) async {
    if (category.id.trim().isEmpty) {
      throw ArgumentError.value(category.id, 'id', 'ID kategori wajib diisi.');
    }
    _validateCategoryArgs(
      namaObjek: category.namaObjek,
      prioritasDefault: category.prioritasDefault,
      targetSlaJam: category.targetSlaJam,
    );
    final normalized = FacilityCategory(
      id: category.id.trim(),
      namaObjek: category.namaObjek.trim(),
      prioritasDefault: category.prioritasDefault.trim().toLowerCase(),
      targetSlaJam: category.targetSlaJam,
    );
    await _db
        .collection('categories')
        .doc(normalized.id)
        .update(normalized.toMap());
  }

  /// Menghapus kategori master bila tidak sedang dipakai oleh laporan aktif.
  Future<void> deleteCategory(String categoryId) async {
    final normalized = categoryId.trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(
        categoryId,
        'categoryId',
        'ID kategori wajib diisi.',
      );
    }
    await _ensureNoActiveReports(
      field: 'category_id',
      value: normalized,
      activeErrorMessage:
          'Kategori tidak dapat dihapus karena masih dipakai oleh tiket aktif.',
    );
    await _db.collection('categories').doc(normalized).delete();
  }

  Future<Map<String, double>> getTechnicianAverageRatings(
    Iterable<Report> reports,
  ) async {
    final eligible = reports
        .where(
          (report) =>
              report.status == ReportStatus.resolved &&
              report.confirmedByReporter &&
              report.reporterUid.isNotEmpty &&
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
        .limit(_reportsLimit)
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
        .limit(_reportsLimit)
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
        .limit(_reportsLimit)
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
        .limit(_logsLimit)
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

  /// Mengambil nama pelapor untuk kebutuhan Admin tanpa membuka PII ke teknisi.
  Future<String?> getReporterName(Report report) async {
    final inlineName = report.reporterName.trim();
    if (inlineName.isNotEmpty) return inlineName;

    final reportId = report.id.trim();
    final uid = report.reporterUid.trim();
    if (reportId.isEmpty || uid.isEmpty) return null;

    final cacheKey = '$reportId:$uid';
    final cached = _reporterNameCache[cacheKey];
    if (cached != null) return cached;

    try {
      final supporterDoc = await _db
          .collection('reports')
          .doc(reportId)
          .collection('supporters')
          .doc(uid)
          .get();
      final supporterName = (supporterDoc.data()?['nama'] ?? '')
          .toString()
          .trim();
      if (supporterDoc.exists && supporterName.isNotEmpty) {
        _reporterNameCache[cacheKey] = supporterName;
        return supporterName;
      }
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
    }

    try {
      final userDoc = await _db.collection('users').doc(uid).get();
      final userName = (userDoc.data()?['nama'] ?? '').toString().trim();
      if (userDoc.exists && userName.isNotEmpty) {
        _reporterNameCache[cacheKey] = userName;
        return userName;
      }
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
    }
    return null;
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
        .map(
          (doc) => doc.exists && doc.data() != null
              ? ReportFeedback.fromDoc(doc)
              : null,
        );
  }

  /// Menyimpan umpan balik satu kali setelah pelapor mengonfirmasi perbaikan.
  Future<void> submitReportFeedback({
    required String reportId,
    required String reporterUid,
    required int rating,
    String comment = '',
  }) async {
    final normalizedReportId = reportId.trim();
    final normalizedReporterUid = reporterUid.trim();
    if (normalizedReportId.isEmpty) {
      throw ArgumentError.value(
        reportId,
        'reportId',
        'ID laporan wajib diisi.',
      );
    }
    if (normalizedReporterUid.isEmpty) {
      throw ArgumentError.value(
        reporterUid,
        'reporterUid',
        'UID pelapor wajib diisi.',
      );
    }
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

    final reportRef = _db.collection('reports').doc(normalizedReportId);
    final feedbackRef = reportRef
        .collection('feedback')
        .doc(normalizedReporterUid);
    await _db.runTransaction((transaction) async {
      final reportSnap = await transaction.get(reportRef);
      final feedbackSnap = await transaction.get(feedbackRef);
      final report = reportSnap.data();
      if (!reportSnap.exists ||
          report == null ||
          report['reporter_uid'] != normalizedReporterUid ||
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
        'reporter_uid': normalizedReporterUid,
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
        .orderBy('created_at', descending: true)
        .limit(_messagesLimit)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map(ReportChatMessage.fromDoc)
              .toList()
              .reversed
              .toList(),
        );
  }

  /// Jumlah pesan dari lawan bicara yang dikirim setelah pengguna terakhir
  /// membuka percakapan laporan tersebut (dibatasi 50 pesan terbaru).
  Stream<int> watchUnreadChatCount(String reportId, String readerUid) {
    return Stream<int>.multi((controller) {
      List<ReportChatMessage>? messages;
      DateTime? readAt;
      var hasReadMarker = false;

      void emitCount() {
        if (controller.isClosed) return;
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

      final messageSubscription = _db
          .collection('reports')
          .doc(reportId)
          .collection('messages')
          .orderBy('created_at', descending: true)
          .limit(50)
          .snapshots()
          .listen((snapshot) {
            try {
              messages = snapshot.docs.map(ReportChatMessage.fromDoc).toList();
              emitCount();
            } catch (error, stackTrace) {
              if (!controller.isClosed) {
                controller.addError(error, stackTrace);
              }
            }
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
        unawaited(messageSubscription.cancel());
        unawaited(readSubscription.cancel());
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
        .limit(_usersLimit)
        .get();
    final users = snap.docs
        .where((doc) => doc.data()['deleted'] != true)
        .map((doc) => AppUser.fromMap(doc.id, doc.data()))
        .toList();
    users.sort((a, b) => a.nama.compareTo(b.nama));
    return users;
  }

  /// Stream seluruh pengguna terdaftar untuk manajemen peran oleh Admin.
  Stream<List<AppUser>> watchAllUsers() {
    return _db.collection('users').limit(_usersLimit).snapshots().map((snap) {
      final users = snap.docs
          .where((doc) => doc.data()['deleted'] != true)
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
    final normalizedUid = uid.trim();
    final normalizedSubRole = subRole.trim().toLowerCase();
    if (normalizedUid.isEmpty) {
      throw ArgumentError.value(uid, 'uid', 'UID pengguna wajib diisi.');
    }
    final validPair =
        (role == UserRole.admin && normalizedSubRole == 'admin') ||
        (role == UserRole.teknisi && normalizedSubRole == 'teknisi') ||
        (role == UserRole.pelapor &&
            const {'mahasiswa', 'dosen', 'staf'}.contains(normalizedSubRole));
    if (!validPair) {
      throw ArgumentError.value(
        subRole,
        'subRole',
        'Pasangan peran ${role.name} dan sub-peran $subRole tidak valid.',
      );
    }
    await _db.collection('users').doc(normalizedUid).update({
      'role': role.name,
      'sub_role': normalizedSubRole,
    });
  }
}
