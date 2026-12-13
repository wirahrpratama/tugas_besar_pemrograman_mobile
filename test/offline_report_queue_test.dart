import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sifasilitas/models/report_models.dart';
import 'package:sifasilitas/services/offline_report_queue.dart';
import 'package:sifasilitas/services/photo_store.dart';
import 'package:sifasilitas/services/report_service.dart';

class _FakePhotoStore extends PhotoStore {
  _FakePhotoStore({this.shouldFail = false, this.uploadCompleter});

  final bool shouldFail;
  final Completer<String>? uploadCompleter;
  int uploadCalls = 0;

  @override
  Future<Uint8List> loadPhoto(String ref) async => Uint8List(0);

  @override
  Future<Uint8List> compressForAnalysis(File file) => file.readAsBytes();

  @override
  Future<String> uploadPhoto(
    File file, {
    String scope = 'report',
    String? reportId,
  }) async {
    uploadCalls++;
    final completer = uploadCompleter;
    if (completer != null) return completer.future;
    if (shouldFail) throw StateError('offline');
    return 'photo:queued-$uploadCalls';
  }

  @override
  Future<String> uploadCompressedBytes(
    Uint8List bytes, {
    String scope = 'report',
    String? reportId,
  }) async {
    uploadCalls++;
    if (shouldFail) throw StateError('offline');
    return 'photo:queued-$uploadCalls';
  }

  @override
  void clearCache() {}
}

class _FakeReportService extends ReportService {
  _FakeReportService({this.onSubmit});

  int submitCalls = 0;
  final Future<Map<String, dynamic>> Function(String deskripsi, int callNumber)?
  onSubmit;

  @override
  Future<Map<String, dynamic>> submitReport({
    required AppUser reporter,
    required CampusLocation location,
    required FacilityCategory category,
    required String deskripsi,
    required String fotoSebelumUrl,
    String? aiSuggestedPriority,
  }) async {
    submitCalls++;
    final custom = onSubmit;
    if (custom != null) {
      return custom(deskripsi, submitCalls);
    }
    return {'merged': false, 'report_id': 'rep-1', 'ticket_number': 'TKT-1'};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const user = AppUser(
    uid: 'u1',
    nama: 'Andi',
    identityNumber: '241402001',
    email: 'andi@students.usu.ac.id',
    subRole: 'mahasiswa',
    role: UserRole.pelapor,
  );
  const location = CampusLocation(
    id: 'loc_1',
    kodeRuangan: 'QR-1',
    namaGedung: 'Gedung A',
    namaRuangan: 'R.101',
    lantai: 1,
  );
  const category = FacilityCategory(
    id: 'cat_ac',
    namaObjek: 'AC',
    prioritasDefault: 'tinggi',
    targetSlaJam: 6,
  );

  late Directory tempDir;
  late File tempPhoto;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('offline_queue_test');
    tempPhoto = File('${tempDir.path}/foto.jpg')..writeAsBytesSync([1, 2, 3]);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('enqueue menyimpan item dan flushQueue mengirim saat online', () async {
    const queue = OfflineReportQueue();
    await queue.enqueue(
      user.uid,
      QueuedReport(
        id: 'q1',
        location: location,
        category: category,
        deskripsi: 'AC tidak dingin',
        fotoPath: tempPhoto.path,
        aiSuggestedPriority: 'tinggi',
        createdAt: DateTime(2026, 12, 8),
      ),
    );

    final loaded = await queue.loadQueue(user.uid);
    expect(loaded, hasLength(1));

    final photoStore = _FakePhotoStore();
    final reportService = _FakeReportService();
    final result = await queue.flushQueue(
      reporter: user,
      photoStore: photoStore,
      reportService: reportService,
    );

    expect(result.sent, 1);
    expect(result.remaining, 0);
    expect(photoStore.uploadCalls, 1);
    expect(reportService.submitCalls, 1);
    expect(await queue.loadQueue(user.uid), isEmpty);
  });

  test('flushQueue menahan item di antrean bila masih offline', () async {
    const queue = OfflineReportQueue();
    await queue.enqueue(
      user.uid,
      QueuedReport(
        id: 'q2',
        location: location,
        category: category,
        deskripsi: 'Lampu mati',
        fotoPath: tempPhoto.path,
        createdAt: DateTime(2026, 12, 8),
      ),
    );

    final result = await queue.flushQueue(
      reporter: user,
      photoStore: _FakePhotoStore(shouldFail: true),
      reportService: _FakeReportService(),
    );

    expect(result.sent, 0);
    expect(result.remaining, 1);
    expect(await queue.loadQueue(user.uid), hasLength(1));
  });

  test(
    'uploadedPhotoRef disimpan dan dipakai ulang saat retry submitReport',
    () async {
      const queue = OfflineReportQueue();
      await queue.enqueue(
        user.uid,
        QueuedReport(
          id: 'q-reuse',
          location: location,
          category: category,
          deskripsi: 'Proyektor berkedip terus menerus',
          fotoPath: tempPhoto.path,
          createdAt: DateTime(2026, 12, 8),
        ),
      );

      final photoStore = _FakePhotoStore();
      var failFirstSubmit = true;
      final reportService = _FakeReportService(
        onSubmit: (_, __) async {
          if (failFirstSubmit) {
            failFirstSubmit = false;
            throw StateError('network-timeout');
          }
          return {
            'merged': false,
            'report_id': 'rep-2',
            'ticket_number': 'TKT-2',
          };
        },
      );

      final first = await queue.flushQueue(
        reporter: user,
        photoStore: photoStore,
        reportService: reportService,
      );
      expect(first.sent, 0);
      expect(first.remaining, 1);
      expect(first.lastError, isNotNull);

      final savedAfterFail = await queue.loadQueue(user.uid);
      expect(savedAfterFail.single.uploadedPhotoRef, 'photo:queued-1');
      expect(savedAfterFail.single.lastError, isNotNull);

      final second = await queue.flushQueue(
        reporter: user,
        photoStore: photoStore,
        reportService: reportService,
      );
      expect(second.sent, 1);
      expect(second.remaining, 0);
      expect(photoStore.uploadCalls, 1);
      expect(reportService.submitCalls, 2);
    },
  );

  test(
    'lock konkurensi per uid mencegah pengiriman ganda saat flush bersamaan',
    () async {
      const queue = OfflineReportQueue();
      await queue.enqueue(
        user.uid,
        QueuedReport(
          id: 'q-lock',
          location: location,
          category: category,
          deskripsi: 'Keran air bocor deras di lantai 1',
          fotoPath: tempPhoto.path,
          createdAt: DateTime(2026, 12, 8),
        ),
      );

      final completer = Completer<String>();
      final photoStore = _FakePhotoStore(uploadCompleter: completer);
      final reportService = _FakeReportService();

      final f1 = queue.flushQueue(
        reporter: user,
        photoStore: photoStore,
        reportService: reportService,
      );
      final f2 = queue.flushQueue(
        reporter: user,
        photoStore: photoStore,
        reportService: reportService,
      );

      await Future<void>.delayed(Duration.zero);
      expect(photoStore.uploadCalls, 1);
      completer.complete('photo:queued-lock');

      final results = await Future.wait([f1, f2]);
      expect(results[0].sent, 1);
      expect(results[1].sent, 1);
      expect(photoStore.uploadCalls, 1);
      expect(reportService.submitCalls, 1);
    },
  );

  test(
    'draf tanpa file foto lokal dibuang dan dilaporkan di droppedMissingPhoto',
    () async {
      const queue = OfflineReportQueue();
      await queue.enqueue(
        user.uid,
        QueuedReport(
          id: 'q-missing',
          location: location,
          category: category,
          deskripsi: 'Kursi patah di ruang kuliah A',
          fotoPath: '${tempDir.path}/hilang.jpg',
          createdAt: DateTime(2026, 12, 8),
        ),
      );

      final result = await queue.flushQueue(
        reporter: user,
        photoStore: _FakePhotoStore(),
        reportService: _FakeReportService(),
      );

      expect(result.sent, 0);
      expect(result.remaining, 0);
      expect(result.droppedMissingPhoto, 1);
      expect(await queue.loadQueue(user.uid), isEmpty);
    },
  );

  test(
    'error permanen tidak memblokir item lain sedangkan error sementara menghentikan batch',
    () async {
      const queue = OfflineReportQueue();
      await queue.enqueue(
        user.uid,
        QueuedReport(
          id: 'q-perm',
          location: location,
          category: category,
          deskripsi: 'Item pertama ditolak permanen server',
          fotoPath: tempPhoto.path,
          createdAt: DateTime(2026, 12, 8),
        ),
      );
      await queue.enqueue(
        user.uid,
        QueuedReport(
          id: 'q-ok',
          location: location,
          category: category,
          deskripsi: 'Item kedua valid untuk dikirimkan',
          fotoPath: tempPhoto.path,
          createdAt: DateTime(2026, 12, 8),
        ),
      );

      final reportServicePerm = _FakeReportService(
        onSubmit: (desc, _) async {
          if (desc.contains('pertama')) {
            throw Exception('403 Forbidden: Tidak berwenang mengirim.');
          }
          return {
            'merged': false,
            'report_id': 'rep-ok',
            'ticket_number': 'TKT-OK',
          };
        },
      );

      final resPerm = await queue.flushQueue(
        reporter: user,
        photoStore: _FakePhotoStore(),
        reportService: reportServicePerm,
      );
      expect(resPerm.sent, 1);
      expect(resPerm.remaining, 1);
      expect(resPerm.lastError, contains('Tidak berwenang'));

      // Tambahkan satu item baru dan simulasikan error sementara pada item pertama -> batch berhenti di item pertama.
      await queue.enqueue(
        user.uid,
        QueuedReport(
          id: 'q-second',
          location: location,
          category: category,
          deskripsi: 'Item antrean setelah error sementara',
          fotoPath: tempPhoto.path,
          createdAt: DateTime(2026, 12, 9),
        ),
      );
      final reportServiceTransient = _FakeReportService(
        onSubmit: (_, __) async => throw StateError('network-down'),
      );
      final resTrans = await queue.flushQueue(
        reporter: user,
        photoStore: _FakePhotoStore(),
        reportService: reportServiceTransient,
      );
      expect(resTrans.sent, 0);
      expect(resTrans.remaining, 2);
      expect(reportServiceTransient.submitCalls, 1);
    },
  );

  test(
    'enqueue saat flushQueue berjalan tidak hilang tertimpa overwrite batch',
    () async {
      const queue = OfflineReportQueue();
      await queue.enqueue(
        user.uid,
        QueuedReport(
          id: 'q-a',
          location: location,
          category: category,
          deskripsi: 'Item A sedang dikirim',
          fotoPath: tempPhoto.path,
          createdAt: DateTime(2026, 12, 8),
        ),
      );

      final uploadCompleter = Completer<String>();
      final photoStore = _FakePhotoStore(uploadCompleter: uploadCompleter);
      final reportService = _FakeReportService();

      final flushFuture = queue.flushQueue(
        reporter: user,
        photoStore: photoStore,
        reportService: reportService,
      );
      await Future<void>.delayed(Duration.zero);

      await queue.enqueue(
        user.uid,
        QueuedReport(
          id: 'q-b',
          location: location,
          category: category,
          deskripsi: 'Item B masuk saat flush berjalan',
          fotoPath: tempPhoto.path,
          createdAt: DateTime(2026, 12, 8, 1),
        ),
      );

      uploadCompleter.complete('photo:queued-a');
      final res = await flushFuture;

      expect(res.sent, 1);
      expect(res.remaining, 1);
      final remainingItems = await queue.loadQueue(user.uid);
      expect(remainingItems.map((e) => e.id).toList(), ['q-b']);
    },
  );

  test(
    'remove saat flushQueue berjalan mencegah item terhapus dikirim atau hidup kembali',
    () async {
      const queue = OfflineReportQueue();
      await queue.enqueue(
        user.uid,
        QueuedReport(
          id: 'q-a',
          location: location,
          category: category,
          deskripsi: 'Item A dikirim',
          fotoPath: tempPhoto.path,
          createdAt: DateTime(2026, 12, 8),
        ),
      );
      await queue.enqueue(
        user.uid,
        QueuedReport(
          id: 'q-b',
          location: location,
          category: category,
          deskripsi: 'Item B dihapus sebelum diproses',
          fotoPath: tempPhoto.path,
          createdAt: DateTime(2026, 12, 8, 1),
        ),
      );

      final firstUploadCompleter = Completer<String>();
      final photoStore = _FakePhotoStore(uploadCompleter: firstUploadCompleter);
      final reportService = _FakeReportService();

      final flushFuture = queue.flushQueue(
        reporter: user,
        photoStore: photoStore,
        reportService: reportService,
      );
      await Future<void>.delayed(Duration.zero);

      await queue.remove(user.uid, 'q-b');
      firstUploadCompleter.complete('photo:queued-a');

      final res = await flushFuture;
      expect(res.sent, 1);
      expect(res.remaining, 0);
      expect(reportService.submitCalls, 1);
      expect(await queue.loadQueue(user.uid), isEmpty);
    },
  );

  test(
    'loadQueue melewati item korup tanpa menghapus item valid lain di antrean',
    () async {
      const queue = OfflineReportQueue();
      final validItem = QueuedReport(
        id: 'q-valid',
        location: location,
        category: category,
        deskripsi: 'Proyektor mati total sejak pagi',
        fotoPath: tempPhoto.path,
        createdAt: DateTime(2026, 12, 8),
      );
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'offline_report_queue_${user.uid}',
        jsonEncode([
          {
            'id': 'q-corrupt',
            'location': 'bukan-map',
            'category': category.toMap(),
            'deskripsi': 'Korup',
            'foto_path': tempPhoto.path,
          },
          validItem.toJson(),
        ]),
      );

      final loaded = await queue.loadQueue(user.uid);
      expect(loaded.map((e) => e.id).toList(), ['q-valid']);
    },
  );
}
