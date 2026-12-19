import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/report_models.dart';

class ReportService {
  ReportService({FirebaseFirestore? firestore}) : _dbOverride = firestore;

  final FirebaseFirestore? _dbOverride;

  FirebaseFirestore get _db => _dbOverride ?? FirebaseFirestore.instance;

  static const Set<String> _validPriorities = {
    'rendah',
    'sedang',
    'tinggi',
    'darurat',
  };

  static const Set<String> _validPelaporSubRoles = {
    'mahasiswa',
    'dosen',
    'staf',
  };

  static final RegExp _photoRefPattern = RegExp(r'^photo:[A-Za-z0-9_-]+$');
  static final RegExp _httpUrlPattern = RegExp(r'^https?://\S+$');

  /// Memvalidasi format referensi foto (`photo:<id>` atau URL `http/https`).
  static bool isValidPhotoUrl(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed.length > 2048) return false;
    return _photoRefPattern.hasMatch(trimmed) ||
        _httpUrlPattern.hasMatch(trimmed);
  }

  /// Nilai status (string Firestore) yang dianggap tiket masih aktif.
  static const List<String> _activeStatusValues = [
    'reported',
    'verified',
    'assigned',
    'in_progress',
  ];

  /// ID dokumen kunci anti-duplikasi: active_tickets/{locationId}_{categoryId}.
  static String activeTicketKey(String locationId, String categoryId) =>
      '${locationId}_$categoryId';

  /// Nomor tiket `TKT-YYYYMMDD-XXXXXX`: tanggal [date] (jam perangkat) diikuti
  /// 6 karakter pertama ID dokumen laporan [reportId].
  static String ticketNumberFor(DateTime date, String reportId) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    final suffix = reportId.length > 6 ? reportId.substring(0, 6) : reportId;
    return 'TKT-$y$m$d-$suffix';
  }

  /// Validasi State Machine sesuai Slide Opsi 5:
  /// reported -> verified -> assigned -> in_progress -> resolved,
  /// serta pemindahan teknisi (assigned / in_progress -> assigned oleh admin)
  /// dan resolved -> in_progress (hanya lewat [confirmResolution]).
  static bool isValidTransition(ReportStatus current, ReportStatus next) {
    if (current == ReportStatus.reported && next == ReportStatus.cancelled) {
      return true;
    }
    if (next == ReportStatus.rejected &&
        (current == ReportStatus.reported ||
            current == ReportStatus.verified)) {
      return true;
    }
    switch (current) {
      case ReportStatus.reported:
        return next == ReportStatus.verified;
      case ReportStatus.verified:
        return next == ReportStatus.assigned;
      case ReportStatus.assigned:
        return next == ReportStatus.inProgress || next == ReportStatus.assigned;
      case ReportStatus.inProgress:
        return next == ReportStatus.resolved || next == ReportStatus.assigned;
      case ReportStatus.resolved:
        return next == ReportStatus.inProgress;
      case ReportStatus.rejected:
      case ReportStatus.cancelled:
        return false;
    }
  }

  static List<String> _stringList(dynamic value) {
    if (value is! Iterable) return const <String>[];
    return value.whereType<String>().toList();
  }

  static int _parseInt(dynamic value, int fallback) {
    if (value is num) return value.toInt();
    if (value is String) {
      final trimmed = value.trim();
      final asInt = int.tryParse(trimmed);
      if (asInt != null) return asInt;
      final asDouble = double.tryParse(trimmed);
      if (asDouble != null && asDouble.isFinite) return asDouble.toInt();
    }
    return fallback;
  }

  /// Tabel peran perubahan status lewat [updateReportStatus]:
  /// - verified / rejected / assigned : hanya admin
  /// - in_progress / resolved         : hanya teknisi yang ditugaskan di tiket
  /// - reported                       : tidak bisa di-set siapa pun
  ///
  /// Pengembalian `resolved -> in_progress` hanya melalui [confirmResolution]
  /// oleh pelapor asli.
  /// [currentAssignedUid] adalah assigned_teknisi_uid pada tiket saat ini.
  static bool canChangeStatus({
    required UserRole role,
    required String actorUid,
    required ReportStatus newStatus,
    required String? currentAssignedUid,
  }) {
    switch (newStatus) {
      case ReportStatus.verified:
      case ReportStatus.rejected:
      case ReportStatus.assigned:
        return role == UserRole.admin;
      case ReportStatus.inProgress:
      case ReportStatus.resolved:
        return role == UserRole.teknisi &&
            currentAssignedUid != null &&
            currentAssignedUid.isNotEmpty &&
            currentAssignedUid == actorUid;
      case ReportStatus.reported:
      case ReportStatus.cancelled:
        return false;
    }
  }

  /// Adds support to an active ticket without requiring a second report/photo.
  Future<Map<String, dynamic>> addSupport({
    required String reportId,
    required AppUser reporter,
  }) async {
    final reportRef = _db.collection('reports').doc(reportId);
    final supporterRef = reportRef.collection('supporters').doc(reporter.uid);
    final userRef = _db.collection('users').doc(reporter.uid);
    return _db.runTransaction<Map<String, dynamic>>((transaction) async {
      final reportSnap = await transaction.get(reportRef);
      final supporterSnap = await transaction.get(supporterRef);
      final userSnap = await transaction.get(userRef);
      final data = reportSnap.data();
      final user = userSnap.data();
      if (!reportSnap.exists ||
          data == null ||
          !userSnap.exists ||
          user == null) {
        throw StateError('Tiket atau profil pelapor tidak ditemukan.');
      }
      if (user['deleted'] == true) {
        throw StateError('Akun pelapor sudah tidak aktif.');
      }
      if (UserRole.tryFromString(user['role']?.toString()) !=
          UserRole.pelapor) {
        throw StateError('Hanya akun pelapor yang dapat mendukung tiket.');
      }
      if (!_activeStatusValues.contains(data['status'])) {
        throw StateError(
          'Tiket ini sudah tidak aktif dan tidak dapat didukung.',
        );
      }
      final supporterUids = _stringList(data['supporter_uids']);
      if (supporterSnap.exists || supporterUids.contains(reporter.uid)) {
        return {
          'merged': true,
          'already_supported': true,
          'report_id': reportId,
          'ticket_number': data['ticket_number'],
          'message': 'Anda sudah tercatat sebagai pendukung tiket ini.',
        };
      }

      final serverNama = (user['nama'] ?? '').toString();
      final effectiveNama = serverNama.trim().isNotEmpty
          ? serverNama
          : reporter.nama.trim();

      transaction.set(supporterRef, {
        'user_uid': reporter.uid,
        'nama': effectiveNama,
        'created_at': FieldValue.serverTimestamp(),
      });
      transaction.update(reportRef, {
        'upvotes_count': FieldValue.increment(1),
        'supporter_uids': FieldValue.arrayUnion(<String>[reporter.uid]),
        'updated_at': FieldValue.serverTimestamp(),
      });
      return {
        'merged': true,
        'already_supported': false,
        'report_id': reportId,
        'ticket_number': data['ticket_number'],
        'message': 'Dukungan Anda berhasil ditambahkan ke tiket aktif.',
      };
    });
  }

  /// Buat Laporan Baru (dengan Pengecekan Anti-Duplikasi + Auto-Upvote).
  ///
  /// Pengecekan duplikat dan pembuatan tiket terjadi dalam SATU transaksi
  /// lewat dokumen kunci `active_tickets/{locationId}_{categoryId}`, sehingga
  /// dua pelapor bersamaan tidak bisa membuat dua tiket aktif yang sama.
  ///
  /// Semua `created_at`/`updated_at` memakai `serverTimestamp()`. Hanya
  /// `sla_deadline` dan tanggal pada nomor tiket yang berasal dari jam perangkat.
  Future<Map<String, dynamic>> submitReport({
    required AppUser reporter,
    required CampusLocation location,
    required FacilityCategory category,
    required String deskripsi,
    required String fotoSebelumUrl,
    String? aiSuggestedPriority,
  }) async {
    if (reporter.role != UserRole.pelapor) {
      throw Exception(
        '403 Forbidden: Hanya akun pelapor yang dapat membuat laporan.',
      );
    }
    if (location.id.trim().isEmpty || category.id.trim().isEmpty) {
      throw Exception(
        '422 Validasi Gagal: Lokasi dan kategori fasilitas wajib dipilih.',
      );
    }
    if (category.targetSlaJam < 1 || category.targetSlaJam > 720) {
      throw Exception('422 Validasi Gagal: Target SLA kategori tidak valid.');
    }
    final trimmedDeskripsi = deskripsi.trim();
    if (trimmedDeskripsi.length < 15 || trimmedDeskripsi.length > 500) {
      throw Exception(
        '422 Validasi Gagal: Deskripsi kerusakan harus antara 15 hingga 500 karakter.',
      );
    }
    final trimmedFoto = fotoSebelumUrl.trim();
    if (!isValidPhotoUrl(trimmedFoto)) {
      throw Exception(
        '422 Validasi Gagal: Foto sebelum perbaikan wajib dilampirkan dengan format yang valid.',
      );
    }

    final now = DateTime.now();
    final slaDeadline = now.add(Duration(hours: category.targetSlaJam));
    final candidatePriority = aiSuggestedPriority?.trim().toLowerCase();
    final fallbackPriority =
        _validPriorities.contains(
          category.prioritasDefault.trim().toLowerCase(),
        )
        ? category.prioritasDefault.trim().toLowerCase()
        : 'sedang';
    final prioritas =
        (candidatePriority != null &&
            _validPriorities.contains(candidatePriority))
        ? candidatePriority
        : fallbackPriority;

    final lockRef = _db
        .collection('active_tickets')
        .doc(activeTicketKey(location.id, category.id));
    final reporterRef = _db.collection('users').doc(reporter.uid);
    final reportRef = _db.collection('reports').doc();
    final ticketNumber = ticketNumberFor(now, reportRef.id);
    final logRef = reportRef.collection('logs').doc();
    final supporterRef = reportRef.collection('supporters').doc(reporter.uid);

    return _db.runTransaction<Map<String, dynamic>>((transaction) async {
      // ---- Semua pembacaan dilakukan lebih dulu (syarat transaksi Firestore) ----
      final lockSnap = await transaction.get(lockRef);
      final reporterSnap = await transaction.get(reporterRef);
      final reporterData = reporterSnap.data();
      if (!reporterSnap.exists ||
          reporterData == null ||
          reporterData['deleted'] == true) {
        throw Exception(
          '403 Forbidden: Akun pelapor tidak ditemukan atau tidak aktif.',
        );
      }
      if (UserRole.tryFromString(reporterData['role']?.toString()) !=
          UserRole.pelapor) {
        throw Exception(
          '403 Forbidden: Hanya akun pelapor yang dapat membuat laporan.',
        );
      }
      var effectiveReporterName = reporter.nama.trim();
      var effectiveReporterSubRole = reporter.subRole.trim();
      final serverNama = (reporterData['nama'] ?? '').toString();
      final serverSubRole = (reporterData['sub_role'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
      if (serverNama.trim().isNotEmpty) effectiveReporterName = serverNama;
      if (serverSubRole.isNotEmpty) effectiveReporterSubRole = serverSubRole;
      if (!_validPelaporSubRoles.contains(effectiveReporterSubRole)) {
        throw Exception('422 Validasi Gagal: Sub-peran pelapor tidak valid.');
      }

      DocumentReference<Map<String, dynamic>>? existingRef;
      Map<String, dynamic>? existingData;
      bool alreadySupported = false;

      if (lockSnap.exists) {
        final existingId = lockSnap.data()?['report_id'];
        if (existingId is String && existingId.isNotEmpty) {
          final candidateRef = _db.collection('reports').doc(existingId);
          DocumentSnapshot<Map<String, dynamic>>? candidateSnap;
          try {
            candidateSnap = await transaction.get(candidateRef);
          } on FirebaseException catch (e) {
            // Kunci basi yang menunjuk ke laporan terminal milik pengguna lain
            // ditolak read oleh rules; perlakukan sebagai basi dan timpa lock.
            if (e.code != 'permission-denied') rethrow;
          }
          final candidateData = candidateSnap?.data();
          // Kunci basi (laporan hilang / sudah resolved / rejected) diabaikan,
          // lalu ditimpa oleh tiket baru di bawah.
          if (candidateSnap != null &&
              candidateSnap.exists &&
              candidateData != null &&
              _activeStatusValues.contains(candidateData['status'])) {
            existingRef = candidateRef;
            existingData = candidateData;
            final existingSupporterSnap = await transaction.get(
              candidateRef.collection('supporters').doc(reporter.uid),
            );
            final existingSupporterUids = _stringList(
              candidateData['supporter_uids'],
            );
            alreadySupported =
                existingSupporterSnap.exists ||
                existingSupporterUids.contains(reporter.uid);
          }
        }
      }

      // ---- Cabang merge: tiket aktif sudah ada ----
      if (existingRef != null && existingData != null) {
        if (alreadySupported) {
          return {
            'merged': true,
            'already_supported': true,
            'report_id': existingRef.id,
            'ticket_number': existingData['ticket_number'],
            'message':
                'Fasilitas ini sudah dilaporkan dan sedang ditangani. Anda sudah tercatat sebagai pendukung tiket ini.',
          };
        }

        transaction
            .set(existingRef.collection('supporters').doc(reporter.uid), {
              'user_uid': reporter.uid,
              'nama': effectiveReporterName,
              'created_at': FieldValue.serverTimestamp(),
            });

        transaction.update(existingRef, {
          'upvotes_count': FieldValue.increment(1),
          'supporter_uids': FieldValue.arrayUnion(<String>[reporter.uid]),
          'updated_at': FieldValue.serverTimestamp(),
        });

        return {
          'merged': true,
          'already_supported': false,
          'report_id': existingRef.id,
          'ticket_number': existingData['ticket_number'],
          'message':
              'Keluhan serupa di ruangan ini sudah aktif. Dukungan Anda (+1 Upvote) berhasil ditambahkan agar prioritas naik!',
        };
      }

      // ---- Cabang tiket baru: buat laporan + kunci secara atomik ----
      transaction.set(reportRef, {
        'ticket_number': ticketNumber,
        'reporter_uid': reporter.uid,
        'reporter_sub_role': effectiveReporterSubRole,
        'location_id': location.id,
        'kode_ruangan': location.kodeRuangan,
        'nama_gedung': location.namaGedung,
        'nama_ruangan': location.namaRuangan,
        'category_id': category.id,
        'nama_objek': category.namaObjek,
        'prioritas': prioritas,
        'prioritas_rank': Report.priorityRankFor(prioritas),
        'target_sla_jam': category.targetSlaJam,
        'deskripsi': trimmedDeskripsi,
        'foto_sebelum_url': trimmedFoto,
        'foto_sesudah_url': null,
        'status': ReportStatus.reported.value,
        'assigned_teknisi_uid': null,
        'assigned_teknisi_nama': null,
        'upvotes_count': 1,
        'supporter_uids': <String>[reporter.uid],
        'confirmed_by_reporter': false,
        'created_at': FieldValue.serverTimestamp(),
        'sla_deadline': Timestamp.fromDate(slaDeadline),
        'updated_at': FieldValue.serverTimestamp(),
      });

      transaction.set(supporterRef, {
        'user_uid': reporter.uid,
        'nama': effectiveReporterName,
        'created_at': FieldValue.serverTimestamp(),
      });

      transaction.set(logRef, {
        'actor_uid': reporter.uid,
        'actor_nama': effectiveReporterName,
        'actor_role': reporter.role.name,
        'status_lama': null,
        'status_baru': ReportStatus.reported.value,
        'catatan': 'Laporan awal dibuat melalui aplikasi.',
        'created_at': FieldValue.serverTimestamp(),
      });

      transaction.set(lockRef, {
        'report_id': reportRef.id,
        'location_id': location.id,
        'category_id': category.id,
        'created_at': FieldValue.serverTimestamp(),
      });

      return {
        'merged': false,
        'report_id': reportRef.id,
        'ticket_number': ticketNumber,
        'message':
            'Tiket laporan baru berhasil dibuat dengan nomor $ticketNumber.',
      };
    });
  }

  /// Update Status Laporan dengan State Machine Guard + Atomic Audit Trail.
  ///
  /// Identitas dan role aktor dibaca dari `users/{actorUid}` di dalam transaksi
  /// (bukan dari objek kiriman UI). Saat tiket menjadi resolved/rejected,
  /// dokumen kunci `active_tickets` dihapus dalam transaksi yang sama.
  Future<void> updateReportStatus({
    required String reportId,
    required String actorUid,
    required ReportStatus newStatus,
    required String catatan,
    String? assignedTeknisiUid,
    String? fotoSesudahUrl,
  }) async {
    try {
      await _runStatusUpdateTransaction(
        reportId: reportId,
        actorUid: actorUid,
        newStatus: newStatus,
        catatan: catatan,
        assignedTeknisiUid: assignedTeknisiUid,
        fotoSesudahUrl: fotoSesudahUrl,
        includeResolvedAt: newStatus == ReportStatus.resolved,
      );
    } on FirebaseException catch (e) {
      if (newStatus == ReportStatus.resolved && e.code == 'permission-denied') {
        // Fallback jika rules di server belum menyertakan field `resolved_at`.
        await _runStatusUpdateTransaction(
          reportId: reportId,
          actorUid: actorUid,
          newStatus: newStatus,
          catatan: catatan,
          assignedTeknisiUid: assignedTeknisiUid,
          fotoSesudahUrl: fotoSesudahUrl,
          includeResolvedAt: false,
        );
        return;
      }
      rethrow;
    }
  }

  Future<void> _runStatusUpdateTransaction({
    required String reportId,
    required String actorUid,
    required ReportStatus newStatus,
    required String catatan,
    String? assignedTeknisiUid,
    String? fotoSesudahUrl,
    required bool includeResolvedAt,
  }) async {
    final reportRef = _db.collection('reports').doc(reportId);
    final actorRef = _db.collection('users').doc(actorUid);
    final trimmedTeknisiUid = assignedTeknisiUid?.trim();
    final hasTeknisiUid =
        trimmedTeknisiUid != null && trimmedTeknisiUid.isNotEmpty;
    final teknisiRef = hasTeknisiUid
        ? _db.collection('users').doc(trimmedTeknisiUid)
        : null;

    await _db.runTransaction((transaction) async {
      // ---- Semua pembacaan dilakukan lebih dulu ----
      final actorSnap = await transaction.get(actorRef);
      final snap = await transaction.get(reportRef);
      final teknisiSnap =
          (newStatus == ReportStatus.assigned && teknisiRef != null)
          ? await transaction.get(teknisiRef)
          : null;

      final actorData = actorSnap.data();
      final actorRole = actorData == null
          ? null
          : UserRole.tryFromString(actorData['role']?.toString());
      if (!actorSnap.exists ||
          actorData == null ||
          actorData['deleted'] == true ||
          actorRole == null) {
        throw Exception(
          '403 Forbidden: Akun pengguna tidak ditemukan atau tidak aktif.',
        );
      }
      final actor = AppUser.fromMap(actorUid, actorData);

      final data = snap.data();
      if (!snap.exists || data == null) {
        throw Exception('Laporan tidak ditemukan.');
      }

      final currentStatus = ReportStatus.tryFromString(
        data['status']?.toString(),
      );
      if (currentStatus == null) {
        throw Exception(
          '422 Transisi Ilegal: Status laporan saat ini tidak valid.',
        );
      }

      // ---- Otorisasi berdasarkan tabel peran ----
      final rawAssignedUid = data['assigned_teknisi_uid']?.toString().trim();
      final currentAssignedUid =
          (rawAssignedUid == null || rawAssignedUid.isEmpty)
          ? null
          : rawAssignedUid;
      if (!canChangeStatus(
        role: actor.role,
        actorUid: actorUid,
        newStatus: newStatus,
        currentAssignedUid: currentAssignedUid,
      )) {
        throw Exception(
          '403 Forbidden: Peran ${actor.role.name} tidak diizinkan mengubah status ke ${newStatus.value} pada tiket ini.',
        );
      }

      if (currentStatus == ReportStatus.resolved &&
          newStatus == ReportStatus.inProgress) {
        throw Exception(
          '403 Forbidden: Pengembalian status dari resolved ke in_progress hanya dapat dilakukan melalui konfirmasi pelapor.',
        );
      }

      if (!isValidTransition(currentStatus, newStatus)) {
        throw Exception(
          '422 Transisi Ilegal: Tidak dapat mengubah status dari ${currentStatus.value} langsung ke ${newStatus.value}.',
        );
      }

      // ---- Validasi parameter ----
      final trimmedCatatan = catatan.trim();
      if (newStatus == ReportStatus.rejected && trimmedCatatan.isEmpty) {
        throw Exception(
          '422 Validasi Gagal: Alasan penolakan (catatan) wajib diisi.',
        );
      }
      if (trimmedCatatan.length > 500) {
        throw Exception('422 Validasi Gagal: Catatan maksimal 500 karakter.');
      }

      if (newStatus != ReportStatus.assigned && assignedTeknisiUid != null) {
        throw Exception(
          '422 Validasi Gagal: Teknisi hanya dapat dipilih saat status diubah ke Assigned.',
        );
      }

      final isReassignment =
          newStatus == ReportStatus.assigned &&
          (currentStatus == ReportStatus.assigned ||
              currentStatus == ReportStatus.inProgress);

      String? teknisiNama;
      if (newStatus == ReportStatus.assigned) {
        if (!hasTeknisiUid) {
          throw Exception(
            '422 Validasi Gagal: Wajib memilih Teknisi saat mengubah status ke Assigned.',
          );
        }
        if (isReassignment && currentAssignedUid == trimmedTeknisiUid) {
          throw Exception(
            '422 Validasi Gagal: Pilih teknisi lain untuk memindahkan tugas.',
          );
        }
        final teknisiData = teknisiSnap?.data();
        if (teknisiSnap == null ||
            !teknisiSnap.exists ||
            teknisiData == null ||
            teknisiData['deleted'] == true) {
          throw Exception(
            '422 Validasi Gagal: Teknisi yang dipilih tidak ditemukan atau tidak aktif.',
          );
        }
        if (UserRole.tryFromString(teknisiData['role']?.toString()) !=
            UserRole.teknisi) {
          throw Exception(
            '422 Validasi Gagal: Pengguna yang dipilih bukan berperan Teknisi.',
          );
        }
        final teknisi = AppUser.fromMap(trimmedTeknisiUid, teknisiData);
        if (teknisi.nama.trim().isEmpty) {
          throw Exception(
            '422 Validasi Gagal: Profil teknisi belum lengkap (nama kosong).',
          );
        }
        teknisiNama = teknisi.nama;
      }

      if (newStatus != ReportStatus.resolved && fotoSesudahUrl != null) {
        throw Exception(
          '422 Validasi Gagal: Foto sesudah hanya dapat dilampirkan saat menyelesaikan tiket.',
        );
      }

      final trimmedFotoSesudah = fotoSesudahUrl?.trim();
      if (newStatus == ReportStatus.resolved) {
        if (trimmedFotoSesudah == null ||
            !isValidPhotoUrl(trimmedFotoSesudah)) {
          throw Exception(
            '422 Validasi Gagal: Teknisi wajib mengunggah Foto Sesudah perbaikan yang valid sebelum menutup tiket ke Resolved.',
          );
        }
        final fotoSebelum = (data['foto_sebelum_url'] ?? '').toString().trim();
        if (fotoSebelum.isNotEmpty && trimmedFotoSesudah == fotoSebelum) {
          throw Exception(
            '422 Validasi Gagal: Foto sesudah tidak boleh sama dengan foto sebelum perbaikan.',
          );
        }
      }

      // Dokumen kunci dibaca (bila perlu) sebelum penulisan apa pun.
      DocumentReference<Map<String, dynamic>>? lockToDelete;
      if (newStatus == ReportStatus.resolved ||
          newStatus == ReportStatus.rejected) {
        final lockRef = _db
            .collection('active_tickets')
            .doc(
              activeTicketKey(
                (data['location_id'] ?? '').toString(),
                (data['category_id'] ?? '').toString(),
              ),
            );
        final lockSnap = await transaction.get(lockRef);
        // Hanya hapus kunci milik tiket ini; kunci yang menunjuk tiket lain dibiarkan.
        if (lockSnap.exists && lockSnap.data()?['report_id'] == reportId) {
          lockToDelete = lockRef;
        }
      }

      // ---- Penulisan ----
      final updates = <String, dynamic>{
        'status': newStatus.value,
        'updated_at': FieldValue.serverTimestamp(),
      };

      if (newStatus == ReportStatus.assigned) {
        updates['assigned_teknisi_uid'] = trimmedTeknisiUid;
        updates['assigned_teknisi_nama'] = teknisiNama;
      }

      if (includeResolvedAt) {
        updates['resolved_at'] = FieldValue.serverTimestamp();
      }

      if (trimmedFotoSesudah != null) {
        updates['foto_sesudah_url'] = trimmedFotoSesudah;
      }

      transaction.update(reportRef, updates);

      if (lockToDelete != null) {
        transaction.delete(lockToDelete);
      }

      var effectiveCatatan = trimmedCatatan;
      if (isReassignment && teknisiNama != null) {
        final rawPrevNama =
            (data['assigned_teknisi_nama'] ?? '').toString().trim();
        final prevNama =
            rawPrevNama.isEmpty ? 'teknisi sebelumnya' : rawPrevNama;
        final baseNote = 'Teknisi dipindahkan dari $prevNama ke $teknisiNama';
        final combined = trimmedCatatan.isEmpty
            ? baseNote
            : '$baseNote · $trimmedCatatan';
        effectiveCatatan = combined.length <= 500
            ? combined
            : '${combined.substring(0, 497)}...';
      }

      final logRef = reportRef.collection('logs').doc();
      transaction.set(logRef, {
        'actor_uid': actorUid,
        'actor_nama': actor.nama,
        'actor_role': actor.role.name,
        'status_lama': currentStatus.value,
        'status_baru': newStatus.value,
        'catatan': effectiveCatatan,
        'created_at': FieldValue.serverTimestamp(),
      });
    });
  }

  static bool canReporterCancel({
    required ReportStatus status,
    required String reporterUid,
    required String actorUid,
    required List<String> supporterUids,
    required int upvotesCount,
  }) {
    return status == ReportStatus.reported &&
        reporterUid == actorUid &&
        upvotesCount == 1 &&
        supporterUids.length == 1 &&
        supporterUids.single == actorUid;
  }

  /// Membatalkan laporan yang belum diverifikasi dan belum didukung pengguna lain.
  Future<void> cancelUnverifiedReport({
    required String reportId,
    required String reporterUid,
    String? reason,
  }) async {
    final reportRef = _db.collection('reports').doc(reportId);
    final actorRef = _db.collection('users').doc(reporterUid);
    final logRef = reportRef.collection('logs').doc();
    final trimmedReason = reason?.trim() ?? '';
    if (trimmedReason.length > 500) {
      throw ArgumentError.value(
        reason,
        'reason',
        'Alasan maksimal 500 karakter.',
      );
    }

    await _db.runTransaction((transaction) async {
      final actorSnap = await transaction.get(actorRef);
      final reportSnap = await transaction.get(reportRef);
      final actorData = actorSnap.data();
      if (!actorSnap.exists ||
          actorData == null ||
          actorData['deleted'] == true) {
        throw StateError('Akun pelapor tidak ditemukan atau tidak aktif.');
      }
      if (UserRole.tryFromString(actorData['role']?.toString()) !=
          UserRole.pelapor) {
        throw StateError('Hanya akun pelapor yang dapat membatalkan laporan.');
      }
      final actor = AppUser.fromMap(reporterUid, actorData);
      final actorNamaFromProfile = actor.nama;

      final data = reportSnap.data();
      if (!reportSnap.exists || data == null) {
        throw StateError('Laporan tidak ditemukan.');
      }

      final reporterId = (data['reporter_uid'] ?? '').toString();
      final status = ReportStatus.tryFromString(data['status']?.toString());
      if (status == null) {
        throw StateError('Status laporan tidak valid.');
      }
      final supporterUids = _stringList(data['supporter_uids']);
      final upvotesCount = _parseInt(data['upvotes_count'], 1);
      if (!canReporterCancel(
        status: status,
        reporterUid: reporterId,
        actorUid: reporterUid,
        supporterUids: supporterUids,
        upvotesCount: upvotesCount,
      )) {
        throw StateError(
          'Laporan hanya dapat dibatalkan oleh pelapor asli sebelum diverifikasi '
          'dan sebelum didukung pengguna lain.',
        );
      }

      final locationId = (data['location_id'] ?? '').toString();
      final categoryId = (data['category_id'] ?? '').toString();
      final lockRef = _db
          .collection('active_tickets')
          .doc(activeTicketKey(locationId, categoryId));
      final lockSnap = await transaction.get(lockRef);
      final shouldDeleteLock =
          lockSnap.exists && lockSnap.data()?['report_id'] == reportId;

      transaction.update(reportRef, {
        'status': ReportStatus.cancelled.value,
        'updated_at': FieldValue.serverTimestamp(),
        'cancelled_at': FieldValue.serverTimestamp(),
      });
      if (shouldDeleteLock) transaction.delete(lockRef);
      transaction.set(logRef, {
        'actor_uid': reporterUid,
        'actor_nama': actorNamaFromProfile.trim().isNotEmpty
            ? actorNamaFromProfile
            : (data['reporter_name'] ?? '').toString(),
        'actor_role': UserRole.pelapor.name,
        'status_lama': ReportStatus.reported.value,
        'status_baru': ReportStatus.cancelled.value,
        'catatan': trimmedReason.isEmpty
            ? 'Laporan dibatalkan oleh pelapor sebelum diverifikasi.'
            : trimmedReason,
        'created_at': FieldValue.serverTimestamp(),
      });
    });
  }

  /// Konfirmasi penyelesaian perbaikan oleh pelapor asli pada tiket `resolved`.
  ///
  /// - Jika [diterima] == `true`: menandai `confirmed_by_reporter = true` dan
  ///   mencatat log konfirmasi (`resolved -> resolved`).
  /// - Jika [diterima] == `false`: [catatan] wajib diisi; status dikembalikan
  ///   ke `in_progress`, kunci `active_tickets` dipulihkan bila slot masih kosong,
  ///   dan log penolakan (`resolved -> in_progress`) dicatat atomik.
  Future<void> confirmResolution(
    String reportId,
    String actorUid, {
    required bool diterima,
    String? catatan,
  }) async {
    final reportRef = _db.collection('reports').doc(reportId);
    final actorRef = _db.collection('users').doc(actorUid);

    await _db.runTransaction((transaction) async {
      // ---- Semua pembacaan dilakukan lebih dulu ----
      final actorSnap = await transaction.get(actorRef);
      final snap = await transaction.get(reportRef);

      final actorData = actorSnap.data();
      if (!actorSnap.exists ||
          actorData == null ||
          actorData['deleted'] == true ||
          UserRole.tryFromString(actorData['role']?.toString()) == null) {
        throw Exception(
          '403 Forbidden: Akun pengguna tidak ditemukan atau tidak aktif.',
        );
      }
      final actor = AppUser.fromMap(actorUid, actorData);

      final data = snap.data();
      if (!snap.exists || data == null) {
        throw Exception('Laporan tidak ditemukan.');
      }

      if (data['reporter_uid'] != actorUid) {
        throw Exception(
          '403 Forbidden: Hanya pelapor asli yang dapat mengonfirmasi penyelesaian laporan.',
        );
      }

      final currentStatus = ReportStatus.tryFromString(
        data['status']?.toString(),
      );
      if (currentStatus != ReportStatus.resolved) {
        throw Exception(
          '422 Transisi Ilegal: Konfirmasi hanya dapat dilakukan pada laporan berstatus resolved.',
        );
      }

      if (data['confirmed_by_reporter'] == true) {
        throw Exception(
          '422 Validasi Gagal: Penyelesaian laporan sudah pernah dikonfirmasi.',
        );
      }

      final trimmedCatatan = (catatan ?? '').trim();
      if (trimmedCatatan.length > 500) {
        throw Exception('422 Validasi Gagal: Catatan maksimal 500 karakter.');
      }
      if (!diterima && trimmedCatatan.isEmpty) {
        throw Exception(
          '422 Validasi Gagal: Alasan penolakan (catatan) wajib diisi saat menolak hasil perbaikan.',
        );
      }

      final locationId = (data['location_id'] ?? '').toString();
      final categoryId = (data['category_id'] ?? '').toString();
      DocumentReference<Map<String, dynamic>>? lockToRestore;
      if (!diterima && locationId.isNotEmpty && categoryId.isNotEmpty) {
        final lockRef = _db
            .collection('active_tickets')
            .doc(activeTicketKey(locationId, categoryId));
        final lockSnap = await transaction.get(lockRef);
        if (!lockSnap.exists) {
          lockToRestore = lockRef;
        } else {
          final lockReportId = lockSnap.data()?['report_id'];
          if (lockReportId is! String || lockReportId.isEmpty) {
            lockToRestore = lockRef;
          } else {
            DocumentSnapshot<Map<String, dynamic>>? lockReportSnap;
            try {
              lockReportSnap = await transaction.get(
                _db.collection('reports').doc(lockReportId),
              );
            } on FirebaseException catch (e) {
              // Kunci basi menunjuk ke laporan terminal milik pelapor lain
              // ditolak read oleh rules; perlakukan sebagai basi dan timpa lock.
              if (e.code != 'permission-denied') rethrow;
            }
            final lockReportStatus = lockReportSnap?.data()?['status'];
            if (lockReportSnap == null ||
                !lockReportSnap.exists ||
                !_activeStatusValues.contains(lockReportStatus)) {
              lockToRestore = lockRef;
            } else if (lockReportId != reportId) {
              throw Exception(
                '422 Validasi Gagal: Sudah ada tiket aktif baru untuk fasilitas ini. Gunakan tiket aktif tersebut atau hubungi Admin.',
              );
            }
          }
        }
      }

      // ---- Penulisan ----
      final nextStatus = diterima
          ? ReportStatus.resolved
          : ReportStatus.inProgress;
      final logCatatan = trimmedCatatan.isNotEmpty
          ? trimmedCatatan
          : 'Perbaikan dikonfirmasi selesai oleh pelapor.';

      final updates = <String, dynamic>{
        'confirmed_by_reporter': diterima,
        'updated_at': FieldValue.serverTimestamp(),
      };
      if (!diterima) {
        updates['status'] = ReportStatus.inProgress.value;
      }

      transaction.update(reportRef, updates);

      if (lockToRestore != null) {
        transaction.set(lockToRestore, {
          'report_id': reportId,
          'location_id': locationId,
          'category_id': categoryId,
          'created_at': FieldValue.serverTimestamp(),
        });
      }

      final logRef = reportRef.collection('logs').doc();
      transaction.set(logRef, {
        'actor_uid': actorUid,
        'actor_nama': actor.nama,
        'actor_role': actor.role.name,
        'status_lama': ReportStatus.resolved.value,
        'status_baru': nextStatus.value,
        'catatan': logCatatan,
        'created_at': FieldValue.serverTimestamp(),
      });
    });
  }
}
