import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/firestore_paths.dart';
import '../models/shopping_item.dart';
import 'cached_list.dart';
import 'offline_write.dart';

/// Reads and writes the shared shopping list of one household in Cloud Firestore.
///
/// Path: households/{householdId}/shoppingItems/{itemId} (see FirestorePaths
/// and docs/firestore_schema.md, section 3.6).
///
/// Every write returns `true` when the server confirmed it and `false` when
/// the app is offline and the change is only saved on the device for now
/// (Firestore sends it when the connection is back). No save waits forever.
///
/// Widgets never use this class directly; they go through ShoppingProvider.
class ShoppingRepository {
  ShoppingRepository({FirebaseFirestore? firestore}) : _firestore = firestore;

  final FirebaseFirestore? _firestore;

  /// Looked up only when data is read or written, so creating the provider
  /// (for example in widget tests) does not need a Firebase app.
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _items(String householdId) =>
      _db.collection(FirestorePaths.householdShoppingItems(householdId));

  DocumentReference<Map<String, dynamic>> _item(String householdId, String itemId) =>
      _db.doc(FirestorePaths.shoppingItem(householdId, itemId));

  /// Live list of the household's shopping items, and whether it came from
  /// the device's cache (offline).
  Stream<CachedList<ShoppingItem>> watchItems(String householdId) {
    return watchCached(_items(householdId), ShoppingItem.fromMap);
  }

  Future<bool> _save(Future<void> write, String what, bool offline) async {
    if (offline) return saveWithoutWaiting(write, what);
    return waitForServer(write);
  }

  /// Adds a new item that nobody has bought yet. `createdAt` is set by the
  /// server, as the schema asks.
  Future<bool> addItem(
    String householdId, {
    required String name,
    required double quantity,
    required String unit,
    required String addedById,
    bool offline = false,
  }) {
    final item = ShoppingItem(
      id: '',
      name: name,
      quantity: quantity,
      unit: unit,
      addedById: addedById,
    );
    // doc() + set() instead of add(): the id is made on the device, so the
    // write can start without waiting for the server.
    final write = _items(householdId).doc().set({
      ...item.toMap(),
      'createdAt': FieldValue.serverTimestamp(),
    });
    return _save(write, name, offline);
  }

  /// "Undo": writes the deleted item back with its original id and fields.
  Future<bool> restoreItem(String householdId, ShoppingItem item, {bool offline = false}) {
    final data = item.toMap();
    data['createdAt'] = item.createdAt ?? DateTime.now();
    return _save(_item(householdId, item.id).set(data), item.name, offline);
  }

  Future<bool> updateItem(
    String householdId,
    String itemId, {
    required String name,
    required double quantity,
    required String unit,
    bool offline = false,
  }) {
    final write = _item(householdId, itemId).update({
      'name': name,
      'quantity': quantity,
      'unit': unit,
    });
    return _save(write, name, offline);
  }

  Future<bool> deleteItem(String householdId, String itemId, {bool offline = false}) {
    return _save(_item(householdId, itemId).delete(), 'the removal', offline);
  }

  /// Marks several items as bought by one member, in a single batch write.
  /// Sibel's purchase confirmation (S10) may do this together with creating
  /// the expense instead; it does not touch inventory or expenses.
  Future<bool> markPurchased(
    String householdId,
    List<String> itemIds,
    String buyerId,
    DateTime date, {
    bool offline = false,
  }) {
    final batch = _db.batch();
    for (final id in itemIds) {
      batch.update(_item(householdId, id), {
        'isPurchased': true,
        'boughtById': buyerId,
        'purchasedOn': date,
      });
    }
    return _save(batch.commit(), 'the purchase', offline);
  }
}
