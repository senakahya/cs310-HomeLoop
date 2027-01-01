import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeloop/providers/profile_provider.dart';
import 'package:homeloop/screens/profile/profile_screen.dart';
import 'package:homeloop/services/user_repository.dart';
import 'package:provider/provider.dart';

/// Like Firestore without a connection: changes are stored on the device, but
/// the server never confirms them.
class _OfflineFirestore extends FakeFirebaseFirestore {
  @override
  WriteBatch batch() => _OfflineBatch(super.batch());
}

class _OfflineBatch implements WriteBatch {
  _OfflineBatch(this._batch);
  final WriteBatch _batch;

  @override
  void update<T>(DocumentReference<T> document, T data) =>
      _batch.update<T>(document, data);

  @override
  Future<void> commit() async {
    await _batch.commit();
    return Completer<void>().future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<ProfileProvider> _profileFor(FakeFirebaseFirestore db) async {
  await db.doc('users/ada').set(
      {'name': 'Ada', 'email': 'ada@example.com', 'colorHex': 'E07A5F'});
  await db.doc('users/ada/households/home').set({'joinedAt': Timestamp.now()});
  await db
      .doc('households/home/members/ada')
      .set({'name': 'Ada', 'colorHex': 'E07A5F'});
  return ProfileProvider(
      repository: UserRepository(
          firestore: db, serverTimeout: const Duration(milliseconds: 50)))
    ..bind('ada');
}

void main() {
  test('An online save changes the profile and the household member copy',
      () async {
    final db = FakeFirebaseFirestore();
    final profiles = await _profileFor(db);
    addTearDown(profiles.dispose);
    await pumpEventQueue();

    expect(await profiles.save(name: ' Ada L. ', colorHex: '3D7DD8'),
        ProfileSaveResult.saved);
    final member = await db.doc('households/home/members/ada').get();
    expect(member.data(), {'name': 'Ada L.', 'colorHex': '3D7DD8'});
  });

  testWidgets('Saving the profile offline stops loading and says it will sync',
      (tester) async {
    final profiles = await _profileFor(_OfflineFirestore());
    await tester.pumpWidget(ChangeNotifierProvider<ProfileProvider?>(
      create: (_) => profiles,
      child: ChangeNotifierProvider<ProfileProvider>.value(
        value: profiles,
        child: const MaterialApp(home: ProfileScreen()),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField), 'Ada Lovelace');
    await tester.pump();
    await tester.tap(find.text('Save changes'));
    await tester.pump();
    expect(find.text('Saving…'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.text('Saving…'), findsNothing);
    expect(find.textContaining('Profile saved offline'), findsOneWidget);
    expect(profiles.profile?.name, 'Ada Lovelace');
  });
}
