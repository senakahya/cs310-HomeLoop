import 'package:flutter/foundation.dart';

import '../models/recipe.dart';
import '../services/recipe_repository.dart';

enum RecipeStatus { idle, loading, ready, error }

/// Shared state for the recipe catalog.
/// The screens read [recipes] and [status]; only this class talks to the
/// repository. Every change calls notifyListeners, so all screens that
/// watch this provider update at the same time.
class RecipeProvider extends ChangeNotifier {
  RecipeProvider(this._repository);

  final RecipeRepository _repository;

  RecipeStatus _status = RecipeStatus.idle;
  List<Recipe> _recipes = const [];
  String? _error;
  bool _importing = false;
  Future<void>? _inFlight;

  RecipeStatus get status => _status;
  List<Recipe> get recipes => _recipes;
  String? get error => _error;
  bool get isImporting => _importing;
  bool get isEmpty => _status == RecipeStatus.ready && _recipes.isEmpty;

  Recipe? byId(String id) {
    for (final r in _recipes) {
      if (r.id == id) return r;
    }
    return null;
  }

  /// Loads the catalog once. If a load is already running, waits for it.
  /// Later calls do nothing unless the last load failed.
  Future<void> ensureLoaded() {
    if (_status == RecipeStatus.ready) return Future.value();
    return _inFlight ?? load();
  }

  /// Loads (or reloads) the catalog from Firestore.
  Future<void> load() => _inFlight ??= _load().whenComplete(() => _inFlight = null);

  Future<void> _load() async {
    _status = RecipeStatus.loading;
    _error = null;
    notifyListeners();
    try {
      _recipes = await _repository.fetchRecipes();
      _status = RecipeStatus.ready;
    } on RecipeLoadException catch (e) {
      _error = e.message;
      _status = RecipeStatus.error;
    } catch (_) {
      _error = 'Something went wrong while loading the recipes.';
      _status = RecipeStatus.error;
    }
    notifyListeners();
  }

  /// Demo helper: writes the sample recipes to Firestore, then reloads.
  /// Returns the number of recipes written; throws [RecipeLoadException].
  Future<int> importDemoRecipes() async {
    _importing = true;
    notifyListeners();
    try {
      final count = await _repository.importDemoRecipes();
      await load();
      return count;
    } finally {
      _importing = false;
      notifyListeners();
    }
  }
}
