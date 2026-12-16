import 'model_parsing.dart';

/// One ingredient line of a recipe, e.g. "Yogurt · 200 g".
class RecipeIngredient {
  final String name;
  final double amount;
  final String unit;

  const RecipeIngredient(this.name, this.amount, this.unit);

  Map<String, dynamic> toMap() => {
        'name': name,
        'amount': amount,
        'unit': unit,
      };

  /// Returns null when the entry has no usable name, so one broken
  /// ingredient is skipped instead of crashing the whole recipe.
  static RecipeIngredient? fromMap(Object? value) {
    if (value is! Map) return null;
    final name = parseString(value['name']).trim();
    if (name.isEmpty) return null;
    return RecipeIngredient(
      name,
      parseDouble(value['amount'], 1),
      parseString(value['unit'], 'pcs'),
    );
  }
}

/// A recipe from the shared catalog (S20 / S21).
///
/// Firestore document: recipes/{id}
/// { title, minutes, servings, vegetarian,
///   ingredients: [ {name, amount, unit} ], steps: [ String ] }
class Recipe {
  final String id;
  final String title;
  final int minutes;
  final int servings;
  final bool vegetarian;
  final List<RecipeIngredient> ingredients;
  final List<String> steps;

  const Recipe({
    required this.id,
    required this.title,
    required this.minutes,
    required this.servings,
    required this.vegetarian,
    required this.ingredients,
    required this.steps,
  });

  Map<String, dynamic> toMap() => {
        'title': title,
        'minutes': minutes,
        'servings': servings,
        'vegetarian': vegetarian,
        'ingredients': [for (final i in ingredients) i.toMap()],
        'steps': steps,
      };

  /// Missing or wrongly typed fields fall back to safe values.
  factory Recipe.fromMap(String id, Map<String, dynamic>? map) {
    final data = map ?? const <String, dynamic>{};
    final rawIngredients = data['ingredients'];
    final rawSteps = data['steps'];
    return Recipe(
      id: id,
      title: parseString(data['title'], 'Untitled recipe'),
      minutes: parseDouble(data['minutes']).round(),
      servings: parseDouble(data['servings'], 1).round(),
      vegetarian: parseBool(data['vegetarian']),
      ingredients: rawIngredients is List
          ? rawIngredients
              .map(RecipeIngredient.fromMap)
              .whereType<RecipeIngredient>()
              .toList()
          : const [],
      steps: rawSteps is List
          ? rawSteps
              .map((s) => parseString(s).trim())
              .where((s) => s.isNotEmpty)
              .toList()
          : const [],
    );
  }

  /// A recipe without ingredients cannot be matched with the kitchen.
  bool get isUsable => ingredients.isNotEmpty;
}

/// How well a recipe fits the food that is at home right now.
class RecipeMatch {
  final Recipe recipe;

  /// Ingredients that are in the kitchen inventory.
  final List<RecipeIngredient> available;

  /// Ingredients the household still has to buy.
  final List<RecipeIngredient> missing;

  /// Names of available ingredients that expire within 3 days.
  final List<String> expiringUsed;

  const RecipeMatch({
    required this.recipe,
    required this.available,
    required this.missing,
    required this.expiringUsed,
  });

  bool get readyToCook => missing.isEmpty;
}
