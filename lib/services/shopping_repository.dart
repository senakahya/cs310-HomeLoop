import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/firestore_paths.dart';
import '../models/shopping_item.dart';
import 'cached_list.dart';

/// Reads and writes the shared shopping list of one household in Cloud Firestore.
///
/// Path: households/{householdId}/shoppingItems/{itemId} (see FirestorePaths
/// and docs/firestore_schema.md, section 3.6).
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

  /// Adds a new item that nobody has bought yet. `createdAt` is set by the
  /// server, as the schema asks.
  Future<void> addItem(
    String householdId, {
    required String name,
    required double quantity,
    required String unit,
    required String addedById,
  }) {
    final item = ShoppingItem(
      id: '',
      name: name,
      quantity: quantity,
      unit: unit,
      addedById: addedById,
    );
    return _items(householdId).add({
      ...item.toMap(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// "Undo": writes the deleted item back with its original id and fields.
  Future<void> restoreItem(String householdId, ShoppingItem item) {
    final data = item.toMap();
    data['createdAt'] = item.createdAt ?? DateTime.now();
    return _item(householdId, item.id).set(data);
  }

  Future<void> updateItem(
    String householdId,
    String itemId, {
    required String name,
    required double quantity,
    required String unit,
  }) {
    return _item(householdId, itemId).update({
      'name': name,
      'quantity': quantity,
      'unit': unit,
    });
  }

  Future<void> deleteItem(String householdId, String itemId) {
    return _item(householdId, itemId).delete();
  }

  /// Marks several items as bought by one member, in a single batch write.
  /// Sibel's purchase confirmation (S10) may do this together with creating
  /// the expense instead; it does not touch inventory or expenses.
  Future<void> markPurchased(
    String householdId,
    List<String> itemIds,
    String buyerId,
    DateTime date,
  ) {
    final batch = _db.batch();
    for (final id in itemIds) {
      batch.update(_item(householdId, id), {
        'isPurchased': true,
        'boughtById': buyerId,
        'purchasedOn': date,
      });
    }
    return batch.commit();
  }
}
