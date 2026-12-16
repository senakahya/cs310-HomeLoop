import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/firestore_paths.dart';
import '../models/recipe.dart';

/// Thrown when recipe data cannot be read or saved.
/// [message] is short and safe to show on screen.
class RecipeLoadException implements Exception {
  final String message;
  const RecipeLoadException(this.message);

  @override
  String toString() => 'RecipeLoadException: $message';
}

/// All Firestore access for recipes (docs/firestore_schema.md, 3.9 and 3.10):
///
/// * `recipes/{recipeId}` – the shared catalog. Signed-in users may only read
///   it; it is filled with `tool/seed_recipes.py`, not by the app.
/// * `users/{uid}/savedRecipes/{recipeId}` – the user's saved recipes,
///   `{ savedAt: server timestamp }`. Only the owner can read and write them.
///
/// Widgets never use this class directly; they go through RecipeProvider.
class RecipeRepository {
  RecipeRepository({FirebaseFirestore? firestore}) : _firestore = firestore;

  final FirebaseFirestore? _firestore;
  static const Duration _timeout = Duration(seconds: 12);

  /// Looked up only when data is read or written, so creating the provider
  /// (for example in widget tests) does not need a Firebase app.
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _catalog =>
      _db.collection(FirestorePaths.recipes);

  CollectionReference<Map<String, dynamic>> _saved(String uid) =>
      _db.collection(FirestorePaths.userSavedRecipes(uid));

  // ---------------------------------------------------------------- catalog
  /// Reads every recipe and converts it into a [Recipe] object.
  /// Documents without ingredients are skipped; the rest is sorted by title.
  Future<List<Recipe>> fetchRecipes() async {
    try {
      final snapshot = await _catalog.get().timeout(_timeout);
      final recipes = snapshot.docs
          .map((doc) => Recipe.fromMap(doc.id, doc.data()))
          .where((r) => r.isUsable)
          .toList()
        ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      return recipes;
    } on TimeoutException {
      throw const RecipeLoadException(
          'Loading recipes took too long. Check your connection and try again.');
    } on FirebaseException catch (e) {
      throw RecipeLoadException(_messageFor(e.code, 'Recipes could not be loaded'));
    }
  }

  // ----------------------------------------------------------- saved recipes
  /// Live set of recipe IDs that [uid] has saved.
  Stream<Set<String>> watchSavedIds(String uid) {
    return _saved(uid)
        .snapshots()
        .map((snapshot) => {for (final doc in snapshot.docs) doc.id});
  }

  /// Saves a recipe for [uid]. The document ID is the recipe ID, so saving
  /// twice keeps one document.
  Future<void> saveRecipe(String uid, String recipeId) async {
    try {
      await _db
          .doc(FirestorePaths.userSavedRecipe(uid, recipeId))
          .set({'savedAt': FieldValue.serverTimestamp()}).timeout(_timeout);
    } on TimeoutException {
      throw const RecipeLoadException('Saving took too long. Try again.');
    } on FirebaseException catch (e) {
      throw RecipeLoadException(_messageFor(e.code, 'The recipe could not be saved'));
    }
  }

  /// Removes a saved recipe of [uid]. The catalog itself is not changed.
  Future<void> unsaveRecipe(String uid, String recipeId) async {
    try {
      await _db.doc(FirestorePaths.userSavedRecipe(uid, recipeId)).delete().timeout(_timeout);
    } on TimeoutException {
      throw const RecipeLoadException('Removing took too long. Try again.');
    } on FirebaseException catch (e) {
      throw RecipeLoadException(_messageFor(e.code, 'The recipe could not be removed'));
    }
  }

  // ------------------------------------------------------------------ seed
  /// Parses the seed file `tool/recipes_seed.json`:
  /// `{"recipes": [ {"id": ..., "title": ..., ...}, ... ]}`.
  /// Used by the tests; the seed script reads the same file.
  static List<Recipe> parseRecipesJson(String source) {
    final decoded = jsonDecode(source);
    final list = decoded is Map ? decoded['recipes'] : decoded;
    if (list is! List) return const [];
    final recipes = <Recipe>[];
    for (final entry in list) {
      if (entry is! Map) continue;
      final map = Map<String, dynamic>.from(entry);
      final id = map['id'];
      if (id is! String || id.isEmpty) continue;
      final recipe = Recipe.fromMap(id, map);
      if (recipe.isUsable) recipes.add(recipe);
    }
    return recipes;
  }

  static String _messageFor(String code, String fallback) {
    switch (code) {
      case 'permission-denied':
        return 'You do not have permission to do this. Please sign in again.';
      case 'unavailable':
        return 'No connection to the server. Check your internet and try again.';
      case 'deadline-exceeded':
        return 'The server took too long to answer. Try again.';
      default:
        return '$fallback ($code).';
    }
  }
}
