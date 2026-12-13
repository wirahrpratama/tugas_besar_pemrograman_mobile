import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:sifasilitas/models/report_models.dart';
import 'package:sifasilitas/screens/home/teknisi_dashboard.dart';
import 'package:sifasilitas/screens/tracking/photo_preview_dialog.dart';
import 'package:sifasilitas/services/ai_classifier_service.dart';
import 'package:sifasilitas/services/photo_store.dart';
import 'package:sifasilitas/services/report_repository.dart';
import 'package:sifasilitas/services/report_service.dart';
import 'package:sifasilitas/widgets/report_photo.dart';

import 'report/fake_image_picker.dart';

void main() {
  testWidgets('technician can filter assigned and in-progress tasks', (
    tester,
  ) async {
    final repository = _FakeReportRepository([
      _report('TKT-ASSIGNED', ReportStatus.assigned),
      _report('TKT-PROGRESS', ReportStatus.inProgress),
    ]);

    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: repository,
        child: MaterialApp(home: TeknisiDashboard(user: _technician)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Halo, Vincent'), findsOneWidget);
    expect(find.text('TKT-ASSIGNED'), findsOneWidget);
    expect(find.text('TKT-PROGRESS'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Ditugaskan'));
    await tester.pumpAndSettle();

    expect(find.text('TKT-ASSIGNED'), findsOneWidget);
    expect(find.text('TKT-PROGRESS'), findsNothing);
  });

  testWidgets(
    'menyembunyikan nama pribadi pelapor dan membedakan status konfirmasi selesai',
    (tester) async {
      final repository = _FakeReportRepository([
        _report(
          'TKT-CONFIRMED',
          ReportStatus.resolved,
          reporterName: 'Siti Rahmawati',
          confirmedByReporter: true,
        ),
        _report(
          'TKT-UNCONFIRMED',
          ReportStatus.resolved,
          reporterName: 'Siti Rahmawati',
          confirmedByReporter: false,
        ),
      ]);

      await tester.pumpWidget(
        Provider<ReportRepository>.value(
          value: repository,
          child: const MaterialApp(home: TeknisiDashboard(user: _technician)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('TKT-CONFIRMED'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Siti Rahmawati'), findsNothing);
      expect(find.text('Pelapor (mahasiswa)'), findsOneWidget);
      expect(
        find.text('Sudah dikonfirmasi selesai oleh pelapor.'),
        findsOneWidget,
      );

      await tester.tap(find.text('TKT-CONFIRMED'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('TKT-UNCONFIRMED'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('TKT-UNCONFIRMED'));
      await tester.pumpAndSettle();

      expect(find.text('Menunggu konfirmasi pelapor.'), findsOneWidget);
    },
  );

  testWidgets(
    'teknisi melihat foto kerusakan utuh dan membuka dialog pratinjau zoom saat diketuk',
    (tester) async {
      final repository = _FakeReportRepository([
        _report(
          'TKT-TEK-PHOTO',
          ReportStatus.assigned,
          fotoSebelumUrl: 'photo:tek-before-1',
        ),
      ]);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<ReportRepository>.value(value: repository),
            Provider<PhotoStore>.value(value: _FakePhotoStore()),
          ],
          child: const MaterialApp(home: TeknisiDashboard(user: _technician)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('TKT-TEK-PHOTO'));
      await tester.pumpAndSettle();

      final photo = tester.widget<ReportPhoto>(find.byType(ReportPhoto));
      expect(photo.fit, BoxFit.contain);

      final expandable = find.byType(ExpandableReportPhoto);
      await tester.ensureVisible(expandable);
      await tester.pumpAndSettle();
      await tester.tap(expandable);
      await tester.pumpAndSettle();

      expect(find.byType(TrackingPhotoPreviewDialog), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(TrackingPhotoPreviewDialog),
          matching: find.text('Foto kerusakan awal'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'teknisi tetap dapat menutup tiket lewat override saat AI menolak kesesuaian foto',
    (tester) async {
      final tempFile = File('${Directory.systemTemp.path}/tek_override.jpg')
        ..writeAsBytesSync(_FakePhotoStore._png);
      addTearDown(() async {
        if (await tempFile.exists()) await tempFile.delete();
      });

      final repository = _FakeReportRepository([
        _report(
          'TKT-AI-OVERRIDE',
          ReportStatus.inProgress,
          fotoSebelumUrl: 'photo:tek-before-1',
        ),
      ]);
      final service = _FakeTeknisiReportService();
      final picker = FakeImagePicker()..hasil = XFile(tempFile.path);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<ReportRepository>.value(value: repository),
            Provider<PhotoStore>.value(value: _FakePhotoStore()),
            Provider<ReportService>.value(value: service),
            Provider<ImagePicker>.value(value: picker),
            Provider<AiClassifierService?>.value(value: _UnverifiedPhotoAi()),
          ],
          child: const MaterialApp(home: TeknisiDashboard(user: _technician)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('TKT-AI-OVERRIDE'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Selesaikan dengan Foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Selesaikan dengan Foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih dari galeri'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Bukti perlu diperiksa ulang'), findsOneWidget);
      expect(find.text('Pilih foto lain'), findsOneWidget);
      expect(find.text('Tetap tutup tiket'), findsOneWidget);

      await tester.tap(find.text('Tetap tutup tiket'));
      await tester.pumpAndSettle();

      expect(service.resolvedReportIds, ['TKT-AI-OVERRIDE']);
      expect(find.text('Tiket berhasil diselesaikan.'), findsOneWidget);
    },
  );

  testWidgets(
    'teknisi dashboard tombol Coba lagi memulihkan daftar tugas setelah error',
    (tester) async {
      final repository = _FakeReportRepository([
        _report('TKT-TEK-RETRY', ReportStatus.assigned),
      ])..reportsError = Exception('network error');

      await tester.pumpWidget(
        Provider<ReportRepository>.value(
          value: repository,
          child: const MaterialApp(home: TeknisiDashboard(user: _technician)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tugas gagal dimuat'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
      expect(repository.watchCalls, 1);

      repository.reportsError = null;
      await tester.ensureVisible(find.text('Coba lagi'));
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();

      expect(repository.watchCalls, 2);
      expect(find.text('Tugas gagal dimuat'), findsNothing);
      expect(find.text('TKT-TEK-RETRY'), findsOneWidget);
    },
  );
}

const _technician = AppUser(
  uid: 'technician-1',
  nama: 'Vincent',
  identityNumber: '241402039',
  email: 'vincent@example.com',
  subRole: 'teknisi',
  role: UserRole.teknisi,
);

Report _report(
  String ticketNumber,
  ReportStatus status, {
  String reporterName = 'Pelapor',
  bool confirmedByReporter = false,
  String fotoSebelumUrl = '',
}) => Report(
  id: ticketNumber,
  ticketNumber: ticketNumber,
  reporterUid: 'reporter-1',
  reporterName: reporterName,
  reporterSubRole: 'mahasiswa',
  locationId: 'location-1',
  kodeRuangan: 'QR-101',
  namaGedung: 'Gedung A',
  namaRuangan: 'Ruang 101',
  categoryId: 'cat-ac',
  namaObjek: 'AC',
  prioritas: 'tinggi',
  prioritasRank: 2,
  targetSlaJam: 6,
  deskripsi: 'AC tidak dingin.',
  fotoSebelumUrl: fotoSebelumUrl,
  status: status,
  upvotesCount: 1,
  supporterUids: const ['reporter-1'],
  confirmedByReporter: confirmedByReporter,
);

class _FakePhotoStore extends PhotoStore {
  static final _png = Uint8List.fromList(<int>[
    0x89,
    0x50,
    0x4E,
    0x47,
    0x0D,
    0x0A,
    0x1A,
    0x0A,
    0x00,
    0x00,
    0x00,
    0x0D,
    0x49,
    0x48,
    0x44,
    0x52,
    0x00,
    0x00,
    0x00,
    0x01,
    0x00,
    0x00,
    0x00,
    0x01,
    0x08,
    0x06,
    0x00,
    0x00,
    0x00,
    0x1F,
    0x15,
    0xC4,
    0x89,
    0x00,
    0x00,
    0x00,
    0x0A,
    0x49,
    0x44,
    0x41,
    0x54,
    0x78,
    0x9C,
    0x63,
    0x00,
    0x01,
    0x00,
    0x00,
    0x05,
    0x00,
    0x01,
    0x0D,
    0x0A,
    0x2D,
    0xB4,
    0x00,
    0x00,
    0x00,
    0x00,
    0x49,
    0x45,
    0x4E,
    0x44,
    0xAE,
    0x42,
    0x60,
    0x82,
  ]);

  @override
  Future<Uint8List> loadPhoto(String ref) async => _png;

  @override
  Future<Uint8List> compressForAnalysis(File file) async => _png;

  @override
  Future<String> uploadPhoto(
    File file, {
    String scope = 'report',
    String? reportId,
  }) async => 'photo:uploaded';

  @override
  Future<String> uploadCompressedBytes(
    Uint8List bytes, {
    String scope = 'report',
    String? reportId,
  }) async => 'photo:uploaded';

  @override
  void clearCache() {}
}

class _FakeReportRepository implements ReportRepository {
  _FakeReportRepository(this.reports);

  final List<Report> reports;
  Object? reportsError;
  int watchCalls = 0;

  @override
  Stream<List<Report>> watchReportsForTeknisi(String uid) {
    watchCalls++;
    if (reportsError != null) return Stream.error(reportsError!);
    return Stream.value(reports);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeTeknisiReportService implements ReportService {
  final List<String> resolvedReportIds = [];

  @override
  Future<void> updateReportStatus({
    required String reportId,
    required String actorUid,
    required ReportStatus newStatus,
    required String catatan,
    String? assignedTeknisiUid,
    String? fotoSesudahUrl,
  }) async {
    if (newStatus == ReportStatus.resolved) {
      resolvedReportIds.add(reportId);
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnverifiedPhotoAi implements AiClassifierService {
  @override
  Future<RepairPhotoAssessment?> compareRepairPhotos({
    required Uint8List before,
    required Uint8List after,
  }) async => const RepairPhotoAssessment(
    sameFacility: false,
    repaired: false,
    summary: 'Kerusakan Wi-Fi tidak terlihat secara visual.',
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
