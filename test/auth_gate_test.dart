import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sifasilitas/models/report_models.dart';
import 'package:sifasilitas/screens/auth/login_screen.dart';
import 'package:sifasilitas/screens/auth/verify_email_screen.dart';
import 'package:sifasilitas/screens/auth_gate.dart';
import 'package:sifasilitas/screens/home/admin_dashboard.dart';
import 'package:sifasilitas/screens/home/pelapor_home.dart';
import 'package:sifasilitas/screens/home/teknisi_dashboard.dart';
import 'package:sifasilitas/services/auth_service.dart';
import 'package:sifasilitas/services/report_repository.dart';

class _FakeFirebaseUser extends Fake implements User {
  _FakeFirebaseUser({
    required this.uid,
    required this.email,
    required this.emailVerified,
  });

  @override
  final String uid;

  @override
  final String? email;

  @override
  final bool emailVerified;
}

class _FakeAuthService implements AuthService {
  _FakeAuthService({
    required Stream<User?> authStream,
    Map<String, Stream<AppUser?>>? profileStreams,
  }) : _authStream = authStream,
       _profileStreams = profileStreams ?? {};

  final Stream<User?> _authStream;
  final Map<String, Stream<AppUser?>> _profileStreams;

  @override
  final ValueNotifier<bool> registering = ValueNotifier<bool>(false);

  @override
  bool get isRegistering => registering.value;

  @override
  final ValueNotifier<bool> refreshingVerification = ValueNotifier<bool>(false);

  @override
  bool get isRefreshingVerification => refreshingVerification.value;

  int signOutCalls = 0;

  @override
  User? get currentUser => null;

  @override
  Stream<User?> userChanges() => _authStream;

  @override
  Stream<AppUser?> watchAppUser(String uid) =>
      _profileStreams[uid] ?? Stream.value(null);

  @override
  Future<void> signOut() async {
    signOutCalls++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeReportRepository implements ReportRepository {
  @override
  Stream<List<FacilityCategory>> watchCategories() =>
      Stream.value(const <FacilityCategory>[]);

  @override
  Stream<List<CampusLocation>> watchLocations() =>
      Stream.value(const <CampusLocation>[]);

  @override
  Stream<List<Report>> watchReportsForReporter(String uid) =>
      Stream.value(const <Report>[]);

  @override
  Stream<List<Report>> watchReportsForTeknisi(String uid) =>
      Stream.value(const <Report>[]);

  @override
  Stream<List<Report>> watchReportsForAdmin({
    ReportStatus? status,
    String? prioritas,
  }) => Stream.value(const <Report>[]);

  @override
  Stream<int> watchUnreadChatCount(String reportId, String readerUid) =>
      Stream.value(0);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget wrapWithGate(_FakeAuthService auth) {
    return MultiProvider(
      providers: [
        Provider<AuthService>.value(value: auth),
        Provider<ReportRepository>.value(value: _FakeReportRepository()),
      ],
      child: const MaterialApp(home: AuthGate()),
    );
  }

  testWidgets('pengguna belum login diarahkan ke LoginScreen', (tester) async {
    final auth = _FakeAuthService(authStream: Stream.value(null));
    await tester.pumpWidget(wrapWithGate(auth));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets(
    'pelapor yang belum verifikasi email diarahkan ke VerifyEmailScreen',
    (tester) async {
      final fbUser = _FakeFirebaseUser(
        uid: 'pel-1',
        email: 'pelapor@usu.ac.id',
        emailVerified: false,
      );
      const profile = AppUser(
        uid: 'pel-1',
        nama: 'Budi',
        identityNumber: '241402001',
        email: 'pelapor@usu.ac.id',
        subRole: 'mahasiswa',
        role: UserRole.pelapor,
      );
      final auth = _FakeAuthService(
        authStream: Stream.value(fbUser),
        profileStreams: {'pel-1': Stream.value(profile)},
      );

      await tester.pumpWidget(wrapWithGate(auth));
      await tester.pumpAndSettle();

      expect(find.byType(VerifyEmailScreen), findsOneWidget);
    },
  );

  testWidgets('pelapor terverifikasi diarahkan ke PelaporHome', (tester) async {
    final fbUser = _FakeFirebaseUser(
      uid: 'pel-2',
      email: 'pelapor2@usu.ac.id',
      emailVerified: true,
    );
    const profile = AppUser(
      uid: 'pel-2',
      nama: 'Sari',
      identityNumber: '241402002',
      email: 'pelapor2@usu.ac.id',
      subRole: 'mahasiswa',
      role: UserRole.pelapor,
    );
    final auth = _FakeAuthService(
      authStream: Stream.value(fbUser),
      profileStreams: {'pel-2': Stream.value(profile)},
    );

    await tester.pumpWidget(wrapWithGate(auth));
    await tester.pumpAndSettle();

    expect(find.byType(PelaporHome), findsOneWidget);
  });

  testWidgets(
    'teknisi diarahkan ke TeknisiDashboard meski belum verifikasi email',
    (tester) async {
      final fbUser = _FakeFirebaseUser(
        uid: 'tek-1',
        email: 'teknisi@usu.ac.id',
        emailVerified: false,
      );
      const profile = AppUser(
        uid: 'tek-1',
        nama: 'Andi Teknisi',
        identityNumber: '198801012015011001',
        email: 'teknisi@usu.ac.id',
        subRole: 'teknisi',
        role: UserRole.teknisi,
      );
      final auth = _FakeAuthService(
        authStream: Stream.value(fbUser),
        profileStreams: {'tek-1': Stream.value(profile)},
      );

      await tester.pumpWidget(wrapWithGate(auth));
      await tester.pumpAndSettle();

      expect(find.byType(TeknisiDashboard), findsOneWidget);
    },
  );

  testWidgets('admin diarahkan ke AdminDashboard', (tester) async {
    final fbUser = _FakeFirebaseUser(
      uid: 'adm-1',
      email: 'admin@usu.ac.id',
      emailVerified: true,
    );
    const profile = AppUser(
      uid: 'adm-1',
      nama: 'Admin Kampus',
      identityNumber: '198501012010011001',
      email: 'admin@usu.ac.id',
      subRole: 'admin',
      role: UserRole.admin,
    );
    final auth = _FakeAuthService(
      authStream: Stream.value(fbUser),
      profileStreams: {'adm-1': Stream.value(profile)},
    );

    await tester.pumpWidget(wrapWithGate(auth));
    await tester.pumpAndSettle();

    expect(find.byType(AdminDashboard), findsOneWidget);
  });

  testWidgets(
    'grace period registrasi menahan layar error profil selama 500ms',
    (tester) async {
      final fbUser = _FakeFirebaseUser(
        uid: 'reg-1',
        email: 'baru@usu.ac.id',
        emailVerified: false,
      );
      final profileCtrl = StreamController<AppUser?>();
      addTearDown(profileCtrl.close);

      final auth = _FakeAuthService(
        authStream: Stream.value(fbUser),
        profileStreams: {'reg-1': profileCtrl.stream},
      );
      auth.registering.value = true;

      await tester.pumpWidget(wrapWithGate(auth));
      await tester.pump();
      profileCtrl.add(null);
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        find.text('Profil akun tidak ditemukan. Hubungi admin fasilitas.'),
        findsNothing,
      );

      auth.registering.value = false;
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.text('Profil akun tidak ditemukan. Hubungi admin fasilitas.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'profil hilang menampilkan tombol Keluar yang memanggil signOut',
    (tester) async {
      final fbUser = _FakeFirebaseUser(
        uid: 'missing-1',
        email: 'hilang@usu.ac.id',
        emailVerified: true,
      );
      final auth = _FakeAuthService(
        authStream: Stream.value(fbUser),
        profileStreams: {'missing-1': Stream.value(null)},
      );

      await tester.pumpWidget(wrapWithGate(auth));
      await tester.pumpAndSettle();

      expect(
        find.text('Profil akun tidak ditemukan. Hubungi admin fasilitas.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Keluar'));
      await tester.pump();
      expect(auth.signOutCalls, 1);
    },
  );

  testWidgets('stream profil error menampilkan pesan koneksi ramah', (
    tester,
  ) async {
    final fbUser = _FakeFirebaseUser(
      uid: 'err-1',
      email: 'err@usu.ac.id',
      emailVerified: true,
    );
    final auth = _FakeAuthService(
      authStream: Stream.value(fbUser),
      profileStreams: {'err-1': Stream.error(StateError('network-error'))},
    );

    await tester.pumpWidget(wrapWithGate(auth));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Gagal memuat profil akun. Periksa koneksi internet lalu coba lagi.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'menahan transisi ke PelaporHome selama refresh ID token verifikasi berlangsung',
    (tester) async {
      final authCtrl = StreamController<User?>();
      addTearDown(authCtrl.close);
      const profile = AppUser(
        uid: 'pel-race',
        nama: 'Rudi',
        identityNumber: '241402010',
        email: 'rudi@usu.ac.id',
        subRole: 'mahasiswa',
        role: UserRole.pelapor,
      );
      final auth = _FakeAuthService(
        authStream: authCtrl.stream,
        profileStreams: {'pel-race': Stream.value(profile)},
      );

      await tester.pumpWidget(wrapWithGate(auth));
      authCtrl.add(
        _FakeFirebaseUser(
          uid: 'pel-race',
          email: 'rudi@usu.ac.id',
          emailVerified: false,
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byType(VerifyEmailScreen), findsOneWidget);
      expect(find.byType(PelaporHome), findsNothing);

      // Simulasikan user.reload() memancarkan emailVerified=true sebelum getIdToken(true) selesai.
      auth.refreshingVerification.value = true;
      authCtrl.add(
        _FakeFirebaseUser(
          uid: 'pel-race',
          email: 'rudi@usu.ac.id',
          emailVerified: true,
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byType(VerifyEmailScreen), findsOneWidget);
      expect(find.byType(PelaporHome), findsNothing);

      // Setelah getIdToken(true) selesai, AuthGate berpindah ke PelaporHome.
      auth.refreshingVerification.value = false;
      await tester.pumpAndSettle();
      expect(find.byType(PelaporHome), findsOneWidget);
    },
  );
}
