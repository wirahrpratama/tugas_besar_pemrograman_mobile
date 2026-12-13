import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:sifasilitas/screens/auth/forgot_password_screen.dart';
import 'package:sifasilitas/screens/auth/login_screen.dart';
import 'package:sifasilitas/screens/auth/register_screen.dart';
import 'package:sifasilitas/services/auth_service.dart';
import 'package:sifasilitas/widgets/app_top_bar.dart';

Widget _wrap(Widget child) {
  return Provider<AuthService>(
    create: (_) => AuthService(),
    child: MaterialApp(home: child),
  );
}

void main() {
  testWidgets('Login menampilkan error validasi saat form kosong', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(const LoginScreen()));

    expect(find.byType(AppTopBar), findsOneWidget);
    expect(find.byType(AppBackButton), findsNothing);
    expect(find.byTooltip('Profil Akun'), findsNothing);

    await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
    await tester.pump();

    expect(find.text('Email wajib diisi.'), findsOneWidget);
    expect(find.text('Password wajib diisi.'), findsOneWidget);
  });

  testWidgets('Register mengganti label NIM menjadi NIP untuk dosen', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(const RegisterScreen()));

    expect(find.byType(AppTopBar), findsOneWidget);
    expect(find.text('NIM'), findsOneWidget);
    expect(find.text('NIP'), findsNothing);

    await tester.tap(find.text('Mahasiswa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dosen').last);
    await tester.pumpAndSettle();

    expect(find.text('NIP'), findsOneWidget);
    expect(find.text('NIM'), findsNothing);
  });

  testWidgets('Register menerima email umum dan menolak format salah', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(const RegisterScreen()));

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'leondo@gmail.com',
    );
    final daftarButton = find.widgetWithText(FilledButton, 'Daftar');
    await tester.ensureVisible(daftarButton);
    await tester.tap(daftarButton);
    await tester.pump();

    expect(
      find.text('Gunakan email kampus (@students.usu.ac.id atau @usu.ac.id).'),
      findsNothing,
    );
    expect(find.text('Format email tidak valid.'), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'bukan-email',
    );
    await tester.tap(daftarButton);
    await tester.pump();

    expect(find.text('Format email tidak valid.'), findsOneWidget);
  });

  testWidgets(
    'Login, Register, dan Lupa Password mengabaikan submit keyboard ganda saat loading',
    (tester) async {
      final loginCompleter = Completer<void>();
      final registerCompleter = Completer<void>();
      final resetCompleter = Completer<void>();
      final fakeAuth = _FakeAuthSubmitService(
        loginCompleter: loginCompleter,
        registerCompleter: registerCompleter,
        resetCompleter: resetCompleter,
      );

      await tester.pumpWidget(
        Provider<AuthService>.value(
          value: fakeAuth,
          child: const MaterialApp(home: LoginScreen()),
        ),
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'user@usu.ac.id',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'Password1',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(fakeAuth.signInCalls, 1);
      loginCompleter.complete();
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        Provider<AuthService>.value(
          value: fakeAuth,
          child: const MaterialApp(home: RegisterScreen()),
        ),
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama Lengkap'),
        'Budi Uji',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'NIM'),
        '241402001',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'budi@students.usu.ac.id',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'Password1',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Konfirmasi Password'),
        'Password1',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(fakeAuth.registerCalls, 1);
      registerCompleter.complete();
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        Provider<AuthService>.value(
          value: fakeAuth,
          child: const MaterialApp(home: ForgotPasswordScreen()),
        ),
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'budi@students.usu.ac.id',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(fakeAuth.resetCalls, 1);
      resetCompleter.complete();
      await tester.pumpAndSettle();
    },
  );

  test('AuthService.dispose membebaskan ValueNotifier internal', () {
    final service = AuthService();
    service.dispose();

    expect(() => service.registering.addListener(() {}), throwsFlutterError);
    expect(
      () => service.refreshingVerification.addListener(() {}),
      throwsFlutterError,
    );
  });
}

class _FakeAuthSubmitService implements AuthService {
  _FakeAuthSubmitService({
    required this.loginCompleter,
    required this.registerCompleter,
    required this.resetCompleter,
  });

  final Completer<void> loginCompleter;
  final Completer<void> registerCompleter;
  final Completer<void> resetCompleter;
  int signInCalls = 0;
  int registerCalls = 0;
  int resetCalls = 0;

  @override
  Future<void> signIn({required String email, required String password}) {
    signInCalls++;
    return loginCompleter.future;
  }

  @override
  Future<void> register({
    required String nama,
    required String identityNumber,
    required String email,
    required String password,
    required String subRole,
  }) {
    registerCalls++;
    return registerCompleter.future;
  }

  @override
  Future<void> sendPasswordReset(String email) {
    resetCalls++;
    return resetCompleter.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
