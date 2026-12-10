import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sifasilitas/models/report_models.dart';
import 'package:sifasilitas/services/offline_report_queue.dart';
import 'package:sifasilitas/services/photo_store.dart';
import 'package:sifasilitas/services/report_service.dart';

class _FakePhotoStore extends PhotoStore {
  _FakePhotoStore({this.shouldFail = false});

  final bool shouldFail;
  int uploadCalls = 0;

  @override
  Future<Uint8List> loadPhoto(String ref) async => Uint8List(0);

  @override
  Future<Uint8List> compressForAnalysis(File file) => file.readAsBytes();

  @override
  Future<String> uploadPhoto(File file) async {
    uploadCalls++;
    if (shouldFail) throw StateError('offline');
    return 'photo:queued-1';
  }
}

class _FakeReportService extends ReportService {
  int submitCalls = 0;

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
}
