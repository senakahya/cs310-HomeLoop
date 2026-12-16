import '../models/inventory_item.dart';
import '../models/recipe.dart';
import 'formatters.dart';

/// Thrown when the assistant cannot be reached (S20·a).
class RecipeAssistantUnavailable implements Exception {
  const RecipeAssistantUnavailable();
}

/// The answer of the assistant to one question.
class AssistantReply {
  final String message;
  final List<RecipeMatch> recipes;

  const AssistantReply(this.message, this.recipes);
}

/// Recipe ideas based on the kitchen inventory (proposal feature 7).
///
/// Step 3: the recipes come from the Firestore catalog (RecipeProvider) and
/// the food from the household's Firestore inventory (InventoryProvider).
/// The screens pass both in, so this class keeps no data of its own and only
/// ranks the recipes: food that expires soon is used first.
class RecipeAssistant {
  RecipeAssistant._();

  static final RecipeAssistant instance = RecipeAssistant._();

  /// Demo switch to show the "no connection" state (S20·a).
  bool simulateOffline = false;

  /// Checks which ingredients of [recipe] are in [inventory] and which of
  /// them expire soon. Expired food is never suggested: it counts as missing.
  RecipeMatch match(Recipe recipe, List<InventoryItem> inventory) {
    final available = <RecipeIngredient>[];
    final missing = <RecipeIngredient>[];
    final expiring = <String>[];
    for (final ingredient in recipe.ingredients) {
      final item = _find(inventory, ingredient.name);
      if (item == null || item.totalQuantity <= 0 || _isExpired(item.nextExpiry)) {
        missing.add(ingredient);
        continue;
      }
      available.add(ingredient);
      if (_expiresSoon(item.nextExpiry)) expiring.add(ingredient.name);
    }
    return RecipeMatch(
      recipe: recipe,
      available: available,
      missing: missing,
      expiringUsed: expiring,
    );
  }

  /// Recipes ranked for today: expiring food first, then fewest missing items.
  /// Recipes that use nothing from the kitchen are left out.
  List<RecipeMatch> rank(
    List<Recipe> catalog,
    List<InventoryItem> inventory, {
    bool vegetarianOnly = false,
    bool quickOnly = false,
  }) {
    final matches = <RecipeMatch>[];
    for (final recipe in catalog) {
      if (vegetarianOnly && !recipe.vegetarian) continue;
      if (quickOnly && recipe.minutes > 20) continue;
      final m = match(recipe, inventory);
      if (m.available.isEmpty) continue;
      matches.add(m);
    }
    int score(RecipeMatch m) =>
        m.expiringUsed.length * 3 + m.available.length - m.missing.length * 2;
    matches.sort((a, b) => score(b).compareTo(score(a)));
    return matches;
  }

  /// First message when the screen opens.
  Future<AssistantReply> welcome(List<Recipe> catalog, List<InventoryItem> inventory) async {
    await _fakeNetworkDelay();
    if (catalog.isEmpty) {
      return const AssistantReply('There are no recipes in the catalog yet.', []);
    }
    if (inventory.isEmpty) {
      return const AssistantReply(
        'Your inventory is empty. Add the food you have at home and I will suggest recipes.',
        [],
      );
    }
    final dated = inventory.where((i) => i.nextExpiry != null).toList()
      ..sort((a, b) => a.nextExpiry!.compareTo(b.nextExpiry!));
    final expiring = dated.where((i) => _expiresSoon(i.nextExpiry)).toList();
    final expired = dated.where((i) => _isExpired(i.nextExpiry)).toList();
    final ideas = rank(catalog, inventory).take(2).toList();
    final expiredNote = expired.isEmpty
        ? ''
        : ' ${expired.map((i) => i.name).join(', ')} '
            '${expired.length == 1 ? 'has' : 'have'} expired, so I left '
            '${expired.length == 1 ? 'it' : 'them'} out.';
    if (ideas.isEmpty) {
      return AssistantReply(
        'None of the recipes uses the food you have right now.$expiredNote '
        'Add more food to your inventory and ask again.',
        const [],
      );
    }
    if (expiring.isEmpty) {
      return AssistantReply('Nothing expires soon.$expiredNote Here are ideas with what you have:', ideas);
    }
    final parts = expiring
        .take(2)
        .map((i) => '${i.name} expires ${Fmt.expiry(i.nextExpiry).toLowerCase()}')
        .join(' and ');
    return AssistantReply('$parts.$expiredNote Here are ideas for today:', ideas);
  }

  /// Answers a typed question or a quick filter.
  Future<AssistantReply> ask(
    String question,
    List<Recipe> catalog,
    List<InventoryItem> inventory, {
    List<String> alreadyShown = const [],
  }) async {
    await _fakeNetworkDelay();
    final q = question.toLowerCase();
    final vegetarian = q.contains('vegetarian') || q.contains('veggie') ||
        q.contains('without meat') || q.contains('no meat');
    final quick = q.contains('quick') || q.contains('fast') || q.contains('20 min');

    var ideas = rank(catalog, inventory, vegetarianOnly: vegetarian, quickOnly: quick);
    final fresh = ideas.where((m) => !alreadyShown.contains(m.recipe.id)).toList();
    if (fresh.isNotEmpty) ideas = fresh;
    ideas = ideas.take(2).toList();

    if (ideas.isEmpty) {
      return const AssistantReply(
        "I couldn't find a recipe for that with the food you have. Try another idea.",
        [],
      );
    }
    String intro = 'Here are more ideas:';
    if (vegetarian && quick) {
      intro = 'Quick vegetarian ideas:';
    } else if (vegetarian) {
      intro = 'Vegetarian ideas from your kitchen:';
    } else if (quick) {
      intro = 'Ready in 20 minutes or less:';
    } else if (q.contains('expir')) {
      intro = 'These use the food that expires first:';
    }
    return AssistantReply(intro, ideas);
  }

  /// Same product, ignoring upper/lower case and extra spaces.
  static InventoryItem? _find(List<InventoryItem> inventory, String name) {
    final key = name.trim().toLowerCase();
    for (final item in inventory) {
      if (item.name.trim().toLowerCase() == key) return item;
    }
    return null;
  }

  static bool _isExpired(DateTime? d) => d != null && Fmt.daysFromToday(d) < 0;

  static bool _expiresSoon(DateTime? d) {
    if (d == null) return false;
    final days = Fmt.daysFromToday(d);
    return days >= 0 && days <= 3;
  }

  Future<void> _fakeNetworkDelay() async {
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (simulateOffline) throw const RecipeAssistantUnavailable();
  }
}
