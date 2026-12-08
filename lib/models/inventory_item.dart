import 'package:flutter/material.dart';

import 'model_parsing.dart';

enum StorageLocation { fridge, freezer, pantry }

extension StorageLocationX on StorageLocation {
  String get label {
    switch (this) {
      case StorageLocation.fridge:
        return 'Fridge';
      case StorageLocation.freezer:
        return 'Freezer';
      case StorageLocation.pantry:
        return 'Pantry';
    }
  }

  IconData get icon {
    switch (this) {
      case StorageLocation.fridge:
        return Icons.kitchen_outlined;
      case StorageLocation.freezer:
        return Icons.ac_unit_rounded;
      case StorageLocation.pantry:
        return Icons.inventory_2_outlined;
    }
  }
}

/// The same product bought on different days is kept as separate batches,
/// because each batch can have its own expiry date.
class InventoryBatch {
  final String id;
  double quantity;

  /// Date printed on the package. Null = the package has no expiry date.
  DateTime? expiry;

  InventoryBatch({required this.id, required this.quantity, this.expiry});

  /// Stored inside the `batches` array of an inventory document.
  /// DateTime is written as a Firestore Timestamp by the SDK.
  Map<String, dynamic> toMap() => {
        'id': id,
        'quantity': quantity,
        'expiry': expiry,
      };

  /// Missing or wrong fields fall back to safe values instead of crashing.
  factory InventoryBatch.fromMap(Map<String, dynamic>? map, {String fallbackId = ''}) {
    final data = map ?? const <String, dynamic>{};
    return InventoryBatch(
      id: parseString(data['id'], fallbackId),
      quantity: parseDouble(data['quantity']),
      expiry: parseDate(data['expiry']),
    );
  }
}

/// A product in the kitchen inventory (S11).
class InventoryItem {
  final String id;
  String name;
  String unit;
  StorageLocation location;
  final List<InventoryBatch> batches;

  InventoryItem({
    required this.id,
    required this.name,
    required this.unit,
    required this.location,
    required this.batches,
  });

  double get totalQuantity {
    double total = 0;
    for (final b in batches) {
      total += b.quantity;
    }
    return total;
  }

  /// The soonest expiry date of all batches (null if no batch has a date).
  DateTime? get nextExpiry {
    DateTime? soonest;
    for (final b in batches) {
      final e = b.expiry;
      if (e != null && (soonest == null || e.isBefore(soonest))) {
        soonest = e;
      }
    }
    return soonest;
  }

  static const List<String> units = ['pcs', 'g', 'kg', 'mL', 'L', 'pack', 'jar'];

  /// Firestore document: households/{householdId}/inventory/{id}.
  /// The document id is not stored inside the map.
  Map<String, dynamic> toMap() => {
        'name': name,
        'unit': unit,
        'location': location.name,
        'batches': batches.map((b) => b.toMap()).toList(),
      };

  factory InventoryItem.fromMap(String id, Map<String, dynamic>? map) {
    final data = map ?? const <String, dynamic>{};
    final rawBatches = data['batches'];
    final batches = <InventoryBatch>[];
    if (rawBatches is List) {
      for (var i = 0; i < rawBatches.length; i++) {
        final raw = rawBatches[i];
        if (raw is Map) {
          batches.add(InventoryBatch.fromMap(
            Map<String, dynamic>.from(raw),
            fallbackId: '$id-b$i',
          ));
        }
      }
    }
    return InventoryItem(
      id: id,
      name: parseString(data['name'], 'Unnamed item'),
      unit: parseString(data['unit'], 'pcs'),
      location: parseLocation(data['location']),
      batches: batches,
    );
  }

  /// A copy with its own batch objects, used to undo a delete.
  InventoryItem copy() => InventoryItem(
        id: id,
        name: name,
        unit: unit,
        location: location,
        batches: batches
            .map((b) => InventoryBatch(id: b.id, quantity: b.quantity, expiry: b.expiry))
            .toList(),
      );
}

/// Unknown or missing location values become the pantry.
StorageLocation parseLocation(Object? value) {
  for (final loc in StorageLocation.values) {
    if (loc.name == value) return loc;
  }
  return StorageLocation.pantry;
}
