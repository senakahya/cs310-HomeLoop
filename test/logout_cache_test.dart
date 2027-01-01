import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart'
    show FirebaseAuth, User, UserCredential;
import 'package:flutter_test/flutter_test.dart';
import 'package:homeloop/providers/auth_provider.dart';
import 'package:homeloop/providers/profile_provider.dart';
import 'package:homeloop/services/auth_service.dart';
import 'package:homeloop/services/local_cache_cleaner.dart';
import 'package:homeloop/services/user_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/household_test_app.dart';

/// Records the order of the calls made during logout and login.
class _FakeFirestore implements FirebaseFirestore {
  _FakeFirestore(this.calls);
  final List<String> calls;
  bool failClear = false;
  Future<void> pendingWrites = Future.value();

  @override
  Future<void> terminate() async => calls.add('terminate');

  @override
  Future<void> clearPersistence() async {
    if (failClear) throw StateError('still running');
    calls.add('clear');
  }

  @override
  Future<void> waitForPendingWrites() => pendingWrites;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeUser implements User {
  @override
  String get uid => 'first';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCredential implements UserCredential {
  @override
  User? get user => _FakeUser();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuth implements FirebaseAuth {
  _FakeAuth(this.calls);
  final List<String> calls;
  bool failSignOut = false;

  @override
  Stream<User?> authStateChanges() => Stream.value(_FakeUser());

  @override
  Future<void> signOut() async {
    if (failSignOut) throw StateError('failed');
    calls.add('signOut');
  }

  @override
  Future<UserCredential> signInWithEmailAndPassword(
      {required String email, required String password}) async {
    calls.add('signIn');
    return _FakeCredential();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late List<String> calls;
  late _FakeFirestore db;
  late _FakeAuth firebaseAuth;
  late AuthService service;

  LocalCacheCleaner cleaner() =>
      LocalCacheCleaner(firestore: db, settleDelay: Duration.zero);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    calls = [];
    db = _FakeFirestore(calls);
    firebaseAuth = _FakeAuth(calls);
    service = AuthService(
        auth: firebaseAuth,
        users: UserRepository(firestore: db),
        cache: cleaner());
  });

  Future<bool> marked() async => (await SharedPreferences.getInstance())
      .containsKey(LocalCacheCleaner.markKey);

  test('Logout drops the user first and then clears the Firestore cache',
      () async {
    final auth = AuthProvider(service);
    addTearDown(auth.dispose);
    await pumpEventQueue();
    expect(auth.uid, 'first');
    auth.addListener(() => calls.add('uid: ${auth.uid}'));

    await auth.signOut();
    expect(calls, ['signOut', 'uid: null', 'terminate', 'clear']);
    expect(await marked(), false);
  });

  test('Logout clears the profile held in memory', () async {
    final data = FakeFirebaseFirestore();
    await data.doc('users/first').set({'name': 'Ada'});
    final profiles =
        ProfileProvider(repository: UserRepository(firestore: data));
    addTearDown(profiles.dispose);
    profiles.bind('first');
    await pumpEventQueue();
    expect(profiles.profile?.name, 'Ada');

    profiles.bind(null);
    expect(profiles.profile, isNull);
    await data.doc('users/first').update({'name': 'Late change'});
    await pumpEventQueue();
    expect(profiles.profile, isNull);
  });

  test('A failed clear is done after a restart, before the next login',
      () async {
    db.failClear = true;
    await service.signOut();
    await service.clearLocalData();
    expect(calls, isNot(contains('clear')));
    expect(await marked(), true);

    // A new service, like after closing and reopening the app.
    db.failClear = false;
    calls.clear();
    final restarted = AuthService(
        auth: firebaseAuth,
        users: UserRepository(firestore: db),
        cache: cleaner());
    await restarted.signIn(email: 'b@example.com', password: 'password');
    expect(calls, ['terminate', 'clear', 'signIn']);
  });

  test('The cache is kept when the user did not log out', () async {
    await service.clearLocalData();
    firebaseAuth.failSignOut = true;
    await expectLater(service.signOut(), throwsStateError);
    await service.clearLocalData();
    expect(calls, isEmpty);
  });

  test('Changes the server has not confirmed are reported as unsent', () async {
    const short = Duration(milliseconds: 10);
    expect(await cleaner().hasUnsentChanges(timeout: short), false);
    db.pendingWrites = Completer<void>().future; // offline: never confirmed
    expect(await cleaner().hasUnsentChanges(timeout: short), true);
  });

  testWidgets('Logout with unsent changes asks first and can be cancelled',
      (tester) async {
    final app = await HouseholdTestApp.create();
    app.session.unsentChanges = true;
    await app.pump(tester);
    await tester.tap(find.byTooltip('Profile'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign out without syncing?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(app.session.uid, 'sena');

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out').last);
    await tester.pumpAndSettle();
    expect(app.session.uid, isNull);
    expect(find.text('Welcome back'), findsOneWidget);
  });
}
