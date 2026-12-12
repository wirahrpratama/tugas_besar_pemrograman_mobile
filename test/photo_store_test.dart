import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sifasilitas/services/photo_store.dart';

class _FakeUser extends Fake implements User {
  _FakeUser(this.uid);

  @override
  final String uid;
}

class _FakeAuth extends Fake implements FirebaseAuth {
  _FakeAuth(this._user);

  final User? _user;

  @override
  User? get currentUser => _user;
}

// ignore: subtype_of_sealed_class
class _FakeDocSnap extends Fake
    implements DocumentSnapshot<Map<String, dynamic>> {
  _FakeDocSnap(this.id, this._data);

  @override
  final String id;

  final Map<String, dynamic>? _data;

  @override
  bool get exists => _data != null;

  @override
  Map<String, dynamic>? data() => _data;
}

// ignore: subtype_of_sealed_class
class _FakeDocRef extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  _FakeDocRef(this.id, this._db);

  @override
  final String id;

  final _FakeFirestore _db;

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) async {
    _db.docs[id] = Map<String, dynamic>.from(data);
  }

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([
    GetOptions? options,
  ]) async {
    _db.getCalls++;
    return _FakeDocSnap(id, _db.docs[id]);
  }
}

// ignore: subtype_of_sealed_class
class _FakeColRef extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  _FakeColRef(this._db);

  final _FakeFirestore _db;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) {
    final id = path ?? 'photo_${++_db.generatedId}';
    return _FakeDocRef(id, _db);
  }
}

class _FakeFirestore extends Fake implements FirebaseFirestore {
  final Map<String, Map<String, dynamic>> docs = {};
  int generatedId = 0;
  int getCalls = 0;

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) {
    expect(collectionPath, 'report_photos');
    return _FakeColRef(this);
  }
}

void main() {
  group('PhotoStore static helpers', () {
    test('isPhotoRef dan photoIdFromRef memvalidasi format referensi', () {
      expect(PhotoStore.isPhotoRef('photo:abc123'), isTrue);
      expect(PhotoStore.isPhotoRef('  photo:abc123  '), isTrue);
      expect(PhotoStore.photoIdFromRef('  photo:abc123  '), 'abc123');

      expect(PhotoStore.isPhotoRef('photo:'), isFalse);
      expect(PhotoStore.isPhotoRef('https://example.com/a.jpg'), isFalse);
      expect(PhotoStore.isPhotoRef(null), isFalse);
      expect(PhotoStore.photoIdFromRef('photo:   '), isNull);
    });
  });

  group('FirestorePhotoStore', () {
    late Directory tempDir;
    late File sampleFile;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('photo_store_test');
      sampleFile = File('${tempDir.path}/sample.jpg')
        ..writeAsBytesSync(List<int>.filled(64, 7));
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'uploadCompressedBytes menyimpan metadata dan memanfaatkan cache memori',
      () async {
        final db = _FakeFirestore();
        final auth = _FakeAuth(_FakeUser('user-1'));
        final store = FirestorePhotoStore(firestore: db, auth: auth);
        final bytes = Uint8List.fromList([1, 2, 3, 4, 5]);

        final ref = await store.uploadCompressedBytes(
          bytes,
          scope: 'chat',
          reportId: 'rep-9',
        );
        expect(ref, 'photo:photo_1');
        expect(db.docs['photo_1']?['owner_uid'], 'user-1');
        expect(db.docs['photo_1']?['scope'], 'chat');
        expect(db.docs['photo_1']?['report_id'], 'rep-9');

        // Mengambil pertama kali harus membaca dari cache tanpa query Firestore.
        final fromCache = await store.loadPhoto(ref);
        expect(fromCache, bytes);
        expect(db.getCalls, 0);

        // Setelah clearCache(), loadPhoto harus membaca ulang dari Firestore.
        store.clearCache();
        final fromFirestore = await store.loadPhoto(ref);
        expect(fromFirestore, bytes);
        expect(db.getCalls, 1);

        // Panggilan berikutnya kembali mengenai cache.
        await store.loadPhoto(ref);
        expect(db.getCalls, 1);
      },
    );

    test(
      'validasi ukuran, scope chat, autentikasi, dan ref tidak valid',
      () async {
        final db = _FakeFirestore();
        final auth = _FakeAuth(_FakeUser('user-1'));
        final store = FirestorePhotoStore(firestore: db, auth: auth);

        await expectLater(
          () => store.uploadCompressedBytes(Uint8List(0)),
          throwsStateError,
        );
        await expectLater(
          () => store.uploadCompressedBytes(Uint8List(PhotoStore.maxBytes)),
          throwsStateError,
        );
        await expectLater(
          () => store.uploadCompressedBytes(
            Uint8List.fromList([1, 2, 3]),
            scope: 'chat',
          ),
          throwsArgumentError,
        );
        await expectLater(
          () => store.loadPhoto('https://example.com/not-ref.jpg'),
          throwsArgumentError,
        );
        await expectLater(
          () => store.loadPhoto('photo:missing-doc'),
          throwsStateError,
        );

        final signedOutStore = FirestorePhotoStore(
          firestore: db,
          auth: _FakeAuth(null),
        );
        await expectLater(
          () =>
              signedOutStore.uploadCompressedBytes(Uint8List.fromList([1, 2])),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('401 Unauthorized'),
            ),
          ),
        );
      },
    );

    test(
      'uploadPhoto menurunkan skala dimensi dan kualitas hingga di bawah batas',
      () async {
        final db = _FakeFirestore();
        final auth = _FakeAuth(_FakeUser('user-1'));
        final attempts = <(int, int, int)>[];

        final store = FirestorePhotoStore(
          firestore: db,
          auth: auth,
          compressor:
              (
                file, {
                required minWidth,
                required minHeight,
                required quality,
              }) async {
                attempts.add((minWidth, minHeight, quality));
                // Lolos hanya setelah skala dimensi turun ke 0.75 (768px) dan kualitas 25.
                if (minWidth <= 768 && quality <= 25) {
                  return Uint8List.fromList([9, 8, 7]);
                }
                return Uint8List(PhotoStore.maxBytes + 100);
              },
        );

        final ref = await store.uploadPhoto(sampleFile);
        expect(ref, 'photo:photo_1');
        expect(attempts.first, (1024, 1024, 60));
        expect(attempts.last, (768, 768, 25));
        expect(attempts.length, 8);
      },
    );
  });
}
