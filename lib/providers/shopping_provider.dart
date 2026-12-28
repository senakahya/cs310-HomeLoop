import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/shopping_item.dart';
import '../services/cached_list.dart';
import '../services/shopping_repository.dart';

/// Shared state of the household's shopping list (S08–S10).
///
/// Data flow: Firestore → ShoppingRepository.watchItems (stream of
/// ShoppingItem objects) → this provider → screens (context.watch).
class ShoppingProvider extends ChangeNotifier {
  ShoppingProvider({ShoppingRepository? repository})
      : _repository = repository ?? ShoppingRepository();

  final ShoppingRepository _repository;
  StreamSubscription<CachedList<ShoppingItem>>? _subscription;

  String? _householdId;
  String _userId = '';
  List<ShoppingItem> _items = [];
  bool _isLoading = false;
  String? _error;
  bool _isOffline = false;
  bool _disposed = false;
  Timer? _offlineTimer;

  /// Whether the last data from Firestore came from the cache. Unlike
  /// [isOffline] it has no delay; saves use it to skip waiting for a server
  /// that cannot be reached.
  bool _fromCache = false;

  // ------------------------------------------------------------------ state
  String? get householdId => _householdId;
  bool get hasHousehold => _householdId != null;
  bool get isLoading => _isLoading;
  String? get error => _error;

  /// True when the list on screen comes from the device's cache because the
  /// server cannot be reached. Screens show OfflineBanner when this is true.
  bool get isOffline => _isOffline;

  /// The signed-in user; saved as `addedById` on new items.
  String get currentUserId => _userId;

  List<ShoppingItem> get shoppingItems => List.unmodifiable(_items);

  /// Not bought yet, newest first.
  List<ShoppingItem> get toBuy {
    final list = _items.where((i) => !i.isPurchased).toList();
    // A new item has no server time yet (pending), so it is treated as newest.
    final now = DateTime.now().add(const Duration(days: 1));
    list.sort((a, b) => (b.createdAt ?? now).compareTo(a.createdAt ?? now));
    return list;
  }

  /// Bought items, most recently bought first.
  List<ShoppingItem> get purchased {
    final list = _items.where((i) => i.isPurchased).toList();
    list.sort((a, b) => (b.purchasedOn ?? DateTime(2000)).compareTo(a.purchasedOn ?? DateTime(2000)));
    return list;
  }

  ShoppingItem? itemById(String id) {
    for (final item in _items) {
      if (item.id == id) return item;
    }
    return null;
  }

  // ---------------------------------------------------------------- loading
  /// Tells the provider which household and user it works for. Called by the
  /// household provider (ChangeNotifierProxyProvider in main.dart) whenever
  /// the signed-in user or the selected household changes.
  void bind({required String? householdId, required String currentUserId}) {
    _userId = currentUserId;
    if (householdId == null && _householdId == null) return;
    setHousehold(householdId);
  }

  void setUser(String? userId) {
    _userId = userId ?? '';
  }

  /// Starts listening to the list of the selected household; null = none.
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
          _error = 'Could not load the shopping list. Check your connection and try again.';
          debugPrint('ShoppingProvider: $e');
          notifyListeners();
        },
      );
    } catch (e) {
      // For example no Firebase app (widget tests) or an invalid id.
      _isLoading = false;
      _error = 'Could not load the shopping list. Check your connection and try again.';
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

  void retry() {
    final id = _householdId;
    _subscription?.cancel();
    _subscription = null;
    _householdId = null;
    setHousehold(id);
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

  /// S09 add (also used by "Add to shopping list" on S13 and by recipes).
  Future<bool> addItem(String name, double quantity, String unit) {
    return _repository.addItem(
      _requireHousehold,
      name: name,
      quantity: quantity,
      unit: unit,
      addedById: _userId,
      offline: _fromCache,
    );
  }

  /// S09 edit.
  Future<bool> updateItem(ShoppingItem item, String name, double quantity, String unit) {
    return _repository.updateItem(
      _requireHousehold,
      item.id,
      name: name,
      quantity: quantity,
      unit: unit,
      offline: _fromCache,
    );
  }

  /// S08 swipe-to-remove / S09 delete. Returns a copy for [restoreItem].
  Future<ShoppingItem> removeItem(ShoppingItem item) async {
    final backup = item.copy();
    await _repository.deleteItem(_requireHousehold, item.id, offline: _fromCache);
    return backup;
  }

  /// "Undo": writes the same document back with the same id.
  /// The Security Rules only let the member who added an item create it again,
  /// so Undo of another member's item can fail; the screen then shows an error.
  Future<bool> restoreItem(ShoppingItem item) {
    return _repository.restoreItem(_requireHousehold, item, offline: _fromCache);
  }

  /// S10: records who bought the items. It does NOT change inventory or expenses.
  Future<bool> markPurchased(List<String> itemIds, String buyerId, DateTime date) {
    return _repository.markPurchased(_requireHousehold, itemIds, buyerId, date, offline: _fromCache);
  }

  @override
  void dispose() {
    _disposed = true;
    _offlineTimer?.cancel();
    _subscription?.cancel();
    super.dispose();
  }
}
