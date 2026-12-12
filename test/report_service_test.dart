import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sifasilitas/models/report_models.dart';
import 'package:sifasilitas/services/report_repository.dart';
import 'package:sifasilitas/services/report_service.dart';

// ignore: subtype_of_sealed_class
class _FakeSnap<T extends Object?> extends Fake implements DocumentSnapshot<T> {
  _FakeSnap(this.id, T? data) : exists = data != null, _data = data;

  @override
  final String id;

  @override
  final bool exists;

  final T? _data;

  @override
  T? data() => _data;
}

// ignore: subtype_of_sealed_class
class _FakeDocRef extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  _FakeDocRef(this.path, this.id, this._store);

  @override
  final String path;

  @override
  final String id;

  final _InMemoryStore _store;

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([
    GetOptions? options,
  ]) async {
    if (_store.throwPermissionDeniedOnReadPaths.contains(path)) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Simulated read denial for $path.',
      );
    }
    final data = _store.docs[path];
    return _FakeSnap<Map<String, dynamic>>(
      id,
      data == null ? null : Map<String, dynamic>.from(data),
    );
  }

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) =>
      _FakeColRef('$path/$collectionPath', _store);
}

// ignore: subtype_of_sealed_class
class _FakeColRef extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  _FakeColRef(this.path, this._store);

  @override
  final String path;

  final _InMemoryStore _store;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? docId]) {
    final id = docId ?? _store.nextId();
    return _FakeDocRef('$path/$id', id, _store);
  }
}

class _InMemoryStore {
  final Map<String, Map<String, dynamic>> docs = {};
  final List<({String op, String path, Map<String, dynamic> data})> ops = [];
  int _seq = 0;
  String? throwPermissionDeniedIfUpdateHasKey;
  final Set<String> throwPermissionDeniedOnReadPaths = {};

  String nextId() => 'doc_${++_seq}_abcdef';
}

class _FakeTx extends Fake implements Transaction {
  _FakeTx(this._store);

  final _InMemoryStore _store;

  @override
  Future<DocumentSnapshot<T>> get<T extends Object?>(
    DocumentReference<T> documentReference,
  ) async {
    if (_store.throwPermissionDeniedOnReadPaths.contains(
      documentReference.path,
    )) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Simulated read denial for ${documentReference.path}.',
      );
    }
    final data = _store.docs[documentReference.path];
    return _FakeSnap<T>(
      documentReference.id,
      data == null ? null : Map<String, dynamic>.from(data) as T,
    );
  }

  @override
  Transaction set<T>(
    DocumentReference<T> documentReference,
    T data, [
    SetOptions? options,
  ]) {
    final map = Map<String, dynamic>.from(data as Map);
    _store.docs[documentReference.path] = map;
    _store.ops.add((op: 'set', path: documentReference.path, data: map));
    return this;
  }

  @override
  Transaction update(
    DocumentReference<Object?> documentReference,
    Map<Object, Object?> data,
  ) {
    final casted = data.map((k, v) => MapEntry(k.toString(), v));
    final forbiddenKey = _store.throwPermissionDeniedIfUpdateHasKey;
    if (forbiddenKey != null && casted.containsKey(forbiddenKey)) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Simulated rules rejection for $forbiddenKey.',
      );
    }
    final current = Map<String, dynamic>.from(
      _store.docs[documentReference.path] ?? {},
    );
    current.addAll(casted);
    _store.docs[documentReference.path] = current;
    _store.ops.add((op: 'update', path: documentReference.path, data: casted));
    return this;
  }

  @override
  Transaction delete(DocumentReference<Object?> documentReference) {
    _store.docs.remove(documentReference.path);
    _store.ops.add((op: 'delete', path: documentReference.path, data: {}));
    return this;
  }
}

class _FakeFirestore extends Fake implements FirebaseFirestore {
  final _InMemoryStore store = _InMemoryStore();

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) =>
      _FakeColRef(collectionPath, store);

  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) {
    final tx = _FakeTx(store);
    return transactionHandler(tx);
  }
}

void main() {
  group('ReportService.isValidTransition', () {
    // Satu-satunya transisi yang sah (current -> daftar next).
    const allowed = <ReportStatus, Set<ReportStatus>>{
      ReportStatus.reported: {
        ReportStatus.verified,
        ReportStatus.rejected,
        ReportStatus.cancelled,
      },
      ReportStatus.verified: {ReportStatus.assigned, ReportStatus.rejected},
      ReportStatus.assigned: {ReportStatus.inProgress},
      ReportStatus.inProgress: {ReportStatus.resolved},
      ReportStatus.resolved: {ReportStatus.inProgress},
      ReportStatus.rejected: {},
      ReportStatus.cancelled: {},
    };

    for (final current in ReportStatus.values) {
      for (final next in ReportStatus.values) {
        final expected = allowed[current]!.contains(next);
        test('${current.value} -> ${next.value} == $expected', () {
          expect(ReportService.isValidTransition(current, next), expected);
        });
      }
    }
  });

  group('ReportService.canReporterCancel', () {
    test(
      'hanya pelapor asli dapat batalkan tiket reported tanpa pendukung',
      () {
        expect(
          ReportService.canReporterCancel(
            status: ReportStatus.reported,
            reporterUid: 'pelapor-1',
            actorUid: 'pelapor-1',
            supporterUids: const ['pelapor-1'],
            upvotesCount: 1,
          ),
          isTrue,
        );
        expect(
          ReportService.canReporterCancel(
            status: ReportStatus.reported,
            reporterUid: 'pelapor-1',
            actorUid: 'pelapor-2',
            supporterUids: const ['pelapor-1', 'pelapor-2'],
            upvotesCount: 2,
          ),
          isFalse,
        );
        expect(
          ReportService.canReporterCancel(
            status: ReportStatus.verified,
            reporterUid: 'pelapor-1',
            actorUid: 'pelapor-1',
            supporterUids: const ['pelapor-1'],
            upvotesCount: 1,
          ),
          isFalse,
        );
        expect(
          ReportService.canReporterCancel(
            status: ReportStatus.reported,
            reporterUid: 'pelapor-1',
            actorUid: 'pelapor-1',
            supporterUids: const ['pelapor-1', 'pelapor-2'],
            upvotesCount: 2,
          ),
          isFalse,
        );
      },
    );
  });

  group('ReportService.cancelUnverifiedReport', () {
    test(
      'membatalkan, menghapus lock yang cocok, dan mencatat audit log',
      () async {
        final firestore = _FakeFirestore();
        final reportPath = 'reports/report-1';
        final lockPath =
            'active_tickets/${ReportService.activeTicketKey('loc-1', 'cat-1')}';
        firestore.store.docs[reportPath] = {
          'reporter_uid': 'pelapor-1',
          'reporter_name': 'Pelapor Satu',
          'location_id': 'loc-1',
          'category_id': 'cat-1',
          'status': 'reported',
          'supporter_uids': ['pelapor-1'],
          'upvotes_count': 1,
        };
        firestore.store.docs[lockPath] = {'report_id': 'report-1'};

        await ReportService(firestore: firestore).cancelUnverifiedReport(
          reportId: 'report-1',
          reporterUid: 'pelapor-1',
          reason: 'Salah memilih ruangan.',
        );

        expect(firestore.store.docs[reportPath]!['status'], 'cancelled');
        expect(firestore.store.docs[lockPath], isNull);
        final log = firestore.store.docs['reports/report-1/logs/doc_1_abcdef'];
        expect(log?['actor_uid'], 'pelapor-1');
        expect(log?['actor_role'], 'pelapor');
        expect(log?['status_lama'], 'reported');
        expect(log?['status_baru'], 'cancelled');
        expect(log?['catatan'], 'Salah memilih ruangan.');
      },
    );

    test('menolak pembatalan jika laporan sudah memiliki pendukung', () async {
      final firestore = _FakeFirestore();
      firestore.store.docs['reports/report-2'] = {
        'reporter_uid': 'pelapor-1',
        'location_id': 'loc-1',
        'category_id': 'cat-1',
        'status': 'reported',
        'supporter_uids': ['pelapor-1', 'pelapor-2'],
        'upvotes_count': 2,
      };

      await expectLater(
        ReportService(firestore: firestore).cancelUnverifiedReport(
          reportId: 'report-2',
          reporterUid: 'pelapor-1',
        ),
        throwsStateError,
      );
      expect(firestore.store.ops, isEmpty);
      expect(firestore.store.docs['reports/report-2']!['status'], 'reported');
    });
  });

  group('ReportService.canChangeStatus (tabel peran)', () {
    const actor = 'uid-teknisi-1';
    const other = 'uid-teknisi-2';

    bool can(UserRole role, ReportStatus next, {String? assigned = actor}) =>
        ReportService.canChangeStatus(
          role: role,
          actorUid: actor,
          newStatus: next,
          currentAssignedUid: assigned,
        );

    test('admin: hanya verified, rejected, assigned', () {
      expect(can(UserRole.admin, ReportStatus.verified), isTrue);
      expect(can(UserRole.admin, ReportStatus.rejected), isTrue);
      expect(can(UserRole.admin, ReportStatus.assigned), isTrue);
      expect(can(UserRole.admin, ReportStatus.inProgress), isFalse);
      expect(can(UserRole.admin, ReportStatus.resolved), isFalse);
      expect(can(UserRole.admin, ReportStatus.reported), isFalse);
    });

    test('teknisi: tidak boleh verified, rejected, assigned', () {
      expect(can(UserRole.teknisi, ReportStatus.verified), isFalse);
      expect(can(UserRole.teknisi, ReportStatus.rejected), isFalse);
      expect(can(UserRole.teknisi, ReportStatus.assigned), isFalse);
      expect(can(UserRole.teknisi, ReportStatus.reported), isFalse);
    });

    test('teknisi yang ditugaskan boleh in_progress dan resolved', () {
      expect(can(UserRole.teknisi, ReportStatus.inProgress), isTrue);
      expect(can(UserRole.teknisi, ReportStatus.resolved), isTrue);
    });

    test('teknisi lain (bukan yang ditugaskan) ditolak', () {
      expect(
        can(UserRole.teknisi, ReportStatus.inProgress, assigned: other),
        isFalse,
      );
      expect(
        can(UserRole.teknisi, ReportStatus.resolved, assigned: other),
        isFalse,
      );
    });

    test('tiket belum punya teknisi: in_progress/resolved ditolak', () {
      expect(
        can(UserRole.teknisi, ReportStatus.inProgress, assigned: null),
        isFalse,
      );
      expect(
        can(UserRole.teknisi, ReportStatus.resolved, assigned: ''),
        isFalse,
      );
    });

    test('admin tidak boleh in_progress/resolved walau UID-nya sama', () {
      expect(can(UserRole.admin, ReportStatus.inProgress), isFalse);
      expect(can(UserRole.admin, ReportStatus.resolved), isFalse);
    });

    test('pelapor ditolak untuk semua status', () {
      for (final s in ReportStatus.values) {
        expect(can(UserRole.pelapor, s), isFalse, reason: s.value);
      }
    });
  });

  group('ReportService.ticketNumberFor', () {
    test('format TKT-YYYYMMDD-XXXXXX dari 6 karakter pertama ID dokumen', () {
      expect(
        ReportService.ticketNumberFor(
          DateTime(2026, 11, 17),
          'AbCdEfGhIjKlMnOpQrSt',
        ),
        'TKT-20261117-AbCdEf',
      );
    });

    test('bulan dan hari satu digit diberi nol di depan', () {
      expect(
        ReportService.ticketNumberFor(DateTime(2026, 3, 5), 'abcdef123456'),
        'TKT-20260305-abcdef',
      );
    });

    test('cocok dengan pola yang didokumentasikan', () {
      final number = ReportService.ticketNumberFor(
        DateTime(2026, 12, 31),
        'Zy9Xw8Vu7Ts6Rq5Po4Nm',
      );
      expect(number, matches(RegExp(r'^TKT-\d{8}-[A-Za-z0-9]{6}$')));
    });

    test('ID yang lebih pendek dari 6 karakter tidak melempar error', () {
      expect(
        ReportService.ticketNumberFor(DateTime(2026, 1, 2), 'abc'),
        'TKT-20260102-abc',
      );
    });
  });

  group('ReportService.activeTicketKey', () {
    test('format {locationId}_{categoryId}', () {
      expect(
        ReportService.activeTicketKey('loc_r101', 'cat_ac'),
        'loc_r101_cat_ac',
      );
    });
  });

  group('ReportService transaksi (supporter_uids, confirmResolution, guard)', () {
    const pelapor = AppUser(
      uid: 'u_pelapor',
      nama: 'Aldi',
      identityNumber: '241402001',
      email: 'aldi@students.usu.ac.id',
      subRole: 'mahasiswa',
      role: UserRole.pelapor,
    );
    const pendukung = AppUser(
      uid: 'u_pendukung',
      nama: 'Bima',
      identityNumber: '241402002',
      email: 'bima@students.usu.ac.id',
      subRole: 'mahasiswa',
      role: UserRole.pelapor,
    );
    const lokasi = CampusLocation(
      id: 'loc_r101',
      kodeRuangan: 'QR-GDA-101',
      namaGedung: 'Gedung A',
      namaRuangan: 'R-101',
      lantai: 1,
    );
    const kategori = FacilityCategory(
      id: 'cat_ac',
      namaObjek: 'AC',
      prioritasDefault: 'tinggi',
      targetSlaJam: 6,
    );

    late _FakeFirestore db;
    late ReportService service;

    setUp(() {
      db = _FakeFirestore();
      db.store.docs['users/u_pelapor'] = pelapor.toMap();
      db.store.docs['users/u_pendukung'] = pendukung.toMap();
      db.store.docs['users/u_teknisi'] = const AppUser(
        uid: 'u_teknisi',
        nama: 'Teknisi',
        identityNumber: '199001012020011001',
        email: 'tek@usu.ac.id',
        subRole: 'teknisi',
        role: UserRole.teknisi,
      ).toMap();
      service = ReportService(firestore: db);
    });

    test(
      'submitReport mengisi prioritas_rank & supporter_uids dan merge menambah pendukung',
      () async {
        final res1 = await service.submitReport(
          reporter: pelapor,
          location: lokasi,
          category: kategori,
          deskripsi: 'AC mati total di ruangan',
          fotoSebelumUrl: 'photo:p1',
          aiSuggestedPriority: 'darurat',
        );
        expect(res1['merged'], isFalse);

        final reportPath = db.store.ops
            .firstWhere(
              (o) =>
                  o.path.startsWith('reports/') &&
                  !o.path.contains('/logs/') &&
                  !o.path.contains('/supporters/'),
            )
            .path;
        final created = db.store.docs[reportPath]!;
        expect(created['prioritas'], 'darurat');
        expect(created['prioritas_rank'], 1);
        expect(created['supporter_uids'], ['u_pelapor']);

        final res2 = await service.submitReport(
          reporter: pendukung,
          location: lokasi,
          category: kategori,
          deskripsi: 'AC juga mati tidak menyala',
          fotoSebelumUrl: 'photo:p2',
        );
        expect(res2['merged'], isTrue);
        expect(res2['already_supported'], isFalse);
        final mergeUpdate = db.store.ops.lastWhere(
          (o) => o.op == 'update' && o.path == reportPath,
        );
        expect(mergeUpdate.data.containsKey('supporter_uids'), isTrue);
        expect(mergeUpdate.data.containsKey('upvotes_count'), isTrue);
      },
    );

    test(
      'addSupport menambah dukungan atomik tanpa membuat tiket baru',
      () async {
        final created = await service.submitReport(
          reporter: pelapor,
          location: lokasi,
          category: kategori,
          deskripsi: 'AC mati dan ruangan terasa panas',
          fotoSebelumUrl: 'photo:p1',
        );
        final reportId = created['report_id'] as String;

        final result = await service.addSupport(
          reportId: reportId,
          reporter: pendukung,
        );

        expect(result['merged'], isTrue);
        expect(result['already_supported'], isFalse);
        expect(
          db
              .store
              .docs['reports/$reportId/supporters/${pendukung.uid}']?['user_uid'],
          pendukung.uid,
        );
        expect(
          db.store.ops.any(
            (operation) =>
                operation.op == 'update' &&
                operation.path == 'reports/$reportId' &&
                operation.data.containsKey('upvotes_count'),
          ),
          isTrue,
        );
        final repeat = await service.addSupport(
          reportId: reportId,
          reporter: pendukung,
        );
        expect(repeat['already_supported'], isTrue);
      },
    );

    test(
      'submitReport mengembalikan report_id di ketiga cabang (baru, gabung, sudah mendukung)',
      () async {
        final baru = await service.submitReport(
          reporter: pelapor,
          location: lokasi,
          category: kategori,
          deskripsi: 'AC mati sama sekali sejak pagi',
          fotoSebelumUrl: 'photo:p1',
        );
        final reportPath = db.store.ops
            .firstWhere(
              (o) =>
                  o.path.startsWith('reports/') &&
                  !o.path.contains('/logs/') &&
                  !o.path.contains('/supporters/'),
            )
            .path;
        final reportId = reportPath.split('/')[1];
        expect(baru['merged'], isFalse);
        expect(baru['report_id'], reportId);

        final gabung = await service.submitReport(
          reporter: pendukung,
          location: lokasi,
          category: kategori,
          deskripsi: 'AC juga mati di sisi depan',
          fotoSebelumUrl: 'photo:p2',
        );
        expect(gabung['merged'], isTrue);
        expect(gabung['already_supported'], isFalse);
        expect(gabung['report_id'], reportId);

        final ulang = await service.submitReport(
          reporter: pendukung,
          location: lokasi,
          category: kategori,
          deskripsi: 'AC masih mati belum diperbaiki',
          fotoSebelumUrl: 'photo:p3',
        );
        expect(ulang['merged'], isTrue);
        expect(ulang['already_supported'], isTrue);
        expect(ulang['report_id'], reportId);
      },
    );

    test(
      'submitReport menolak deskripsi < 15 karakter dan peran non-pelapor',
      () async {
        await expectLater(
          service.submitReport(
            reporter: pelapor,
            location: lokasi,
            category: kategori,
            deskripsi: 'Pendek',
            fotoSebelumUrl: 'photo:p1',
          ),
          throwsA(
            predicate((e) => e.toString().contains('422 Validasi Gagal')),
          ),
        );

        const adminUser = AppUser(
          uid: 'u_admin',
          nama: 'Admin',
          identityNumber: '198001012010011001',
          email: 'admin@usu.ac.id',
          subRole: 'admin',
          role: UserRole.admin,
        );
        await expectLater(
          service.submitReport(
            reporter: adminUser,
            location: lokasi,
            category: kategori,
            deskripsi: 'AC mati total di ruangan utama',
            fotoSebelumUrl: 'photo:p1',
          ),
          throwsA(predicate((e) => e.toString().contains('403 Forbidden'))),
        );
      },
    );

    test(
      'updateReportStatus menolak teknisi mengembalikan resolved -> in_progress',
      () async {
        db.store.docs['reports/rep1'] = {
          'reporter_uid': 'u_pelapor',
          'assigned_teknisi_uid': 'u_teknisi',
          'location_id': 'loc_r101',
          'category_id': 'cat_ac',
          'status': 'resolved',
          'confirmed_by_reporter': false,
        };

        await expectLater(
          service.updateReportStatus(
            reportId: 'rep1',
            actorUid: 'u_teknisi',
            newStatus: ReportStatus.inProgress,
            catatan: 'Coba buka ulang',
          ),
          throwsA(predicate((e) => e.toString().contains('403 Forbidden'))),
        );
      },
    );

    test(
      'confirmResolution terima: set confirmed_by_reporter dan tulis log',
      () async {
        db.store.docs['reports/rep1'] = {
          'reporter_uid': 'u_pelapor',
          'location_id': 'loc_r101',
          'category_id': 'cat_ac',
          'status': 'resolved',
          'confirmed_by_reporter': false,
        };

        await service.confirmResolution('rep1', 'u_pelapor', diterima: true);

        expect(db.store.docs['reports/rep1']!['confirmed_by_reporter'], isTrue);
        expect(db.store.docs['reports/rep1']!['status'], 'resolved');

        final logOp = db.store.ops.lastWhere(
          (o) => o.path.startsWith('reports/rep1/logs/'),
        );
        expect(logOp.data['actor_uid'], 'u_pelapor');
        expect(logOp.data['status_lama'], 'resolved');
        expect(logOp.data['status_baru'], 'resolved');
        expect((logOp.data['catatan'] as String).isNotEmpty, isTrue);
      },
    );

    test(
      'confirmResolution tolak: wajib catatan, kembalikan status ke in_progress, pulihkan lock, tulis log',
      () async {
        db.store.docs['reports/rep1'] = {
          'reporter_uid': 'u_pelapor',
          'location_id': 'loc_r101',
          'category_id': 'cat_ac',
          'status': 'resolved',
          'confirmed_by_reporter': false,
        };

        await expectLater(
          service.confirmResolution(
            'rep1',
            'u_pelapor',
            diterima: false,
            catatan: '   ',
          ),
          throwsA(
            predicate((e) => e.toString().contains('422 Validasi Gagal')),
          ),
        );

        await service.confirmResolution(
          'rep1',
          'u_pelapor',
          diterima: false,
          catatan: 'AC masih meneteskan air',
        );

        expect(db.store.docs['reports/rep1']!['status'], 'in_progress');
        expect(
          db.store.docs['reports/rep1']!['confirmed_by_reporter'],
          isFalse,
        );
        expect(
          db.store.docs['active_tickets/loc_r101_cat_ac']?['report_id'],
          'rep1',
        );

        final logOp = db.store.ops.lastWhere(
          (o) => o.path.startsWith('reports/rep1/logs/'),
        );
        expect(logOp.data['status_lama'], 'resolved');
        expect(logOp.data['status_baru'], 'in_progress');
        expect(logOp.data['catatan'], 'AC masih meneteskan air');
      },
    );

    test(
      'confirmResolution menolak aktor bukan pelapor asli dan status bukan resolved',
      () async {
        db.store.docs['reports/rep1'] = {
          'reporter_uid': 'u_pelapor',
          'location_id': 'loc_r101',
          'category_id': 'cat_ac',
          'status': 'resolved',
          'confirmed_by_reporter': false,
        };

        await expectLater(
          service.confirmResolution('rep1', 'u_pendukung', diterima: true),
          throwsA(predicate((e) => e.toString().contains('403 Forbidden'))),
        );

        db.store.docs['reports/rep1']!['status'] = 'in_progress';
        await expectLater(
          service.confirmResolution('rep1', 'u_pelapor', diterima: true),
          throwsA(
            predicate((e) => e.toString().contains('422 Transisi Ilegal')),
          ),
        );
      },
    );

    test(
      'updateReportStatus resolved menulis resolved_at dan fallback tanpa resolved_at saat permission-denied',
      () async {
        db.store.docs['reports/rep_res'] = {
          'reporter_uid': 'u_pelapor',
          'assigned_teknisi_uid': 'u_teknisi',
          'location_id': 'loc_r101',
          'category_id': 'cat_ac',
          'status': 'in_progress',
          'confirmed_by_reporter': false,
        };
        db.store.docs['active_tickets/loc_r101_cat_ac'] = {
          'report_id': 'rep_res',
        };

        await service.updateReportStatus(
          reportId: 'rep_res',
          actorUid: 'u_teknisi',
          newStatus: ReportStatus.resolved,
          catatan: 'Selesai diperbaiki.',
          fotoSesudahUrl: 'photo:after1',
        );

        expect(db.store.docs['reports/rep_res']!['status'], 'resolved');
        expect(
          db.store.docs['reports/rep_res']!['foto_sesudah_url'],
          'photo:after1',
        );
        expect(
          db.store.docs['reports/rep_res']!.containsKey('resolved_at'),
          isTrue,
        );
        expect(db.store.docs['active_tickets/loc_r101_cat_ac'], isNull);

        db.store.docs['reports/rep_res_legacy'] = {
          'reporter_uid': 'u_pelapor',
          'assigned_teknisi_uid': 'u_teknisi',
          'location_id': 'loc_r101',
          'category_id': 'cat_ac',
          'status': 'in_progress',
          'confirmed_by_reporter': false,
        };
        db.store.docs['active_tickets/loc_r101_cat_ac'] = {
          'report_id': 'rep_res_legacy',
        };
        db.store.throwPermissionDeniedIfUpdateHasKey = 'resolved_at';

        await service.updateReportStatus(
          reportId: 'rep_res_legacy',
          actorUid: 'u_teknisi',
          newStatus: ReportStatus.resolved,
          catatan: 'Selesai diperbaiki.',
          fotoSesudahUrl: 'photo:after2',
        );

        expect(db.store.docs['reports/rep_res_legacy']!['status'], 'resolved');
        expect(
          db.store.docs['reports/rep_res_legacy']!['foto_sesudah_url'],
          'photo:after2',
        );
        expect(
          db.store.docs['reports/rep_res_legacy']!.containsKey('resolved_at'),
          isFalse,
        );
        expect(db.store.docs['active_tickets/loc_r101_cat_ac'], isNull);
      },
    );

    test(
      'submitReport memakai nama dan sub_role terbaru dari Firestore serta menolak peran server non-pelapor',
      () async {
        db.store.docs['users/u_pelapor'] = {
          ...pelapor.toMap(),
          'nama': 'Aldi Nama Terbaru',
          'sub_role': 'dosen',
        };

        final created = await service.submitReport(
          reporter: pelapor,
          location: lokasi,
          category: kategori,
          deskripsi: 'AC mati di ruangan lab utama',
          fotoSebelumUrl: 'photo:fresh1',
        );
        final reportId = created['report_id'] as String;

        expect(
          db.store.docs['reports/$reportId']?['reporter_name'],
          'Aldi Nama Terbaru',
        );
        expect(db.store.docs['reports/$reportId']?['reporter_sub_role'], 'dosen');
        expect(
          db.store.docs['reports/$reportId/supporters/${pelapor.uid}']?['nama'],
          'Aldi Nama Terbaru',
        );
        final logOp = db.store.ops.lastWhere(
          (o) => o.path.startsWith('reports/$reportId/logs/'),
        );
        expect(logOp.data['actor_nama'], 'Aldi Nama Terbaru');

        db.store.docs['users/u_pelapor'] = {
          ...pelapor.toMap(),
          'role': 'teknisi',
          'sub_role': 'teknisi',
        };
        await expectLater(
          service.submitReport(
            reporter: pelapor,
            location: lokasi,
            category: kategori,
            deskripsi: 'Coba kirim setelah peran berubah di server',
            fotoSebelumUrl: 'photo:fresh2',
          ),
          throwsA(predicate((e) => e.toString().contains('403 Forbidden'))),
        );
      },
    );

    test(
      'stale lock active_tickets ke laporan permission-denied diabaikan pada getActiveReport & submitReport',
      () async {
        db.store.docs['reports/rep_old_resolved'] = {
          'reporter_uid': 'u_pelapor',
          'status': 'resolved',
        };
        db.store.docs['active_tickets/loc_r101_cat_ac'] = {
          'report_id': 'rep_old_resolved',
          'location_id': 'loc_r101',
          'category_id': 'cat_ac',
        };
        db.store.throwPermissionDeniedOnReadPaths.add(
          'reports/rep_old_resolved',
        );

        final repo = ReportRepository(firestore: db);
        final active = await repo.getActiveReport('loc_r101', 'cat_ac');
        expect(active, isNull);

        final created = await service.submitReport(
          reporter: pendukung,
          location: lokasi,
          category: kategori,
          deskripsi: 'AC mati kembali setelah perbaikan sebelumnya.',
          fotoSebelumUrl: 'photo:new_ticket',
        );
        expect(created['merged'], isFalse);
        expect(
          db.store.docs['active_tickets/loc_r101_cat_ac']?['report_id'],
          created['report_id'],
        );
      },
    );

    test(
      'confirmResolution tolak menimpa stale lock active_tickets saat read memicu permission-denied',
      () async {
        db.store.docs['reports/rep_reopen'] = {
          'reporter_uid': 'u_pelapor',
          'location_id': 'loc_r101',
          'category_id': 'cat_ac',
          'status': 'resolved',
          'confirmed_by_reporter': false,
        };
        db.store.docs['reports/rep_other_done'] = {
          'reporter_uid': 'u_pendukung',
          'status': 'resolved',
        };
        db.store.docs['active_tickets/loc_r101_cat_ac'] = {
          'report_id': 'rep_other_done',
          'location_id': 'loc_r101',
          'category_id': 'cat_ac',
        };
        db.store.throwPermissionDeniedOnReadPaths.add('reports/rep_other_done');

        await service.confirmResolution(
          'rep_reopen',
          'u_pelapor',
          diterima: false,
          catatan: 'Masih belum dingin setelah diperbaiki',
        );

        expect(db.store.docs['reports/rep_reopen']?['status'], 'in_progress');
        expect(
          db.store.docs['active_tickets/loc_r101_cat_ac']?['report_id'],
          'rep_reopen',
        );
      },
    );

    test(
      'updateReportStatus dan confirmResolution menolak catatan lebih dari 500 karakter',
      () async {
        db.store.docs['reports/rep_len'] = {
          'reporter_uid': 'u_pelapor',
          'location_id': 'loc_r101',
          'category_id': 'cat_ac',
          'status': 'reported',
          'confirmed_by_reporter': false,
        };
        db.store.docs['users/u_admin'] = const AppUser(
          uid: 'u_admin',
          nama: 'Admin',
          identityNumber: '198001012010011001',
          email: 'admin@usu.ac.id',
          subRole: 'admin',
          role: UserRole.admin,
        ).toMap();

        final terlaluPanjang = 'a' * 501;
        await expectLater(
          service.updateReportStatus(
            reportId: 'rep_len',
            actorUid: 'u_admin',
            newStatus: ReportStatus.rejected,
            catatan: terlaluPanjang,
          ),
          throwsA(
            predicate((e) => e.toString().contains('422 Validasi Gagal')),
          ),
        );

        db.store.docs['reports/rep_len']!['status'] = 'resolved';
        await expectLater(
          service.confirmResolution(
            'rep_len',
            'u_pelapor',
            diterima: false,
            catatan: terlaluPanjang,
          ),
          throwsA(
            predicate((e) => e.toString().contains('422 Validasi Gagal')),
          ),
        );
      },
    );

    test(
      'addSupport mengembalikan already_supported=true bila UID ada di supporter_uids meski subdokumen belum ada',
      () async {
        db.store.docs['reports/rep_legacy_sup'] = {
          'ticket_number': 'TKT-LEGACY-01',
          'reporter_uid': 'u_pelapor',
          'status': 'reported',
          'upvotes_count': 2,
          'supporter_uids': ['u_pelapor', 'u_pendukung'],
        };

        final res = await service.addSupport(
          reportId: 'rep_legacy_sup',
          reporter: pendukung,
        );

        expect(res['merged'], isTrue);
        expect(res['already_supported'], isTrue);
        expect(db.store.docs['reports/rep_legacy_sup']?['upvotes_count'], 2);
      },
    );

    test(
      'submitReport mempertahankan nama mentah server agar cocok dengan firestore.rules',
      () async {
        db.store.docs['users/u_pelapor'] = {
          ...pelapor.toMap(),
          'nama': 'Aldi Spasi ',
        };

        final created = await service.submitReport(
          reporter: pelapor,
          location: lokasi,
          category: kategori,
          deskripsi: 'AC berisik keras di ruang kelas utama',
          fotoSebelumUrl: 'photo:raw_name',
        );
        final reportId = created['report_id'] as String;
        expect(
          db.store.docs['reports/$reportId']?['reporter_name'],
          'Aldi Spasi ',
        );
      },
    );
  });
}
