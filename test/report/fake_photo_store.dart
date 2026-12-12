import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:sifasilitas/services/photo_store.dart';

/// Pengganti [PhotoStore] untuk widget test (tanpa Firestore/kompresi).
class FakePhotoStore implements PhotoStore {
  /// Referensi yang dikembalikan upload berikutnya.
  String ref = 'photo:uji1';

  /// Bila diisi, `uploadPhoto` melempar ini (boleh Exception atau Error).
  Object? error;

  /// Bila diisi, `uploadPhoto` menunggu completer ini (upload lambat).
  Completer<String>? pending;

  /// Path file setiap upload, sesuai urutan.
  final List<String> uploads = [];

  @override
  Future<Uint8List> compressForAnalysis(File file) async =>
      Uint8List.fromList([1, 2, 3]);

  @override
  Future<String> uploadPhoto(
    File file, {
    String scope = 'report',
    String? reportId,
  }) async {
    uploads.add(file.path);
    final e = error;
    if (e != null) throw e;
    final wait = pending;
    if (wait != null) return wait.future;
    return ref;
  }

  @override
  Future<String> uploadCompressedBytes(
    Uint8List bytes, {
    String scope = 'report',
    String? reportId,
  }) async {
    uploads.add('bytes:${bytes.length}');
    final e = error;
    if (e != null) throw e;
    final wait = pending;
    if (wait != null) return wait.future;
    return ref;
  }

  @override
  void clearCache() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
