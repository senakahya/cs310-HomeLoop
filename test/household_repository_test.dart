import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeloop/models/household.dart';
import 'package:homeloop/models/member.dart';
import 'package:homeloop/services/household_failure.dart';
import 'package:homeloop/services/household_repository.dart';

void main() {
  const code = 'SunnyFlatInviteCode00000000000001';
  late FakeFirebaseFirestore db;
  late HouseholdRepository repo;
  setUp(() async {
    db = FakeFirebaseFirestore();
    repo = HouseholdRepository(firestore: db, inviteCode: () => code);
    for (final uid in ['owner', 'mate']) {
      await db.doc('users/$uid').set({
        'name': uid,
        'email': '$uid@example.com',
        'colorHex': 'E07A5F',
        'activeHouseholdId': null,
        'createdAt': FieldValue.serverTimestamp()
      });
    }
  });
  test(
      'Create matches the common schema and atomically writes the membership, index and invite',
      () async {
    final id = await repo.createHousehold('owner', ' Flat ', Currency.all[1]);
    final home = (await db.doc('households/$id').get()).data()!;
    expect(home.keys.toSet(), {
      'name',
      'currencyCode',
      'currencySymbol',
      'inviteCode',
      'ownerId',
      'createdAt'
    });
    expect(home['name'], 'Flat');
    expect(home['currencyCode'], 'EUR');
    expect(home['createdAt'], isA<Timestamp>());
    expect(
        (await db.doc('households/$id/members/owner').get())
            .data()!
            .keys
            .toSet(),
        {'name', 'colorHex', 'isOwner', 'joinedAt'});
    expect((await db.doc('users/owner/households/$id').get()).data()!.keys,
        ['joinedAt']);
    expect(
        (await db.doc('users/owner').get()).data()!['activeHouseholdId'], id);
    expect((await db.doc('invites/$code').get()).data()!['householdId'], id);
    expect((await repo.watchHouseholds('owner').first).single.id, id);
  });
  test(
      'Join is idempotent, preserves join time and streams names through individual household reads',
      () async {
    final id = await repo.createHousehold('owner', 'Flat', Currency.all.first);
    expect(await repo.joinHousehold('mate', code), id);
    final joined = (await db.doc('households/$id/members/mate').get()).data()!;
    expect(joined['joinCode'], code);
    expect(joined['isOwner'], false);
    await repo.joinHousehold('mate', code);
    expect(
        (await db.doc('households/$id/members/mate').get()).data()!['joinedAt'],
        joined['joinedAt']);
    final home = (await repo.watchHouseholds('mate').first).single;
    expect((await repo.watchMembers(home).first).map((member) => member.id),
        ['mate', 'owner']);
    await repo.renameHousehold('owner', id, 'Renamed');
    expect((await repo.watchHouseholds('mate').first).single.name, 'Renamed');
  });
  test('Malformed, missing and expired invitations cannot create a membership',
      () async {
    final id = await repo.createHousehold('owner', 'Flat', Currency.all.first);
    for (final invalid in [
      '123456',
      'InvalidInviteCode0000000000000000',
      '../../users'
    ]) {
      await expectLater(repo.joinHousehold('mate', invalid),
          throwsA(isA<HouseholdFailure>()));
    }
    await db
        .doc('invites/$code')
        .update({'expiresAt': Timestamp.fromDate(DateTime(2000))});
    await expectLater(
        repo.joinHousehold('mate', code), throwsA(isA<HouseholdFailure>()));
    expect((await db.doc('users/mate/households/$id').get()).exists, false);
  });
  test('Missing profiles do not produce partial households', () async {
    await expectLater(
        repo.createHousehold('missing', 'Flat', Currency.all.first),
        throwsA(isA<HouseholdFailure>()));
    expect((await db.collection('households').get()).docs, isEmpty);
  });
  test('Owner leave and non-owner management are blocked by the domain policy',
      () async {
    final id = await repo.createHousehold('owner', 'Flat', Currency.all.first);
    await repo.joinHousehold('mate', code);
    await expectLater(repo.removeMember('owner', id, 'owner', leaving: true),
        throwsA(isA<HouseholdFailure>()));
    await expectLater(repo.renameHousehold('mate', id, 'Hijack'),
        throwsA(isA<HouseholdFailure>()));
    await expectLater(repo.removeMember('mate', id, 'owner'),
        throwsA(isA<HouseholdFailure>()));
    expect((await db.doc('households/$id').get()).data()!['ownerId'], 'owner');
  });
  test(
      'Leave removes both membership records, clears active selection and retains historical data',
      () async {
    final id = await repo.createHousehold('owner', 'Flat', Currency.all.first);
    await repo.joinHousehold('mate', code);
    await db.doc('households/$id/expenses/past').set({'amount': 50});
    await repo.removeMember('mate', id, 'mate', leaving: true);
    expect(await repo.watchHouseholds('mate').first, isEmpty);
    expect((await db.doc('households/$id/members/mate').get()).exists, false);
    expect((await db.doc('users/mate').get()).data()!['activeHouseholdId'],
        isNull);
    expect((await db.doc('households/$id/expenses/past').get()).exists, true);
    expect(await repo.joinHousehold('mate', code), id);
  });
  test(
      'Owner removal preserves the other private profile and refreshing revokes the previous invite',
      () async {
    final id = await repo.createHousehold('owner', 'Flat', Currency.all.first);
    await repo.joinHousehold('mate', code);
    await repo.removeMember('owner', id, 'mate');
    expect((await db.doc('users/mate').get()).data()!['activeHouseholdId'], id);
    expect((await db.doc('users/mate/households/$id').get()).exists, false);
    final fresh = HouseholdRepository(
        firestore: db, inviteCode: () => 'RefreshedInviteCode00000000000001');
    await fresh.refreshInvite('owner', id);
    expect((await db.doc('invites/$code').get()).exists, false);
    await expectLater(
        repo.joinHousehold('mate', code), throwsA(isA<HouseholdFailure>()));
    expect(
        await repo.joinHousehold('mate', 'RefreshedInviteCode00000000000001'),
        id);
  });
  test('Models handle missing/null fields and preserve typed valid values', () {
    final home = Household.fromMap(
        'home', {'name': null, 'currencyCode': null, 'createdAt': null});
    expect(home.name, 'Household');
    expect(home.createdAt, isNull);
    expect(home.ownerId, isEmpty);
    final member = Member.fromMap(
        'uid', {'name': null, 'colorHex': 'broken', 'joinedAt': null},
        ownerId: 'someone-else');
    expect(member.isOwner, false);
    expect(member.joinedAt, isNull);
    expect(member.color, isNotNull);
    final valid = Household(
        id: 'hid',
        ownerId: 'owner',
        name: 'Flat',
        currencyCode: 'EUR',
        currencySymbol: '€',
        inviteCode: code,
        createdAt: DateTime(2026, 12, 12));
    final decoded = Household.fromMap(valid.id, valid.toMap());
    expect(decoded.createdAt, valid.createdAt);
    expect(decoded.currencySymbol, '€');
  });
}
