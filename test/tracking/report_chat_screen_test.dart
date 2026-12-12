import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:sifasilitas/models/report_models.dart';
import 'package:sifasilitas/screens/tracking/report_chat_screen.dart';
import 'package:sifasilitas/services/photo_store.dart';
import 'package:sifasilitas/services/report_repository.dart';
import 'package:sifasilitas/theme/app_theme.dart';

import 'fake_tracking_deps.dart';

void main() {
  Future<void> pumpChat(
    WidgetTester tester, {
    Report? report,
    String? reportId,
    String? ticketNumber,
    AppUser user = trackingPelaporUser,
    Future<XFile?> Function()? pickPhoto,
    required FakeTrackingRepository repo,
    FakeTrackingPhotoStore? photoStore,
  }) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ReportRepository>.value(value: repo),
          Provider<PhotoStore>.value(
            value: photoStore ?? FakeTrackingPhotoStore(),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: ReportChatScreen(
            report: report,
            reportId: reportId,
            ticketNumber: ticketNumber,
            pickPhoto: pickPhoto,
            user: user,
          ),
        ),
      ),
    );
  }

  group('ReportChatScreen tampilan & status baca', () {
    testWidgets('menampilkan judul sesuai peran dan prioritas nomor tiket', (
      tester,
    ) async {
      final repo = FakeTrackingRepository();
      await pumpChat(
        tester,
        reportId: 'rep-99',
        ticketNumber: 'TKT-CUSTOM-01',
        user: trackingAdminUser,
        repo: repo,
      );
      await tester.pumpAndSettle();

      expect(find.text('Chat Pelapor'), findsOneWidget);
      expect(find.text('#TKT-CUSTOM-01'), findsOneWidget);
      expect(
        find.text(
          'Belum ada pesan. Sampaikan informasi tambahan tentang laporan ini.',
        ),
        findsOneWidget,
      );
      expect(repo.markedReadCalls, [
        {'reportId': 'rep-99', 'readerUid': 'admin-1'},
      ]);
    });

    testWidgets('menampilkan loading lalu error saat stream pesan gagal', (
      tester,
    ) async {
      final controller = StreamController<List<ReportChatMessage>>();
      addTearDown(controller.close);
      final repo = FakeTrackingRepository()
        ..chatStreamOverride = controller.stream;

      await pumpChat(tester, reportId: 'rep-1', repo: repo);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      controller.addError(Exception('offline'));
      await tester.pumpAndSettle();

      expect(
        find.text('Percakapan gagal dimuat. Periksa koneksi lalu coba lagi.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'merender gelembung pesan, fallback nama pelapor, waktu lokal, dan pratinjau foto',
      (tester) async {
        final utcTime = DateTime.utc(2026, 12, 4, 3, 5);
        final local = utcTime.toLocal();
        final expectedTime =
            '${local.day.toString().padLeft(2, '0')}/'
            '${local.month.toString().padLeft(2, '0')}/'
            '${local.year} '
            '${local.hour.toString().padLeft(2, '0')}:'
            '${local.minute.toString().padLeft(2, '0')}';

        final repo = FakeTrackingRepository(
          initialMessages: [
            ReportChatMessage(
              id: 'm1',
              senderUid: 'admin-1',
              senderName: 'Admin Fasilitas',
              senderRole: UserRole.admin,
              text: 'Teknisi segera menuju lokasi.',
              photoRef: 'photo:msg-img',
              createdAt: utcTime,
            ),
            const ReportChatMessage(
              id: 'm2',
              senderUid: 'pelapor-lain',
              senderName: '   ',
              senderRole: UserRole.pelapor,
              text: 'Terima kasih infonya.',
            ),
            const ReportChatMessage(
              id: 'm3',
              senderUid: 'pelapor-1',
              senderName: 'Rafi Andara',
              senderRole: UserRole.pelapor,
              text: 'Ditunggu ya min.',
            ),
          ],
        );

        await pumpChat(tester, report: makeTrackingReport(), repo: repo);
        await tester.pumpAndSettle();

        expect(find.text('Admin'), findsOneWidget);
        expect(find.text('Pelapor'), findsOneWidget);
        expect(find.text('Anda'), findsOneWidget);
        expect(find.text(expectedTime), findsOneWidget);

        // Ketuk foto pesan untuk membuka pratinjau zoomable.
        await tester.tap(find.byType(InkWell).first);
        await tester.pumpAndSettle();
        expect(find.text('Lampiran foto'), findsOneWidget);
        expect(find.byType(InteractiveViewer), findsOneWidget);
        expect(find.text('100%'), findsOneWidget);

        await tester.tap(find.byTooltip('Perbesar'));
        await tester.pumpAndSettle();
        expect(find.text('150%'), findsOneWidget);

        await tester.tap(find.byTooltip('Tutup pratinjau'));
        await tester.pumpAndSettle();
        expect(find.byType(InteractiveViewer), findsNothing);
      },
    );

    testWidgets(
      'menandai terbaca saat pesan baru dari lawan bicara datang, tidak saat pesan sendiri',
      (tester) async {
        final controller = StreamController<List<ReportChatMessage>>();
        addTearDown(controller.close);
        final repo = FakeTrackingRepository()
          ..chatStreamOverride = controller.stream;

        await pumpChat(tester, reportId: 'rep-1', repo: repo);
        await tester.pump();
        expect(repo.markedReadCalls, hasLength(1));

        // Pesan dari lawan bicara -> trigger markChatRead.
        controller.add(const [
          ReportChatMessage(
            id: 'm1',
            senderUid: 'admin-1',
            senderName: 'Admin',
            senderRole: UserRole.admin,
            text: 'Halo',
          ),
        ]);
        await tester.pump();
        await tester.pump();
        expect(repo.markedReadCalls, hasLength(2));

        // Pesan baru dari diri sendiri -> tidak memanggil markChatRead lagi.
        controller.add(const [
          ReportChatMessage(
            id: 'm1',
            senderUid: 'admin-1',
            senderName: 'Admin',
            senderRole: UserRole.admin,
            text: 'Halo',
          ),
          ReportChatMessage(
            id: 'm2',
            senderUid: 'pelapor-1',
            senderName: 'Rafi Andara',
            senderRole: UserRole.pelapor,
            text: 'Halo juga',
          ),
        ]);
        await tester.pump();
        await tester.pump();
        expect(repo.markedReadCalls, hasLength(2));
      },
    );
  });

  group('ReportChatScreen kirim pesan & lampiran', () {
    testWidgets(
      'mengabaikan spasi kosong, men-trim teks, dan menghapus input setelah terkirim',
      (tester) async {
        final repo = FakeTrackingRepository();
        await pumpChat(tester, reportId: 'rep-1', repo: repo);
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), '   ');
        await tester.tap(find.byTooltip('Kirim pesan'));
        await tester.pump();
        expect(repo.sentMessages, isEmpty);

        await tester.enterText(
          find.byType(TextField),
          '  Mohon dicek kembali.  ',
        );
        await tester.tap(find.byTooltip('Kirim pesan'));
        await tester.pumpAndSettle();

        expect(repo.sentMessages, [
          {
            'reportId': 'rep-1',
            'senderUid': 'pelapor-1',
            'text': 'Mohon dicek kembali.',
            'photoRef': null,
          },
        ]);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          isEmpty,
        );
      },
    );

    testWidgets(
      'menonaktifkan input & tombol selama upload foto berlangsung dan mencegah kirim ganda',
      (tester) async {
        final uploadCompleter = Completer<String>();
        final repo = FakeTrackingRepository();
        final photoStore = FakeTrackingPhotoStore()
          ..uploadPending = uploadCompleter;

        await pumpChat(
          tester,
          reportId: 'rep-1',
          repo: repo,
          photoStore: photoStore,
          pickPhoto: () async => XFile('/tmp/proof.jpg'),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Lampirkan foto'));
        await tester.pumpAndSettle();
        expect(find.text('Foto siap dikirim'), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'Lampiran terbaru');
        await tester.tap(find.byTooltip('Kirim pesan'));
        await tester.pump();

        expect(
          tester.widget<TextField>(find.byType(TextField)).enabled,
          isFalse,
        );
        final sendBtn = find.ancestor(
          of: find.byType(CircularProgressIndicator),
          matching: find.byType(IconButton),
        );
        expect(tester.widget<IconButton>(sendBtn).onPressed, isNull);

        uploadCompleter.complete('photo:uploaded-99');
        await tester.pumpAndSettle();

        expect(repo.sentMessages, [
          {
            'reportId': 'rep-1',
            'senderUid': 'pelapor-1',
            'text': 'Lampiran terbaru',
            'photoRef': 'photo:uploaded-99',
          },
        ]);
        expect(find.text('Foto siap dikirim'), findsNothing);
      },
    );

    testWidgets(
      'dapat membatalkan lampiran foto dan mempertahankan input jika pengiriman gagal',
      (tester) async {
        final repo = FakeTrackingRepository()
          ..sendMessageError = StateError('Koneksi gagal.');

        await pumpChat(
          tester,
          reportId: 'rep-1',
          repo: repo,
          pickPhoto: () async => XFile('/tmp/a.jpg'),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Lampirkan foto'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Hapus lampiran'));
        await tester.pumpAndSettle();
        expect(find.text('Foto siap dikirim'), findsNothing);

        await tester.enterText(find.byType(TextField), 'Pesan tertahan');
        await tester.tap(find.byTooltip('Kirim pesan'));
        await tester.pumpAndSettle();

        expect(
          find.text('Pesan gagal dikirim: Koneksi gagal.'),
          findsOneWidget,
        );
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          'Pesan tertahan',
        );
      },
    );

    testWidgets('menangani PlatformException saat memilih foto', (
      tester,
    ) async {
      final repo = FakeTrackingRepository();

      await pumpChat(
        tester,
        reportId: 'rep-1',
        repo: repo,
        pickPhoto: () async =>
            throw PlatformException(code: 'photo_access_denied'),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Lampirkan foto'));
      await tester.pumpAndSettle();
      expect(find.text('Galeri foto tidak dapat dibuka.'), findsOneWidget);
    });

    testWidgets(
      'mencegah tap ganda saat picker terbuka dan mengabaikan already_active',
      (tester) async {
        final repo = FakeTrackingRepository();
        final pickerPending = Completer<XFile?>();
        var pickCalls = 0;

        await pumpChat(
          tester,
          reportId: 'rep-double-pick',
          repo: repo,
          pickPhoto: () {
            pickCalls++;
            return pickerPending.future;
          },
        );
        await tester.pumpAndSettle();

        final attachBtn = find.widgetWithIcon(
          IconButton,
          Icons.attach_file_rounded,
        );
        await tester.tap(attachBtn);
        await tester.pump();

        expect(tester.widget<IconButton>(attachBtn).onPressed, isNull);
        await tester.tap(attachBtn, warnIfMissed: false);
        await tester.pump();
        expect(pickCalls, 1);

        pickerPending.completeError(PlatformException(code: 'already_active'));
        await tester.pumpAndSettle();

        expect(find.text('Galeri foto tidak dapat dibuka.'), findsNothing);
        expect(tester.widget<IconButton>(attachBtn).onPressed, isNotNull);
      },
    );

    testWidgets('menangani Exception umum saat memilih foto', (tester) async {
      final repo = FakeTrackingRepository();

      await pumpChat(
        tester,
        reportId: 'rep-2',
        repo: repo,
        pickPhoto: () async => throw Exception('picker error'),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Lampirkan foto'));
      await tester.pumpAndSettle();
      expect(find.text('Foto gagal dipilih. Coba lagi.'), findsOneWidget);
    });

    testWidgets('tata letak bebas overflow pada layar HP 360 dp', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final repo = FakeTrackingRepository(
        initialMessages: [
          ReportChatMessage(
            id: 'm1',
            senderUid: 'admin-1',
            senderName: 'Admin Fasilitas',
            senderRole: UserRole.admin,
            text:
                'Pesan cukup panjang untuk memeriksa wrapping gelembung pesan di layar selebar 360 dp.',
            photoRef: 'photo:chat-360',
            createdAt: DateTime(2026, 12, 4, 9, 0),
          ),
          ReportChatMessage(
            id: 'm2',
            senderUid: 'pelapor-1',
            senderName: 'Rafi Andara',
            senderRole: UserRole.pelapor,
            text: 'Baik min, foto ruangan terbaru sudah saya lampirkan.',
            createdAt: DateTime(2026, 12, 4, 9, 5),
          ),
        ],
      );

      await pumpChat(
        tester,
        reportId: 'rep-360',
        ticketNumber: 'TKT-20261204-PANJANG360',
        repo: repo,
        pickPhoto: () async => XFile('/tmp/preview-360.jpg'),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Lampirkan foto'));
      await tester.pumpAndSettle();

      expect(find.text('Foto siap dikirim'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
