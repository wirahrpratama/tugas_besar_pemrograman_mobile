import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';

import '../services/auth_service.dart';

/// Mengubah error teknis menjadi pesan Bahasa Indonesia yang aman & ramah pengguna.
String friendlyErrorMessage(
  Object error, {
  String fallback = 'Terjadi kesalahan. Silakan coba lagi.',
}) {
  if (error is AuthException) {
    return error.message;
  }
  if (error is TimeoutException) {
    return 'Koneksi habis waktu. Periksa jaringan Anda lalu coba lagi.';
  }
  if (error is SocketException) {
    return 'Tidak ada koneksi internet. Periksa jaringan Anda lalu coba lagi.';
  }
  if (error is FirebaseAuthException) {
    switch (error.code) {
      case 'network-request-failed':
        return 'Tidak ada koneksi internet. Periksa jaringan Anda lalu coba lagi.';
      case 'too-many-requests':
        return 'Terlalu banyak percobaan. Tunggu beberapa saat lalu coba lagi.';
      case 'requires-recent-login':
        return 'Sesi sudah lama. Silakan keluar lalu masuk kembali.';
      case 'user-disabled':
        return 'Akun ini dinonaktifkan. Hubungi admin fasilitas.';
      default:
        return fallback;
    }
  }
  if (error is FirebaseException) {
    switch (error.code) {
      case 'permission-denied':
        return 'Anda tidak memiliki izin atau akun belum terverifikasi.';
      case 'unauthenticated':
        return 'Sesi login tidak valid atau telah berakhir. Silakan masuk ulang.';
      case 'unavailable':
      case 'network-request-failed':
        return 'Layanan sementara tidak tersedia. Periksa koneksi lalu coba lagi.';
      case 'deadline-exceeded':
      case 'aborted':
        return 'Permintaan habis waktu atau terjadi bentrok data. Silakan coba lagi.';
      case 'not-found':
        return 'Data yang diminta tidak ditemukan.';
      case 'already-exists':
        return 'Data sudah tercatat. Muat ulang halaman untuk melihat pembaruan.';
      case 'resource-exhausted':
        return 'Batas permintaan tercapai. Tunggu beberapa saat lalu coba lagi.';
      case 'failed-precondition':
        return 'Status data telah berubah. Muat ulang lalu coba lagi.';
      default:
        return fallback;
    }
  }

  var text = error.toString().trim();
  for (final prefix in const <String>[
    'Exception: ',
    'Bad state: ',
    'Invalid argument(s): ',
  ]) {
    if (text.startsWith(prefix)) {
      text = text.substring(prefix.length).trim();
    }
  }

  for (final codePrefix in const <String>[
    '401 Unauthorized:',
    '403 Forbidden:',
    '404 Not Found:',
    '409 Conflict:',
    '422 Validasi Gagal:',
  ]) {
    if (text.startsWith(codePrefix)) {
      final detail = text.substring(codePrefix.length).trim();
      return detail.isNotEmpty ? detail : fallback;
    }
  }

  final lower = text.toLowerCase();
  if (text.isEmpty ||
      text.length > 220 ||
      lower.contains('[cloud_firestore/') ||
      lower.contains('[firebase_auth/') ||
      lower.contains('socketexception') ||
      lower.contains('clientexception') ||
      lower.contains('handshakeexception') ||
      lower.contains('formatexception') ||
      lower.startsWith('instance of ')) {
    return fallback;
  }

  return text;
}
