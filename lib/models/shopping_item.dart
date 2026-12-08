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
  final DateTime? createdAt;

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
  });

  static const List<String> units = ['pcs', 'kg', 'g', 'L', 'pack', 'bottle', 'loaf', 'jar'];

  /// Firestore document: households/{householdId}/shoppingItems/{id}.
  /// Field names follow the team's Step 3 Firestore structure.
  Map<String, dynamic> toMap() => {
        'name': name,
        'quantity': quantity,
        'unit': unit,
        'addedBy': addedById,
        'purchased': isPurchased,
        'purchasedBy': boughtById,
        'purchasedAt': purchasedOn,
        'createdAt': createdAt,
      };

  /// Missing or wrongly typed fields fall back to safe values.
  factory ShoppingItem.fromMap(String id, Map<String, dynamic>? map) {
    final data = map ?? const <String, dynamic>{};
    final boughtBy = data['purchasedBy'];
    return ShoppingItem(
      id: id,
      name: parseString(data['name'], 'Unnamed item'),
      quantity: parseDouble(data['quantity'], 1),
      unit: parseString(data['unit'], 'pcs'),
      addedById: parseString(data['addedBy']),
      isPurchased: parseBool(data['purchased']),
      boughtById: boughtBy is String && boughtBy.isNotEmpty ? boughtBy : null,
      purchasedOn: parseDate(data['purchasedAt']),
      createdAt: parseDate(data['createdAt']),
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
      );
}
