import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sifasilitas/models/report_models.dart';
import 'package:sifasilitas/screens/home/teknisi_dashboard.dart';
import 'package:sifasilitas/screens/tracking/photo_preview_dialog.dart';
import 'package:sifasilitas/services/photo_store.dart';
import 'package:sifasilitas/services/report_repository.dart';
import 'package:sifasilitas/widgets/report_photo.dart';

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

  @override
  Stream<List<Report>> watchReportsForTeknisi(String uid) =>
      Stream.value(reports);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
