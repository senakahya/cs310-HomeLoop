import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/inventory_item.dart';

/// Reads and writes the kitchen inventory of one household in Cloud Firestore.
///
/// Path: households/{householdId}/inventory/{itemId}
/// Each document is one product; its purchases with different expiry dates
/// are stored in the `batches` array.
///
/// Widgets never use this class directly; they go through InventoryProvider.
class InventoryRepository {
  InventoryRepository({FirebaseFirestore? firestore})
      : _firestore = firestore;

  final FirebaseFirestore? _firestore;

  /// Looked up only when data is read or written, so creating the provider
  /// (for example in widget tests) does not need a Firebase app.
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _items(String householdId) =>
      _db.collection('households').doc(householdId).collection('inventory');

  /// Live list of all products. Emits again whenever any member changes them.
  Stream<List<InventoryItem>> watchItems(String householdId) {
    return _items(householdId).snapshots().map((snapshot) => snapshot.docs
        .map((doc) => InventoryItem.fromMap(doc.id, doc.data()))
        .toList());
  }

  /// A new unique id for a product document.
  String newItemId(String householdId) => _items(householdId).doc().id;

  /// A new unique id for a batch inside a product.
  String newBatchId(String householdId) => _items(householdId).doc().id;

  /// Creates the product or replaces it completely (also used for "Undo").
  Future<void> saveItem(String householdId, InventoryItem item) {
    return _items(householdId).doc(item.id).set(item.toMap());
  }

  Future<void> deleteItem(String householdId, String itemId) {
    return _items(householdId).doc(itemId).delete();
  }
}
