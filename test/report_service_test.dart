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
      ReportStatus.assigned: {ReportStatus.inProgress, ReportStatus.assigned},
      ReportStatus.inProgress: {ReportStatus.resolved, ReportStatus.assigned},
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
        firestore.store.docs['users/pelapor-1'] = {
          'nama': 'Pelapor Satu',
          'email': 'p1@students.usu.ac.id',
          'sub_role': 'mahasiswa',
          'role': 'pelapor',
        };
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
      firestore.store.docs['users/pelapor-1'] = {
        'nama': 'Pelapor Satu',
        'email': 'p1@students.usu.ac.id',
        'sub_role': 'mahasiswa',
        'role': 'pelapor',
      };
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

    test(
      'menolak pembatalan jika akun pelapor tidak ada, terhapus, atau bukan pelapor',
      () async {
        final firestore = _FakeFirestore();
        firestore.store.docs['reports/report-3'] = {
          'reporter_uid': 'pelapor-x',
          'location_id': 'loc-1',
          'category_id': 'cat-1',
          'status': 'reported',
          'supporter_uids': ['pelapor-x'],
          'upvotes_count': 1,
        };

        // Dokumen user tidak ada.
        await expectLater(
          ReportService(firestore: firestore).cancelUnverifiedReport(
            reportId: 'report-3',
            reporterUid: 'pelapor-x',
          ),
          throwsStateError,
        );

        // Akun ditandai deleted=true.
        firestore.store.docs['users/pelapor-x'] = {
          'nama': 'Pelapor X',
          'role': 'pelapor',
          'deleted': true,
        };
        await expectLater(
          ReportService(firestore: firestore).cancelUnverifiedReport(
            reportId: 'report-3',
            reporterUid: 'pelapor-x',
          ),
          throwsStateError,
        );

        // Akun bukan peran pelapor.
        firestore.store.docs['users/pelapor-x'] = {
          'nama': 'Teknisi X',
          'role': 'teknisi',
        };
        await expectLater(
          ReportService(firestore: firestore).cancelUnverifiedReport(
            reportId: 'report-3',
            reporterUid: 'pelapor-x',
          ),
          throwsStateError,
        );
        expect(firestore.store.docs['reports/report-3']!['status'], 'reported');
      },
    );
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
          db.store.docs['reports/$reportId']?.containsKey('reporter_name'),
          isFalse,
        );
        expect(
          db.store.docs['reports/$reportId']?['reporter_sub_role'],
          'dosen',
        );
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
          db.store.docs['reports/$reportId']?.containsKey('reporter_name'),
          isFalse,
        );
        expect(
          db.store.docs['reports/$reportId/supporters/${pelapor.uid}']?['nama'],
          'Aldi Spasi ',
        );
        final logOp = db.store.ops.lastWhere(
          (o) => o.path.startsWith('reports/$reportId/logs/'),
        );
        expect(logOp.data['actor_nama'], 'Aldi Spasi ');
      },
    );

    test(
      'updateReportStatus dan cancelUnverifiedReport aman saat field Firestore bertipe non-standar',
      () async {
        db.store.docs['users/u_teknisi_str'] = const AppUser(
          uid: 'u_teknisi_str',
          nama: 'Teknisi Uji',
          identityNumber: '198501012010011002',
          email: 'tek@usu.ac.id',
          subRole: 'teknisi',
          role: UserRole.teknisi,
        ).toMap();
        db.store.docs['reports/rep_non_string'] = {
          'reporter_uid': 'u_pelapor',
          'location_id': 'loc_r101',
          'category_id': 'cat_ac',
          'status': 'assigned',
          'assigned_teknisi_uid': 12345,
          'confirmed_by_reporter': false,
        };

        await expectLater(
          service.updateReportStatus(
            reportId: 'rep_non_string',
            actorUid: 'u_teknisi_str',
            newStatus: ReportStatus.inProgress,
            catatan: 'Mulai kerja',
          ),
          throwsA(predicate((e) => e.toString().contains('403 Forbidden'))),
        );

        db.store.docs['reports/rep_str_upvote'] = {
          'reporter_uid': 'u_pelapor',
          'location_id': 'loc_r101',
          'category_id': 'cat_ac',
          'status': 'reported',
          'upvotes_count': '1',
          'supporter_uids': ['u_pelapor'],
        };
        await service.cancelUnverifiedReport(
          reportId: 'rep_str_upvote',
          reporterUid: 'u_pelapor',
          reason: 'Salah ruang',
        );
        expect(db.store.docs['reports/rep_str_upvote']?['status'], 'cancelled');
      },
    );

    test(
      'updateReportStatus menolak transisi status ilegal dan status korup',
      () async {
        db.store.docs['users/u_admin'] = const AppUser(
          uid: 'u_admin',
          nama: 'Admin',
          identityNumber: '198001012010011001',
          email: 'admin@usu.ac.id',
          subRole: 'admin',
          role: UserRole.admin,
        ).toMap();
        db.store.docs['reports/rep_trans'] = {
          'reporter_uid': 'u_pelapor',
          'assigned_teknisi_uid': 'u_teknisi',
          'location_id': 'loc_r101',
          'category_id': 'cat_ac',
          'status': 'reported',
          'foto_sebelum_url': 'photo:before_1',
          'confirmed_by_reporter': false,
        };

        // reported -> assigned (loncat verified)
        await expectLater(
          service.updateReportStatus(
            reportId: 'rep_trans',
            actorUid: 'u_admin',
            newStatus: ReportStatus.assigned,
            catatan: 'Langsung tugaskan',
            assignedTeknisiUid: 'u_teknisi',
          ),
          throwsA(
            predicate((e) => e.toString().contains('422 Transisi Ilegal')),
          ),
        );

        // reported -> resolved (loncat)
        await expectLater(
          service.updateReportStatus(
            reportId: 'rep_trans',
            actorUid: 'u_teknisi',
            newStatus: ReportStatus.resolved,
            catatan: 'Tutup langsung',
            fotoSesudahUrl: 'photo:after_1',
          ),
          throwsA(
            predicate((e) => e.toString().contains('422 Transisi Ilegal')),
          ),
        );

        // verified -> in_progress (loncat assigned)
        db.store.docs['reports/rep_trans']!['status'] = 'verified';
        await expectLater(
          service.updateReportStatus(
            reportId: 'rep_trans',
            actorUid: 'u_teknisi',
            newStatus: ReportStatus.inProgress,
            catatan: 'Mulai sebelum assign',
          ),
          throwsA(
            predicate((e) => e.toString().contains('422 Transisi Ilegal')),
          ),
        );

        // verified -> resolved
        await expectLater(
          service.updateReportStatus(
            reportId: 'rep_trans',
            actorUid: 'u_teknisi',
            newStatus: ReportStatus.resolved,
            catatan: 'Selesai sebelum assign',
            fotoSesudahUrl: 'photo:after_1',
          ),
          throwsA(
            predicate((e) => e.toString().contains('422 Transisi Ilegal')),
          ),
        );

        // assigned -> resolved (loncat in_progress)
        db.store.docs['reports/rep_trans']!['status'] = 'assigned';
        await expectLater(
          service.updateReportStatus(
            reportId: 'rep_trans',
            actorUid: 'u_teknisi',
            newStatus: ReportStatus.resolved,
            catatan: 'Langsung resolved',
            fotoSesudahUrl: 'photo:after_1',
          ),
          throwsA(
            predicate((e) => e.toString().contains('422 Transisi Ilegal')),
          ),
        );

        // rejected -> verified
        db.store.docs['reports/rep_trans']!['status'] = 'rejected';
        await expectLater(
          service.updateReportStatus(
            reportId: 'rep_trans',
            actorUid: 'u_admin',
            newStatus: ReportStatus.verified,
            catatan: 'Buka lagi',
          ),
          throwsA(
            predicate((e) => e.toString().contains('422 Transisi Ilegal')),
          ),
        );

        // cancelled -> verified
        db.store.docs['reports/rep_trans']!['status'] = 'cancelled';
        await expectLater(
          service.updateReportStatus(
            reportId: 'rep_trans',
            actorUid: 'u_admin',
            newStatus: ReportStatus.verified,
            catatan: 'Buka batal',
          ),
          throwsA(
            predicate((e) => e.toString().contains('422 Transisi Ilegal')),
          ),
        );

        // Status korup di Firestore
        db.store.docs['reports/rep_trans']!['status'] = 'invalid_status';
        await expectLater(
          service.updateReportStatus(
            reportId: 'rep_trans',
            actorUid: 'u_admin',
            newStatus: ReportStatus.verified,
            catatan: 'Coba verifikasi',
          ),
          throwsA(
            predicate((e) => e.toString().contains('422 Transisi Ilegal')),
          ),
        );
      },
    );

    test(
      'updateReportStatus mewajibkan foto bukti valid saat resolved dan menolak foto pada status lain',
      () async {
        db.store.docs['users/u_admin'] = const AppUser(
          uid: 'u_admin',
          nama: 'Admin',
          identityNumber: '198001012010011001',
          email: 'admin@usu.ac.id',
          subRole: 'admin',
          role: UserRole.admin,
        ).toMap();
        db.store.docs['reports/rep_photo_guard'] = {
          'reporter_uid': 'u_pelapor',
          'assigned_teknisi_uid': 'u_teknisi',
          'location_id': 'loc_r101',
          'category_id': 'cat_ac',
          'status': 'in_progress',
          'foto_sebelum_url': 'photo:before_same',
          'confirmed_by_reporter': false,
        };

        for (final badPhoto in <String?>[
          null,
          '',
          '   ',
          'not-a-valid-ref',
          'photo:spasi tidak boleh',
          'photo:before_same',
        ]) {
          await expectLater(
            service.updateReportStatus(
              reportId: 'rep_photo_guard',
              actorUid: 'u_teknisi',
              newStatus: ReportStatus.resolved,
              catatan: 'Selesai',
              fotoSesudahUrl: badPhoto,
            ),
            throwsA(
              predicate((e) => e.toString().contains('422 Validasi Gagal')),
            ),
            reason: 'Seharusnya menolak fotoSesudahUrl=$badPhoto',
          );
        }

        // Menolak melampirkan fotoSesudahUrl saat status bukan resolved.
        db.store.docs['reports/rep_photo_guard']!['status'] = 'assigned';
        await expectLater(
          service.updateReportStatus(
            reportId: 'rep_photo_guard',
            actorUid: 'u_teknisi',
            newStatus: ReportStatus.inProgress,
            catatan: 'Mulai',
            fotoSesudahUrl: 'photo:after_early',
          ),
          throwsA(
            predicate((e) => e.toString().contains('422 Validasi Gagal')),
          ),
        );
      },
    );

    test(
      'audit trail mencatat seluruh siklus hidup termasuk penolakan dan konfirmasi pelapor',
      () async {
        db.store.docs['users/u_admin'] = const AppUser(
          uid: 'u_admin',
          nama: 'Admin Kampus',
          identityNumber: '198001012010011001',
          email: 'admin@usu.ac.id',
          subRole: 'admin',
          role: UserRole.admin,
        ).toMap();

        final created = await service.submitReport(
          reporter: pelapor,
          location: lokasi,
          category: kategori,
          deskripsi: 'AC ruang kuliah mengeluarkan air terus-menerus.',
          fotoSebelumUrl: 'photo:before_cycle',
        );
        final reportId = created['report_id'] as String;

        await service.updateReportStatus(
          reportId: reportId,
          actorUid: 'u_admin',
          newStatus: ReportStatus.verified,
          catatan: 'Laporan terverifikasi.',
        );
        await service.updateReportStatus(
          reportId: reportId,
          actorUid: 'u_admin',
          newStatus: ReportStatus.assigned,
          catatan: 'Tugaskan teknisi.',
          assignedTeknisiUid: 'u_teknisi',
        );
        await service.updateReportStatus(
          reportId: reportId,
          actorUid: 'u_teknisi',
          newStatus: ReportStatus.inProgress,
          catatan: 'Sedang diperbaiki.',
        );
        await service.updateReportStatus(
          reportId: reportId,
          actorUid: 'u_teknisi',
          newStatus: ReportStatus.resolved,
          catatan: 'Pipa pembuangan dibersihkan.',
          fotoSesudahUrl: 'photo:after_cycle_1',
        );
        await service.confirmResolution(
          reportId,
          pelapor.uid,
          diterima: false,
          catatan: 'Masih menetes saat AC menyala.',
        );
        await service.updateReportStatus(
          reportId: reportId,
          actorUid: 'u_teknisi',
          newStatus: ReportStatus.resolved,
          catatan: 'Pipa diganti baru.',
          fotoSesudahUrl: 'photo:after_cycle_2',
        );
        await service.confirmResolution(
          reportId,
          pelapor.uid,
          diterima: true,
          catatan: 'Sudah kering dan dingin.',
        );

        final logOps = db.store.ops
            .where((o) => o.path.startsWith('reports/$reportId/logs/'))
            .map((o) => (o.data['status_lama'], o.data['status_baru']))
            .toList();
        expect(logOps, [
          (null, 'reported'),
          ('reported', 'verified'),
          ('verified', 'assigned'),
          ('assigned', 'in_progress'),
          ('in_progress', 'resolved'),
          ('resolved', 'in_progress'),
          ('in_progress', 'resolved'),
          ('resolved', 'resolved'),
        ]);
      },
    );

    test(
      'menolak akun tidak ditemukan atau deleted=true pada seluruh mutasi tiket',
      () async {
        db.store.docs['users/u_admin'] = const AppUser(
          uid: 'u_admin',
          nama: 'Admin',
          identityNumber: '198001012010011001',
          email: 'admin@usu.ac.id',
          subRole: 'admin',
          role: UserRole.admin,
        ).toMap();
        db.store.docs['users/u_pelapor_del'] = {
          ...pelapor.toMap(),
          'deleted': true,
        };
        const deletedPelapor = AppUser(
          uid: 'u_pelapor_del',
          nama: 'Terhapus',
          identityNumber: '241402099',
          email: 'del@students.usu.ac.id',
          subRole: 'mahasiswa',
          role: UserRole.pelapor,
        );

        await expectLater(
          service.submitReport(
            reporter: deletedPelapor,
            location: lokasi,
            category: kategori,
            deskripsi: 'AC mati di ruang kelas lantai 1',
            fotoSebelumUrl: 'photo:p1',
          ),
          throwsA(predicate((e) => e.toString().contains('403 Forbidden'))),
        );

        db.store.docs['reports/rep_del_actor'] = {
          'reporter_uid': 'u_pelapor_del',
          'assigned_teknisi_uid': 'u_teknisi_del',
          'location_id': 'loc_r101',
          'category_id': 'cat_ac',
          'status': 'verified',
          'upvotes_count': 1,
          'supporter_uids': ['u_pelapor_del'],
          'confirmed_by_reporter': false,
        };

        await expectLater(
          service.addSupport(
            reportId: 'rep_del_actor',
            reporter: deletedPelapor,
          ),
          throwsStateError,
        );

        db.store.docs['users/u_teknisi_del'] = {
          'nama': 'Teknisi Terhapus',
          'email': 'tekdel@usu.ac.id',
          'sub_role': 'teknisi',
          'role': 'teknisi',
          'deleted': true,
        };
        await expectLater(
          service.updateReportStatus(
            reportId: 'rep_del_actor',
            actorUid: 'u_admin',
            newStatus: ReportStatus.assigned,
            catatan: 'Assign ke teknisi terhapus',
            assignedTeknisiUid: 'u_teknisi_del',
          ),
          throwsA(
            predicate((e) => e.toString().contains('422 Validasi Gagal')),
          ),
        );

        db.store.docs['reports/rep_del_actor']!['status'] = 'in_progress';
        await expectLater(
          service.updateReportStatus(
            reportId: 'rep_del_actor',
            actorUid: 'u_teknisi_del',
            newStatus: ReportStatus.resolved,
            catatan: 'Selesai',
            fotoSesudahUrl: 'photo:after_x',
          ),
          throwsA(predicate((e) => e.toString().contains('403 Forbidden'))),
        );

        db.store.docs['reports/rep_del_actor']!['status'] = 'resolved';
        await expectLater(
          service.confirmResolution(
            'rep_del_actor',
            'u_pelapor_del',
            diterima: true,
          ),
          throwsA(predicate((e) => e.toString().contains('403 Forbidden'))),
        );
      },
    );

    test(
      'admin dapat memindahkan teknisi pada status assigned dan in_progress beserta audit log',
      () async {
        db.store.docs['users/u_admin'] = const AppUser(
          uid: 'u_admin',
          nama: 'Admin Kampus',
          identityNumber: '198001012010011001',
          email: 'admin@usu.ac.id',
          subRole: 'admin',
          role: UserRole.admin,
        ).toMap();
        db.store.docs['users/u_teknisi'] = const AppUser(
          uid: 'u_teknisi',
          nama: 'Teknisi A',
          identityNumber: '199001012020011001',
          email: 'teka@usu.ac.id',
          subRole: 'teknisi',
          role: UserRole.teknisi,
        ).toMap();
        db.store.docs['users/u_teknisi_2'] = const AppUser(
          uid: 'u_teknisi_2',
          nama: 'Teknisi B',
          identityNumber: '199001012020011002',
          email: 'tekb@usu.ac.id',
          subRole: 'teknisi',
          role: UserRole.teknisi,
        ).toMap();
        db.store.docs['reports/rep_reassign'] = {
          'reporter_uid': 'u_pelapor',
          'location_id': 'loc_r101',
          'category_id': 'cat_ac',
          'status': 'assigned',
          'assigned_teknisi_uid': 'u_teknisi',
          'assigned_teknisi_nama': 'Teknisi A',
          'foto_sebelum_url': 'photo:before_1',
          'confirmed_by_reporter': false,
        };

        await service.updateReportStatus(
          reportId: 'rep_reassign',
          actorUid: 'u_admin',
          newStatus: ReportStatus.assigned,
          catatan: 'Teknisi A berhalangan',
          assignedTeknisiUid: 'u_teknisi_2',
        );

        final afterAssigned = db.store.docs['reports/rep_reassign']!;
        expect(afterAssigned['status'], 'assigned');
        expect(afterAssigned['assigned_teknisi_uid'], 'u_teknisi_2');
        expect(afterAssigned['assigned_teknisi_nama'], 'Teknisi B');

        final log1 = db.store.ops.lastWhere(
          (o) => o.path.startsWith('reports/rep_reassign/logs/'),
        );
        expect(log1.data['status_lama'], 'assigned');
        expect(log1.data['status_baru'], 'assigned');
        expect(
          log1.data['catatan'],
          'Teknisi dipindahkan dari Teknisi A ke Teknisi B · Teknisi A berhalangan',
        );

        // Kembalikan dari in_progress -> assigned ke Teknisi A tanpa catatan tambahan.
        db.store.docs['reports/rep_reassign']!['status'] = 'in_progress';
        await service.updateReportStatus(
          reportId: 'rep_reassign',
          actorUid: 'u_admin',
          newStatus: ReportStatus.assigned,
          catatan: '',
          assignedTeknisiUid: 'u_teknisi',
        );

        final afterInProgress = db.store.docs['reports/rep_reassign']!;
        expect(afterInProgress['status'], 'assigned');
        expect(afterInProgress['assigned_teknisi_uid'], 'u_teknisi');
        expect(afterInProgress['assigned_teknisi_nama'], 'Teknisi A');

        final log2 = db.store.ops.lastWhere(
          (o) => o.path.startsWith('reports/rep_reassign/logs/'),
        );
        expect(log2.data['status_lama'], 'in_progress');
        expect(log2.data['status_baru'], 'assigned');
        expect(
          log2.data['catatan'],
          'Teknisi dipindahkan dari Teknisi B ke Teknisi A',
        );
      },
    );

    test(
      'pemindahan teknisi menolak teknisi sama, non-admin, dan status resolved',
      () async {
        db.store.docs['users/u_admin'] = const AppUser(
          uid: 'u_admin',
          nama: 'Admin Kampus',
          identityNumber: '198001012010011001',
          email: 'admin@usu.ac.id',
          subRole: 'admin',
          role: UserRole.admin,
        ).toMap();
        db.store.docs['users/u_teknisi_2'] = const AppUser(
          uid: 'u_teknisi_2',
          nama: 'Teknisi B',
          identityNumber: '199001012020011002',
          email: 'tekb@usu.ac.id',
          subRole: 'teknisi',
          role: UserRole.teknisi,
        ).toMap();
        db.store.docs['reports/rep_guard'] = {
          'reporter_uid': 'u_pelapor',
          'location_id': 'loc_r101',
          'category_id': 'cat_ac',
          'status': 'assigned',
          'assigned_teknisi_uid': 'u_teknisi',
          'assigned_teknisi_nama': 'Teknisi A',
          'foto_sebelum_url': 'photo:before_1',
          'confirmed_by_reporter': false,
        };

        await expectLater(
          service.updateReportStatus(
            reportId: 'rep_guard',
            actorUid: 'u_admin',
            newStatus: ReportStatus.assigned,
            catatan: 'Sama',
            assignedTeknisiUid: 'u_teknisi',
          ),
          throwsA(
            predicate((e) => e.toString().contains('422 Validasi Gagal')),
          ),
        );

        await expectLater(
          service.updateReportStatus(
            reportId: 'rep_guard',
            actorUid: 'u_teknisi',
            newStatus: ReportStatus.assigned,
            catatan: 'Teknisi pindah sendiri',
            assignedTeknisiUid: 'u_teknisi_2',
          ),
          throwsA(predicate((e) => e.toString().contains('403 Forbidden'))),
        );

        await expectLater(
          service.updateReportStatus(
            reportId: 'rep_guard',
            actorUid: 'u_pelapor',
            newStatus: ReportStatus.assigned,
            catatan: 'Pelapor pindah',
            assignedTeknisiUid: 'u_teknisi_2',
          ),
          throwsA(predicate((e) => e.toString().contains('403 Forbidden'))),
        );

        db.store.docs['reports/rep_guard']!['status'] = 'resolved';
        await expectLater(
          service.updateReportStatus(
            reportId: 'rep_guard',
            actorUid: 'u_admin',
            newStatus: ReportStatus.assigned,
            catatan: 'Sudah selesai',
            assignedTeknisiUid: 'u_teknisi_2',
          ),
          throwsA(
            predicate((e) => e.toString().contains('422 Transisi Ilegal')),
          ),
        );
      },
    );
  });

  group('ReportRepository.submitReportFeedback', () {
    test(
      'hanya mengizinkan rating 1-5 setelah pelapor asli mengonfirmasi penyelesaian',
      () async {
        final db = _FakeFirestore();
        final repo = ReportRepository(firestore: db);
        db.store.docs['reports/rep_fb'] = {
          'reporter_uid': 'u_pelapor',
          'status': 'in_progress',
          'confirmed_by_reporter': false,
        };

        // Rating di luar 1..5 atau komentar > 500 karakter ditolak.
        for (final invalidRating in [0, -1, 6]) {
          await expectLater(
            repo.submitReportFeedback(
              reportId: 'rep_fb',
              reporterUid: 'u_pelapor',
              rating: invalidRating,
            ),
            throwsArgumentError,
          );
        }
        await expectLater(
          repo.submitReportFeedback(
            reportId: 'rep_fb',
            reporterUid: 'u_pelapor',
            rating: 5,
            comment: 'a' * 501,
          ),
          throwsArgumentError,
        );

        // Status belum resolved -> ditolak.
        await expectLater(
          repo.submitReportFeedback(
            reportId: 'rep_fb',
            reporterUid: 'u_pelapor',
            rating: 5,
          ),
          throwsStateError,
        );

        // Status resolved tetapi belum dikonfirmasi -> ditolak.
        db.store.docs['reports/rep_fb']!['status'] = 'resolved';
        await expectLater(
          repo.submitReportFeedback(
            reportId: 'rep_fb',
            reporterUid: 'u_pelapor',
            rating: 5,
          ),
          throwsStateError,
        );

        // Setelah dikonfirmasi, bukan pelapor asli tetap ditolak.
        db.store.docs['reports/rep_fb']!['confirmed_by_reporter'] = true;
        await expectLater(
          repo.submitReportFeedback(
            reportId: 'rep_fb',
            reporterUid: 'u_pendukung',
            rating: 5,
          ),
          throwsStateError,
        );

        // Pelapor asli sukses mengirim rating 1..5, lalu pengiriman kedua ditolak.
        await repo.submitReportFeedback(
          reportId: 'rep_fb',
          reporterUid: 'u_pelapor',
          rating: 5,
          comment: 'Sangat cepat dan rapi.',
        );
        expect(
          db.store.docs['reports/rep_fb/feedback/u_pelapor']?['rating'],
          5,
        );
        expect(
          db.store.docs['reports/rep_fb/feedback/u_pelapor']?['comment'],
          'Sangat cepat dan rapi.',
        );
        await expectLater(
          repo.submitReportFeedback(
            reportId: 'rep_fb',
            reporterUid: 'u_pelapor',
            rating: 4,
          ),
          throwsStateError,
        );
      },
    );
  });

  group('ReportRepository.getReporterName', () {
    test(
      'menggunakan reporterName legacy tanpa membaca Firestore, lalu fallback ke supporters dan users',
      () async {
        final db = _FakeFirestore();
        final repo = ReportRepository(firestore: db);

        final legacyReport = Report(
          id: 'rep_legacy',
          ticketNumber: 'TKT-LEGACY',
          reporterUid: 'u_legacy',
          reporterName: 'Nama Legacy',
          reporterSubRole: 'mahasiswa',
          locationId: 'loc_1',
          kodeRuangan: 'QR-1',
          namaGedung: 'Gedung A',
          namaRuangan: '101',
          categoryId: 'cat_1',
          namaObjek: 'AC',
          prioritas: 'sedang',
          prioritasRank: 3,
          targetSlaJam: 12,
          deskripsi: 'AC rusak.',
          fotoSebelumUrl: 'photo:p1',
          status: ReportStatus.reported,
          upvotesCount: 1,
          supporterUids: const ['u_legacy'],
          confirmedByReporter: false,
        );
        db.store.throwPermissionDeniedOnReadPaths.addAll([
          'reports/rep_legacy/supporters/u_legacy',
          'users/u_legacy',
        ]);
        expect(await repo.getReporterName(legacyReport), 'Nama Legacy');

        // Dokumen baru tanpa reporter_name membaca nama dari supporters/{uid} + cache.
        db.store.docs['reports/rep_new/supporters/u_new'] = {
          'user_uid': 'u_new',
          'nama': 'Pelapor Supporter',
        };
        final newReport = Report(
          id: 'rep_new',
          ticketNumber: 'TKT-NEW',
          reporterUid: 'u_new',
          reporterSubRole: 'dosen',
          locationId: 'loc_1',
          kodeRuangan: 'QR-1',
          namaGedung: 'Gedung A',
          namaRuangan: '101',
          categoryId: 'cat_1',
          namaObjek: 'AC',
          prioritas: 'sedang',
          prioritasRank: 3,
          targetSlaJam: 12,
          deskripsi: 'AC rusak.',
          fotoSebelumUrl: 'photo:p2',
          status: ReportStatus.reported,
          upvotesCount: 1,
          supporterUids: const ['u_new'],
          confirmedByReporter: false,
        );
        expect(await repo.getReporterName(newReport), 'Pelapor Supporter');
        db.store.docs.remove('reports/rep_new/supporters/u_new');
        expect(await repo.getReporterName(newReport), 'Pelapor Supporter');

        // Jika supporters tidak tersedia, fallback membaca users/{uid}.
        db.store.docs['users/u_fallback'] = {'nama': 'Pelapor Users'};
        final fallbackReport = Report(
          id: 'rep_fb_user',
          ticketNumber: 'TKT-FB',
          reporterUid: 'u_fallback',
          reporterSubRole: 'staf',
          locationId: 'loc_1',
          kodeRuangan: 'QR-1',
          namaGedung: 'Gedung A',
          namaRuangan: '101',
          categoryId: 'cat_1',
          namaObjek: 'AC',
          prioritas: 'sedang',
          prioritasRank: 3,
          targetSlaJam: 12,
          deskripsi: 'AC rusak.',
          fotoSebelumUrl: 'photo:p3',
          status: ReportStatus.reported,
          upvotesCount: 1,
          supporterUids: const ['u_fallback'],
          confirmedByReporter: false,
        );
        expect(await repo.getReporterName(fallbackReport), 'Pelapor Users');

        // Mengembalikan null jika id/uid kosong atau tidak ditemukan di keduanya.
        final missingReport = Report(
          id: 'rep_missing',
          ticketNumber: 'TKT-MISS',
          reporterUid: 'u_missing',
          reporterSubRole: 'mahasiswa',
          locationId: 'loc_1',
          kodeRuangan: 'QR-1',
          namaGedung: 'Gedung A',
          namaRuangan: '101',
          categoryId: 'cat_1',
          namaObjek: 'AC',
          prioritas: 'sedang',
          prioritasRank: 3,
          targetSlaJam: 12,
          deskripsi: 'AC rusak.',
          fotoSebelumUrl: 'photo:p4',
          status: ReportStatus.reported,
          upvotesCount: 1,
          supporterUids: const ['u_missing'],
          confirmedByReporter: false,
        );
        expect(await repo.getReporterName(missingReport), isNull);
      },
    );
  });
}
