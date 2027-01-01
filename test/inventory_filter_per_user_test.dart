import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeloop/models/inventory_item.dart';
import 'package:homeloop/providers/inventory_provider.dart';
import 'package:homeloop/services/inventory_filter_prefs.dart';
import 'package:homeloop/services/inventory_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The saved inventory filter belongs to one user: another account on the same
/// phone must not get it.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  InventoryProvider newProvider() {
    final provider = InventoryProvider(
        repository: InventoryRepository(firestore: FakeFirebaseFirestore()));
    addTearDown(provider.dispose);
    return provider;
  }

  test('Each user gets their own filter back after logout and login', () async {
    final inventory = newProvider();
    inventory.bind(householdId: 'home', userId: 'first');
    await pumpEventQueue();
    await inventory.setFilter(StorageLocation.freezer);

    inventory.bind(householdId: null, userId: null);
    expect(inventory.filter, isNull);

    // Same household, other member.
    inventory.bind(householdId: 'home', userId: 'second');
    await pumpEventQueue();
    expect(inventory.filter, isNull);
    await inventory.setFilter(StorageLocation.pantry);

    inventory.bind(householdId: 'home', userId: 'first');
    await pumpEventQueue();
    expect(inventory.filter, StorageLocation.freezer);
  });

  test('The filter is restored after the app is restarted', () async {
    final before = newProvider();
    before.bind(householdId: 'home', userId: 'first');
    await pumpEventQueue();
    await before.setFilter(StorageLocation.fridge);

    final after = newProvider();
    after.bind(householdId: 'home', userId: 'first');
    await pumpEventQueue();
    expect(after.filter, StorageLocation.fridge);
  });

  test('A filter chosen while the saved one is loading is kept', () async {
    await InventoryFilterPrefs().save('first', StorageLocation.fridge);
    final inventory = newProvider();
    inventory.bind(householdId: 'home', userId: 'first');
    await inventory.setFilter(StorageLocation.pantry);
    await pumpEventQueue();
    expect(inventory.filter, StorageLocation.pantry);
  });
}
