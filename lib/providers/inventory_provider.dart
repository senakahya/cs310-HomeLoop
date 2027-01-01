import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/formatters.dart';
import '../models/inventory_item.dart';
import '../services/cached_list.dart';
import '../services/inventory_filter_prefs.dart';
import '../services/inventory_repository.dart';

/// Shared state of the kitchen inventory (S11–S14).
///
/// Data flow: Firestore → InventoryRepository.watchItems (stream of
/// InventoryItem objects) → this provider → screens (context.watch).
/// A change saved on one screen or by another member arrives through the
/// stream, so every screen that watches this provider rebuilds by itself.
class InventoryProvider extends ChangeNotifier {
  InventoryProvider({
    InventoryRepository? repository,
    InventoryFilterPrefs? filterPrefs,
  })  : _repository = repository ?? InventoryRepository(),
        _filterPrefs = filterPrefs ?? InventoryFilterPrefs();

  final InventoryRepository _repository;
  final InventoryFilterPrefs _filterPrefs;
  StreamSubscription<CachedList<InventoryItem>>? _subscription;

  String? _householdId;
  List<InventoryItem> _items = [];
  bool _isLoading = false;
  String? _error;
  bool _isOffline = false;
  Timer? _offlineTimer;

  /// Whether the last data from Firestore came from the cache. Unlike
  /// [isOffline] it has no delay; saves use it to skip waiting for a server
  /// that cannot be reached.
  bool _fromCache = false;
  String? _userId;
  StorageLocation? _filter;

  /// Goes up when the user or the filter changes, so a saved filter that
  /// arrives too late is ignored.
  int _filterVersion = 0;
  bool _disposed = false;

  // ------------------------------------------------------------------ state
  String? get householdId => _householdId;
  bool get hasHousehold => _householdId != null;
  bool get isLoading => _isLoading;

  /// A message for the error state, or null when loading worked.
  String? get error => _error;

  /// True when the list on screen comes from the device's cache because the
  /// server cannot be reached. Screens show OfflineBanner when this is true.
  bool get isOffline => _isOffline;

  List<InventoryItem> get items => List.unmodifiable(_items);

  /// Location filter of S11, saved with SharedPreferences. null = All.
  StorageLocation? get filter => _filter;

  /// Sorted by the soonest expiry date; items without a date go last.
  List<InventoryItem> get inventorySorted {
    final list = List<InventoryItem>.from(_items);
    list.sort((a, b) {
      final ea = a.nextExpiry;
      final eb = b.nextExpiry;
      if (ea == null && eb == null) return a.name.compareTo(b.name);
      if (ea == null) return 1;
      if (eb == null) return -1;
      return ea.compareTo(eb);
    });
    return list;
  }

  /// Products whose next batch expires in 3 days or less (used by Home and Recipes).
  List<InventoryItem> get expiringSoon {
    return inventorySorted.where((i) {
      final e = i.nextExpiry;
      return e != null && Fmt.daysFromToday(e) <= 3;
    }).toList();
  }

  InventoryItem? inventoryById(String id) {
    for (final item in _items) {
      if (item.id == id) return item;
    }
    return null;
  }

  // ---------------------------------------------------------------- loading
  /// Tells the provider which household and user it works for. Called by the household
  /// provider (ChangeNotifierProxyProvider in main.dart) whenever the signed-in
  /// user or the selected household changes. null = no household yet.
  void bind({required String? householdId, required String? userId}) {
    _setUser(userId);
    if (householdId == null && _householdId == null) return;
    setHousehold(householdId);
  }

  /// Starts listening to the inventory of the selected household.
  /// Called again when the user switches household; null = no household.
  void setHousehold(String? householdId) {
    if (householdId == _householdId && _subscription != null) return;
    _householdId = householdId;
    _subscription?.cancel();
    _subscription = null;
    _items = [];
    _error = null;
    _offlineTimer?.cancel();
    _offlineTimer = null;
    _isOffline = false;
    _fromCache = false;

    if (householdId == null) {
      _isLoading = false;
      notifyListeners();
      return;
    }

    _isLoading = true;
    notifyListeners();
    try {
      _subscription = _repository.watchItems(householdId).listen(
        (result) {
          _items = result.items;
          _isLoading = false;
          _error = null;
          _fromCache = result.isFromCache;
          _updateOffline(result.isFromCache);
          notifyListeners();
        },
        onError: (Object e) {
          _isLoading = false;
          _error = 'Could not load the inventory. Check your connection and try again.';
          debugPrint('InventoryProvider: $e');
          notifyListeners();
        },
      );
    } catch (e) {
      // For example no Firebase app (widget tests) or an invalid id.
      _isLoading = false;
      _error = 'Could not load the inventory. Check your connection and try again.';
      debugPrint('$runtimeType: $e');
      notifyListeners();
    }
  }

  /// How long the data must keep coming from the cache before the screen says
  /// "Offline". When the app starts, Firestore often answers from the cache
  /// for a moment before the server answers; this avoids a flashing banner.
  static const Duration offlineDelay = Duration(seconds: 2);

  void _updateOffline(bool fromCache) {
    if (!fromCache) {
      _offlineTimer?.cancel();
      _offlineTimer = null;
      _isOffline = false;
      return;
    }
    if (_isOffline || _offlineTimer != null) return;
    _offlineTimer = Timer(offlineDelay, () {
      _offlineTimer = null;
      if (_disposed) return;
      _isOffline = true;
      notifyListeners();
    });
  }

  /// "Try again" button of the error state.
  void retry() {
    final id = _householdId;
    _subscription?.cancel();
    _subscription = null;
    _householdId = null;
    setHousehold(id);
  }

  // ----------------------------------------------------------------- filter
  /// Drops the previous user's filter and loads the one [userId] saved.
  void _setUser(String? userId) {
    if (userId == _userId) return;
    _userId = userId;
    _filter = null;
    final version = ++_filterVersion;
    notifyListeners();
    if (userId != null) unawaited(_loadFilter(userId, version));
  }

  Future<void> _loadFilter(String userId, int version) async {
    try {
      final saved = await _filterPrefs.load(userId);
      if (_disposed || version != _filterVersion) return;
      _filter = saved;
      notifyListeners();
    } catch (e) {
      debugPrint('InventoryProvider: could not read the saved filter: $e');
    }
  }

  Future<void> setFilter(StorageLocation? filter) async {
    _filter = filter;
    _filterVersion++;
    notifyListeners();
    final userId = _userId;
    if (userId == null) return;
    try {
      await _filterPrefs.save(userId, filter);
    } catch (e) {
      debugPrint('InventoryProvider: could not save the filter: $e');
    }
  }

  // ------------------------------------------------------------------- CRUD
  String get _requireHousehold {
    final id = _householdId;
    if (id == null) throw StateError('No household selected');
    return id;
  }

  // Every save below returns true when the server confirmed it, and false
  // when the app is offline and the change is only saved on this device for
  // now (Firestore sends it later). Screens then say "will sync when online".
  // No save waits forever.

  /// S12 add: if the same product already exists in the same place with the
  /// same unit, the new package becomes a new batch of that product.
  Future<bool> addFood({
    required String name,
    required double quantity,
    required String unit,
    required StorageLocation location,
    DateTime? expiry,
  }) async {
    final householdId = _requireHousehold;
    final batch = InventoryBatch(
      id: _repository.newBatchId(householdId),
      quantity: quantity,
      expiry: expiry,
    );
    for (final item in _items) {
      if (item.name.toLowerCase() == name.toLowerCase() &&
          item.location == location &&
          item.unit == unit) {
        return _repository.addBatch(householdId, item, batch, offline: _fromCache);
      }
    }
    final item = InventoryItem(
      id: _repository.newItemId(householdId),
      name: name,
      unit: unit,
      location: location,
      batches: [batch],
    );
    return _repository.saveItem(householdId, item, offline: _fromCache);
  }

  /// S12 edit: changes the product details and one of its batches.
  Future<bool> updateFood({
    required InventoryItem item,
    required InventoryBatch batch,
    required String name,
    required double quantity,
    required String unit,
    required StorageLocation location,
    DateTime? expiry,
  }) {
    return _repository.updateBatch(
      _requireHousehold,
      item: inventoryById(item.id) ?? item,
      batchId: batch.id,
      name: name,
      unit: unit,
      location: location,
      quantity: quantity,
      expiry: expiry,
      offline: _fromCache,
    );
  }

  /// S11 swipe-to-remove. Returns a copy that can be passed to [restoreItem].
  Future<InventoryItem> removeItem(InventoryItem item) async {
    final householdId = _requireHousehold;
    final backup = item.copy();
    await _repository.deleteItem(householdId, item.id, offline: _fromCache);
    return backup;
  }

  /// "Undo" after a remove: writes the same document back.
  Future<bool> restoreItem(InventoryItem item) {
    return _repository.saveItem(_requireHousehold, item, offline: _fromCache);
  }

  /// S14: reduces a batch after food is consumed or discarded.
  /// An empty batch is removed; when no batch is left the product is deleted.
  /// `usedUp` is true if the whole product is used up.
  Future<({bool usedUp, bool synced})> useStock(
      InventoryItem item, InventoryBatch batch, double amount) {
    return _repository.useStock(
      _requireHousehold,
      inventoryById(item.id) ?? item,
      batch.id,
      amount,
      offline: _fromCache,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _offlineTimer?.cancel();
    _subscription?.cancel();
    super.dispose();
  }
}
