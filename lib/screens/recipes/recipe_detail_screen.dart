import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/formatters.dart';
import '../../data/recipe_assistant.dart';
import '../../models/inventory_item.dart';
import '../../models/recipe.dart';
import '../../models/shopping_item.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/recipe_provider.dart';
import '../../providers/shopping_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/recipe_repository.dart' show RecipeLoadException;
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/bottom_actions.dart';
import '../../widgets/feedback_widgets.dart';
import '../../widgets/headers.dart';
import '../../widgets/inputs.dart';
import '../../widgets/status_badge.dart';
import 'recipe_card.dart';

/// S21 · Recipe detail – which ingredients are at home, which are missing,
/// and the steps.
///
/// Data: the kitchen comes from [InventoryProvider], the shopping list from
/// [ShoppingProvider] and the saved state from [RecipeProvider] (all Firestore).
/// "Add missing" writes the items to the household's shopping list, and the
/// bookmark saves the recipe in users/{uid}/savedRecipes.
class RecipeDetailScreen extends StatefulWidget {
  final Recipe recipe;
  const RecipeDetailScreen({super.key, required this.recipe});

  @override
  State<RecipeDetailScreen> createState() => _RecipeDetailScreenState();
}

class _RecipeDetailScreenState extends State<RecipeDetailScreen> {
  bool _adding = false;
  bool _saving = false;

  Recipe get recipe => widget.recipe;

  @override
  void initState() {
    super.initState();
    // Starts following the saved recipes when S21 is opened directly.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<RecipeProvider>().ensureLoaded();
    });
  }

  /// Shopping units are simpler than recipe units (no "tsp", "cloves"…).
  static (double, String) _shoppingAmount(RecipeIngredient ing) {
    if (ShoppingItem.units.contains(ing.unit) && ing.amount > 0) return (ing.amount, ing.unit);
    if (ing.unit == 'mL' && ing.amount > 0) return (ing.amount / 1000, 'L');
    return (1, 'pack');
  }

  Future<void> _addMissing(RecipeMatch match) async {
    final shopping = context.read<ShoppingProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final onList = shopping.toBuy.map((i) => i.name.trim().toLowerCase()).toSet();
    final toAdd = match.missing.where((i) => !onList.contains(i.name.trim().toLowerCase())).toList();
    if (toAdd.isEmpty) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('The missing ingredients are already on the shopping list')));
      return;
    }
    setState(() => _adding = true);
    int added = 0;
    try {
      for (final ing in toAdd) {
        final (amount, unit) = _shoppingAmount(ing);
        await shopping.addItem(ing.name, amount, unit);
        added++;
      }
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text('$added item${added == 1 ? '' : 's'} added to the shopping list'),
          // A snack bar with an action stays open by default; close it after 4 s.
          persist: false,
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'View',
            onPressed: () {
              if (!mounted) return;
              Navigator.of(context).pushNamedAndRemoveUntil(
                AppRoutes.main,
                (route) => false,
                arguments: 1, // Shopping tab
              );
            },
          ),
        ));
    } catch (e) {
      debugPrint('RecipeDetailScreen: $e');
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(added == 0
              ? 'Could not add the items to the shopping list. Try again.'
              : 'Only $added of ${toAdd.length} items were added. Try again for the rest.'),
        ));
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _toggleSaved() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      final saved = await context.read<RecipeProvider>().toggleSaved(recipe.id);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(saved ? 'Saved to your recipes' : 'Removed from saved recipes')));
    } on RecipeLoadException catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final inventory = context.watch<InventoryProvider>();
    final shopping = context.watch<ShoppingProvider>();
    final saved = context.watch<RecipeProvider>().isSaved(recipe.id);
    final match = RecipeAssistant.instance.match(recipe, inventory.items);
    final onList = shopping.toBuy.map((i) => i.name.trim().toLowerCase()).toSet();
    final stillMissing =
        match.missing.where((i) => !onList.contains(i.name.trim().toLowerCase())).length;
    final kitchenError = inventory.error;

    return Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
              children: [
                ScreenHeader(
                  actions: [
                    IconButton(
                      tooltip: saved ? 'Remove from saved recipes' : 'Save recipe',
                      onPressed: _saving ? null : _toggleSaved,
                      icon: Icon(
                        saved ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded,
                        color: saved ? AppColors.primary : AppColors.ink,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                const ClipRRect(
                  borderRadius: BorderRadius.all(Radius.circular(AppRadius.card)),
                  child: SizedBox(
                    height: 130,
                    width: double.infinity,
                    child: FittedBox(fit: BoxFit.cover, child: RecipePicture(size: 130, radius: 0)),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(recipe.title, style: AppTextStyles.display.copyWith(fontSize: 26)),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    PillChip(label: '${recipe.minutes} min', icon: Icons.schedule_rounded),
                    PillChip(label: '${recipe.servings} servings', icon: Icons.people_outline_rounded),
                    if (recipe.vegetarian) const PillChip(label: 'Vegetarian', icon: Icons.eco_outlined),
                  ],
                ),
                if (kitchenError != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  InfoNote(
                    tone: NoteTone.error,
                    title: 'Your kitchen could not be loaded.',
                    text: 'The "In kitchen" marks may be wrong. $kitchenError',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppButton(
                    label: 'Try again',
                    icon: Icons.refresh_rounded,
                    style: AppButtonStyle.secondary,
                    onPressed: inventory.retry,
                  ),
                ] else if (inventory.isLoading) ...[
                  const SizedBox(height: AppSpacing.md),
                  const InfoNote(text: 'Checking your kitchen…'),
                ] else if (match.expiringUsed.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  InfoNote(
                    tone: NoteTone.warning,
                    text: 'Uses ${_expiringText(inventory.items, match)}.',
                  ),
                ],
                SectionHeader(title: 'Ingredients · ${recipe.ingredients.length}'),
                AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.xs),
                  child: Column(
                    children: [
                      for (int i = 0; i < recipe.ingredients.length; i++) ...[
                        if (i > 0) const RowDivider(),
                        _IngredientRow(
                          ingredient: recipe.ingredients[i],
                          have: match.available.contains(recipe.ingredients[i]),
                        ),
                      ],
                    ],
                  ),
                ),
                SectionHeader(title: 'Steps · ${recipe.steps.length}'),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (int i = 0; i < recipe.steps.length; i++)
                        Padding(
                          padding: EdgeInsets.only(bottom: i == recipe.steps.length - 1 ? 0 : AppSpacing.md),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 24,
                                height: 24,
                                alignment: Alignment.center,
                                decoration: const BoxDecoration(color: AppColors.primarySoft, shape: BoxShape.circle),
                                child: Text('${i + 1}',
                                    style: AppTextStyles.badge.copyWith(color: AppColors.primary, fontSize: 12)),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(child: Text(recipe.steps[i], style: AppTextStyles.body.copyWith(height: 1.4))),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(AppSpacing.xs, AppSpacing.md, AppSpacing.xs, AppSpacing.xl),
                  child: Text('Suggested from your kitchen – check ingredients and allergies.', style: AppTextStyles.caption),
                ),
              ],
            ),
          ),
          bottomNavigationBar: BottomActions(
            children: [
              Expanded(
                child: match.missing.isEmpty
                    ? const AppButton(label: 'Everything is in your kitchen', icon: Icons.check_rounded, onPressed: null)
                    : AppButton(
                        label: _adding
                            ? 'Adding…'
                            : stillMissing == 0
                                ? 'Missing items are on the list'
                                : 'Add $stillMissing missing to shopping list',
                        icon: Icons.add_shopping_cart_rounded,
                        onPressed: stillMissing == 0 || _adding || !shopping.hasHousehold
                            ? null
                            : () => _addMissing(match),
                      ),
              ),
            ],
          ),
        );
  }

  String _expiringText(List<InventoryItem> inventory, RecipeMatch match) {
    final parts = <String>[];
    for (final name in match.expiringUsed) {
      final key = name.trim().toLowerCase();
      final item = inventory.where((i) => i.name.trim().toLowerCase() == key);
      final when = item.isEmpty ? '' : ' (expires ${Fmt.expiry(item.first.nextExpiry).toLowerCase()})';
      parts.add('$name$when');
    }
    return parts.join(' and ');
  }
}

class _IngredientRow extends StatelessWidget {
  final RecipeIngredient ingredient;
  final bool have;

  const _IngredientRow({required this.ingredient, required this.have});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Icon(
            have ? Icons.check_circle_rounded : Icons.cancel_outlined,
            size: 22,
            color: have ? AppColors.primary : AppColors.red,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: Text(ingredient.name, style: AppTextStyles.bodyStrong)),
          Text('${Fmt.qty(ingredient.amount)} ${ingredient.unit}', style: AppTextStyles.caption),
          const SizedBox(width: AppSpacing.sm),
          StatusBadge(
            text: have ? 'In kitchen' : 'Missing',
            tone: have ? BadgeTone.success : BadgeTone.danger,
          ),
        ],
      ),
    );
  }
}
