import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sifasilitas/services/auth_service.dart';

class _FakeUserCredential extends Fake implements UserCredential {}

class _FakePasswordUser extends Fake implements User {
  _FakePasswordUser({
    required this.uid,
    this.email,
    this.throwOnReauth,
    this.throwOnUpdatePassword,
  });

  @override
  final String uid;

  @override
  final String? email;

  final Object? throwOnReauth;
  final Object? throwOnUpdatePassword;

  final List<String> events = <String>[];
  String? updatedPassword;

  @override
  Future<UserCredential> reauthenticateWithCredential(
    AuthCredential credential,
  ) async {
    events.add('reauthenticate');
    if (throwOnReauth != null) throw throwOnReauth!;
    return _FakeUserCredential();
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    events.add('updatePassword');
    if (throwOnUpdatePassword != null) throw throwOnUpdatePassword!;
    updatedPassword = newPassword;
  }
}

class _FakeAuth extends Fake implements FirebaseAuth {
  _FakeAuth(this.user);

  final _FakePasswordUser? user;

  @override
  User? get currentUser => user;
}

class _FakeFirestore extends Fake implements FirebaseFirestore {}

void main() {
  test(
    'changePassword melakukan re-autentikasi lalu updatePassword secara berurutan',
    () async {
      final user = _FakePasswordUser(
        uid: 'rep-1',
        email: 'pelapor@students.usu.ac.id',
      );
      final authService = AuthService(
        auth: _FakeAuth(user),
        firestore: _FakeFirestore(),
      );

      await authService.changePassword(
        currentPassword: 'Lama1234',
        newPassword: 'Baru1234',
      );

      expect(user.events, ['reauthenticate', 'updatePassword']);
      expect(user.updatedPassword, 'Baru1234');
    },
  );

  test(
    'changePassword melempar AuthException saat password saat ini salah tanpa memanggil updatePassword',
    () async {
      for (final code in ['wrong-password', 'invalid-credential']) {
        final user = _FakePasswordUser(
          uid: 'rep-1',
          email: 'pelapor@students.usu.ac.id',
          throwOnReauth: FirebaseAuthException(code: code),
        );
        final authService = AuthService(
          auth: _FakeAuth(user),
          firestore: _FakeFirestore(),
        );

        await expectLater(
          () => authService.changePassword(
            currentPassword: 'Salah123',
            newPassword: 'Baru1234',
          ),
          throwsA(
            isA<AuthException>().having(
              (e) => e.message,
              'message',
              'Password saat ini salah.',
            ),
          ),
        );
        expect(user.events, ['reauthenticate']);
      }
    },
  );

  test(
    'changePassword menolak sesi hilang, input kosong, atau password baru sama dengan yang lama',
    () async {
      final noSession = AuthService(
        auth: _FakeAuth(null),
        firestore: _FakeFirestore(),
      );
      await expectLater(
        () => noSession.changePassword(
          currentPassword: 'Lama1234',
          newPassword: 'Baru1234',
        ),
        throwsA(isA<AuthException>()),
      );

      final user = _FakePasswordUser(
        uid: 'rep-1',
        email: 'pelapor@students.usu.ac.id',
      );
      final authService = AuthService(
        auth: _FakeAuth(user),
        firestore: _FakeFirestore(),
      );

      await expectLater(
        () => authService.changePassword(
          currentPassword: '',
          newPassword: 'Baru1234',
        ),
        throwsA(isA<AuthException>()),
      );
      await expectLater(
        () => authService.changePassword(
          currentPassword: 'Lama1234',
          newPassword: '',
        ),
        throwsA(isA<AuthException>()),
      );
      await expectLater(
        () => authService.changePassword(
          currentPassword: 'Lama1234',
          newPassword: 'Lama1234',
        ),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            'Password baru harus berbeda dari password saat ini.',
          ),
        ),
      );
      expect(user.events, isEmpty);
    },
  );

  test(
    'changePassword memetakan weak-password dan requires-recent-login ke pesan ramah',
    () async {
      final weakUser = _FakePasswordUser(
        uid: 'rep-1',
        email: 'pelapor@students.usu.ac.id',
        throwOnUpdatePassword: FirebaseAuthException(code: 'weak-password'),
      );
      final weakAuth = AuthService(
        auth: _FakeAuth(weakUser),
        firestore: _FakeFirestore(),
      );
      await expectLater(
        () => weakAuth.changePassword(
          currentPassword: 'Lama1234',
          newPassword: 'Baru1234',
        ),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            'Password terlalu lemah.',
          ),
        ),
      );

      final staleUser = _FakePasswordUser(
        uid: 'rep-1',
        email: 'pelapor@students.usu.ac.id',
        throwOnUpdatePassword: FirebaseAuthException(
          code: 'requires-recent-login',
        ),
      );
      final staleAuth = AuthService(
        auth: _FakeAuth(staleUser),
        firestore: _FakeFirestore(),
      );
      await expectLater(
        () => staleAuth.changePassword(
          currentPassword: 'Lama1234',
          newPassword: 'Baru1234',
        ),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            'Sesi sudah lama. Silakan keluar lalu masuk kembali.',
          ),
        ),
      );
    },
  );
}
