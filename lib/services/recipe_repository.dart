import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../models/recipe.dart';

/// Thrown when the recipe catalog cannot be loaded or saved.
/// [message] is short and safe to show on screen.
class RecipeLoadException implements Exception {
  final String message;
  const RecipeLoadException(this.message);

  @override
  String toString() => 'RecipeLoadException: $message';
}

/// All Firestore access for the shared recipe catalog (collection `recipes`).
/// Widgets never talk to Firestore directly; they go through RecipeProvider,
/// which uses this class.
class RecipeRepository {
  RecipeRepository({FirebaseFirestore? firestore}) : _firestore = firestore;

  final FirebaseFirestore? _firestore;

  static const String collectionName = 'recipes';
  static const String demoAsset = 'assets/data/recipes.json';
  static const Duration _timeout = Duration(seconds: 12);

  CollectionReference<Map<String, dynamic>> get _recipes =>
      (_firestore ?? FirebaseFirestore.instance).collection(collectionName);

  /// Reads every recipe and converts it into a [Recipe] object.
  /// Documents without ingredients are skipped; the rest is sorted by title.
  Future<List<Recipe>> fetchRecipes() async {
    try {
      final snapshot = await _recipes.get().timeout(_timeout);
      final recipes = snapshot.docs
          .map((doc) => Recipe.fromMap(doc.id, doc.data()))
          .where((r) => r.isUsable)
          .toList()
        ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      return recipes;
    } on TimeoutException {
      throw const RecipeLoadException('Loading recipes took too long. Check your connection and try again.');
    } on FirebaseException catch (e) {
      throw RecipeLoadException(_messageFor(e.code));
    }
  }

  /// Writes the demo recipes from [demoAsset] into Firestore.
  /// Each recipe keeps its id, so running it twice does not create copies.
  /// Returns how many recipes were written.
  Future<int> importDemoRecipes() async {
    final recipes = parseRecipesJson(await rootBundle.loadString(demoAsset));
    try {
      final batch = (_firestore ?? FirebaseFirestore.instance).batch();
      for (final recipe in recipes) {
        batch.set(_recipes.doc(recipe.id), recipe.toMap());
      }
      await batch.commit().timeout(_timeout);
      return recipes.length;
    } on TimeoutException {
      throw const RecipeLoadException('Saving the demo recipes took too long. Try again.');
    } on FirebaseException catch (e) {
      throw RecipeLoadException(_messageFor(e.code));
    }
  }

  /// Parses `{"recipes": [ {"id": ..., "title": ..., ...}, ... ]}`.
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

  static String _messageFor(String code) {
    switch (code) {
      case 'permission-denied':
        return 'You do not have permission to read the recipes.';
      case 'unavailable':
        return 'No connection to the server. Check your internet and try again.';
      case 'deadline-exceeded':
        return 'The server took too long to answer. Try again.';
      default:
        return 'Recipes could not be loaded ($code).';
    }
  }
}
