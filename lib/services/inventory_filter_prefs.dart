import 'package:shared_preferences/shared_preferences.dart';

import '../models/inventory_item.dart';

/// Remembers the location filter of the inventory screen (All / Fridge /
/// Freezer / Pantry) with SharedPreferences, so it is restored when the app
/// is opened again. The key includes the user: another account on the same
/// phone never gets someone else's filter.
class InventoryFilterPrefs {
  static String keyFor(String userId) => 'inventory_location_filter_$userId';
  static const _all = 'all';

  /// null = "All".
  Future<StorageLocation?> load(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.get(keyFor(userId));
    // Missing, "All" or a broken value of another type.
    if (saved is! String || saved == _all) return null;
    for (final loc in StorageLocation.values) {
      if (loc.name == saved) return loc;
    }
    return null;
  }

  Future<void> save(String userId, StorageLocation? filter) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(keyFor(userId), filter?.name ?? _all);
  }
}
