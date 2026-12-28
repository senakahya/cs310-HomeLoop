import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/firestore_paths.dart';
import '../models/inventory_item.dart';
import 'cached_list.dart';
import 'offline_write.dart';

/// Reads and writes the kitchen inventory of one household in Cloud Firestore.
///
/// Path: households/{householdId}/inventory/{itemId} (see FirestorePaths and
/// docs/firestore_schema.md). Each document is one product; its purchases with
/// different expiry dates are stored in the `batches` array.
///
/// Changes to an existing product (new batch, edit, consumed / discarded) run
/// in a transaction: the current document is read and changed in one step, so
/// two members updating the same product at the same time do not overwrite
/// each other's change.
///
/// Offline: a transaction needs the server, so when the app is offline
/// ([offline] = true) the change is made on the copy the app already shows and
/// saved on the device; Firestore sends it when the connection is back. Every
/// write returns `true` when the server confirmed it and `false` when it is
/// only saved on the device for now ("will sync when online"). No save waits
/// forever.
///
/// Widgets never use this class directly; they go through InventoryProvider.
class InventoryRepository {
  InventoryRepository({FirebaseFirestore? firestore}) : _firestore = firestore;

  final FirebaseFirestore? _firestore;

  /// Looked up only when data is read or written, so creating the provider
  /// (for example in widget tests) does not need a Firebase app.
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _items(String householdId) =>
      _db.collection(FirestorePaths.householdInventory(householdId));

  DocumentReference<Map<String, dynamic>> _item(String householdId, String itemId) =>
      _db.doc(FirestorePaths.inventoryItem(householdId, itemId));

  /// Live list of all products. Emits again whenever any member changes them,
  /// and says whether the data came from the device's cache (offline).
  Stream<CachedList<InventoryItem>> watchItems(String householdId) {
    return watchCached(_items(householdId), InventoryItem.fromMap);
  }

  /// A new unique id for a product document.
  String newItemId(String householdId) => _items(householdId).doc().id;

  /// A new unique id for a batch inside a product.
  String newBatchId(String householdId) => _items(householdId).doc().id;

  /// How long an online transaction may take before we give up with an error.
  static const Duration transactionTimeout = Duration(seconds: 10);

  /// Creates the product or replaces it completely (new product, "Undo").
  Future<bool> saveItem(String householdId, InventoryItem item, {bool offline = false}) async {
    final write = _item(householdId, item.id).set(item.toMap());
    if (offline) return saveWithoutWaiting(write, item.name);
    return waitForServer(write);
  }

  Future<bool> deleteItem(String householdId, String itemId, {bool offline = false}) async {
    final write = _item(householdId, itemId).delete();
    if (offline) return saveWithoutWaiting(write, 'the removal');
    return waitForServer(write);
  }

  /// Adds a batch to an existing product. If the product was deleted in the
  /// meantime, it is created again with only this batch.
  Future<bool> addBatch(
    String householdId,
    InventoryItem item,
    InventoryBatch batch, {
    bool offline = false,
  }) async {
    final ref = _item(householdId, item.id);
    if (offline) {
      final updated = item.copy()..batches.add(batch);
      return saveWithoutWaiting(ref.set(updated.toMap()), 'a new batch of ${item.name}');
    }
    await _transaction((tx) async {
      final snap = await tx.get(ref);
      final current = snap.exists
          ? InventoryItem.fromMap(snap.id, snap.data())
          : (item.copy()..batches.clear());
      current.batches.add(batch);
      tx.set(ref, current.toMap());
    });
    return true;
  }

  /// Edits the product details and one of its batches.
  Future<bool> updateBatch(
    String householdId, {
    required InventoryItem item,
    required String batchId,
    required String name,
    required String unit,
    required StorageLocation location,
    required double quantity,
    DateTime? expiry,
    bool offline = false,
  }) async {
    final ref = _item(householdId, item.id);
    InventoryItem edit(InventoryItem current) {
      current
        ..name = name
        ..unit = unit
        ..location = location;
      for (final b in current.batches) {
        if (b.id == batchId) {
          b.quantity = quantity;
          b.expiry = expiry;
        }
      }
      return current;
    }

    if (offline) {
      return saveWithoutWaiting(ref.set(edit(item.copy()).toMap()), 'the changes to ${item.name}');
    }
    await _transaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw StateError('This item was removed by another member.');
      tx.set(ref, edit(InventoryItem.fromMap(snap.id, snap.data())).toMap());
    });
    return true;
  }

  /// Consumed / discarded: takes [amount] from one batch. An empty batch is
  /// removed; when no batch is left the product is deleted.
  /// `usedUp` is true when the whole product is used up.
  Future<({bool usedUp, bool synced})> useStock(
    String householdId,
    InventoryItem item,
    String batchId,
    double amount, {
    bool offline = false,
  }) async {
    final ref = _item(householdId, item.id);
    InventoryItem take(InventoryItem current) {
      for (final b in current.batches) {
        if (b.id == batchId) b.quantity = b.quantity - amount;
      }
      current.batches.removeWhere((b) => b.quantity <= 0.0001);
      return current;
    }

    if (offline) {
      final updated = take(item.copy());
      if (updated.batches.isEmpty) {
        return (usedUp: true, synced: saveWithoutWaiting(ref.delete(), item.name));
      }
      return (usedUp: false, synced: saveWithoutWaiting(ref.set(updated.toMap()), item.name));
    }
    final usedUp = await _transaction<bool>((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw StateError('This item was removed by another member.');
      final current = take(InventoryItem.fromMap(snap.id, snap.data()));
      if (current.batches.isEmpty) {
        tx.delete(ref);
        return true;
      }
      tx.set(ref, current.toMap());
      return false;
    });
    return (usedUp: usedUp, synced: true);
  }

  /// Runs an online transaction, but never waits forever: if the connection
  /// drops in the middle, the screen gets an error it can show.
  Future<T> _transaction<T>(TransactionHandler<T> handler) async {
    try {
      return await _db.runTransaction<T>(handler).timeout(transactionTimeout);
    } on TimeoutException {
      throw StateError('No connection to the server. Try again.');
    }
  }
}
