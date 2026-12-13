import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sifasilitas/models/report_models.dart';
import 'package:sifasilitas/screens/home/pelapor_home.dart';
import 'package:sifasilitas/screens/home/pelapor_updates_screen.dart';
import 'package:sifasilitas/screens/report/scan_qr_screen.dart';
import 'package:sifasilitas/screens/tracking/report_chat_screen.dart';
import 'package:sifasilitas/screens/tracking/report_tracking_screen.dart';
import 'package:sifasilitas/services/offline_report_queue.dart';
import 'package:sifasilitas/services/photo_store.dart';
import 'package:sifasilitas/services/report_repository.dart';
import 'package:sifasilitas/services/report_service.dart';
import 'package:sifasilitas/theme/app_theme.dart';

import 'report/fake_photo_store.dart';
import 'report/fake_report_service.dart';

void main() {
  const pelapor = AppUser(
    uid: 'pelapor-1',
    nama: 'Leondo Purba',
    identityNumber: '241402053',
    email: 'leondo@email.com',
    subRole: 'mahasiswa',
    role: UserRole.pelapor,
  );

  Report makeReport(
    String ticket,
    ReportStatus status, {
    bool confirmed = false,
    List<String> supporters = const ['pelapor-1'],
  }) => Report(
    id: ticket,
    ticketNumber: ticket,
    reporterUid: 'pelapor-1',
    reporterName: 'Leondo Purba',
    reporterSubRole: 'mahasiswa',
    locationId: 'loc-1',
    kodeRuangan: 'QR-101',
    namaGedung: 'Gedung A',
    namaRuangan: 'Ruang 101',
    categoryId: 'cat-ac',
    namaObjek: 'AC Ruangan',
    prioritas: 'tinggi',
    prioritasRank: 2,
    targetSlaJam: 6,
    deskripsi: 'AC bocor dan tidak dingin.',
    fotoSebelumUrl: '',
    status: status,
    upvotesCount: 1,
    supporterUids: supporters,
    confirmedByReporter: confirmed,
  );

  testWidgets('PelaporHome menyembunyikan sapaan dan statistik di beranda', (
    tester,
  ) async {
    final repo = _FakePelaporRepo([
      makeReport('TKT-01', ReportStatus.inProgress),
      makeReport('TKT-02', ReportStatus.reported),
      makeReport('TKT-03', ReportStatus.resolved),
    ]);

    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: repo,
        child: const MaterialApp(home: PelaporHome(user: pelapor)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Halo, Leondo Purba'), findsNothing);
    expect(find.text('NIM 241402053'), findsNothing);
    expect(find.text('Mahasiswa'), findsNothing);
    expect(find.text('Pindai QR ruangan'), findsOneWidget);
    expect(find.text('Pilih Ruangan'), findsOneWidget);

    final mainScrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Sedang Dikerjakan'),
      200,
      scrollable: mainScrollable,
    );
    expect(find.text('Sedang Dikerjakan'), findsOneWidget);
    expect(find.text('+1 aduan aktif lainnya'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('SLA 2 Jam'),
      -200,
      scrollable: mainScrollable,
    );
    expect(find.text('SLA 2 Jam'), findsOneWidget);
  });

  testWidgets('Kartu aduan di beranda membuka tracking langsung', (
    tester,
  ) async {
    final repo = _FakePelaporRepo([
      makeReport('TKT-HOME', ReportStatus.reported),
    ]);

    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: repo,
        child: const MaterialApp(home: PelaporHome(user: pelapor)),
      ),
    );
    await tester.pumpAndSettle();

    final mainScrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('#TKT-HOME'),
      200,
      scrollable: mainScrollable,
    );
    await tester.tap(find.text('Lihat Tracking'));
    await tester.pumpAndSettle();

    expect(find.text('Tracking Laporan'), findsOneWidget);
    expect(find.text('Progres Penanganan'), findsOneWidget);
  });

  testWidgets('Tab Riwayat menampilkan semua laporan pelapor', (tester) async {
    final repo = _FakePelaporRepo([
      makeReport('TKT-01', ReportStatus.inProgress),
      makeReport('TKT-02', ReportStatus.reported),
      makeReport('TKT-03', ReportStatus.resolved),
    ]);

    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: repo,
        child: const MaterialApp(home: PelaporHome(user: pelapor)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Riwayat'));
    await tester.pumpAndSettle();

    expect(find.text('#TKT-01'), findsOneWidget);
    expect(find.text('#TKT-02'), findsOneWidget);
    expect(find.text('Sedang Dikerjakan'), findsWidgets);
    expect(find.text('Menunggu Verifikasi'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('#TKT-03'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('#TKT-03'), findsOneWidget);
    expect(find.text('Selesai'), findsOneWidget);
  });

  testWidgets('Tab Riwayat tidak memberi tombol tanggal lebar tak terbatas', (
    tester,
  ) async {
    final repo = _FakePelaporRepo([
      makeReport('TKT-HISTORY-LAYOUT', ReportStatus.reported),
    ]);

    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: repo,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const PelaporHome(user: pelapor),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Riwayat'));
    await tester.pumpAndSettle();

    expect(find.text('Rentang tanggal'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Filter status Riwayat hanya menampilkan status yang dipilih', (
    tester,
  ) async {
    final repo = _FakePelaporRepo([
      makeReport('TKT-AKTIF', ReportStatus.inProgress),
      makeReport('TKT-MENUNGGU', ReportStatus.reported),
    ]);

    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: repo,
        child: const MaterialApp(home: PelaporHome(user: pelapor)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Riwayat'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('history-filter-reported')));
    await tester.pumpAndSettle();

    expect(find.text('#TKT-MENUNGGU'), findsOneWidget);
    expect(find.text('#TKT-AKTIF'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('history-filter-all')));
    await tester.pumpAndSettle();
    expect(find.text('#TKT-AKTIF'), findsOneWidget);
  });

  testWidgets('Filter tanggal Riwayat membuka pemilih rentang tanggal', (
    tester,
  ) async {
    final repo = _FakePelaporRepo([
      makeReport('TKT-TANGGAL', ReportStatus.reported),
    ]);

    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: repo,
        child: const MaterialApp(home: PelaporHome(user: pelapor)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Riwayat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rentang tanggal'));
    await tester.pumpAndSettle();

    expect(find.text('Pilih rentang tanggal laporan'), findsOneWidget);
  });

  testWidgets('Pusat Pembaruan menyediakan tracking dan chat per laporan', (
    tester,
  ) async {
    final updateLog = ReportLog(
      id: 'log-1',
      actorUid: 'admin-1',
      actorNama: 'Admin Fasilitas',
      actorRole: UserRole.admin,
      statusLama: ReportStatus.assigned,
      statusBaru: ReportStatus.inProgress,
      catatan: 'Teknisi mulai menangani laporan.',
    );
    final repo = _FakePelaporRepo([
      makeReport('TKT-UPDATES', ReportStatus.inProgress),
    ])..latestLogs['TKT-UPDATES'] = updateLog;

    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: repo,
        child: const MaterialApp(home: PelaporHome(user: pelapor)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Pusat pembaruan'));
    await tester.pumpAndSettle();

    expect(find.text('Pusat Pembaruan'), findsOneWidget);
    expect(find.text('Lihat tracking'), findsOneWidget);
    expect(find.text('Chat Admin'), findsOneWidget);
    expect(find.text('Teknisi mulai menangani laporan.'), findsOneWidget);
  });

  testWidgets('Tracking hanya menawarkan pembatalan aman sebelum verifikasi', (
    tester,
  ) async {
    final report = makeReport('TKT-CANCEL', ReportStatus.reported);
    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: _FakePelaporRepo([report]),
        child: MaterialApp(
          home: ReportTrackingScreen(report: report, user: pelapor),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Batalkan laporan'), findsOneWidget);
    expect(find.text('Perlu koreksi?'), findsOneWidget);

    final supportedReport = makeReport(
      'TKT-SUPPORTED',
      ReportStatus.reported,
      supporters: const ['pelapor-1', 'pelapor-2'],
    );
    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: _FakePelaporRepo([supportedReport]),
        child: MaterialApp(
          home: ReportTrackingScreen(report: supportedReport, user: pelapor),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Batalkan laporan'), findsNothing);
    expect(find.text('Hubungi Admin'), findsOneWidget);
  });

  testWidgets(
    'Dialog pembatalan mengirim alasan tanpa memakai controller usang',
    (tester) async {
      final report = makeReport('TKT-CANCEL-DIALOG', ReportStatus.reported);
      final service = _FakeCancellationService();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<ReportRepository>.value(value: _FakePelaporRepo([report])),
            Provider<ReportService>.value(value: service),
          ],
          child: MaterialApp(
            home: ReportTrackingScreen(report: report, user: pelapor),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Batalkan laporan'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Salah memilih ruangan.');
      await tester.tap(find.text('Batalkan tiket'));
      await tester.pumpAndSettle();

      expect(service.reason, 'Salah memilih ruangan.');
      expect(find.text('Laporan berhasil dibatalkan.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Pelapor dapat memberi rating setelah konfirmasi perbaikan', (
    tester,
  ) async {
    final report = makeReport(
      'TKT-FEEDBACK',
      ReportStatus.resolved,
      confirmed: true,
    );
    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: _FakePelaporRepo([report]),
        child: MaterialApp(
          home: ReportTrackingScreen(report: report, user: pelapor),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bagaimana hasil perbaikannya?'), findsOneWidget);
    expect(find.text('Kirim penilaian'), findsOneWidget);
  });

  testWidgets('chat mengirim lampiran foto tanpa teks', (tester) async {
    final repo = _FakePelaporRepo([
      makeReport('TKT-PHOTO', ReportStatus.reported),
    ]);
    final photos = FakePhotoStore();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ReportRepository>.value(value: repo),
          Provider<PhotoStore>.value(value: photos),
        ],
        child: MaterialApp(
          home: ReportChatScreen(
            report: makeReport('TKT-PHOTO', ReportStatus.reported),
            user: pelapor,
            pickPhoto: () async => XFile('/tmp/chat-photo.jpg'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Lampirkan foto'));
    await tester.pumpAndSettle();
    expect(find.text('Foto siap dikirim'), findsOneWidget);
    await tester.tap(find.byTooltip('Kirim pesan'));
    await tester.pumpAndSettle();

    expect(photos.uploads, ['/tmp/chat-photo.jpg']);
    expect(repo.sentPhotoRefs, ['photo:uji1']);
    expect(repo.sentMessages, ['']);
  });

  testWidgets('Tracking meminta alasan saat pelapor menolak perbaikan', (
    tester,
  ) async {
    final report = makeReport('TKT-RESOLVED', ReportStatus.resolved);
    final repo = _FakePelaporRepo([report]);
    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: repo,
        child: MaterialApp(
          home: ReportTrackingScreen(report: report, user: pelapor),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ya, perbaikan selesai'), findsOneWidget);
    await tester.tap(find.text('Belum selesai'));
    await tester.pumpAndSettle();
    expect(find.text('Jelaskan perbaikan yang belum selesai'), findsOneWidget);
    expect(find.text('Alasan'), findsOneWidget);
  });

  testWidgets('Tombol Chat Admin pada kartu membuka dan mengirim pesan', (
    tester,
  ) async {
    final repo = _FakePelaporRepo([
      makeReport('TKT-CHAT', ReportStatus.reported),
    ]);
    repo.unreadCounts['TKT-CHAT'] = 2;

    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: repo,
        child: const MaterialApp(home: PelaporHome(user: pelapor)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Riwayat'));
    await tester.pumpAndSettle();
    expect(find.text('Chat Admin · 2 baru'), findsOneWidget);
    await tester.tap(find.text('Chat Admin · 2 baru'));
    await tester.pumpAndSettle();

    expect(find.text('Chat Admin'), findsOneWidget);
    expect(repo.markedReadReportIds, ['TKT-CHAT']);
    await tester.enterText(find.byType(TextField), 'Mohon cek laporan saya.');
    await tester.tap(find.byTooltip('Kirim pesan'));
    await tester.pumpAndSettle();

    expect(repo.sentMessages, ['Mohon cek laporan saya.']);
  });

  testWidgets('Lihat Tracking membuka progres laporan terpilih', (
    tester,
  ) async {
    final report = makeReport('TKT-TRACK', ReportStatus.reported);
    final repo = _FakePelaporRepo([report]);

    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: repo,
        child: const MaterialApp(home: PelaporHome(user: pelapor)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Riwayat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('#TKT-TRACK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lihat Tracking'));
    await tester.pumpAndSettle();

    expect(find.text('Tracking Laporan'), findsOneWidget);
    expect(find.text('Progres Penanganan'), findsOneWidget);
    expect(find.text('Menunggu Verifikasi'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Riwayat Pembaruan'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Riwayat Pembaruan'), findsOneWidget);
  });

  testWidgets('Mengetuk kategori membuka pemindai dengan kategori terpilih', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: PelaporHome(user: pelapor)),
    );

    final mainScrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Kelistrikan'),
      200,
      scrollable: mainScrollable,
    );
    await tester.tap(find.text('Kelistrikan'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final scanner = tester.widget<ScanQrScreen>(find.byType(ScanQrScreen));
    expect(scanner.initialCategoryId, 'cat_lampu');
  });

  testWidgets('Pencarian memfilter kategori dan dapat di-reset', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: PelaporHome(user: pelapor)),
    );

    await tester.enterText(find.byType(TextField), 'Proyektor');
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(InkWell),
        matching: find.text('Proyektor'),
      ),
      findsOneWidget,
    );
    expect(find.text('Kelistrikan'), findsNothing);

    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();

    expect(find.text('Kelistrikan'), findsOneWidget);
  });

  testWidgets('Pencarian di Riwayat memfilter tiket dan isi laporan', (
    tester,
  ) async {
    final repo = _FakePelaporRepo([
      makeReport('TKT-01', ReportStatus.inProgress),
      makeReport('TKT-02', ReportStatus.reported),
      makeReport('TKT-03', ReportStatus.resolved),
    ]);

    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: repo,
        child: const MaterialApp(home: PelaporHome(user: pelapor)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Riwayat'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'TKT-02');
    await tester.pumpAndSettle();

    expect(find.text('#TKT-02'), findsOneWidget);
    expect(find.text('#TKT-01'), findsNothing);
    expect(find.text('#TKT-03'), findsNothing);

    await tester.enterText(find.byType(TextField), 'AC bocor');
    await tester.pumpAndSettle();
    expect(find.text('#TKT-01'), findsOneWidget);
    expect(find.text('#TKT-02'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('#TKT-03'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('#TKT-03'), findsOneWidget);
  });

  testWidgets('Mengetuk strip alur menampilkan 3 langkah penanganan', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: PelaporHome(user: pelapor)),
    );

    final mainScrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Pindai QR\nRuangan'),
      200,
      scrollable: mainScrollable,
    );
    await tester.tap(find.text('Pindai QR\nRuangan'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Pindai Kode QR Ruangan'), findsOneWidget);
    expect(find.textContaining('Foto Kerusakan & Analisis AI'), findsOneWidget);
    expect(find.textContaining('Penanganan & Hasil Perbaikan'), findsOneWidget);
  });

  testWidgets('Tata letak beranda bebas overflow pada layar 360dp', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repo = _FakePelaporRepo([
      makeReport('TKT-01', ReportStatus.inProgress),
      makeReport('TKT-02', ReportStatus.reported),
    ]);

    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: repo,
        child: const MaterialApp(home: PelaporHome(user: pelapor)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Halo, Leondo Purba'), findsNothing);
    expect(find.text('Pindai QR ruangan'), findsOneWidget);
    expect(find.text('Kelistrikan'), findsOneWidget);
    expect(find.text('Semua Layanan'), findsOneWidget);
  });

  testWidgets(
    'antrean offline otomatis ter-flush sekali saat aplikasi resumed dan banner hilang',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final tempDir = Directory.systemTemp.createTempSync('pelapor_home_q_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final photoFile = File('${tempDir.path}/offline.jpg')
        ..writeAsBytesSync([1, 2, 3]);

      const queue = OfflineReportQueue();
      await queue.enqueue(
        pelapor.uid,
        QueuedReport(
          id: 'q-resume-1',
          location: const CampusLocation(
            id: 'loc-1',
            kodeRuangan: 'QR-101',
            namaGedung: 'Gedung A',
            namaRuangan: 'Ruang 101',
            lantai: 1,
          ),
          category: const FacilityCategory(
            id: 'cat_ac',
            namaObjek: 'AC & Pendingin Ruangan',
            prioritasDefault: 'tinggi',
            targetSlaJam: 6,
          ),
          deskripsi: 'AC tidak menyala sama sekali sejak pagi hari.',
          fotoPath: photoFile.path,
          createdAt: DateTime(2026, 12, 10),
        ),
      );

      final repo = _FakePelaporRepo(const []);
      final photos = FakePhotoStore()..error = StateError('offline');
      final service = FakeReportService();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<ReportRepository>.value(value: repo),
            Provider<PhotoStore>.value(value: photos),
            Provider<ReportService>.value(value: service),
          ],
          child: const MaterialApp(home: PelaporHome(user: pelapor)),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('1 laporan menunggu koneksi untuk dikirim.'),
        findsOneWidget,
      );
      expect(service.calls, isEmpty);

      photos.error = null;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(service.calls, hasLength(1));
      expect(
        find.text('1 laporan menunggu koneksi untuk dikirim.'),
        findsNothing,
      );
      expect(
        find.text('1 laporan dari antrean offline berhasil dikirim.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'quick detail riwayat bebas overflow pada layar 360x640 dengan tiket panjang',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = _FakePelaporRepo([
        makeReport('TKT-20261204-PANJANG99', ReportStatus.reported),
      ]);

      await tester.pumpWidget(
        Provider<ReportRepository>.value(
          value: repo,
          child: const MaterialApp(home: PelaporHome(user: pelapor)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Riwayat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('#TKT-20261204-PANJANG99'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Lihat Tracking'), findsOneWidget);
      expect(find.text('#TKT-20261204-PANJANG99'), findsWidgets);
      expect(find.text('Menunggu Verifikasi'), findsWidgets);
    },
  );

  testWidgets(
    'Pusat Pembaruan tombol Coba lagi memuat ulang stream setelah error',
    (tester) async {
      final repo = _FakePelaporRepo([
        makeReport('TKT-UPD-RETRY', ReportStatus.inProgress),
      ])..reportsError = Exception('network error');

      await tester.pumpWidget(
        Provider<ReportRepository>.value(
          value: repo,
          child: const MaterialApp(home: PelaporUpdatesScreen(user: pelapor)),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Pembaruan gagal dimuat. Periksa koneksi lalu coba lagi.'),
        findsOneWidget,
      );
      expect(find.text('Coba lagi'), findsOneWidget);
      expect(repo.watchReporterCalls, 1);

      repo.reportsError = null;
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();

      expect(repo.watchReporterCalls, 2);
      expect(find.text('Lihat tracking'), findsOneWidget);
    },
  );
}

class _FakeCancellationService implements ReportService {
  String? reason;

  @override
  Future<void> cancelUnverifiedReport({
    required String reportId,
    required String reporterUid,
    String? reason,
  }) async {
    this.reason = reason;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePelaporRepo implements ReportRepository {
  _FakePelaporRepo(this.reports);

  final List<Report> reports;
  Object? reportsError;
  int watchReporterCalls = 0;
  final List<String> sentMessages = [];
  final List<String?> sentPhotoRefs = [];
  final List<String> markedReadReportIds = [];
  final Map<String, int> unreadCounts = {};
  final Map<String, ReportLog> latestLogs = {};

  static const _categories = [
    FacilityCategory(
      id: 'cat_ac',
      namaObjek: 'AC & Pendingin Ruangan',
      prioritasDefault: 'tinggi',
      targetSlaJam: 6,
    ),
    FacilityCategory(
      id: 'cat_proyektor',
      namaObjek: 'Proyektor & Layar Presentasi',
      prioritasDefault: 'tinggi',
      targetSlaJam: 4,
    ),
    FacilityCategory(
      id: 'cat_jaringan',
      namaObjek: 'Jaringan Wi-Fi & Kabel LAN',
      prioritasDefault: 'tinggi',
      targetSlaJam: 4,
    ),
    FacilityCategory(
      id: 'cat_lampu',
      namaObjek: 'Lampu & Kelistrikan Ruangan',
      prioritasDefault: 'darurat',
      targetSlaJam: 2,
    ),
    FacilityCategory(
      id: 'cat_toilet',
      namaObjek: 'Toilet & Sanitasi Air',
      prioritasDefault: 'sedang',
      targetSlaJam: 8,
    ),
    FacilityCategory(
      id: 'cat_ruang_kelas',
      namaObjek: 'Ruang Kelas (Kursi, Meja, Pintu, Papan Tulis)',
      prioritasDefault: 'rendah',
      targetSlaJam: 24,
    ),
  ];

  @override
  Stream<List<FacilityCategory>> watchCategories() => Stream.value(_categories);

  @override
  Stream<List<Report>> watchReportsForReporter(String uid) {
    watchReporterCalls++;
    if (reportsError != null) return Stream.error(reportsError!);
    return Stream.value(reports);
  }

  @override
  Stream<Report?> watchReport(String id) {
    final matches = reports.where((report) => report.id == id);
    return Stream.value(matches.isEmpty ? null : matches.first);
  }

  @override
  Stream<List<ReportLog>> watchLogs(String reportId) =>
      Stream.value(const <ReportLog>[]);

  @override
  Stream<ReportLog?> watchLatestLog(String reportId) =>
      Stream.value(latestLogs[reportId]);

  @override
  Stream<ReportFeedback?> watchReportFeedback(
    String reportId,
    String reporterUid,
  ) => Stream.value(null);

  @override
  Future<void> submitReportFeedback({
    required String reportId,
    required String reporterUid,
    required int rating,
    String comment = '',
  }) async {}

  @override
  Stream<List<ReportChatMessage>> watchChatMessages(String reportId) =>
      Stream.value(const <ReportChatMessage>[]);

  @override
  Stream<int> watchUnreadChatCount(String reportId, String readerUid) =>
      Stream.value(unreadCounts[reportId] ?? 0);

  @override
  Future<void> markChatRead({
    required String reportId,
    required String readerUid,
  }) async {
    markedReadReportIds.add(reportId);
  }

  @override
  Future<void> sendChatMessage({
    required String reportId,
    required AppUser sender,
    required String text,
    String? photoRef,
  }) async {
    sentMessages.add(text);
    sentPhotoRefs.add(photoRef);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
