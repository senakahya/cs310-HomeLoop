import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeloop/providers/recipe_provider.dart';
import 'package:homeloop/services/recipe_repository.dart';

Map<String, dynamic> recipe(String title, {List<Map<String, dynamic>>? ingredients}) => {
      'title': title,
      'minutes': 10,
      'servings': 2,
      'vegetarian': true,
      'ingredients': ingredients ??
          [
            {'name': 'Milk', 'amount': 200, 'unit': 'mL'},
          ],
      'steps': ['Mix.'],
    };

void main() {
  late FakeFirebaseFirestore db;
  late RecipeRepository repository;

  setUp(() async {
    db = FakeFirebaseFirestore();
    repository = RecipeRepository(firestore: db);
    await db.doc('recipes/r2').set(recipe('Pancakes'));
    await db.doc('recipes/r1').set(recipe('Oats'));
    // A broken document without ingredients is skipped, not shown.
    await db.doc('recipes/r3').set(recipe('Broken', ingredients: []));
  });

  test('Catalog is read from Firestore and sorted by title', () async {
    final recipes = await repository.fetchRecipes();
    expect(recipes.map((r) => r.id), ['r1', 'r2']);
    expect(recipes.first.title, 'Oats');
    expect(recipes.first.ingredients.first.amount, 200);
  });

  test('Saving and removing writes users/{uid}/savedRecipes', () async {
    await repository.saveRecipe('u1', 'r1');
    final saved = await db.doc('users/u1/savedRecipes/r1').get();
    expect(saved.exists, isTrue);
    expect(saved.data()!.keys, ['savedAt']);
    expect(await repository.watchSavedIds('u1').first, {'r1'});

    await repository.unsaveRecipe('u1', 'r1');
    expect((await db.doc('users/u1/savedRecipes/r1').get()).exists, isFalse);
    expect(await repository.watchSavedIds('u1').first, isEmpty);
  });

  test('Provider loads the catalog and toggles a saved recipe', () async {
    final provider = RecipeProvider(repository: repository)..bindUser('u1');
    await provider.ensureLoaded();
    expect(provider.status, RecipeStatus.ready);
    expect(provider.recipes, hasLength(2));

    expect(await provider.toggleSaved('r2'), isTrue);
    expect(provider.isSaved('r2'), isTrue);
    expect(provider.savedRecipes.map((r) => r.title), ['Pancakes']);

    expect(await provider.toggleSaved('r2'), isFalse);
    expect(provider.isSaved('r2'), isFalse);
    provider.dispose();
  });

  test('Saved recipes are cleared when another user signs in', () async {
    await repository.saveRecipe('u1', 'r1');
    final provider = RecipeProvider(repository: repository)..bindUser('u1');
    await provider.ensureLoaded();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(provider.isSaved('r1'), isTrue);

    provider.bindUser('u2');
    expect(provider.isSaved('r1'), isFalse);
    provider.dispose();
  });

  test('Saving without a signed-in user fails with a message', () async {
    final provider = RecipeProvider(repository: repository);
    await expectLater(provider.toggleSaved('r1'), throwsA(isA<RecipeLoadException>()));
    provider.dispose();
  });
}
