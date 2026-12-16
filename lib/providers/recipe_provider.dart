import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/recipe.dart';
import '../services/recipe_repository.dart';

enum RecipeStatus { idle, loading, ready, error }

/// Shared state for recipes (S20, S21 and Saved recipes).
///
/// Data flow:
///   Firestore `recipes`                → RecipeRepository.fetchRecipes → [recipes]
///   Firestore `users/{uid}/savedRecipes` → RecipeRepository.watchSavedIds → [isSaved]
///   → this provider → screens (context.watch).
///
/// Only this class talks to the repository. Every change calls
/// notifyListeners, so all screens that watch it update at the same time.
class RecipeProvider extends ChangeNotifier {
  RecipeProvider({RecipeRepository? repository})
      : _repository = repository ?? RecipeRepository();

  final RecipeRepository _repository;

  // ---------------------------------------------------------------- catalog
  RecipeStatus _status = RecipeStatus.idle;
  List<Recipe> _recipes = const [];
  String? _error;
  Future<void>? _inFlight;

  RecipeStatus get status => _status;
  List<Recipe> get recipes => _recipes;
  String? get error => _error;
  bool get isLoading => _status == RecipeStatus.idle || _status == RecipeStatus.loading;
  bool get isEmpty => _status == RecipeStatus.ready && _recipes.isEmpty;

  Recipe? byId(String id) {
    for (final r in _recipes) {
      if (r.id == id) return r;
    }
    return null;
  }

  // ----------------------------------------------------------- saved recipes
  String? _uid;
  Set<String> _savedIds = {};
  bool _savedLoading = false;
  String? _savedError;
  bool _savedWanted = false;
  StreamSubscription<Set<String>>? _savedSubscription;
  bool _disposed = false;

  /// The signed-in user whose saved recipes are shown.
  String? get userId => _uid;
  bool get savedLoading => _savedLoading;
  String? get savedError => _savedError;
  bool isSaved(String recipeId) => _savedIds.contains(recipeId);

  /// Saved recipes that are still in the catalog, sorted like the catalog.
  List<Recipe> get savedRecipes =>
      [for (final r in _recipes) if (_savedIds.contains(r.id)) r];

  /// Called by the household provider (ChangeNotifierProxyProvider in
  /// main.dart) when the signed-in user changes. Old data is cleared so one
  /// user never sees another user's saved recipes.
  void bindUser(String? uid) {
    if (uid == _uid) return;
    _uid = uid;
    _savedSubscription?.cancel();
    _savedSubscription = null;
    _savedIds = {};
    _savedError = null;
    _savedLoading = false;
    if (_savedWanted) _listenSaved();
  }

  // ---------------------------------------------------------------- loading
  /// Loads the catalog and starts following the saved recipes. Screens call
  /// this when they open; nothing is read from Firestore before that.
  Future<void> ensureLoaded() {
    _savedWanted = true;
    if (_savedSubscription == null && _savedError == null) _listenSaved();
    if (_status == RecipeStatus.ready) return Future.value();
    return _inFlight ?? load();
  }

  /// Loads (or reloads) the catalog. If a load is already running, waits for it.
  Future<void> load() => _inFlight ??= _loadCatalog().whenComplete(() => _inFlight = null);

  Future<void> _loadCatalog() async {
    _status = RecipeStatus.loading;
    _error = null;
    _notify();
    try {
      _recipes = await _repository.fetchRecipes();
      _status = RecipeStatus.ready;
    } on RecipeLoadException catch (e) {
      _error = e.message;
      _status = RecipeStatus.error;
    } catch (e) {
      // For example no Firebase app (widget tests).
      debugPrint('RecipeProvider: $e');
      _error = 'Something went wrong while loading the recipes.';
      _status = RecipeStatus.error;
    }
    _notify();
  }

  void _listenSaved() {
    final uid = _uid;
    if (uid == null) return;
    _savedLoading = true;
    _savedError = null;
    try {
      _savedSubscription = _repository.watchSavedIds(uid).listen(
        (ids) {
          if (uid != _uid) return; // an answer for a user who signed out
          _savedIds = ids;
          _savedLoading = false;
          _savedError = null;
          _notify();
        },
        onError: (Object e) {
          if (uid != _uid) return;
          debugPrint('RecipeProvider saved: $e');
          _savedLoading = false;
          _savedError = 'Your saved recipes could not be loaded.';
          _notify();
        },
      );
    } catch (e) {
      debugPrint('RecipeProvider saved: $e');
      _savedLoading = false;
      _savedError = 'Your saved recipes could not be loaded.';
    }
    _notify();
  }

  void retrySaved() {
    _savedSubscription?.cancel();
    _savedSubscription = null;
    _savedError = null;
    _listenSaved();
  }

  // ------------------------------------------------------------ save/remove
  /// Saves the recipe, or removes it when it is already saved.
  /// Returns true when the recipe is saved afterwards.
  /// Throws [RecipeLoadException] when the write fails.
  Future<bool> toggleSaved(String recipeId) async {
    final uid = _uid;
    if (uid == null) {
      throw const RecipeLoadException('Sign in to save recipes.');
    }
    if (isSaved(recipeId)) {
      await _repository.unsaveRecipe(uid, recipeId);
      _savedIds = {..._savedIds}..remove(recipeId);
      _notify();
      return false;
    }
    await _repository.saveRecipe(uid, recipeId);
    _savedIds = {..._savedIds, recipeId};
    _notify();
    return true;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _savedSubscription?.cancel();
    super.dispose();
  }
}
