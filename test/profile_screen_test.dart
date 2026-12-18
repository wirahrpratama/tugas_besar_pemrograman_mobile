import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sifasilitas/models/report_models.dart';
import 'package:sifasilitas/screens/profile/profile_screen.dart';
import 'package:sifasilitas/screens/profile/reporter_privacy_screen.dart';
import 'package:sifasilitas/services/auth_service.dart';
import 'package:sifasilitas/services/photo_store.dart';
import 'package:sifasilitas/services/report_repository.dart';

final _tinyPngBytes = Uint8List.fromList(<int>[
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

void main() {
  testWidgets(
    'profil Pelapor membuka ringkasan privasi dan bantuan hapus akun',
    (tester) async {
      const pelapor = AppUser(
        uid: 'rep-1',
        nama: 'Pelapor',
        identityNumber: '241402053',
        email: 'pelapor@email.com',
        subRole: 'mahasiswa',
        role: UserRole.pelapor,
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<AuthService>.value(value: _FakeAuthService(pelapor)),
            Provider<ReportRepository>.value(value: _FakeReportRepo(const [])),
          ],
          child: const MaterialApp(home: ProfileScreen(uid: 'rep-1')),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Privasi & Data'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Privasi & Data'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Privasi & Data'));
      await tester.pumpAndSettle();

      expect(find.text('Informasi penggunaan data'), findsOneWidget);
      expect(find.text('Klasifikasi AI'), findsOneWidget);
      expect(find.textContaining('foto laporan terkompresi'), findsOneWidget);
      expect(find.text('Minta penghapusan akun'), findsOneWidget);
      expect(
        find.textContaining('Akun dan data terkait tidak langsung terhapus'),
        findsOneWidget,
      );
    },
  );

  testWidgets('ProfileScreen menampilkan statistik dan ikon peran teknisi', (
    tester,
  ) async {
    const teknisi = AppUser(
      uid: 'tek-1',
      nama: 'Budi Santoso',
      identityNumber: '198801012015011001',
      email: 'budi@email.com',
      subRole: '',
      role: UserRole.teknisi,
    );

    final reports = [
      _report('TKT-1', ReportStatus.assigned),
      _report('TKT-2', ReportStatus.resolved),
    ];

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AuthService>.value(value: _FakeAuthService(teknisi)),
          Provider<ReportRepository>.value(value: _FakeReportRepo(reports)),
        ],
        child: const MaterialApp(home: ProfileScreen(uid: 'tek-1')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Budi Santoso'), findsNWidgets(2));
    expect(find.text('BS'), findsNWidgets(2)); // TopBar + Avatar Header
    expect(find.text('Teknisi Lapangan'), findsNWidgets(2));
    expect(find.text('Total Tugas'), findsOneWidget);
    expect(find.text('Dikerjakan'), findsOneWidget);
    expect(find.text('Selesai'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('1'), findsNWidgets(2));
  });

  testWidgets('ProfileScreen menampilkan error state saat stream gagal', (
    tester,
  ) async {
    await tester.pumpWidget(
      Provider<AuthService>.value(
        value: _FakeAuthService.error(),
        child: const MaterialApp(home: ProfileScreen(uid: 'u-err')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Gagal memuat profil'), findsOneWidget);
  });

  testWidgets('statistik laporan menampilkan error, bukan angka nol palsu', (
    tester,
  ) async {
    const user = AppUser(
      uid: 'tek-1',
      nama: 'Budi Santoso',
      identityNumber: '198801012015011001',
      email: 'budi@email.com',
      subRole: '',
      role: UserRole.teknisi,
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AuthService>.value(value: _FakeAuthService(user)),
          Provider<ReportRepository>.value(
            value: _FakeReportRepo(const [], error: StateError('offline')),
          ),
        ],
        child: const MaterialApp(home: ProfileScreen(uid: 'tek-1')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Statistik laporan gagal dimuat.'), findsOneWidget);
    expect(find.text('0'), findsNothing);
    expect(find.text('Coba lagi'), findsOneWidget);
  });

  testWidgets('ProfileScreen dapat mengajukan perubahan dan cek status email', (
    tester,
  ) async {
    final auth = _FakeAuthService(
      const AppUser(
        uid: 'tek-1',
        nama: 'Budi Santoso',
        identityNumber: '198801012015011001',
        email: 'budi@email.com',
        subRole: '',
        role: UserRole.teknisi,
        pendingEmail: 'budi.baru@usu.ac.id',
      ),
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AuthService>.value(value: auth),
          Provider<ReportRepository>.value(value: _FakeReportRepo(const [])),
        ],
        child: const MaterialApp(home: ProfileScreen(uid: 'tek-1')),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Cek Status'), 200);
    await tester.ensureVisible(find.text('Cek Status'));
    await tester.pumpAndSettle();
    expect(
      find.text('Menunggu verifikasi ke budi.baru@usu.ac.id'),
      findsOneWidget,
    );

    await tester.tap(find.text('Cek Status'));
    await tester.pumpAndSettle();
    expect(auth.syncEmailCalls, 1);

    // Tombol Ubah ke-2 adalah pada baris Email (setelah Nama Lengkap).
    final ubahEmailBtn = find.widgetWithText(TextButton, 'Ubah').at(1);
    await tester.ensureVisible(ubahEmailBtn);
    await tester.pumpAndSettle();
    await tester.tap(ubahEmailBtn);
    await tester.pumpAndSettle();
    expect(find.text('Ubah Email'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email Baru'),
      'budi.lain@usu.ac.id',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password Saat Ini'),
      'Password1',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(auth.lastRequestedEmail, 'budi.lain@usu.ac.id');
    expect(auth.lastRequestedPassword, 'Password1');
    expect(
      find.textContaining('Tautan verifikasi dikirim ke budi.lain@usu.ac.id'),
      findsOneWidget,
    );
  });

  testWidgets('ProfileScreen dapat mengubah foto profil', (tester) async {
    final auth = _FakeAuthService(
      const AppUser(
        uid: 'tek-1',
        nama: 'Budi Santoso',
        identityNumber: '198801012015011001',
        email: 'budi@email.com',
        subRole: '',
        role: UserRole.teknisi,
      ),
    );
    final photoStore = _FakePhotoStore({'avatar-1': _tinyPngBytes});

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AuthService>.value(value: auth),
          Provider<PhotoStore>.value(value: photoStore),
          Provider<ReportRepository>.value(value: _FakeReportRepo(const [])),
        ],
        child: MaterialApp(
          home: ProfileScreen(
            uid: 'tek-1',
            pickImage: (_) async => File('avatar.jpg'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Ubah foto profil'));
    await tester.pumpAndSettle();
    expect(find.text('Ambil dari kamera'), findsOneWidget);
    expect(find.text('Pilih dari galeri'), findsOneWidget);
    expect(find.text('Hapus foto profil'), findsNothing);

    await tester.tap(find.text('Pilih dari galeri'));
    await tester.pumpAndSettle();

    expect(photoStore.uploadCalls, 1);
    expect(auth.updatedPhotoUrls, ['photo:avatar-1']);
    expect(find.text('Foto profil berhasil diperbarui.'), findsOneWidget);
  });

  testWidgets('ProfileScreen dapat menghapus foto profil yang sudah ada', (
    tester,
  ) async {
    final authWithPhoto = _FakeAuthService(
      const AppUser(
        uid: 'tek-1',
        nama: 'Budi Santoso',
        identityNumber: '198801012015011001',
        email: 'budi@email.com',
        subRole: '',
        role: UserRole.teknisi,
        photoUrl: 'photo:avatar-1',
      ),
    );
    final photoStore = _FakePhotoStore({'avatar-1': _tinyPngBytes});

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AuthService>.value(value: authWithPhoto),
          Provider<PhotoStore>.value(value: photoStore),
          Provider<ReportRepository>.value(value: _FakeReportRepo(const [])),
        ],
        child: const MaterialApp(home: ProfileScreen(uid: 'tek-1')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsWidgets);

    await tester.tap(find.byTooltip('Ubah foto profil'));
    await tester.pumpAndSettle();
    expect(find.text('Hapus foto profil'), findsOneWidget);

    await tester.tap(find.text('Hapus foto profil'));
    await tester.pumpAndSettle();
    expect(authWithPhoto.updatedPhotoUrls, [null]);
    expect(find.text('Foto profil berhasil dihapus.'), findsOneWidget);
  });

  testWidgets(
    'upload foto profil menggantung (offline) berhenti setelah 30 detik',
    (tester) async {
      final auth = _FakeAuthService(
        const AppUser(
          uid: 'tek-1',
          nama: 'Budi Santoso',
          identityNumber: '198801012015011001',
          email: 'budi@email.com',
          subRole: '',
          role: UserRole.teknisi,
        ),
      );
      final photoStore = _FakePhotoStore({'avatar-1': _tinyPngBytes})
        ..uploadCompleter = Completer<String>();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<AuthService>.value(value: auth),
            Provider<PhotoStore>.value(value: photoStore),
            Provider<ReportRepository>.value(value: _FakeReportRepo(const [])),
          ],
          child: MaterialApp(
            home: ProfileScreen(
              uid: 'tek-1',
              pickImage: (_) async => File('avatar.jpg'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Ubah foto profil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih dari galeri'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 31));
      await tester.pump();

      expect(
        find.text('Koneksi habis waktu. Periksa jaringan Anda lalu coba lagi.'),
        findsOneWidget,
      );
      expect(auth.updatedPhotoUrls, isEmpty);
    },
  );

  testWidgets(
    'ReporterPrivacyScreen menampilkan loading dan menangani error umum saat hapus akun',
    (tester) async {
      const pelapor = AppUser(
        uid: 'rep-1',
        nama: 'Pelapor',
        identityNumber: '241402053',
        email: 'pelapor@email.com',
        subRole: 'mahasiswa',
        role: UserRole.pelapor,
      );
      final completer = Completer<void>();
      final auth = _FakeAuthService(pelapor)..deleteCompleter = completer;

      await tester.pumpWidget(
        Provider<AuthService>.value(
          value: auth,
          child: const MaterialApp(home: ReporterPrivacyScreen(user: pelapor)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Hapus akun sekarang'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Hapus akun sekarang'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField), 'Password1');
      await tester.tap(find.text('Hapus akun'));
      await tester.pump();
      await tester.pump();

      expect(find.text('Menghapus akun…'), findsOneWidget);

      completer.completeError(StateError('unexpected-failure'));
      await tester.pumpAndSettle();

      expect(find.text('Hapus akun sekarang'), findsOneWidget);
      expect(find.text('unexpected-failure'), findsOneWidget);
    },
  );

  testWidgets(
    'dialog hapus akun bebas overflow saat keyboard muncul di layar 360x640',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.reset);

      const pelapor = AppUser(
        uid: 'rep-1',
        nama: 'Pelapor',
        identityNumber: '241402053',
        email: 'pelapor@email.com',
        subRole: 'mahasiswa',
        role: UserRole.pelapor,
      );

      await tester.pumpWidget(
        Provider<AuthService>.value(
          value: _FakeAuthService(pelapor),
          child: const MaterialApp(home: ReporterPrivacyScreen(user: pelapor)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Hapus akun sekarang'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Hapus akun sekarang'));
      await tester.pumpAndSettle();

      expect(find.text('Hapus akun permanen?'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pelapor dapat memvalidasi dan mengubah password melalui ProfileScreen',
    (tester) async {
      final auth = _FakeAuthService(
        const AppUser(
          uid: 'rep-1',
          nama: 'Pelapor Satu',
          identityNumber: '241402053',
          email: 'pelapor@students.usu.ac.id',
          subRole: 'mahasiswa',
          role: UserRole.pelapor,
        ),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<AuthService>.value(value: auth),
            Provider<ReportRepository>.value(value: _FakeReportRepo(const [])),
          ],
          child: const MaterialApp(home: ProfileScreen(uid: 'rep-1')),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Password'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      // Tombol Ubah ke-3 adalah pada baris Password (setelah Nama Lengkap & Email).
      final ubahPasswordBtn = find.widgetWithText(TextButton, 'Ubah').at(2);
      await tester.ensureVisible(ubahPasswordBtn);
      await tester.pumpAndSettle();
      await tester.tap(ubahPasswordBtn);
      await tester.pumpAndSettle();

      expect(find.text('Ubah Password'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password Saat Ini'),
        'Lama1234',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password Baru'),
        'abc',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Konfirmasi Password Baru'),
        'abc',
      );
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Password minimal 8 karakter.'), findsOneWidget);
      expect(auth.changePasswordCalls, 0);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password Baru'),
        'Lama1234',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Konfirmasi Password Baru'),
        'Lama1234',
      );
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(
        find.text('Password baru harus berbeda dari password saat ini.'),
        findsOneWidget,
      );
      expect(auth.changePasswordCalls, 0);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password Baru'),
        'Baru1234',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Konfirmasi Password Baru'),
        'Baru1235',
      );
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Konfirmasi password tidak sama.'), findsOneWidget);
      expect(auth.changePasswordCalls, 0);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Konfirmasi Password Baru'),
        'Baru1234',
      );
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      expect(auth.changePasswordCalls, 1);
      expect(auth.lastCurrentPassword, 'Lama1234');
      expect(auth.lastNewPassword, 'Baru1234');
      expect(find.text('Password berhasil diperbarui.'), findsOneWidget);
    },
  );

  testWidgets(
    'ubah password menampilkan pesan error saat password saat ini salah',
    (tester) async {
      final auth = _FakeAuthService(
        const AppUser(
          uid: 'rep-1',
          nama: 'Pelapor Satu',
          identityNumber: '241402053',
          email: 'pelapor@students.usu.ac.id',
          subRole: 'mahasiswa',
          role: UserRole.pelapor,
        ),
      )..changePasswordError = const AuthException('Password saat ini salah.');

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<AuthService>.value(value: auth),
            Provider<ReportRepository>.value(value: _FakeReportRepo(const [])),
          ],
          child: const MaterialApp(home: ProfileScreen(uid: 'rep-1')),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Password'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final ubahPasswordBtn = find.widgetWithText(TextButton, 'Ubah').at(2);
      await tester.ensureVisible(ubahPasswordBtn);
      await tester.pumpAndSettle();
      await tester.tap(ubahPasswordBtn);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password Saat Ini'),
        'Salah123',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password Baru'),
        'Baru1234',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Konfirmasi Password Baru'),
        'Baru1234',
      );
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      expect(auth.changePasswordCalls, 1);
      expect(find.text('Password saat ini salah.'), findsOneWidget);
    },
  );

  testWidgets(
    'dialog ubah password bebas overflow saat keyboard muncul di layar 360x640',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.reset);

      final auth = _FakeAuthService(
        const AppUser(
          uid: 'rep-1',
          nama: 'Pelapor Satu',
          identityNumber: '241402053',
          email: 'pelapor@students.usu.ac.id',
          subRole: 'mahasiswa',
          role: UserRole.pelapor,
        ),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<AuthService>.value(value: auth),
            Provider<ReportRepository>.value(value: _FakeReportRepo(const [])),
          ],
          child: const MaterialApp(home: ProfileScreen(uid: 'rep-1')),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Password'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final ubahPasswordBtn = find.widgetWithText(TextButton, 'Ubah').at(2);
      await tester.ensureVisible(ubahPasswordBtn);
      await tester.pumpAndSettle();
      await tester.tap(ubahPasswordBtn);
      await tester.pumpAndSettle();

      expect(find.text('Ubah Password'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

Report _report(String ticket, ReportStatus status) => Report(
  id: ticket,
  ticketNumber: ticket,
  reporterUid: 'rep-1',
  reporterName: 'Pelapor',
  reporterSubRole: 'mahasiswa',
  locationId: 'loc-1',
  kodeRuangan: 'QR-101',
  namaGedung: 'Gedung A',
  namaRuangan: 'Ruang 101',
  categoryId: 'cat-ac',
  namaObjek: 'AC',
  prioritas: 'tinggi',
  prioritasRank: 2,
  targetSlaJam: 6,
  deskripsi: 'AC rusak.',
  fotoSebelumUrl: '',
  status: status,
  upvotesCount: 1,
  supporterUids: const ['rep-1'],
  confirmedByReporter: false,
);

class _FakeAuthService implements AuthService {
  _FakeAuthService(this._user) : _error = false;
  _FakeAuthService.error() : _user = null, _error = true;

  final AppUser? _user;
  final bool _error;
  Completer<void>? deleteCompleter;
  String? lastRequestedEmail;
  String? lastRequestedPassword;
  String? lastCurrentPassword;
  String? lastNewPassword;
  int changePasswordCalls = 0;
  Object? changePasswordError;
  int syncEmailCalls = 0;
  final List<String?> updatedPhotoUrls = <String?>[];

  @override
  Stream<AppUser?> watchAppUser(String uid) =>
      _error ? Stream.error(Exception('fail')) : Stream.value(_user);

  @override
  Future<void> requestEmailChange({
    required String uid,
    required String newEmail,
    required String currentPassword,
  }) async {
    lastRequestedEmail = newEmail;
    lastRequestedPassword = currentPassword;
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    changePasswordCalls++;
    lastCurrentPassword = currentPassword;
    lastNewPassword = newPassword;
    if (changePasswordError != null) {
      throw changePasswordError!;
    }
  }

  @override
  Future<bool> syncEmailChange(String uid) async {
    syncEmailCalls++;
    return false;
  }

  @override
  Future<void> updatePhotoUrl(String uid, String? photoUrl) async {
    updatedPhotoUrls.add(photoUrl);
  }

  @override
  Future<void> deleteOwnAccount({required String currentPassword}) async {
    final pending = deleteCompleter;
    if (pending != null) return pending.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePhotoStore implements PhotoStore {
  _FakePhotoStore(this.photos);

  final Map<String, Uint8List> photos;
  Completer<String>? uploadCompleter;
  int uploadCalls = 0;

  @override
  Future<Uint8List> loadPhoto(String ref) async {
    final id = PhotoStore.photoIdFromRef(ref);
    if (id == null || !photos.containsKey(id)) {
      throw StateError('Missing $ref');
    }
    return photos[id]!;
  }

  @override
  Future<Uint8List> compressForAnalysis(File file) => file.readAsBytes();

  @override
  Future<String> uploadPhoto(
    File file, {
    String scope = 'report',
    String? reportId,
  }) async {
    uploadCalls++;
    final pending = uploadCompleter;
    if (pending != null) return pending.future;
    return 'photo:avatar-1';
  }

  @override
  Future<String> uploadCompressedBytes(
    Uint8List bytes, {
    String scope = 'report',
    String? reportId,
  }) async {
    uploadCalls++;
    return 'photo:avatar-1';
  }

  @override
  void clearCache() {}
}

class _FakeReportRepo implements ReportRepository {
  _FakeReportRepo(this.reports, {this.error});

  final List<Report> reports;
  final Object? error;

  @override
  Stream<List<Report>> watchReportsForTeknisi(String uid) =>
      error == null ? Stream.value(reports) : Stream.error(error!);

  @override
  Stream<List<Report>> watchReportsForReporter(String uid) =>
      error == null ? Stream.value(reports) : Stream.error(error!);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
