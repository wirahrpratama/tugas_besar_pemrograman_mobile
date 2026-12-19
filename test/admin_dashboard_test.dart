import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sifasilitas/models/report_models.dart';
import 'package:sifasilitas/screens/home/admin_dashboard.dart';
import 'package:sifasilitas/screens/home/widgets/user_role_management_sheet.dart';
import 'package:sifasilitas/screens/tracking/photo_preview_dialog.dart';
import 'package:sifasilitas/screens/tracking/report_tracking_screen.dart';
import 'package:sifasilitas/services/photo_store.dart';
import 'package:sifasilitas/services/report_repository.dart';
import 'package:sifasilitas/services/report_service.dart';
import 'package:sifasilitas/widgets/report_photo.dart';

void main() {
  testWidgets('admin dashboard shows ticket summary and queue filters', (
    tester,
  ) async {
    final repository = _FakeReportRepository([
      _report('TKT-URGENT', 'darurat'),
      _report('TKT-NORMAL', 'sedang'),
    ]);

    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: repository,
        child: MaterialApp(home: AdminDashboard(user: _admin)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Halo, Admin Uji'), findsOneWidget);
    expect(find.text('Tiket tampil'), findsOneWidget);
    expect(find.text('Darurat'), findsOneWidget);
    expect(find.text('Filter antrean'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Antrean tiket'), 200);
    await tester.pumpAndSettle();

    expect(find.text('Antrean tiket'), findsOneWidget);
    expect(find.text('TKT-URGENT'), findsOneWidget);
    expect(find.text('TKT-NORMAL'), findsOneWidget);
  });

  testWidgets('admin dapat membuka percakapan dan mengirim balasan', (
    tester,
  ) async {
    final repository = _FakeReportRepository([_report('TKT-CHAT', 'sedang')]);

    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: repository,
        child: MaterialApp(home: AdminDashboard(user: _admin)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('TKT-CHAT'), 200);
    await tester.tap(find.text('TKT-CHAT'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Chat Pelapor'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chat Pelapor'));
    await tester.pumpAndSettle();

    expect(find.text('Chat Pelapor'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Laporan sedang diperiksa.');
    await tester.tap(find.byTooltip('Kirim pesan'));
    await tester.pumpAndSettle();

    expect(repository.sentMessages, ['Laporan sedang diperiksa.']);
  });

  testWidgets('admin dapat meninjau rating dan komentar laporan selesai', (
    tester,
  ) async {
    final report = _report(
      'TKT-FEEDBACK',
      'sedang',
      status: ReportStatus.resolved,
      confirmed: true,
    );
    final repository = _FakeReportRepository([report])
      ..feedbacks[report.id] = const ReportFeedback(
        reporterUid: 'reporter-1',
        rating: 4,
        comment: 'Perbaikan dilakukan dengan baik.',
      );

    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: repository,
        child: MaterialApp(home: AdminDashboard(user: _admin)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('TKT-FEEDBACK'), 200);
    await tester.tap(find.text('TKT-FEEDBACK'));
    await tester.pumpAndSettle();

    expect(find.text('Umpan balik Pelapor'), findsOneWidget);
    expect(find.text('4/5'), findsOneWidget);
    expect(find.text('Perbaikan dilakukan dengan baik.'), findsOneWidget);
  });

  testWidgets(
    'admin dashboard tidak overflow pada layar sempit dengan kategori panjang',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repository = _FakeReportRepository([
        _report(
          'TKT-LONG-CAT',
          'rendah',
          categoryId: 'cat_ruang_kelas',
          namaObjek: 'Ruang Kelas (Kursi, Meja, Pintu, Papan Tulis)',
        ),
      ]);

      await tester.pumpWidget(
        Provider<ReportRepository>.value(
          value: repository,
          child: MaterialApp(home: AdminDashboard(user: _admin)),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      await tester.scrollUntilVisible(find.text('Semua kategori'), 200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Semua kategori'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.text('Ruang Kelas (Kursi, Meja, Pintu, Papan Tulis)').last,
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Atur ulang'), findsOneWidget);

      await tester.ensureVisible(find.text('Atur ulang'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Atur ulang'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Semua kategori'), findsOneWidget);
    },
  );

  testWidgets('admin dapat menolak tiket melalui dialog alasan tanpa error', (
    tester,
  ) async {
    final repository = _FakeReportRepository([_report('TKT-REJECT', 'sedang')]);
    final reportService = _FakeReportService();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ReportRepository>.value(value: repository),
          Provider<ReportService>.value(value: reportService),
        ],
        child: MaterialApp(home: AdminDashboard(user: _admin)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('TKT-REJECT'), 200);
    await tester.tap(find.text('TKT-REJECT'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Tolak'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tolak'));
    await tester.pumpAndSettle();

    expect(find.text('Tolak laporan'), findsOneWidget);
    final rejectField = tester.widget<TextField>(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
    );
    expect(rejectField.maxLength, 500);
    await tester.enterText(find.byType(TextField), 'Laporan duplikat palsu.');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Tolak'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(reportService.calls, [
      (
        reportId: 'TKT-REJECT',
        actorUid: 'admin-1',
        newStatus: ReportStatus.rejected,
        catatan: 'Laporan duplikat palsu.',
        assignedTeknisiUid: null,
      ),
    ]);
  });

  testWidgets(
    'ubah peran pengguna meminta konfirmasi sebelum memanggil updateUserRole',
    (tester) async {
      final repository = _FakeReportRepository(
        const [],
        users: const [
          AppUser(
            uid: 'user-target',
            nama: 'Dewi Lestari',
            identityNumber: '241402088',
            email: 'dewi@usu.ac.id',
            subRole: 'mahasiswa',
            role: UserRole.pelapor,
          ),
        ],
      );

      await tester.pumpWidget(
        Provider<ReportRepository>.value(
          value: repository,
          child: const MaterialApp(home: AdminDashboard(user: _admin)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Kelola peran pengguna'));
      await tester.pumpAndSettle();
      expect(find.text('Dewi Lestari'), findsOneWidget);

      await tester.tap(find.text('Pelapor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Teknisi').last);
      await tester.pumpAndSettle();

      expect(find.text('Konfirmasi ubah peran'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(repository.roleUpdates, isEmpty);

      await tester.tap(find.text('Pelapor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Admin').last);
      await tester.pumpAndSettle();
      expect(find.text('Konfirmasi ubah peran'), findsOneWidget);
      await tester.tap(find.text('Ya, Ubah'));
      await tester.pumpAndSettle();

      expect(repository.roleUpdates, [
        (uid: 'user-target', role: UserRole.admin, subRole: 'admin'),
      ]);
      expect(
        find.descendant(
          of: find.byType(UserRoleManagementSheet),
          matching: find.text('Peran Dewi Lestari diubah ke ADMIN.'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'UserRoleManagementSheet bebas overflow saat keyboard muncul di layar 360x640',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      addTearDown(tester.view.reset);

      final repository = _FakeReportRepository(
        const [],
        users: const [
          AppUser(
            uid: 'user-target',
            nama: 'Dewi Lestari',
            identityNumber: '241402088',
            email: 'dewi@usu.ac.id',
            subRole: 'mahasiswa',
            role: UserRole.pelapor,
          ),
        ],
      );

      await tester.pumpWidget(
        Provider<ReportRepository>.value(
          value: repository,
          child: const MaterialApp(home: AdminDashboard(user: _admin)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Kelola peran pengguna'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Dewi Lestari'), findsOneWidget);
    },
  );

  testWidgets(
    'admin dashboard menampilkan pesan error ramah saat stream gagal',
    (tester) async {
      final repository = _FakeReportRepository(
        const [],
        reportsError: StateError('secret-raw-stack-error'),
      );

      await tester.pumpWidget(
        Provider<ReportRepository>.value(
          value: repository,
          child: const MaterialApp(home: AdminDashboard(user: _admin)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Antrean gagal dimuat'), findsOneWidget);
      expect(
        find.text('Periksa koneksi internet lalu coba lagi nanti.'),
        findsOneWidget,
      );
      expect(find.textContaining('secret-raw-stack-error'), findsNothing);
      expect(find.text('Coba lagi'), findsOneWidget);
    },
  );

  testWidgets(
    'admin dashboard tombol Coba lagi berlangganan ulang stream setelah error',
    (tester) async {
      final repository = _FakeReportRepository([
        _report('TKT-RETRY', 'tinggi'),
      ], reportsError: StateError('transient-error'));

      await tester.pumpWidget(
        Provider<ReportRepository>.value(
          value: repository,
          child: const MaterialApp(home: AdminDashboard(user: _admin)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Antrean gagal dimuat'), findsOneWidget);
      expect(repository.watchReportsCalls, 1);

      repository.reportsError = null;
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();

      expect(repository.watchReportsCalls, 2);
      expect(find.text('Antrean gagal dimuat'), findsNothing);
      await tester.scrollUntilVisible(find.text('TKT-RETRY'), 200);
      expect(find.text('TKT-RETRY'), findsOneWidget);
    },
  );

  testWidgets(
    'admin melihat foto kerusakan utuh (contain) dan membuka dialog pratinjau zoom untuk foto sebelum/sesudah',
    (tester) async {
      final report = _report(
        'TKT-PHOTO',
        'tinggi',
        status: ReportStatus.resolved,
        fotoSebelumUrl: 'photo:before-1',
        fotoSesudahUrl: 'photo:after-1',
      );
      final repository = _FakeReportRepository([report]);
      final photoStore = _FakePhotoStore();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<ReportRepository>.value(value: repository),
            Provider<PhotoStore>.value(value: photoStore),
          ],
          child: const MaterialApp(home: AdminDashboard(user: _admin)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('TKT-PHOTO'), 200);
      await tester.tap(find.text('TKT-PHOTO'));
      await tester.pumpAndSettle();

      final photos = tester.widgetList<ReportPhoto>(find.byType(ReportPhoto));
      expect(photos, hasLength(2));
      for (final photo in photos) {
        expect(photo.fit, BoxFit.contain);
      }
      expect(find.text('Lihat utuh'), findsNWidgets(2));

      // Ketuk foto sebelum untuk membuka pratinjau penuh & zoom.
      final beforeCard = find.byType(ExpandableReportPhoto).first;
      await tester.ensureVisible(beforeCard);
      await tester.pumpAndSettle();
      await tester.tap(beforeCard);
      await tester.pumpAndSettle();

      expect(find.byType(TrackingPhotoPreviewDialog), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(TrackingPhotoPreviewDialog),
          matching: find.text('Foto kerusakan awal'),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('Perbesar'), findsOneWidget);

      await tester.tap(find.byTooltip('Tutup pratinjau'));
      await tester.pumpAndSettle();
      expect(find.byType(TrackingPhotoPreviewDialog), findsNothing);

      // Ketuk foto sesudah untuk membuka pratinjau hasil perbaikan.
      final afterCard = find.byType(ExpandableReportPhoto).last;
      await tester.ensureVisible(afterCard);
      await tester.pumpAndSettle();
      await tester.tap(afterCard);
      await tester.pumpAndSettle();

      expect(find.byType(TrackingPhotoPreviewDialog), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(TrackingPhotoPreviewDialog),
          matching: find.text('Foto hasil perbaikan'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'aksi admin tetap aman saat kartu dan scaffold ter-unmount sebelum mutasi selesai',
    (tester) async {
      final repository = _FakeReportRepository([
        _report('TKT-UNMOUNT', 'sedang', status: ReportStatus.reported),
      ]);
      final updateCompleter = Completer<void>();
      final reportService = _FakeReportService()
        ..updateCompleter = updateCompleter;

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<ReportRepository>.value(value: repository),
            Provider<ReportService>.value(value: reportService),
          ],
          child: const MaterialApp(home: AdminDashboard(user: _admin)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('TKT-UNMOUNT'), 200);
      await tester.tap(find.text('TKT-UNMOUNT'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Verifikasi'));
      await tester.tap(find.text('Verifikasi'));
      await tester.pump();

      // Unmount seluruh AdminDashboard beserta ScaffoldMessenger sebelum mutasi selesai.
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pump();

      updateCompleter.complete();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'admin memuat nama pelapor melalui getReporterName saat reporterName kosong dan fallback jika tidak ditemukan',
    (tester) async {
      final newReport = _report('TKT-NO-PII', 'sedang', reporterName: '');
      final missingNameReport = _report(
        'TKT-NO-NAME',
        'rendah',
        reporterName: '',
      );
      final repository = _FakeReportRepository([newReport, missingNameReport])
        ..reporterNames['TKT-NO-PII'] = 'Budi Santoso';

      await tester.pumpWidget(
        Provider<ReportRepository>.value(
          value: repository,
          child: const MaterialApp(home: AdminDashboard(user: _admin)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('TKT-NO-PII'), 200);
      await tester.ensureVisible(find.text('TKT-NO-PII'));
      await tester.tap(find.text('TKT-NO-PII'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Pelapor: Budi Santoso'), findsOneWidget);

      await tester.tap(find.text('TKT-NO-PII'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('TKT-NO-NAME'), 200);
      await tester.ensureVisible(find.text('TKT-NO-NAME'));
      await tester.tap(find.text('TKT-NO-NAME'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Pelapor (mahasiswa) · 1 upvote'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'admin dapat membuka halaman Detail Tiket lengkap dari kartu laporan',
    (tester) async {
      final report = _report(
        'TKT-ADMIN-DETAIL',
        'tinggi',
        status: ReportStatus.verified,
        reporterName: 'Andi Wijaya',
      );
      final repository = _FakeReportRepository(
        [report],
        location: const CampusLocation(
          id: 'location-1',
          kodeRuangan: 'QR-101',
          namaGedung: 'Gedung A',
          namaRuangan: 'Ruang 101',
          lantai: 2,
        ),
      );

      await tester.pumpWidget(
        Provider<ReportRepository>.value(
          value: repository,
          child: const MaterialApp(home: AdminDashboard(user: _admin)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('TKT-ADMIN-DETAIL'), 200);
      await tester.tap(find.text('TKT-ADMIN-DETAIL'));
      await tester.pumpAndSettle();

      expect(find.text('Lokasi Lengkap'), findsOneWidget);
      expect(find.text('Detail Tiket'), findsOneWidget);

      await tester.ensureVisible(find.text('Detail Tiket'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Detail Tiket'));
      await tester.pumpAndSettle();

      expect(find.byType(ReportTrackingScreen), findsOneWidget);
      expect(find.text('Detail Tiket'), findsOneWidget);
      expect(find.text('Lantai 2'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Informasi Pelapor & Penanganan'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Andi Wijaya'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Riwayat Pembaruan'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Progres Penanganan'), findsOneWidget);
      expect(find.text('Riwayat Pembaruan'), findsOneWidget);
    },
  );

  testWidgets(
    'admin dapat memindahkan tugas dari teknisi A ke teknisi B dengan alasan',
    (tester) async {
      const tekA = AppUser(
        uid: 'tek-a',
        nama: 'Teknisi A',
        identityNumber: '199001012020011001',
        email: 'teka@usu.ac.id',
        subRole: 'teknisi',
        role: UserRole.teknisi,
      );
      const tekB = AppUser(
        uid: 'tek-b',
        nama: 'Teknisi B',
        identityNumber: '199001012020011002',
        email: 'tekb@usu.ac.id',
        subRole: 'teknisi',
        role: UserRole.teknisi,
      );
      final report = _report(
        'TKT-REASSIGN',
        'tinggi',
        status: ReportStatus.assigned,
        assignedTeknisiUid: 'tek-a',
        assignedTeknisiNama: 'Teknisi A',
      );
      final repository = _FakeReportRepository([report], users: [tekA, tekB]);
      final reportService = _FakeReportService();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<ReportRepository>.value(value: repository),
            Provider<ReportService>.value(value: reportService),
          ],
          child: const MaterialApp(home: AdminDashboard(user: _admin)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('TKT-REASSIGN'), 200);
      await tester.tap(find.text('TKT-REASSIGN'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Pindahkan Teknisi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pindahkan Teknisi'));
      await tester.pumpAndSettle();

      expect(find.text('Teknisi saat ini: Teknisi A'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Teknisi A'), findsNothing);
      expect(find.widgetWithText(ListTile, 'Teknisi B'), findsOneWidget);

      await tester.tap(find.widgetWithText(ListTile, 'Teknisi B'));
      await tester.pump();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Teknisi A sedang mengerjakan tugas mendesak lain.',
      );
      await tester.pump();
      await tester.tap(find.text('Pindahkan'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(reportService.calls, [
        (
          reportId: 'TKT-REASSIGN',
          actorUid: 'admin-1',
          newStatus: ReportStatus.assigned,
          catatan: 'Teknisi A sedang mengerjakan tugas mendesak lain.',
          assignedTeknisiUid: 'tek-b',
        ),
      ]);
      expect(
        find.text('Tugas TKT-REASSIGN dipindahkan ke Teknisi B.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'admin memindahkan tiket in_progress menampilkan pesan saat tidak ada teknisi lain',
    (tester) async {
      const tekA = AppUser(
        uid: 'tek-a',
        nama: 'Teknisi A',
        identityNumber: '199001012020011001',
        email: 'teka@usu.ac.id',
        subRole: 'teknisi',
        role: UserRole.teknisi,
      );
      final report = _report(
        'TKT-SOLO-TEK',
        'sedang',
        status: ReportStatus.inProgress,
        assignedTeknisiUid: 'tek-a',
        assignedTeknisiNama: 'Teknisi A',
      );
      final repository = _FakeReportRepository([report], users: [tekA]);
      final reportService = _FakeReportService();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<ReportRepository>.value(value: repository),
            Provider<ReportService>.value(value: reportService),
          ],
          child: const MaterialApp(home: AdminDashboard(user: _admin)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('TKT-SOLO-TEK'), 200);
      await tester.tap(find.text('TKT-SOLO-TEK'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Pindahkan Teknisi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pindahkan Teknisi'));
      await tester.pumpAndSettle();

      expect(
        find.text('Tidak ada teknisi lain yang tersedia.'),
        findsOneWidget,
      );
      final submitButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Pindahkan'),
      );
      expect(submitButton.onPressed, isNull);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(reportService.calls, isEmpty);
    },
  );
}

const _admin = AppUser(
  uid: 'admin-1',
  nama: 'Admin Uji',
  identityNumber: '0001',
  email: 'admin@example.com',
  subRole: 'admin',
  role: UserRole.admin,
);

Report _report(
  String ticketNumber,
  String priority, {
  ReportStatus status = ReportStatus.reported,
  bool confirmed = false,
  String categoryId = 'cat-ac',
  String namaObjek = 'AC',
  String fotoSebelumUrl = '',
  String? fotoSesudahUrl,
  String reporterName = 'Pelapor',
  String? assignedTeknisiUid,
  String? assignedTeknisiNama,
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
  categoryId: categoryId,
  namaObjek: namaObjek,
  prioritas: priority,
  prioritasRank: Report.priorityRankFor(priority),
  targetSlaJam: 6,
  deskripsi: 'AC tidak dingin.',
  fotoSebelumUrl: fotoSebelumUrl,
  fotoSesudahUrl: fotoSesudahUrl,
  status: status,
  assignedTeknisiUid: assignedTeknisiUid,
  assignedTeknisiNama: assignedTeknisiNama,
  upvotesCount: 1,
  supporterUids: const ['reporter-1'],
  confirmedByReporter: confirmed,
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
  _FakeReportRepository(
    this.reports, {
    this.users = const [],
    this.reportsError,
    this.location,
  });

  final List<Report> reports;
  final List<AppUser> users;
  Object? reportsError;
  final CampusLocation? location;
  int watchReportsCalls = 0;
  final List<String> sentMessages = [];
  final Map<String, ReportFeedback> feedbacks = {};
  final Map<String, String> reporterNames = {};
  final List<({String uid, UserRole role, String subRole})> roleUpdates = [];

  @override
  Stream<List<Report>> watchReportsForAdmin({
    ReportStatus? status,
    String? prioritas,
  }) {
    watchReportsCalls++;
    if (reportsError != null) return Stream.error(reportsError!);
    return Stream.value(
      reports
          .where(
            (report) =>
                (status == null || report.status == status) &&
                (prioritas == null || report.prioritas == prioritas),
          )
          .toList(),
    );
  }

  @override
  Stream<List<AppUser>> watchAllUsers() => Stream.value(users);

  @override
  Future<void> updateUserRole({
    required String uid,
    required UserRole role,
    required String subRole,
  }) async {
    roleUpdates.add((uid: uid, role: role, subRole: subRole));
  }

  @override
  Stream<List<ReportChatMessage>> watchChatMessages(String reportId) =>
      Stream.value(const <ReportChatMessage>[]);

  @override
  Stream<ReportFeedback?> watchReportFeedback(
    String reportId,
    String reporterUid,
  ) => Stream.value(feedbacks[reportId]);

  @override
  Future<void> markChatRead({
    required String reportId,
    required String readerUid,
  }) async {}

  @override
  Future<String?> getReporterName(Report report) async {
    final inline = report.reporterName.trim();
    if (inline.isNotEmpty) return inline;
    return reporterNames[report.id];
  }

  @override
  Future<void> sendChatMessage({
    required String reportId,
    required AppUser sender,
    required String text,
    String? photoRef,
  }) async {
    sentMessages.add(text);
  }

  @override
  Stream<Report?> watchReport(String id) => Stream.value(
    reports.where((r) => r.id == id).firstOrNull,
  );

  @override
  Stream<List<ReportLog>> watchLogs(String reportId) =>
      Stream.value(const <ReportLog>[]);

  @override
  Future<CampusLocation?> getLocationById(String locationId) async => location;

  @override
  Future<List<AppUser>> listTeknisi() async =>
      users.where((user) => user.role == UserRole.teknisi).toList();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeReportService implements ReportService {
  final List<
    ({
      String reportId,
      String actorUid,
      ReportStatus newStatus,
      String catatan,
      String? assignedTeknisiUid,
    })
  >
  calls = [];
  Completer<void>? updateCompleter;

  @override
  Future<void> updateReportStatus({
    required String reportId,
    required String actorUid,
    required ReportStatus newStatus,
    required String catatan,
    String? assignedTeknisiUid,
    String? fotoSesudahUrl,
  }) async {
    final pending = updateCompleter;
    if (pending != null) await pending.future;
    calls.add((
      reportId: reportId,
      actorUid: actorUid,
      newStatus: newStatus,
      catatan: catatan,
      assignedTeknisiUid: assignedTeknisiUid,
    ));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
