import '../models/recipe.dart';
import 'formatters.dart';
import 'home_store.dart';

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
/// are passed in by the screen. The assistant ranks them so that food which
/// expires soon is used first. A later step can swap the ranking for Gemini
/// without changing the screens.
class RecipeAssistant {
  RecipeAssistant._();

  static final RecipeAssistant instance = RecipeAssistant._();

  /// Demo switch to show the "no connection" state (S20·a).
  bool simulateOffline = false;

  final HomeStore _store = HomeStore.instance;

  /// Checks which ingredients of [recipe] are at home and which expire soon.
  RecipeMatch match(Recipe recipe) {
    final available = <RecipeIngredient>[];
    final missing = <RecipeIngredient>[];
    final expiring = <String>[];
    for (final ingredient in recipe.ingredients) {
      final item = _store.inventory.where(
        (i) => i.name.toLowerCase() == ingredient.name.toLowerCase(),
      );
      // Expired food is never suggested: it counts as missing.
      if (item.isEmpty || _isExpired(item.first.nextExpiry)) {
        missing.add(ingredient);
        continue;
      }
      available.add(ingredient);
      if (_expiresSoon(item.first.nextExpiry)) {
        expiring.add(ingredient.name);
      }
    }
    return RecipeMatch(
      recipe: recipe,
      available: available,
      missing: missing,
      expiringUsed: expiring,
    );
  }

  /// Recipes ranked for today: expiring food first, then fewest missing items.
  List<RecipeMatch> rank(
    List<Recipe> catalog, {
    bool vegetarianOnly = false,
    bool quickOnly = false,
  }) {
    final matches = <RecipeMatch>[];
    for (final recipe in catalog) {
      if (vegetarianOnly && !recipe.vegetarian) continue;
      if (quickOnly && recipe.minutes > 20) continue;
      final m = match(recipe);
      if (m.available.isEmpty) continue;
      matches.add(m);
    }
    int score(RecipeMatch m) =>
        m.expiringUsed.length * 3 + m.available.length - m.missing.length * 2;
    matches.sort((a, b) => score(b).compareTo(score(a)));
    return matches;
  }

  /// First message when the screen opens.
  Future<AssistantReply> welcome(List<Recipe> catalog) async {
    await _fakeNetworkDelay();
    final expiring = _store.expiringSoon.where((i) => !_isExpired(i.nextExpiry)).toList();
    final expired = _store.expiringSoon.where((i) => _isExpired(i.nextExpiry)).toList();
    final ideas = rank(catalog).take(2).toList();
    final expiredNote = expired.isEmpty
        ? ''
        : ' ${expired.map((i) => i.name).join(', ')} ${expired.length == 1 ? 'has' : 'have'} expired, so I left ${expired.length == 1 ? 'it' : 'them'} out.';
    if (catalog.isEmpty) {
      return const AssistantReply('There are no recipes in the catalog yet.', []);
    }
    if (_store.inventory.isEmpty) {
      return const AssistantReply(
        'Your inventory is empty. Add the food you have at home and I will suggest recipes.',
        [],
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
    List<Recipe> catalog, {
    List<String> alreadyShown = const [],
  }) async {
    await _fakeNetworkDelay();
    final q = question.toLowerCase();
    final vegetarian = q.contains('vegetarian') || q.contains('veggie') ||
        q.contains('without meat') || q.contains('no meat');
    final quick = q.contains('quick') || q.contains('fast') || q.contains('20 min');

    var ideas = rank(catalog, vegetarianOnly: vegetarian, quickOnly: quick);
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
