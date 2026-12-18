import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/report_models.dart';
import 'photo_store.dart';

class AuthException implements Exception {
  final String message;
  const AuthException(this.message);

  @override
  String toString() => message;
}

class AuthService {
  AuthService({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _authOverride = auth,
      _dbOverride = firestore;

  final FirebaseAuth? _authOverride;
  final FirebaseFirestore? _dbOverride;

  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;
  FirebaseFirestore get _db => _dbOverride ?? FirebaseFirestore.instance;

  /// Menandakan proses pembuatan akun + penulisan profil Firestore sedang berlangsung.
  final ValueNotifier<bool> registering = ValueNotifier<bool>(false);
  bool get isRegistering => registering.value;

  /// Menandakan proses reload + refresh ID token verifikasi email sedang berjalan
  /// agar AuthGate menahan transisi ke PelaporHome sampai token baru siap.
  final ValueNotifier<bool> refreshingVerification = ValueNotifier<bool>(false);
  bool get isRefreshingVerification => refreshingVerification.value;

  /// Sub-peran yang boleh mendaftar sendiri. Akun admin & teknisi dibuat oleh admin.
  static const pelaporSubRoles = ['mahasiswa', 'dosen', 'staf'];

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _db.collection('users').doc(uid);

  User? get currentUser => _auth.currentUser;

  Stream<User?> userChanges() => _auth.userChanges();

  Stream<AppUser?> watchAppUser(String uid) {
    return _userDoc(uid).snapshots().map((snap) {
      final data = snap.data();
      if (data == null || data['deleted'] == true) return null;
      if (UserRole.tryFromString(data['role']?.toString()) == null) {
        return null;
      }
      return AppUser.fromMap(snap.id, data);
    });
  }

  Future<void> register({
    required String nama,
    required String identityNumber,
    required String email,
    required String password,
    required String subRole,
  }) async {
    if (!pelaporSubRoles.contains(subRole)) {
      throw const AuthException('Status pengguna tidak valid.');
    }

    final normalizedEmail = email.trim().toLowerCase();
    registering.value = true;
    try {
      final UserCredential credential;
      try {
        credential = await _auth.createUserWithEmailAndPassword(
          email: normalizedEmail,
          password: password,
        );
      } on FirebaseAuthException catch (e) {
        throw AuthException(_messageFor(e));
      }

      final user = credential.user!;
      final profile = AppUser(
        uid: user.uid,
        nama: nama.trim(),
        identityNumber: identityNumber.trim(),
        email: normalizedEmail,
        subRole: subRole,
        role: UserRole.pelapor,
      );

      try {
        await _userDoc(user.uid).set({
          ...profile.toMap(),
          'fcm_tokens': <String>[],
          'created_at': FieldValue.serverTimestamp(),
        });
      } catch (_) {
        // Hindari akun Auth tanpa profil Firestore.
        try {
          await user.delete();
        } catch (_) {
          try {
            await _auth.signOut();
          } catch (_) {}
        }
        throw const AuthException('Gagal menyimpan profil. Silakan coba lagi.');
      }

      try {
        await user.updateDisplayName(profile.nama);
      } catch (_) {}

      try {
        await user.sendEmailVerification();
      } on FirebaseAuthException {
        // Email verifikasi bisa dikirim ulang dari layar verifikasi.
      }
    } finally {
      registering.value = false;
    }
  }

  Future<void> signIn({required String email, required String password}) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim().toLowerCase(),
        password: password,
      );
      final user = credential.user;
      final authEmail = user?.email?.trim().toLowerCase();
      if (user != null && authEmail != null && authEmail.isNotEmpty) {
        await _syncEmailIfNeeded(user.uid, authEmail);
      }
    } on FirebaseAuthException catch (e) {
      throw AuthException(_messageFor(e));
    }
  }

  Future<void> signOut() async {
    FirestorePhotoStore.shared.clearCache();
    await _auth.signOut();
  }

  /// Menghapus akun Firebase Auth dan profil Firestore milik pengguna yang sedang
  /// login setelah verifikasi ulang kata sandi (Spark Plan / tanpa Cloud Functions).
  Future<void> deleteOwnAccount({required String currentPassword}) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthException('Sesi login tidak ditemukan.');
    }
    try {
      final email = user.email;
      if (email != null && email.isNotEmpty) {
        final credential = EmailAuthProvider.credential(
          email: email,
          password: currentPassword,
        );
        await user.reauthenticateWithCredential(credential);
      }
      try {
        await _userDoc(user.uid).delete();
      } on FirebaseException catch (e) {
        if (e.code == 'permission-denied') {
          // Fallback bila firestore.rules terbaru belum di-deploy:
          // tandai profil terhapus agar tidak muncul di daftar admin.
          await _userDoc(user.uid).update({
            'deleted': true,
            'deleted_at': FieldValue.serverTimestamp(),
          });
        } else {
          rethrow;
        }
      }
      try {
        await user.delete();
      } catch (e) {
        FirestorePhotoStore.shared.clearCache();
        try {
          await _auth.signOut();
        } catch (_) {}
        if (e is FirebaseAuthException) {
          throw AuthException(
            'Profil dihapus, tetapi penghapusan sesi login gagal (${_messageFor(e)}). Sesi telah dikeluarkan.',
          );
        }
        rethrow;
      }
      FirestorePhotoStore.shared.clearCache();
    } on FirebaseAuthException catch (e) {
      throw AuthException(_messageFor(e));
    } on FirebaseException catch (e) {
      throw AuthException(
        'Gagal menghapus data akun (${e.code}). Silakan coba lagi.',
      );
    }
  }

  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim().toLowerCase());
    } on FirebaseAuthException catch (e) {
      // Jangan bocorkan apakah email terdaftar atau tidak.
      if (e.code == 'user-not-found') return;
      throw AuthException(_messageFor(e));
    }
  }

  Future<void> resendEmailVerification() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthException(
        'Sesi login tidak ditemukan. Silakan masuk kembali.',
      );
    }
    try {
      await user.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      throw AuthException(_messageFor(e));
    }
  }

  /// Memuat ulang status verifikasi email. Jika sudah terverifikasi, token
  /// diperbarui agar [userChanges] memancarkan user terbaru ke AuthGate.
  Future<bool> refreshEmailVerified() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    refreshingVerification.value = true;
    try {
      await user.reload();
      final refreshed = _auth.currentUser;
      if (refreshed == null || !refreshed.emailVerified) return false;
      await refreshed.getIdToken(true);
      return true;
    } on FirebaseAuthException catch (e) {
      throw AuthException(_messageFor(e));
    } finally {
      refreshingVerification.value = false;
    }
  }

  Future<void> updateNama(String uid, String nama) async {
    final trimmed = nama.trim();
    try {
      await _userDoc(uid).update({'nama': trimmed});
      await _auth.currentUser?.updateDisplayName(trimmed);
    } on FirebaseException catch (e) {
      throw AuthException('Gagal memperbarui nama (${e.code}).');
    }
  }

  Future<void> updatePhotoUrl(String uid, String? photoUrl) async {
    final trimmed = photoUrl?.trim();
    final value = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    try {
      await _userDoc(uid).update({'photo_url': value});
    } on FirebaseException catch (e) {
      throw AuthException('Gagal memperbarui foto profil (${e.code}).');
    }
  }

  /// Mengirim tautan verifikasi ke [newEmail] setelah re-autentikasi dengan
  /// [currentPassword]. Email di Firebase Auth berubah otomatis setelah tautan
  /// diklik oleh pengguna, lalu dapat disinkronkan via [syncEmailChange].
  Future<void> requestEmailChange({
    required String uid,
    required String newEmail,
    required String currentPassword,
  }) async {
    final user = _auth.currentUser;
    final currentEmail = user?.email?.trim();
    if (user == null || currentEmail == null || currentEmail.isEmpty) {
      throw const AuthException(
        'Sesi login tidak ditemukan. Silakan masuk kembali.',
      );
    }

    final normalized = newEmail.trim().toLowerCase();
    if (normalized == currentEmail.toLowerCase()) {
      throw const AuthException(
        'Email baru harus berbeda dari email saat ini.',
      );
    }

    try {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(
          email: currentEmail,
          password: currentPassword,
        ),
      );
      await user.verifyBeforeUpdateEmail(normalized);
      await _userDoc(uid).update({'pending_email': normalized});
    } on FirebaseAuthException catch (e) {
      throw AuthException(_reauthMessageFor(e));
    } on FirebaseException catch (e) {
      throw AuthException('Gagal memperbarui email (${e.code}).');
    }
  }

  /// Memperbarui password akun setelah re-autentikasi dengan [currentPassword].
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _auth.currentUser;
    final currentEmail = user?.email?.trim();
    if (user == null || currentEmail == null || currentEmail.isEmpty) {
      throw const AuthException(
        'Sesi login tidak ditemukan. Silakan masuk kembali.',
      );
    }
    if (currentPassword.isEmpty) {
      throw const AuthException('Password saat ini wajib diisi.');
    }
    if (newPassword.isEmpty) {
      throw const AuthException('Password baru wajib diisi.');
    }
    if (newPassword == currentPassword) {
      throw const AuthException(
        'Password baru harus berbeda dari password saat ini.',
      );
    }

    try {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(
          email: currentEmail,
          password: currentPassword,
        ),
      );
      await user.updatePassword(newPassword);
    } on FirebaseAuthException catch (e) {
      throw AuthException(_reauthMessageFor(e));
    } on FirebaseException catch (e) {
      throw AuthException('Gagal memperbarui password (${e.code}).');
    }
  }

  static String _reauthMessageFor(FirebaseAuthException e) {
    if (e.code == 'wrong-password' ||
        e.code == 'invalid-credential' ||
        e.code == 'INVALID_LOGIN_CREDENTIALS') {
      return 'Password saat ini salah.';
    }
    return _messageFor(e);
  }

  /// Memuat ulang akun Firebase Auth dan menyinkronkan email baru ke Firestore
  /// bila tautan verifikasi ubah email sudah diklik.
  Future<bool> syncEmailChange(String uid) async {
    final user = _auth.currentUser;
    if (user == null) return false;
    try {
      await user.reload();
      final refreshed = _auth.currentUser;
      final authEmail = refreshed?.email?.trim().toLowerCase();
      if (refreshed == null || authEmail == null || authEmail.isEmpty) {
        return false;
      }
      await refreshed.getIdToken(true);
      return await _syncEmailIfNeeded(uid, authEmail, rethrowOnError: true);
    } on FirebaseAuthException catch (e) {
      throw AuthException(_messageFor(e));
    } on FirebaseException catch (e) {
      throw AuthException('Gagal menyinkronkan email (${e.code}).');
    }
  }

  Future<bool> _syncEmailIfNeeded(
    String uid,
    String authEmail, {
    bool rethrowOnError = false,
  }) async {
    try {
      final snap = await _userDoc(uid).get();
      final data = snap.data();
      if (data == null) return false;
      final storedEmail = (data['email'] ?? '').toString().trim().toLowerCase();
      final pendingEmail = (data['pending_email'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
      if (storedEmail == authEmail && pendingEmail.isEmpty) {
        return false;
      }
      if (storedEmail != authEmail) {
        await _userDoc(uid).update({'email': authEmail, 'pending_email': null});
        return true;
      }
      return false;
    } catch (_) {
      if (rethrowOnError) rethrow;
      return false;
    }
  }

  static String _messageFor(FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':
        return 'Email sudah terdaftar. Silakan masuk atau gunakan Lupa Password.';
      case 'invalid-email':
        return 'Format email tidak valid.';
      case 'weak-password':
        return 'Password terlalu lemah.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
      case 'INVALID_LOGIN_CREDENTIALS':
        return 'Email atau password salah.';
      case 'user-disabled':
        return 'Akun ini dinonaktifkan. Hubungi admin fasilitas.';
      case 'too-many-requests':
        return 'Terlalu banyak percobaan. Coba lagi beberapa saat lagi.';
      case 'network-request-failed':
        return 'Tidak ada koneksi internet.';
      case 'operation-not-allowed':
        return 'Login email/password belum diaktifkan di Firebase Console.';
      case 'requires-recent-login':
        return 'Sesi sudah lama. Silakan keluar lalu masuk kembali.';
      default:
        return 'Terjadi kesalahan (${e.code}). Silakan coba lagi.';
    }
  }

  /// Membersihkan notifier internal saat service tidak lagi digunakan.
  void dispose() {
    registering.dispose();
    refreshingVerification.dispose();
  }
}
