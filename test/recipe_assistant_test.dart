import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:homeloop/data/home_store.dart';
import 'package:homeloop/data/recipe_assistant.dart';
import 'package:homeloop/models/recipe.dart';
import 'package:homeloop/services/recipe_repository.dart';

void main() {
  final assistant = RecipeAssistant.instance;
  // The same demo recipes that the app writes to Firestore.
  final List<Recipe> catalog = RecipeRepository.parseRecipesJson(
    File('assets/data/recipes.json').readAsStringSync(),
  );

  test('Demo catalog is parsed into recipe objects', () {
    expect(catalog, hasLength(6));
    expect(catalog.every((r) => r.ingredients.isNotEmpty && r.steps.isNotEmpty), isTrue);
  });

  test('Ideas that use food expiring soon come first', () {
    final ideas = assistant.rank(catalog);
    expect(ideas, isNotEmpty);
    expect(ideas.first.expiringUsed, isNotEmpty);
  });

  test('Missing ingredients are detected', () {
    final pancakes = assistant.rank(catalog).firstWhere((m) => m.recipe.title == 'Yogurt pancakes');
    final missing = pancakes.missing.map((i) => i.name).toList();
    expect(missing, containsAll(['Flour', 'Baking powder']));
    expect(pancakes.readyToCook, isFalse);
  });

  test('Vegetarian filter only returns vegetarian recipes', () {
    final ideas = assistant.rank(catalog, vegetarianOnly: true);
    expect(ideas.every((m) => m.recipe.vegetarian), isTrue);
  });

  test('An empty catalog gives a friendly message', () async {
    final reply = await assistant.welcome(const []);
    expect(reply.recipes, isEmpty);
    expect(reply.message, contains('no recipes'));
  });

  test('Expired food is never suggested', () async {
    final yogurt = HomeStore.instance.inventory.firstWhere((i) => i.name == 'Yogurt');
    final batch = yogurt.batches.first;
    final original = batch.expiry;
    batch.expiry = DateTime.now().subtract(const Duration(days: 2));

    final oats = assistant.rank(catalog).firstWhere((m) => m.recipe.title == 'Overnight oats');
    expect(oats.missing.map((i) => i.name), contains('Yogurt'));
    expect(oats.expiringUsed, isNot(contains('Yogurt')));

    batch.expiry = original;
  });

  test('Offline mode shows the unavailable state', () async {
    assistant.simulateOffline = true;
    await expectLater(assistant.welcome(catalog), throwsA(isA<RecipeAssistantUnavailable>()));
    assistant.simulateOffline = false;
  });
}
