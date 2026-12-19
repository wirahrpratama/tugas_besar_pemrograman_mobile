import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sifasilitas/models/report_models.dart';
import 'package:sifasilitas/screens/tracking/report_chat_screen.dart';
import 'package:sifasilitas/screens/tracking/report_tracking_screen.dart';
import 'package:sifasilitas/screens/tracking/widgets/tracking_role_cards.dart';
import 'package:sifasilitas/services/photo_store.dart';
import 'package:sifasilitas/services/report_repository.dart';
import 'package:sifasilitas/services/report_service.dart';
import 'package:sifasilitas/theme/app_theme.dart';

import 'fake_tracking_deps.dart';

void main() {
  Future<void> pumpTracking(
    WidgetTester tester, {
    Report? report,
    String? reportId,
    AppUser user = trackingPelaporUser,
    required FakeTrackingRepository repo,
    FakeTrackingService? service,
    FakeTrackingPhotoStore? photoStore,
  }) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ReportRepository>.value(value: repo),
          Provider<ReportService>.value(
            value: service ?? FakeTrackingService(),
          ),
          Provider<PhotoStore>.value(
            value: photoStore ?? FakeTrackingPhotoStore(),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: ReportTrackingScreen(
            report: report,
            reportId: reportId,
            user: user,
          ),
        ),
      ),
    );
  }

  group('ReportTrackingScreen stream states & caching', () {
    testWidgets('menampilkan loading lalu laporan tidak ditemukan saat null', (
      tester,
    ) async {
      final controller = StreamController<Report?>();
      addTearDown(controller.close);
      final repo = FakeTrackingRepository()
        ..reportStreamOverride = controller.stream;

      await pumpTracking(tester, reportId: 'missing-id', repo: repo);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      controller.add(null);
      await tester.pumpAndSettle();

      expect(find.text('Laporan tidak ditemukan.'), findsOneWidget);
    });

    testWidgets(
      'beralih ke pesan tidak ditemukan jika tiket dihapus saat dilihat',
      (tester) async {
        final controller = StreamController<Report?>();
        addTearDown(controller.close);
        final initial = makeTrackingReport();
        final repo = FakeTrackingRepository(initialReport: initial)
          ..reportStreamOverride = controller.stream;

        await pumpTracking(tester, report: initial, repo: repo);
        await tester.pump();
        expect(find.text('#TKT-20261204-AB12CD'), findsOneWidget);

        controller.add(null);
        await tester.pumpAndSettle();

        expect(find.text('Laporan tidak ditemukan.'), findsOneWidget);
      },
    );

    testWidgets('menampilkan pesan error saat stream laporan gagal', (
      tester,
    ) async {
      final repo = FakeTrackingRepository()
        ..reportStreamOverride = Stream<Report?>.error(
          Exception('network error'),
        );

      await pumpTracking(tester, reportId: 'rep-err', repo: repo);
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Status laporan gagal dimuat. Periksa koneksi lalu coba lagi.',
        ),
        findsOneWidget,
      );
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    testWidgets(
      'tombol Coba lagi berlangganan ulang stream tracking setelah error',
      (tester) async {
        final report = makeTrackingReport(
          id: 'rep-retry',
          ticketNumber: 'TKT-20261204-RETRY',
        );
        final repo = FakeTrackingRepository(initialReport: report)
          ..reportStreamOverride = Stream<Report?>.error(
            Exception('network error'),
          );

        await pumpTracking(tester, reportId: 'rep-retry', repo: repo);
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Status laporan gagal dimuat. Periksa koneksi lalu coba lagi.',
          ),
          findsOneWidget,
        );
        expect(repo.watchReportCalls, 1);
        expect(repo.watchLogsCalls, 1);

        repo.reportStreamOverride = null;
        await tester.tap(find.text('Coba lagi'));
        await tester.pumpAndSettle();

        expect(repo.watchReportCalls, 2);
        expect(repo.watchLogsCalls, 2);
        expect(find.text('#TKT-20261204-RETRY'), findsOneWidget);
      },
    );

    testWidgets(
      'cache stream agar rebuild tidak berlangganan ulang kecuali reportId berubah',
      (tester) async {
        final repo1 = FakeTrackingRepository(
          initialReport: makeTrackingReport(id: 'rep-1'),
        );
        final repo2 = FakeTrackingRepository(
          initialReport: makeTrackingReport(
            id: 'rep-2',
            ticketNumber: 'TKT-20261204-SECOND',
          ),
        );

        var activeReportId = 'rep-1';
        var activeRepo = repo1;
        late StateSetter outerSetState;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              outerSetState = setState;
              return MultiProvider(
                providers: [
                  Provider<ReportRepository>.value(value: activeRepo),
                  Provider<ReportService>.value(value: FakeTrackingService()),
                  Provider<PhotoStore>.value(value: FakeTrackingPhotoStore()),
                ],
                child: MaterialApp(
                  home: ReportTrackingScreen(
                    reportId: activeReportId,
                    user: trackingPelaporUser,
                  ),
                ),
              );
            },
          ),
        );
        await tester.pumpAndSettle();

        expect(repo1.watchReportCalls, 1);
        expect(repo1.watchLogsCalls, 1);

        // Rebuild dengan reportId dan repository yang sama.
        outerSetState(() {});
        await tester.pump();
        expect(repo1.watchReportCalls, 1);
        expect(repo1.watchLogsCalls, 1);

        // Ganti reportId dan repository -> wajib re-subscribe.
        outerSetState(() {
          activeReportId = 'rep-2';
          activeRepo = repo2;
        });
        await tester.pumpAndSettle();
        expect(repo2.watchReportCalls, 1);
        expect(repo2.watchLogsCalls, 1);
        expect(find.text('#TKT-20261204-SECOND'), findsOneWidget);
      },
    );
  });

  group('Ringkasan laporan, chip info, SLA & foto', () {
    testWidgets(
      'menampilkan metadata lengkap, SLA terlewat, dan pratinjau foto sebelum & sesudah',
      (tester) async {
        final report = makeTrackingReport(
          status: ReportStatus.inProgress,
          fotoSebelumUrl: 'photo:before-1',
          fotoSesudahUrl: 'photo:after-1',
          assignedTeknisiUid: 'tek-1',
          assignedTeknisiNama: 'Pak Budi',
          upvotesCount: 4,
          slaDeadline: DateTime(2020, 1, 1, 12, 0),
        );
        final repo = FakeTrackingRepository(initialReport: report);
        final photoStore = FakeTrackingPhotoStore();

        await pumpTracking(
          tester,
          report: report,
          repo: repo,
          photoStore: photoStore,
        );
        await tester.pumpAndSettle();

        expect(find.text('#TKT-20261204-AB12CD'), findsOneWidget);
        expect(find.text('AC & Pendingin Ruangan'), findsOneWidget);
        expect(find.text('Ruang 101, Gedung A'), findsOneWidget);
        expect(find.text('Prioritas tinggi'), findsOneWidget);
        expect(find.text('QR-GDA-101'), findsOneWidget);
        expect(find.text('Target SLA 6 jam'), findsOneWidget);
        expect(find.textContaining('Melewati SLA'), findsOneWidget);
        expect(find.text('4 dukungan'), findsOneWidget);
        expect(find.text('Pak Budi'), findsOneWidget);
        expect(find.text('Foto kerusakan awal'), findsOneWidget);
        expect(find.text('Bukti foto setelah perbaikan'), findsOneWidget);
        expect(
          photoStore.loadedRefs,
          containsAll(['photo:before-1', 'photo:after-1']),
        );

        // Ketuk foto kerusakan awal untuk membuka pratinjau.
        await tester.ensureVisible(find.text('Foto kerusakan awal'));
        await tester.tap(
          find.bySemanticsLabel('Foto kerusakan awal. Ketuk untuk memperbesar'),
        );
        await tester.pumpAndSettle();
        expect(find.byType(InteractiveViewer), findsOneWidget);
        expect(find.text('100%'), findsOneWidget);

        await tester.tap(find.byTooltip('Perbesar'));
        await tester.pumpAndSettle();
        expect(find.text('150%'), findsOneWidget);

        await tester.tap(find.byTooltip('Reset zoom'));
        await tester.pumpAndSettle();
        expect(find.text('100%'), findsOneWidget);

        // Ketuk dua kali untuk zoom cepat dan kembalikan ke 100%.
        final viewer = find.byType(InteractiveViewer);
        await tester.tap(viewer);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(viewer);
        await tester.pumpAndSettle();
        expect(find.text('250%'), findsOneWidget);

        await tester.tap(viewer);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(viewer);
        await tester.pumpAndSettle();
        expect(find.text('100%'), findsOneWidget);

        await tester.tap(find.byTooltip('Tutup pratinjau'));
        await tester.pumpAndSettle();
        expect(find.byType(InteractiveViewer), findsNothing);
      },
    );

    testWidgets(
      'tidak merender blok foto bila referensi foto kosong atau spasi saja',
      (tester) async {
        final report = makeTrackingReport(
          fotoSebelumUrl: '   ',
          fotoSesudahUrl: '  ',
        );
        final repo = FakeTrackingRepository(initialReport: report);

        await pumpTracking(tester, report: report, repo: repo);
        await tester.pumpAndSettle();

        expect(find.text('Foto kerusakan awal'), findsNothing);
        expect(find.text('Bukti foto setelah perbaikan'), findsNothing);
      },
    );

    testWidgets(
      'menampilkan waktu pembatalan saat status cancelled dan cancelledAt terisi',
      (tester) async {
        final report = makeTrackingReport(
          status: ReportStatus.cancelled,
          cancelledAt: DateTime(2026, 12, 5, 11, 20),
        );
        final repo = FakeTrackingRepository(initialReport: report);

        await pumpTracking(tester, report: report, repo: repo);
        await tester.pumpAndSettle();

        expect(find.textContaining('Dibatalkan 5 Des 2026'), findsOneWidget);
      },
    );
  });

  group('Progres penanganan & riwayat aktivitas', () {
    testWidgets(
      'menampilkan jalur rejected setelah verified bila log mencatat verifikasi',
      (tester) async {
        final report = makeTrackingReport(status: ReportStatus.rejected);
        final repo = FakeTrackingRepository(
          initialReport: report,
          initialLogs: [
            ReportLog(
              id: 'l1',
              actorUid: 'pelapor-1',
              actorNama: 'Rafi Andara',
              actorRole: UserRole.pelapor,
              statusLama: null,
              statusBaru: ReportStatus.reported,
              catatan: 'Laporan awal dibuat.',
              createdAt: DateTime(2026, 12, 4, 8, 30),
            ),
            ReportLog(
              id: 'l2',
              actorUid: 'admin-1',
              actorNama: 'Admin Fasilitas',
              actorRole: UserRole.admin,
              statusLama: ReportStatus.reported,
              statusBaru: ReportStatus.verified,
              catatan: 'Diverifikasi admin.',
              createdAt: DateTime(2026, 12, 4, 9, 0),
            ),
            ReportLog(
              id: 'l3',
              actorUid: 'admin-1',
              actorNama: 'Admin Fasilitas',
              actorRole: UserRole.admin,
              statusLama: ReportStatus.verified,
              statusBaru: ReportStatus.rejected,
              catatan: 'Duplikat aset lama.',
              createdAt: DateTime(2026, 12, 4, 9, 15),
            ),
          ],
        );

        await pumpTracking(tester, report: report, repo: repo);
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Progres Penanganan'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Terverifikasi'), findsWidgets);
        expect(find.text('Laporan ini tidak dapat diproses.'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Riwayat Pembaruan'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.text('Admin Fasilitas (Admin) • 4 Des 2026, 09:15'),
          findsOneWidget,
        );
        expect(find.text('Duplikat aset lama.'), findsOneWidget);
      },
    );

    testWidgets(
      'riwayat pembaruan membedakan log konfirmasi dan penolakan pelapor',
      (tester) async {
        final report = makeTrackingReport(
          status: ReportStatus.resolved,
          confirmedByReporter: true,
        );
        final repo = FakeTrackingRepository(
          initialReport: report,
          initialLogs: [
            ReportLog(
              id: 'l1',
              actorUid: 'pelapor-1',
              actorNama: 'Rafi Andara',
              actorRole: UserRole.pelapor,
              statusLama: ReportStatus.resolved,
              statusBaru: ReportStatus.inProgress,
              catatan: 'AC masih berisik.',
              createdAt: DateTime(2026, 12, 4, 10, 0),
            ),
            ReportLog(
              id: 'l2',
              actorUid: 'pelapor-1',
              actorNama: 'Rafi Andara',
              actorRole: UserRole.pelapor,
              statusLama: ReportStatus.resolved,
              statusBaru: ReportStatus.resolved,
              catatan: 'Sudah dingin kembali.',
              createdAt: DateTime(2026, 12, 4, 12, 0),
            ),
          ],
        );

        await pumpTracking(tester, report: report, repo: repo);
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Riwayat Pembaruan'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.text('Perbaikan Ditolak Pelapor · Dikerjakan Ulang'),
          findsOneWidget,
        );
        expect(find.text('Perbaikan Dikonfirmasi Pelapor'), findsOneWidget);
      },
    );

    testWidgets('menampilkan status error dan kosong pada Riwayat Pembaruan', (
      tester,
    ) async {
      final report = makeTrackingReport(status: ReportStatus.verified);
      final errorRepo = FakeTrackingRepository(initialReport: report)
        ..logsStreamOverride = Stream<List<ReportLog>>.error(Exception('fail'));

      await pumpTracking(tester, report: report, repo: errorRepo);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Riwayat Pembaruan'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Riwayat pembaruan gagal dimuat.'), findsOneWidget);

      final emptyRepo = FakeTrackingRepository(
        initialReport: report,
        initialLogs: const [],
      );
      await pumpTracking(tester, report: report, repo: emptyRepo);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Riwayat Pembaruan'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Belum ada pembaruan status tambahan.'), findsOneWidget);
    });
  });

  group('Konfirmasi penyelesaian, pembatalan, feedback & chat', () {
    testWidgets(
      'pelapor asli dapat mengonfirmasi selesai dan menolak dengan alasan',
      (tester) async {
        final report = makeTrackingReport(status: ReportStatus.resolved);
        final repo = FakeTrackingRepository(initialReport: report);
        final service = FakeTrackingService();

        await pumpTracking(
          tester,
          report: report,
          repo: repo,
          service: service,
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Ya, perbaikan selesai'));
        await tester.pumpAndSettle();

        expect(service.confirmCalls, hasLength(1));
        expect(service.confirmCalls.first['diterima'], isTrue);
        expect(find.text('Perbaikan berhasil dikonfirmasi.'), findsOneWidget);

        // Bersihkan SnackBar pertama agar SnackBar kedua langsung tampil.
        ScaffoldMessenger.of(
          tester.element(find.byType(ReportTrackingScreen)),
        ).clearSnackBars();
        await tester.pumpAndSettle();

        await tester.tap(find.text('Belum selesai'));
        await tester.pumpAndSettle();

        // Tombol kirim alasan nonaktif sebelum teks diisi.
        final submitReasonBtn = find.widgetWithText(
          FilledButton,
          'Kirim alasan',
        );
        expect(tester.widget<FilledButton>(submitReasonBtn).onPressed, isNull);

        await tester.enterText(
          find.byType(TextField),
          '  AC masih mengeluarkan bunyi keras  ',
        );
        await tester.pump();
        await tester.tap(submitReasonBtn);
        await tester.pumpAndSettle();

        expect(service.confirmCalls, hasLength(2));
        expect(service.confirmCalls.last['diterima'], isFalse);
        expect(
          service.confirmCalls.last['catatan'],
          'AC masih mengeluarkan bunyi keras',
        );
        expect(
          find.text('Laporan dikembalikan untuk perbaikan lanjutan.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'menampilkan pesan error rapi bila konfirmasi melempar StateError',
      (tester) async {
        final report = makeTrackingReport(status: ReportStatus.resolved);
        final repo = FakeTrackingRepository(initialReport: report);
        final service = FakeTrackingService()
          ..confirmError = StateError('Koneksi terputus.');

        await pumpTracking(
          tester,
          report: report,
          repo: repo,
          service: service,
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Ya, perbaikan selesai'));
        await tester.pumpAndSettle();

        expect(
          find.text('Konfirmasi gagal disimpan: Koneksi terputus.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'SnackBar konfirmasi tetap tampil meski kartu ter-unmount oleh update stream saat await',
      (tester) async {
        final report = makeTrackingReport(status: ReportStatus.resolved);
        final controller = StreamController<Report?>();
        addTearDown(controller.close);
        final repo = FakeTrackingRepository(initialReport: report)
          ..reportStreamOverride = controller.stream;
        final confirmPending = Completer<void>();
        final service = FakeTrackingService()..confirmPending = confirmPending;

        await pumpTracking(
          tester,
          report: report,
          repo: repo,
          service: service,
        );
        controller.add(report);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Ya, perbaikan selesai'));
        await tester.pump();

        // Stream memancarkan status sudah dikonfirmasi sebelum confirmResolution selesai.
        controller.add(
          makeTrackingReport(
            status: ReportStatus.resolved,
            confirmedByReporter: true,
          ),
        );
        await tester.pump();
        expect(find.text('Ya, perbaikan selesai'), findsNothing);

        confirmPending.complete();
        await tester.pumpAndSettle();

        expect(find.text('Perbaikan berhasil dikonfirmasi.'), findsOneWidget);
      },
    );

    testWidgets(
      'kartu penilaian memvalidasi bintang, tidak re-subscribe stream, dan menampilkan feedback tersimpan',
      (tester) async {
        final report = makeTrackingReport(
          status: ReportStatus.resolved,
          confirmedByReporter: true,
        );
        final feedbackController = StreamController<ReportFeedback?>();
        addTearDown(feedbackController.close);
        final repo = FakeTrackingRepository(initialReport: report)
          ..feedbackStreamOverride = feedbackController.stream;

        await pumpTracking(tester, report: report, repo: repo);
        await tester.pump();

        // Saat stream masih menunggu, tampilkan loading alih-alih form kosong.
        expect(find.text('Bagaimana hasil perbaikannya?'), findsNothing);

        feedbackController.add(null);
        await tester.pumpAndSettle();

        expect(repo.watchFeedbackCalls, 1);

        // Kirim tanpa memilih bintang -> tampilkan validasi.
        await tester.scrollUntilVisible(
          find.text('Kirim penilaian'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kirim penilaian'));
        await tester.pump();
        expect(find.text('Pilih rating 1 sampai 5 bintang.'), findsOneWidget);

        ScaffoldMessenger.of(
          tester.element(find.byType(ReportTrackingScreen)),
        ).clearSnackBars();
        await tester.pumpAndSettle();

        // Pilih 5 bintang -> tidak boleh memanggil watchReportFeedback lagi.
        await tester.scrollUntilVisible(
          find.byTooltip('5 bintang'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('5 bintang'));
        await tester.pump();
        expect(repo.watchFeedbackCalls, 1);

        await tester.enterText(find.byType(TextField), '  Cepat dan rapi.  ');
        await tester.scrollUntilVisible(
          find.text('Kirim penilaian'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kirim penilaian'));
        await tester.pumpAndSettle();

        expect(repo.submittedFeedbacks, [
          {
            'reportId': 'rep-1',
            'reporterUid': 'pelapor-1',
            'rating': 5,
            'comment': 'Cepat dan rapi.',
          },
        ]);
        expect(
          find.text('Penilaian berhasil dikirim. Terima kasih!'),
          findsOneWidget,
        );

        // Saat dokumen feedback masuk dari stream -> tampilkan ringkasan read-only.
        feedbackController.add(
          const ReportFeedback(
            reporterUid: 'pelapor-1',
            rating: 5,
            comment: 'Cepat dan rapi.',
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Terima kasih atas penilaian Anda'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(find.text('Terima kasih atas penilaian Anda'), findsOneWidget);
        expect(find.text('Cepat dan rapi.'), findsOneWidget);
      },
    );

    testWidgets(
      'pembatalan dan konfirmasi tidak muncul untuk pendukung, tapi kartu chat tetap tersedia',
      (tester) async {
        final report = makeTrackingReport(
          status: ReportStatus.reported,
          upvotesCount: 2,
          supporterUids: const ['pelapor-1', 'pelapor-2'],
        );
        final repo = FakeTrackingRepository(initialReport: report);

        await pumpTracking(
          tester,
          report: report,
          user: trackingSupporterUser,
          repo: repo,
        );
        await tester.pumpAndSettle();

        expect(find.text('Perlu koreksi?'), findsNothing);
        expect(find.text('Chat Admin'), findsOneWidget);

        await tester.tap(find.text('Chat Admin'));
        await tester.pumpAndSettle();
        expect(find.byType(ReportChatScreen), findsOneWidget);
      },
    );

    testWidgets(
      'admin melihat tombol Chat Pelapor dan dapat membuka layar chat',
      (tester) async {
        final report = makeTrackingReport(status: ReportStatus.inProgress);
        final repo = FakeTrackingRepository(initialReport: report);

        await pumpTracking(
          tester,
          report: report,
          user: trackingAdminUser,
          repo: repo,
        );
        await tester.pumpAndSettle();

        expect(find.text('Komunikasi dengan Pelapor'), findsOneWidget);
        await tester.tap(find.text('Chat Pelapor'));
        await tester.pumpAndSettle();

        expect(find.byType(ReportChatScreen), findsOneWidget);
        expect(find.text('Chat Pelapor'), findsWidgets);
      },
    );

    testWidgets(
      'tata letak bebas overflow pada layar HP 360 dp dengan teks panjang',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final longReport = Report(
          id: 'rep-long',
          ticketNumber: 'TKT-20261204-PANJANG99',
          reporterUid: 'pelapor-1',
          reporterName: 'Rafi Andara Nasution Mahasiswa Informatika',
          reporterSubRole: 'mahasiswa',
          locationId: 'loc-1',
          kodeRuangan: 'QR-GEDUNG-FAS-ILKOM-TI-LT3-LAB-A101',
          namaGedung: 'Gedung A Fakultas Ilmu Komputer dan Teknologi Informasi',
          namaRuangan: 'Laboratorium Pemrograman Mobile Lantai Tiga',
          categoryId: 'cat_ruang_kelas',
          namaObjek: 'Ruang Kelas (Kursi, Meja, Pintu, Papan Tulis)',
          prioritas: 'darurat',
          prioritasRank: 1,
          targetSlaJam: 24,
          deskripsi:
              'Kerusakan fasilitas yang cukup panjang untuk memastikan seluruh teks membungkus rapi tanpa overflow di layar 360 dp.',
          fotoSebelumUrl: 'photo:before-360',
          fotoSesudahUrl: 'photo:after-360',
          status: ReportStatus.resolved,
          assignedTeknisiUid: 'tek-1',
          assignedTeknisiNama:
              'Teknisi Lapangan Spesialis Pendingin dan Kelistrikan Kampus',
          upvotesCount: 12,
          supporterUids: const ['pelapor-1'],
          confirmedByReporter: false,
          createdAt: DateTime(2026, 12, 4, 8, 0),
          slaDeadline: DateTime(2020, 1, 1, 10, 0),
          updatedAt: DateTime(2026, 12, 4, 10, 0),
        );
        final repo = FakeTrackingRepository(
          initialReport: longReport,
          initialLogs: [
            ReportLog(
              id: 'l1',
              actorUid: 'tek-1',
              actorNama:
                  'Teknisi Lapangan Spesialis Pendingin dan Kelistrikan Kampus',
              actorRole: UserRole.teknisi,
              statusLama: ReportStatus.inProgress,
              statusBaru: ReportStatus.resolved,
              catatan: 'Perbaikan selesai dan sudah diuji.',
              createdAt: DateTime(2026, 12, 4, 10, 0),
            ),
          ],
        );

        await pumpTracking(tester, report: longReport, repo: repo);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Tampilan Detail Peran Admin & Teknisi', () {
    testWidgets(
      'admin melihat Detail Tiket lengkap termasuk lokasi, info pelapor, aksi tindak lanjut, feedback, dan log',
      (tester) async {
        final report = makeTrackingReport(
          status: ReportStatus.reported,
          upvotesCount: 3,
          assignedTeknisiNama: 'Teknisi Andi',
        );
        final repo = FakeTrackingRepository(
          initialReport: report,
          initialLocation: const CampusLocation(
            id: 'loc-r101',
            kodeRuangan: 'QR-GDA-101',
            namaGedung: 'Gedung A',
            namaRuangan: 'Ruang 101',
            lantai: 3,
          ),
          initialLogs: [
            ReportLog(
              id: 'l1',
              actorUid: 'pelapor-1',
              actorNama: 'Rafi Andara',
              actorRole: UserRole.pelapor,
              statusLama: null,
              statusBaru: ReportStatus.reported,
              catatan: 'Laporan dibuat.',
              createdAt: DateTime(2026, 12, 4, 8, 30),
            ),
          ],
        );
        final service = FakeTrackingService();

        await pumpTracking(
          tester,
          report: report,
          user: trackingAdminUser,
          repo: repo,
          service: service,
        );
        await tester.pumpAndSettle();

        expect(find.text('Detail Tiket'), findsOneWidget);
        expect(find.text('Lokasi Lengkap'), findsOneWidget);
        expect(find.text('Lantai 3'), findsOneWidget);
        expect(find.text('Chat Pelapor'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Tindak Lanjut Admin'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Tindak Lanjut Admin'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Verifikasi'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Verifikasi'), findsOneWidget);
        expect(find.text('Tolak'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Informasi Pelapor & Penanganan'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Rafi Andara'), findsOneWidget);
        expect(find.text('3 pelapor'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AdminTicketInfoCard),
            matching: find.text('Teknisi Andi'),
          ),
          findsOneWidget,
        );

        await tester.scrollUntilVisible(
          find.text('Riwayat Pembaruan'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Progres Penanganan'), findsOneWidget);
        expect(find.text('Riwayat Pembaruan'), findsOneWidget);
        expect(repo.watchLogsCalls, 1);

        await tester.scrollUntilVisible(
          find.text('Verifikasi'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Verifikasi'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Verifikasi'));
        await tester.pumpAndSettle();

        expect(service.statusUpdateCalls, hasLength(1));
        expect(
          service.statusUpdateCalls.single.newStatus,
          ReportStatus.verified,
        );
      },
    );

    testWidgets(
      'admin melihat Umpan balik Pelapor pada Detail Tiket yang sudah selesai dan dikonfirmasi',
      (tester) async {
        final resolvedReport = makeTrackingReport(
          status: ReportStatus.resolved,
          confirmedByReporter: true,
        );
        final repo = FakeTrackingRepository(
          initialReport: resolvedReport,
          initialFeedback: const ReportFeedback(
            reporterUid: 'pelapor-1',
            rating: 5,
            comment: 'Perbaikan sangat cepat.',
          ),
        );

        await pumpTracking(
          tester,
          report: resolvedReport,
          user: trackingAdminUser,
          repo: repo,
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Umpan balik Pelapor'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Umpan balik Pelapor'), findsOneWidget);
        expect(find.text('5/5'), findsOneWidget);
        expect(find.text('Perbaikan sangat cepat.'), findsOneWidget);
        expect(
          find.text('Sudah dikonfirmasi selesai oleh pelapor'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'teknisi melihat Detail Tugas dengan lokasi lengkap tanpa terpotong dan tanpa PII, chat, feedback, atau logs',
      (tester) async {
        final longLocationReport = Report(
          id: 'rep-tek-detail',
          ticketNumber: 'TKT-20261204-TEK001',
          reporterUid: 'pelapor-1',
          reporterName: 'Siti Rahmawati',
          reporterSubRole: 'mahasiswa',
          locationId: 'loc-tek-1',
          kodeRuangan: 'QR-TS-LAB-STRUKTUR-LANTAI3-UTARA',
          namaGedung: 'Gedung Teknik Sipil Sayap Utara Kompleks Akademik',
          namaRuangan: 'Laboratorium Struktur dan Material Bangunan Lantai Tiga',
          categoryId: 'cat_ac',
          namaObjek: 'AC & Pendingin Ruangan',
          prioritas: 'tinggi',
          prioritasRank: 2,
          targetSlaJam: 6,
          deskripsi: 'AC unit barat mengeluarkan bunyi bergetar dan mati.',
          fotoSebelumUrl: '',
          status: ReportStatus.assigned,
          assignedTeknisiUid: 'tek-1',
          assignedTeknisiNama: 'Teknisi Lapangan',
          upvotesCount: 5,
          supporterUids: const ['pelapor-1'],
          confirmedByReporter: false,
          createdAt: DateTime(2026, 12, 4, 8, 30),
          slaDeadline: DateTime(2026, 12, 4, 14, 30),
        );
        final repo = FakeTrackingRepository(
          initialReport: longLocationReport,
          initialLocation: const CampusLocation(
            id: 'loc-tek-1',
            kodeRuangan: 'QR-TS-LAB-STRUKTUR-LANTAI3-UTARA',
            namaGedung: 'Gedung Teknik Sipil Sayap Utara Kompleks Akademik',
            namaRuangan:
                'Laboratorium Struktur dan Material Bangunan Lantai Tiga',
            lantai: 3,
          ),
        );

        await pumpTracking(
          tester,
          report: longLocationReport,
          user: trackingTeknisiUser,
          repo: repo,
        );
        await tester.pumpAndSettle();

        expect(find.text('Detail Tugas'), findsOneWidget);
        expect(find.text('Lokasi Lengkap'), findsOneWidget);
        expect(
          find.text('Gedung Teknik Sipil Sayap Utara Kompleks Akademik'),
          findsOneWidget,
        );
        expect(
          find.text('Laboratorium Struktur dan Material Bangunan Lantai Tiga'),
          findsOneWidget,
        );
        expect(find.text('Lantai 3'), findsOneWidget);
        expect(
          find.text('QR-TS-LAB-STRUKTUR-LANTAI3-UTARA'),
          findsOneWidget,
        );
        expect(find.text('Prioritas tinggi'), findsOneWidget);
        expect(find.text('Target SLA 6 jam'), findsOneWidget);
        expect(find.text('Informasi Tugas'), findsOneWidget);
        expect(find.text('Pelapor (mahasiswa)'), findsOneWidget);
        expect(find.text('Progres Penanganan'), findsOneWidget);

        // Privasi & RBAC Firestore Rules: teknisi tidak boleh mengakses PII,
        // jumlah dukungan, chat, feedback, aksi admin, maupun subkoleksi logs.
        expect(repo.watchLogsCalls, 0);
        expect(find.textContaining('Siti Rahmawati'), findsNothing);
        expect(find.textContaining('dukungan'), findsNothing);
        expect(find.text('Chat Pelapor'), findsNothing);
        expect(find.text('Chat Admin'), findsNothing);
        expect(find.text('Umpan balik Pelapor'), findsNothing);
        expect(find.text('Riwayat Pembaruan'), findsNothing);
        expect(find.text('Verifikasi'), findsNothing);
        expect(find.text('Tugaskan Teknisi'), findsNothing);
        expect(find.text('Pindahkan Teknisi'), findsNothing);
        expect(find.text('Tolak'), findsNothing);
      },
    );

    testWidgets(
      'Detail Tiket Admin dan Detail Tugas Teknisi bebas overflow pada layar 360x800 dengan lokasi panjang',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final longReport = Report(
          id: 'rep-360-role',
          ticketNumber: 'TKT-20261204-LONG360',
          reporterUid: 'pelapor-1',
          reporterName: 'Rafi Andara Nasution Mahasiswa Informatika',
          reporterSubRole: 'mahasiswa',
          locationId: 'loc-long',
          kodeRuangan: 'QR-GEDUNG-FASILKOM-TI-LT3-LAB-PEMROGRAMAN-01',
          namaGedung:
              'Gedung A Fakultas Ilmu Komputer dan Teknologi Informasi',
          namaRuangan: 'Laboratorium Pemrograman Mobile Lantai Tiga Sayap Barat',
          categoryId: 'cat_ac',
          namaObjek: 'AC & Pendingin Ruangan',
          prioritas: 'darurat',
          prioritasRank: 1,
          targetSlaJam: 4,
          deskripsi:
              'Unit pendingin ruangan berbunyi keras dan mengeluarkan bau hangus.',
          fotoSebelumUrl: '',
          status: ReportStatus.reported,
          upvotesCount: 7,
          supporterUids: const ['pelapor-1'],
          confirmedByReporter: false,
          createdAt: DateTime(2026, 12, 4, 8, 0),
          slaDeadline: DateTime(2026, 12, 4, 12, 0),
        );
        final repo = FakeTrackingRepository(
          initialReport: longReport,
          initialLocation: const CampusLocation(
            id: 'loc-long',
            kodeRuangan: 'QR-GEDUNG-FASILKOM-TI-LT3-LAB-PEMROGRAMAN-01',
            namaGedung:
                'Gedung A Fakultas Ilmu Komputer dan Teknologi Informasi',
            namaRuangan:
                'Laboratorium Pemrograman Mobile Lantai Tiga Sayap Barat',
            lantai: 3,
          ),
        );

        await pumpTracking(
          tester,
          report: longReport,
          user: trackingAdminUser,
          repo: repo,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await pumpTracking(
          tester,
          report: longReport,
          user: trackingTeknisiUser,
          repo: repo,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'admin dapat memindahkan teknisi pada Detail Tiket in_progress tanpa overflow di 360x640 dan log tampil rapi',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        const tekB = AppUser(
          uid: 'tek-2',
          nama: 'Teknisi Budi',
          identityNumber: '199001012020011009',
          email: 'budi.tek@usu.ac.id',
          subRole: 'teknisi',
          role: UserRole.teknisi,
        );
        final report = makeTrackingReport(
          status: ReportStatus.inProgress,
          assignedTeknisiUid: trackingTeknisiUser.uid,
          assignedTeknisiNama: trackingTeknisiUser.nama,
        );
        final repo = FakeTrackingRepository(
          initialReport: report,
          initialTechnicians: const [trackingTeknisiUser, tekB],
          initialLogs: [
            ReportLog(
              id: 'log-reassign',
              actorUid: trackingAdminUser.uid,
              actorNama: trackingAdminUser.nama,
              actorRole: UserRole.admin,
              statusLama: ReportStatus.inProgress,
              statusBaru: ReportStatus.assigned,
              catatan:
                  'Teknisi dipindahkan dari Teknisi Lama ke Teknisi Lapangan',
              createdAt: DateTime(2026, 12, 4, 10, 0),
            ),
          ],
        );
        final service = FakeTrackingService();

        await pumpTracking(
          tester,
          report: report,
          user: trackingAdminUser,
          repo: repo,
          service: service,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.scrollUntilVisible(
          find.text('Teknisi Dipindahkan'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Teknisi Dipindahkan'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Pindahkan Teknisi'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Pindahkan Teknisi'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pindahkan Teknisi'));
        await tester.pumpAndSettle();

        expect(
          find.text('Teknisi saat ini: ${trackingTeknisiUser.nama}'),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(ListTile, trackingTeknisiUser.nama),
          findsNothing,
        );
        await tester.tap(find.widgetWithText(ListTile, 'Teknisi Budi'));
        await tester.pump();
        await tester.enterText(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          ),
          'Teknisi utama sedang tugas di gedung lain',
        );
        await tester.pump();
        await tester.tap(find.text('Pindahkan'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(service.statusUpdateCalls, hasLength(1));
        expect(
          service.statusUpdateCalls.single.newStatus,
          ReportStatus.assigned,
        );
        expect(
          service.statusUpdateCalls.single.assignedTeknisiUid,
          'tek-2',
        );
        expect(
          service.statusUpdateCalls.single.catatan,
          'Teknisi utama sedang tugas di gedung lain',
        );
      },
    );
  });
}
