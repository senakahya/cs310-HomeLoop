import 'package:flutter_test/flutter_test.dart';
import 'package:homeloop/models/recipe.dart';
import 'package:homeloop/services/recipe_repository.dart';

void main() {
  test('toMap and fromMap keep every field', () {
    const recipe = Recipe(
      id: 'r9',
      title: 'Lentil soup',
      minutes: 30,
      servings: 4,
      vegetarian: true,
      ingredients: [RecipeIngredient('Lentils', 250, 'g'), RecipeIngredient('Onion', 1, 'pcs')],
      steps: ['Cook the lentils.', 'Blend and season.'],
    );
    final copy = Recipe.fromMap('r9', recipe.toMap());
    expect(copy.title, 'Lentil soup');
    expect(copy.minutes, 30);
    expect(copy.servings, 4);
    expect(copy.vegetarian, isTrue);
    expect(copy.ingredients.map((i) => i.name), ['Lentils', 'Onion']);
    expect(copy.ingredients.first.amount, 250);
    expect(copy.steps, hasLength(2));
  });

  test('Missing or null fields do not crash', () {
    final empty = Recipe.fromMap('x', null);
    expect(empty.title, 'Untitled recipe');
    expect(empty.minutes, 0);
    expect(empty.servings, 1);
    expect(empty.vegetarian, isFalse);
    expect(empty.ingredients, isEmpty);
    expect(empty.steps, isEmpty);
    expect(empty.isUsable, isFalse);
  });

  test('Wrong types and broken ingredients are skipped', () {
    final recipe = Recipe.fromMap('y', {
      'title': 'Toast',
      'minutes': '5',
      'servings': 2.0,
      'vegetarian': 'yes',
      'ingredients': [
        {'name': 'Bread', 'amount': 2, 'unit': 'pcs'},
        {'amount': 1},
        'not a map',
        {'name': 'Butter'},
      ],
      'steps': ['Toast the bread.', null, '  '],
    });
    expect(recipe.minutes, 5);
    expect(recipe.servings, 2);
    expect(recipe.vegetarian, isFalse);
    expect(recipe.ingredients.map((i) => i.name), ['Bread', 'Butter']);
    expect(recipe.ingredients.last.amount, 1);
    expect(recipe.ingredients.last.unit, 'pcs');
    expect(recipe.steps, ['Toast the bread.']);
  });

  test('Demo JSON without an id or ingredients is ignored', () {
    final recipes = RecipeRepository.parseRecipesJson('''
      {"recipes": [
        {"id": "a", "title": "Ok", "ingredients": [{"name": "Eggs"}], "steps": ["Cook."]},
        {"title": "No id", "ingredients": [{"name": "Eggs"}]},
        {"id": "b", "title": "No ingredients"}
      ]}
    ''');
    expect(recipes.map((r) => r.id), ['a']);
  });
}
