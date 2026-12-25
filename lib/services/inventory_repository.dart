import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/firestore_paths.dart';
import '../models/inventory_item.dart';
import 'cached_list.dart';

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

  /// Creates the product or replaces it completely (new product, "Undo").
  Future<void> saveItem(String householdId, InventoryItem item) {
    return _item(householdId, item.id).set(item.toMap());
  }

  Future<void> deleteItem(String householdId, String itemId) {
    return _item(householdId, itemId).delete();
  }

  /// Adds a batch to an existing product. If the product was deleted in the
  /// meantime, it is created again with only this batch.
  Future<void> addBatch(String householdId, InventoryItem item, InventoryBatch batch) {
    final ref = _item(householdId, item.id);
    return _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      final current = snap.exists
          ? InventoryItem.fromMap(snap.id, snap.data())
          : (item.copy()..batches.clear());
      current.batches.add(batch);
      tx.set(ref, current.toMap());
    });
  }

  /// Edits the product details and one of its batches.
  Future<void> updateBatch(
    String householdId, {
    required String itemId,
    required String batchId,
    required String name,
    required String unit,
    required StorageLocation location,
    required double quantity,
    DateTime? expiry,
  }) {
    final ref = _item(householdId, itemId);
    return _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw StateError('This item was removed by another member.');
      final current = InventoryItem.fromMap(snap.id, snap.data())
        ..name = name
        ..unit = unit
        ..location = location;
      for (final b in current.batches) {
        if (b.id == batchId) {
          b.quantity = quantity;
          b.expiry = expiry;
        }
      }
      tx.set(ref, current.toMap());
    });
  }

  /// Consumed / discarded: takes [amount] from one batch. An empty batch is
  /// removed; when no batch is left the product is deleted.
  /// Returns true if the whole product is used up.
  Future<bool> useStock(String householdId, String itemId, String batchId, double amount) {
    final ref = _item(householdId, itemId);
    return _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw StateError('This item was removed by another member.');
      final current = InventoryItem.fromMap(snap.id, snap.data());
      for (final b in current.batches) {
        if (b.id == batchId) b.quantity = b.quantity - amount;
      }
      current.batches.removeWhere((b) => b.quantity <= 0.0001);
      if (current.batches.isEmpty) {
        tx.delete(ref);
        return true;
      }
      tx.set(ref, current.toMap());
      return false;
    });
  }
}
