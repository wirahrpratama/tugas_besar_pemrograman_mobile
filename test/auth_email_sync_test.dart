import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sifasilitas/services/auth_service.dart';

class _FakeUserCredential extends Fake implements UserCredential {
  _FakeUserCredential(this.user);

  @override
  final User? user;
}

class _FakeSyncUser extends Fake implements User {
  _FakeSyncUser({
    required this.uid,
    required this.email,
    required this.events,
    this.reloadedEmail,
    this.emailVerified = false,
    this.reloadedEmailVerified,
    this.onGetIdToken,
  });

  @override
  final String uid;

  @override
  String? email;

  @override
  bool emailVerified;

  final String? reloadedEmail;
  final bool? reloadedEmailVerified;
  final void Function()? onGetIdToken;
  final List<String> events;

  @override
  Future<void> reload() async {
    events.add('reload');
    if (reloadedEmail != null) {
      email = reloadedEmail;
    }
    if (reloadedEmailVerified != null) {
      emailVerified = reloadedEmailVerified!;
    }
  }

  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async {
    events.add('getIdToken($forceRefresh)');
    onGetIdToken?.call();
    return 'fake-token';
  }
}

class _FakeSyncAuth extends Fake implements FirebaseAuth {
  _FakeSyncAuth(this.user);

  final _FakeSyncUser user;

  @override
  User? get currentUser => user;

  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async => _FakeUserCredential(user);
}

// ignore: subtype_of_sealed_class
class _FakeSyncDocSnap extends Fake
    implements DocumentSnapshot<Map<String, dynamic>> {
  _FakeSyncDocSnap(this._data);

  final Map<String, dynamic>? _data;

  @override
  bool get exists => _data != null;

  @override
  Map<String, dynamic>? data() => _data;
}

// ignore: subtype_of_sealed_class
class _FakeSyncDocRef extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  _FakeSyncDocRef(this.id, this.store);

  @override
  final String id;

  final _FakeSyncFirestore store;

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([
    GetOptions? options,
  ]) async {
    store.events.add('firestore.get($id)');
    return _FakeSyncDocSnap(store.docs[id]);
  }

  @override
  Future<void> update(Map<Object, Object?> data) async {
    store.events.add('firestore.update($id)');
    if (store.throwOnUpdate != null) {
      throw store.throwOnUpdate!;
    }
    final current = Map<String, dynamic>.from(store.docs[id] ?? {});
    current.addAll(data.map((k, v) => MapEntry(k.toString(), v)));
    store.docs[id] = current;
  }
}

// ignore: subtype_of_sealed_class
class _FakeSyncCollection extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  _FakeSyncCollection(this.store);

  final _FakeSyncFirestore store;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _FakeSyncDocRef(path!, store);
}

class _FakeSyncFirestore extends Fake implements FirebaseFirestore {
  _FakeSyncFirestore(this.events);

  final List<String> events;
  final Map<String, Map<String, dynamic>> docs = {};
  Object? throwOnUpdate;

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) =>
      _FakeSyncCollection(this);
}

void main() {
  test(
    'syncEmailChange merefresh ID token sebelum mengupdate email di Firestore',
    () async {
      final events = <String>[];
      final firestore = _FakeSyncFirestore(events)
        ..docs['u1'] = {
          'email': 'lama@usu.ac.id',
          'pending_email': 'baru@usu.ac.id',
        };
      final user = _FakeSyncUser(
        uid: 'u1',
        email: 'lama@usu.ac.id',
        reloadedEmail: 'baru@usu.ac.id',
        events: events,
      );
      final authService = AuthService(
        auth: _FakeSyncAuth(user),
        firestore: firestore,
      );

      final changed = await authService.syncEmailChange('u1');

      expect(changed, isTrue);
      expect(events, [
        'reload',
        'getIdToken(true)',
        'firestore.get(u1)',
        'firestore.update(u1)',
      ]);
      expect(firestore.docs['u1']?['email'], 'baru@usu.ac.id');
      expect(firestore.docs['u1']?['pending_email'], isNull);
    },
  );

  test(
    'syncEmailChange melempar AuthException saat update Firestore gagal (tidak ditelan)',
    () async {
      final events = <String>[];
      final firestore = _FakeSyncFirestore(events)
        ..docs['u1'] = {'email': 'lama@usu.ac.id'}
        ..throwOnUpdate = FirebaseException(
          plugin: 'cloud_firestore',
          code: 'permission-denied',
        );
      final user = _FakeSyncUser(
        uid: 'u1',
        email: 'baru@usu.ac.id',
        events: events,
      );
      final authService = AuthService(
        auth: _FakeSyncAuth(user),
        firestore: firestore,
      );

      await expectLater(
        () => authService.syncEmailChange('u1'),
        throwsA(isA<AuthException>()),
      );
    },
  );

  test(
    'signIn tidak gagal meskipun sinkronisasi email pasca-login melempar error Firestore',
    () async {
      final events = <String>[];
      final firestore = _FakeSyncFirestore(events)
        ..docs['u1'] = {'email': 'lama@usu.ac.id'}
        ..throwOnUpdate = FirebaseException(
          plugin: 'cloud_firestore',
          code: 'unavailable',
        );
      final user = _FakeSyncUser(
        uid: 'u1',
        email: 'baru@usu.ac.id',
        events: events,
      );
      final authService = AuthService(
        auth: _FakeSyncAuth(user),
        firestore: firestore,
      );

      await authService.signIn(email: 'baru@usu.ac.id', password: 'Password1');
      expect(events, ['firestore.get(u1)', 'firestore.update(u1)']);
    },
  );

  test(
    'refreshEmailVerified menjaga refreshingVerification=true selama reload & getIdToken(true)',
    () async {
      final events = <String>[];
      late AuthService authService;
      var flagDuringGetIdToken = false;
      final user = _FakeSyncUser(
        uid: 'u1',
        email: 'pelapor@usu.ac.id',
        emailVerified: false,
        reloadedEmailVerified: true,
        events: events,
        onGetIdToken: () {
          flagDuringGetIdToken = authService.isRefreshingVerification;
        },
      );
      authService = AuthService(
        auth: _FakeSyncAuth(user),
        firestore: _FakeSyncFirestore(events),
      );

      final observedStates = <bool>[];
      authService.refreshingVerification.addListener(() {
        observedStates.add(authService.isRefreshingVerification);
      });

      final verified = await authService.refreshEmailVerified();

      expect(verified, isTrue);
      expect(flagDuringGetIdToken, isTrue);
      expect(authService.isRefreshingVerification, isFalse);
      expect(observedStates, [true, false]);
      expect(events, ['reload', 'getIdToken(true)']);
    },
  );
}
