import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeloop/models/inventory_item.dart';
import 'package:homeloop/services/inventory_repository.dart';
import 'package:homeloop/services/offline_write.dart';
import 'package:homeloop/services/shopping_repository.dart';

/// Saves must never "load forever" when the phone is offline (Step 5).
/// No real Firebase: FakeFirebaseFirestore and futures that never complete.
void main() {
  group('waitForServer', () {
    test('returns true when the server confirms the write', () async {
      expect(await waitForServer(Future<void>.value()), isTrue);
    });

    test('returns false instead of waiting forever when there is no answer', () async {
      final neverAnswers = Completer<void>().future;
      final synced = await waitForServer(neverAnswers, timeout: const Duration(milliseconds: 50));
      expect(synced, isFalse);
    });

    test('passes on real errors such as permission-denied', () async {
      expect(
        waitForServer(Future<void>.error(StateError('permission-denied'))),
        throwsStateError,
      );
    });
  });

  group('InventoryRepository', () {
    const home = 'h1';
    late FakeFirebaseFirestore db;
    late InventoryRepository repo;
    late InventoryItem milk;

    setUp(() async {
      db = FakeFirebaseFirestore();
      repo = InventoryRepository(firestore: db);
      milk = InventoryItem(
        id: 'milk',
        name: 'Milk',
        unit: 'L',
        location: StorageLocation.fridge,
        batches: [InventoryBatch(id: 'b1', quantity: 2)],
      );
      expect(await repo.saveItem(home, milk), isTrue);
    });

    Future<Map<String, dynamic>?> read() async =>
        (await db.doc('households/$home/inventory/milk').get()).data();

    test('online: useStock runs the transaction and reports synced', () async {
      final result = await repo.useStock(home, milk, 'b1', 0.5);
      expect(result.usedUp, isFalse);
      expect(result.synced, isTrue);
      expect((await read())!['batches'][0]['quantity'], 1.5);
    });

    test('offline: useStock changes the shown copy without a transaction', () async {
      final result = await repo.useStock(home, milk, 'b1', 0.5, offline: true);
      expect(result.synced, isFalse); // "will sync when online"
      await pumpEventQueue();
      expect((await read())!['batches'][0]['quantity'], 1.5);
    });

    test('offline: using up the last batch deletes the product', () async {
      final result = await repo.useStock(home, milk, 'b1', 2, offline: true);
      expect(result.usedUp, isTrue);
      await pumpEventQueue();
      expect(await read(), isNull);
    });

    test('offline: a new batch is added to the product', () async {
      final synced = await repo.addBatch(
        home,
        milk,
        InventoryBatch(id: 'b2', quantity: 1),
        offline: true,
      );
      expect(synced, isFalse);
      await pumpEventQueue();
      expect((await read())!['batches'], hasLength(2));
    });

    test('offline: editing a batch keeps the other fields', () async {
      await repo.updateBatch(
        home,
        item: milk,
        batchId: 'b1',
        name: 'Oat milk',
        unit: 'L',
        location: StorageLocation.fridge,
        quantity: 3,
        offline: true,
      );
      await pumpEventQueue();
      final data = (await read())!;
      expect(data['name'], 'Oat milk');
      expect(data['batches'][0]['quantity'], 3);
    });
  });

  test('ShoppingRepository: add and delete report synced when online', () async {
    final db = FakeFirebaseFirestore();
    final repo = ShoppingRepository(firestore: db);
    expect(await repo.addItem('h1', name: 'Eggs', quantity: 6, unit: 'pcs', addedById: 'u1'), isTrue);
    final docs = (await db.collection('households/h1/shoppingItems').get()).docs;
    expect(docs.single.data()['name'], 'Eggs');
    expect(await repo.deleteItem('h1', docs.single.id), isTrue);
  });
}
