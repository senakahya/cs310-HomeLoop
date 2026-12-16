import 'model_parsing.dart';

/// One line of the shared shopping list (S08).
class ShoppingItem {
  final String id;
  String name;
  double quantity;
  String unit;
  final String addedById;

  bool isPurchased;
  String? boughtById;
  DateTime? purchasedOn;

  /// When the item was put on the list (used to show the newest first).
  /// null while the server timestamp of a new item is still pending.
  final DateTime? createdAt;

  /// Optional link to the expense created when the item was bought (Sibel, S10).
  String? purchaseExpenseId;

  ShoppingItem({
    required this.id,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.addedById,
    this.isPurchased = false,
    this.boughtById,
    this.purchasedOn,
    this.createdAt,
    this.purchaseExpenseId,
  });

  static const List<String> units = ['pcs', 'kg', 'g', 'L', 'pack', 'bottle', 'loaf', 'jar'];

  /// Firestore document: households/{householdId}/shoppingItems/{id}.
  /// Field names follow docs/firestore_schema.md (section 3.6), which the
  /// Security Rules check exactly. The document id is not stored in the map.
  Map<String, dynamic> toMap() => {
        'name': name,
        'quantity': quantity,
        'unit': unit,
        'addedById': addedById,
        'isPurchased': isPurchased,
        'boughtById': boughtById,
        'purchasedOn': purchasedOn,
        'createdAt': createdAt,
        if (purchaseExpenseId != null) 'purchaseExpenseId': purchaseExpenseId,
      };

  /// Missing or wrongly typed fields fall back to safe values.
  factory ShoppingItem.fromMap(String id, Map<String, dynamic>? map) {
    final data = map ?? const <String, dynamic>{};
    final boughtBy = data['boughtById'];
    final expenseId = data['purchaseExpenseId'];
    return ShoppingItem(
      id: id,
      name: parseString(data['name'], 'Unnamed item'),
      quantity: parseDouble(data['quantity'], 1),
      unit: parseString(data['unit'], 'pcs'),
      addedById: parseString(data['addedById']),
      isPurchased: parseBool(data['isPurchased']),
      boughtById: boughtBy is String && boughtBy.isNotEmpty ? boughtBy : null,
      purchasedOn: parseDate(data['purchasedOn']),
      createdAt: parseDate(data['createdAt']),
      purchaseExpenseId: expenseId is String && expenseId.isNotEmpty ? expenseId : null,
    );
  }

  ShoppingItem copy() => ShoppingItem(
        id: id,
        name: name,
        quantity: quantity,
        unit: unit,
        addedById: addedById,
        isPurchased: isPurchased,
        boughtById: boughtById,
        purchasedOn: purchasedOn,
        createdAt: createdAt,
        purchaseExpenseId: purchaseExpenseId,
      );
}
