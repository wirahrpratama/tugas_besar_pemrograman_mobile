import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sifasilitas/services/auth_service.dart';
import 'package:sifasilitas/services/report_repository.dart';

class _FakeUserCredential extends Fake implements UserCredential {}

class _FakeUser extends Fake implements User {
  _FakeUser({required this.uid, this.email, this.throwOnDelete});

  @override
  final String uid;

  @override
  final String? email;

  final Object? throwOnDelete;

  int reauthCalls = 0;
  int deleteCalls = 0;

  @override
  Future<UserCredential> reauthenticateWithCredential(
    AuthCredential credential,
  ) async {
    reauthCalls++;
    return _FakeUserCredential();
  }

  @override
  Future<void> delete() async {
    deleteCalls++;
    if (throwOnDelete != null) {
      throw throwOnDelete!;
    }
  }
}

class _FakeFirebaseAuth extends Fake implements FirebaseAuth {
  _FakeFirebaseAuth(this.user);

  final _FakeUser user;
  int signOutCalls = 0;

  @override
  User? get currentUser => user;

  @override
  Future<void> signOut() async {
    signOutCalls++;
  }
}

// ignore: subtype_of_sealed_class
class _FakeQueryDocSnap extends Fake
    implements QueryDocumentSnapshot<Map<String, dynamic>> {
  _FakeQueryDocSnap(this.id, this._data);

  @override
  final String id;

  final Map<String, dynamic> _data;

  @override
  bool get exists => true;

  @override
  Map<String, dynamic> data() => _data;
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
class _FakeQuerySnap extends Fake
    implements QuerySnapshot<Map<String, dynamic>> {
  _FakeQuerySnap(this.docs);

  @override
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;
}

// ignore: subtype_of_sealed_class
class _FakeDocRef extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  _FakeDocRef(this.id, this._store);

  @override
  final String id;

  final _FakeUsersFirestore _store;

  @override
  Stream<DocumentSnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) => Stream.value(_FakeDocSnap(id, _store.docs[id]));

  @override
  Future<void> delete() async {
    if (_store.throwPermissionDeniedOnDelete) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );
    }
    _store.docs.remove(id);
  }

  @override
  Future<void> update(Map<Object, Object?> data) async {
    final current = Map<String, dynamic>.from(_store.docs[id] ?? {});
    current.addAll(data.map((k, v) => MapEntry(k.toString(), v)));
    _store.docs[id] = current;
  }
}

// ignore: subtype_of_sealed_class
class _FakeQuery extends Fake implements Query<Map<String, dynamic>> {
  _FakeQuery(this._store, this._roleFilter);

  final _FakeUsersFirestore _store;
  final String _roleFilter;

  @override
  Query<Map<String, dynamic>> limit(int limit) => this;

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    final matching = _store.docs.entries
        .where((e) => e.value['role'] == _roleFilter)
        .map((e) => _FakeQueryDocSnap(e.key, e.value))
        .toList();
    return _FakeQuerySnap(matching);
  }
}

// ignore: subtype_of_sealed_class
class _FakeUsersColRef extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  _FakeUsersColRef(this._store);

  final _FakeUsersFirestore _store;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _FakeDocRef(path!, _store);

  @override
  Query<Map<String, dynamic>> limit(int limit) => this;

  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) {
    final docs = _store.docs.entries
        .map((e) => _FakeQueryDocSnap(e.key, e.value))
        .toList();
    return Stream.value(_FakeQuerySnap(docs));
  }

  @override
  Query<Map<String, dynamic>> where(
    Object field, {
    Object? isEqualTo,
    Object? isNotEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Object? isGreaterThanOrEqualTo,
    Object? arrayContains,
    Iterable<Object?>? arrayContainsAny,
    Iterable<Object?>? whereIn,
    Iterable<Object?>? whereNotIn,
    bool? isNull,
  }) => _FakeQuery(_store, isEqualTo.toString());
}

class _FakeUsersFirestore extends Fake implements FirebaseFirestore {
  final Map<String, Map<String, dynamic>> docs = {};
  bool throwPermissionDeniedOnDelete = false;

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) =>
      _FakeUsersColRef(this);
}

void main() {
  test(
    'deleteOwnAccount menghapus dokumen users/{uid} dan Auth user',
    () async {
      final firestore = _FakeUsersFirestore()
        ..docs['u-del'] = {
          'nama': 'Pelapor Dihapus',
          'identity_number': '241402010',
          'email': 'del@students.usu.ac.id',
          'sub_role': 'mahasiswa',
          'role': 'pelapor',
        };
      final fakeUser = _FakeUser(uid: 'u-del', email: 'del@students.usu.ac.id');
      final authService = AuthService(
        auth: _FakeFirebaseAuth(fakeUser),
        firestore: firestore,
      );

      await authService.deleteOwnAccount(currentPassword: 'Password1');

      expect(fakeUser.reauthCalls, 1);
      expect(fakeUser.deleteCalls, 1);
      expect(firestore.docs.containsKey('u-del'), isFalse);
    },
  );

  test(
    'deleteOwnAccount fallback menandai deleted=true saat delete ditolak dan menyaring dari watchAllUsers',
    () async {
      final firestore = _FakeUsersFirestore()
        ..throwPermissionDeniedOnDelete = true
        ..docs['u-del'] = {
          'nama': 'Pelapor Lama',
          'identity_number': '241402011',
          'email': 'lama@students.usu.ac.id',
          'sub_role': 'mahasiswa',
          'role': 'pelapor',
        }
        ..docs['u-aktif'] = {
          'nama': 'Pelapor Aktif',
          'identity_number': '241402012',
          'email': 'aktif@students.usu.ac.id',
          'sub_role': 'mahasiswa',
          'role': 'pelapor',
        }
        ..docs['u-tek-del'] = {
          'nama': 'Teknisi Terhapus',
          'identity_number': '1990',
          'email': 'tek@usu.ac.id',
          'sub_role': 'teknisi',
          'role': 'teknisi',
          'deleted': true,
        };
      final fakeUser = _FakeUser(
        uid: 'u-del',
        email: 'lama@students.usu.ac.id',
      );
      final authService = AuthService(
        auth: _FakeFirebaseAuth(fakeUser),
        firestore: firestore,
      );
      final repo = ReportRepository(firestore: firestore);

      await authService.deleteOwnAccount(currentPassword: 'Password1');

      expect(fakeUser.deleteCalls, 1);
      expect(firestore.docs['u-del']?['deleted'], isTrue);
      expect(await authService.watchAppUser('u-del').first, isNull);

      final visibleUsers = await repo.watchAllUsers().first;
      expect(visibleUsers.map((u) => u.uid), ['u-aktif']);

      final visibleTeknisi = await repo.listTeknisi();
      expect(visibleTeknisi, isEmpty);
    },
  );

  test(
    'deleteOwnAccount keluar sesi saat user.delete() gagal setelah profil terhapus',
    () async {
      final firestore = _FakeUsersFirestore()
        ..docs['u-partial'] = {
          'nama': 'Pelapor Parsial',
          'identity_number': '241402019',
          'email': 'parsial@students.usu.ac.id',
          'sub_role': 'mahasiswa',
          'role': 'pelapor',
        };
      final fakeUser = _FakeUser(
        uid: 'u-partial',
        email: 'parsial@students.usu.ac.id',
        throwOnDelete: FirebaseAuthException(code: 'network-request-failed'),
      );
      final fakeAuth = _FakeFirebaseAuth(fakeUser);
      final authService = AuthService(auth: fakeAuth, firestore: firestore);

      await expectLater(
        () => authService.deleteOwnAccount(currentPassword: 'Password1'),
        throwsA(isA<AuthException>()),
      );

      expect(firestore.docs.containsKey('u-partial'), isFalse);
      expect(fakeUser.deleteCalls, 1);
      expect(fakeAuth.signOutCalls, 1);
    },
  );
}
