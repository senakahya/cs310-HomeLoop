import 'dart:async';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeloop/data/home_store.dart';
import 'package:homeloop/models/household.dart';
import 'package:homeloop/models/household_account.dart';
import 'package:homeloop/models/member.dart';
import 'package:homeloop/providers/household_provider.dart';
import 'package:homeloop/services/household_failure.dart';
import 'package:homeloop/services/household_repository.dart';

class ControlledRepository extends HouseholdRepository {
  final accounts = StreamController<HouseholdAccount?>.broadcast();
  final homes = StreamController<List<Household>>.broadcast();
  final roster = StreamController<List<Member>>.broadcast();
  String? selected;
  Completer<String>? pendingCreate;
  ControlledRepository() : super(firestore: FakeFirebaseFirestore());
  @override
  Stream<HouseholdAccount?> watchAccount(String uid) => accounts.stream;
  @override
  Stream<List<Household>> watchHouseholds(String uid) => homes.stream;
  @override
  Stream<List<Member>> watchMembers(Household home) => roster.stream;
  @override
  Future<void> selectHousehold(String uid, String? hid) async {
    selected = hid;
  }

  @override
  Future<String> createHousehold(String uid, String name, Currency currency) =>
      pendingCreate!.future;
}

void main() {
  const account = HouseholdAccount(
      id: 'uid', name: 'Sena', colorHex: 'E07A5F', activeHouseholdId: 'second');
  Household home(String id) => Household(
      id: id,
      ownerId: 'uid',
      name: id,
      currencyCode: 'TRY',
      currencySymbol: '₺',
      inviteCode: 'InviteCode0000000000000000000001');
  late ControlledRepository repo;
  late HouseholdProvider provider;
  setUp(() {
    repo = ControlledRepository();
    provider = HouseholdProvider(repository: repo);
  });
  tearDown(() async {
    provider.dispose();
    await repo.accounts.close();
    await repo.homes.close();
    await repo.roster.close();
  });
  Future<void> load() async {
    provider.bind(userId: 'uid');
    repo.accounts.add(account);
    repo.homes.add([home('first'), home('second')]);
    await pumpEventQueue();
  }

  test('Restores server selection and persists an explicit switch', () async {
    await load();
    expect(provider.householdId, 'second');
    expect(await provider.switchHousehold('first'), true);
    expect(repo.selected, 'first');
    expect(provider.householdId, 'first');
    expect(await provider.switchHousehold('missing'), false);
  });

  test(
      'An operation from a previous session cannot switch the same user after a new sign-in',
      () async {
    await load();
    repo.pendingCreate = Completer<String>();
    final pending = provider.createHousehold('New home', Currency.all.first);
    provider.bind(userId: null);
    await load();
    expect(provider.householdId, 'second');
    repo.pendingCreate!.complete('first');
    expect(await pending, false);
    expect(provider.householdId, 'second');
    expect(provider.isBusy, false);
    expect(provider.takeNotice(), isNull);
  });
  test('Loading, empty and error states can recover', () async {
    provider.bind(userId: 'uid');
    expect(provider.isLoading, true);
    repo.accounts.add(account);
    repo.homes.add([]);
    await pumpEventQueue();
    expect(provider.isLoading, false);
    expect(provider.households, isEmpty);
    repo.homes.addError(const HouseholdFailure('No connection'));
    await pumpEventQueue();
    expect(provider.error, 'No connection');
    provider.retry();
    expect(provider.isLoading, true);
    repo.accounts.add(account);
    repo.homes.add([home('first')]);
    await pumpEventQueue();
    expect(provider.error, isNull);
    expect(provider.householdId, 'first');
  });
  test(
      'Remote removal selects another home; logout drops late callbacks and cached data',
      () async {
    await load();
    repo.homes.add([home('first')]);
    await pumpEventQueue();
    expect(provider.householdId, 'first');
    provider.bind(userId: null);
    repo.homes.add([home('second')]);
    repo.accounts.add(account);
    repo.roster
        .add([const Member(id: 'uid', name: 'Late', colorHex: 'E07A5F')]);
    await pumpEventQueue();
    expect(provider.userId, isNull);
    expect(provider.members, isEmpty);
    expect(provider.households, isEmpty);
    expect(provider.household, isNull);
  });
  test('Member stream failures clear the roster and can be retried', () async {
    await load();
    expect(provider.membersLoading, true);
    repo.roster.addError(const HouseholdFailure('Roster failed'));
    await pumpEventQueue();
    expect(provider.membersError, 'Roster failed');
    provider.retryMembers();
    repo.roster.add([]);
    await pumpEventQueue();
    expect(provider.membersError, isNull);
    expect(provider.membersLoading, false);
  });
  test('Missing profiles cannot expose household state', () async {
    provider.bind(userId: 'uid');
    repo.accounts.add(null);
    repo.homes.add([home('first')]);
    await pumpEventQueue();
    expect(provider.error, contains('profile is not ready'));
    expect(provider.household, isNull);
  });
  test('Legacy bridge isolates real users and never injects sample records',
      () {
    final store = HomeStore.demo();
    expect(store.shoppingItems, isNotEmpty);
    store.syncHouseholds('uid', account, [home('first')], home('first'), []);
    expect(store.shoppingItems, isEmpty);
    store.addShoppingItem('Private', 1, 'pcs');
    store.syncHouseholds(null, null, [], null, []);
    store.syncHouseholds(
        'other',
        const HouseholdAccount(id: 'other', name: 'Other', colorHex: 'E07A5F'),
        [home('first')],
        home('first'),
        []);
    expect(store.shoppingItems, isEmpty);
    expect(store.currentUserId, 'other');
    store.dispose();
  });
}
