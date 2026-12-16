import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:homeloop/data/recipe_assistant.dart';
import 'package:homeloop/models/inventory_item.dart';
import 'package:homeloop/models/recipe.dart';
import 'package:homeloop/services/recipe_repository.dart';

InventoryItem food(String name, {int? expiresInDays, double quantity = 1}) {
  final today = DateTime.now();
  return InventoryItem(
    id: name.toLowerCase(),
    name: name,
    unit: 'pcs',
    location: StorageLocation.fridge,
    batches: [
      InventoryBatch(
        id: 'b1',
        quantity: quantity,
        expiry: expiresInDays == null
            ? null
            : DateTime(today.year, today.month, today.day + expiresInDays),
      ),
    ],
  );
}

void main() {
  final assistant = RecipeAssistant.instance;
  // The same recipes that tool/seed_recipes.py writes to Firestore.
  final List<Recipe> catalog = RecipeRepository.parseRecipesJson(
    File('tool/recipes_seed.json').readAsStringSync(),
  );
  // A kitchen like the Step 2 demo: yogurt and milk expire soon.
  final kitchen = [
    food('Yogurt', expiresInDays: 1),
    food('Milk', expiresInDays: 2),
    food('Eggs', expiresInDays: 10),
    food('Rice'),
  ];

  test('Seed catalog is parsed into recipe objects', () {
    expect(catalog, hasLength(6));
    expect(catalog.every((r) => r.ingredients.isNotEmpty && r.steps.isNotEmpty), isTrue);
  });

  test('Ideas that use food expiring soon come first', () {
    final ideas = assistant.rank(catalog, kitchen);
    expect(ideas, isNotEmpty);
    expect(ideas.first.expiringUsed, isNotEmpty);
  });

  test('Missing ingredients are detected', () {
    final pancakes =
        assistant.rank(catalog, kitchen).firstWhere((m) => m.recipe.title == 'Yogurt pancakes');
    expect(pancakes.missing.map((i) => i.name), containsAll(['Flour', 'Baking powder']));
    expect(pancakes.readyToCook, isFalse);
  });

  test('Names match without caring about upper case', () {
    final oats = catalog.firstWhere((r) => r.title == 'Overnight oats');
    final match = assistant.match(oats, [food('yogurt', expiresInDays: 5), food(' MILK ')]);
    expect(match.available.map((i) => i.name), containsAll(['Yogurt', 'Milk']));
  });

  test('Vegetarian filter only returns vegetarian recipes', () {
    final ideas = assistant.rank(catalog, kitchen, vegetarianOnly: true);
    expect(ideas.every((m) => m.recipe.vegetarian), isTrue);
  });

  test('Expired or used-up food is never suggested', () {
    final oats = catalog.firstWhere((r) => r.title == 'Overnight oats');
    final match = assistant.match(oats, [
      food('Yogurt', expiresInDays: -2),
      food('Milk', expiresInDays: 1, quantity: 0),
    ]);
    expect(match.missing.map((i) => i.name), containsAll(['Yogurt', 'Milk']));
    expect(match.expiringUsed, isEmpty);
  });

  test('An empty catalog or kitchen gives a friendly message', () async {
    final noRecipes = await assistant.welcome(const [], kitchen);
    expect(noRecipes.recipes, isEmpty);
    expect(noRecipes.message, contains('no recipes'));

    final noFood = await assistant.welcome(catalog, const []);
    expect(noFood.recipes, isEmpty);
    expect(noFood.message, contains('inventory is empty'));
  });

  test('Offline mode shows the unavailable state', () async {
    assistant.simulateOffline = true;
    await expectLater(
      assistant.welcome(catalog, kitchen),
      throwsA(isA<RecipeAssistantUnavailable>()),
    );
    assistant.simulateOffline = false;
  });
}
