/// Shared Firestore collection names and document paths for HomeLoop.
///
/// Keep this file in sync with docs/firestore_schema.md.
/// User IDs are Firebase Auth UIDs; household IDs are Firestore document IDs,
/// not invitation codes. These helpers do not grant access to any documents.
class FirestorePaths {
  FirestorePaths._();

  // Collection names.
  static const String users = 'users';
  static const String households = 'households';
  static const String members = 'members';
  static const String inventory = 'inventory';
  static const String shoppingItems = 'shoppingItems';
  static const String expenses = 'expenses';
  static const String settlements = 'settlements';
  static const String recipes = 'recipes';
  static const String savedRecipes = 'savedRecipes';
  static const String invites = 'invites';

  // User profile and user-scoped collections.
  static String user(String uid) => '$users/${_segment(uid)}';

  static String userHouseholds(String uid) => '${user(uid)}/$households';

  static String userHousehold(String uid, String householdId) =>
      '${userHouseholds(uid)}/${_segment(householdId)}';

  static String userSavedRecipes(String uid) => '${user(uid)}/$savedRecipes';

  static String userSavedRecipe(String uid, String recipeId) =>
      '${userSavedRecipes(uid)}/${_segment(recipeId)}';

  // Household and household-scoped collections.
  static String household(String householdId) =>
      '$households/${_segment(householdId)}';

  static String householdMembers(String householdId) =>
      '${household(householdId)}/$members';

  static String householdMember(String householdId, String uid) =>
      '${householdMembers(householdId)}/${_segment(uid)}';

  static String householdInventory(String householdId) =>
      '${household(householdId)}/$inventory';

  static String inventoryItem(String householdId, String itemId) =>
      '${householdInventory(householdId)}/${_segment(itemId)}';

  static String householdShoppingItems(String householdId) =>
      '${household(householdId)}/$shoppingItems';

  static String shoppingItem(String householdId, String itemId) =>
      '${householdShoppingItems(householdId)}/${_segment(itemId)}';

  static String householdExpenses(String householdId) =>
      '${household(householdId)}/$expenses';

  static String expense(String householdId, String expenseId) =>
      '${householdExpenses(householdId)}/${_segment(expenseId)}';

  static String householdSettlements(String householdId) =>
      '${household(householdId)}/$settlements';

  static String settlement(String householdId, String settlementId) =>
      '${householdSettlements(householdId)}/${_segment(settlementId)}';

  // Shared recipe catalog and invitation lookup.
  static String recipe(String recipeId) => '$recipes/${_segment(recipeId)}';

  static String invite(String inviteCode) => '$invites/${_segment(inviteCode)}';

  // Prevent an empty ID or a nested path from being passed as a single ID.
  // This is basic input validation, not a substitute for Security Rules.
  static String _segment(String id) {
    if (id.trim().isEmpty || id.contains('/') || id == '.' || id == '..') {
      throw ArgumentError.value(id, 'id', 'Expected a single document ID');
    }
    return id;
  }
}
