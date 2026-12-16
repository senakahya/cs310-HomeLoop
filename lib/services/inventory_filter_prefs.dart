import 'package:shared_preferences/shared_preferences.dart';

import '../models/inventory_item.dart';

/// Remembers the location filter of the inventory screen (All / Fridge /
/// Freezer / Pantry) with SharedPreferences, so it is restored when the app
/// is opened again.
class InventoryFilterPrefs {
  static const _key = 'inventory_location_filter';
  static const _all = 'all';

  /// null = "All".
  Future<StorageLocation?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_key);
    if (saved == null || saved == _all) return null;
    for (final loc in StorageLocation.values) {
      if (loc.name == saved) return loc;
    }
    return null;
  }

  Future<void> save(StorageLocation? filter) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, filter?.name ?? _all);
  }
}
