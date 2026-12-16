import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/recipe_assistant.dart';
import '../../models/recipe.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/recipe_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/recipe_repository.dart' show RecipeLoadException;
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/headers.dart';
import 'recipe_card.dart';

/// S21·b · Saved recipes – the recipes the signed-in user bookmarked.
///
/// Data: users/{uid}/savedRecipes (only the IDs) + the recipes catalog,
/// both through [RecipeProvider]. Swipe a card to remove it (with Undo).
class SavedRecipesScreen extends StatefulWidget {
  const SavedRecipesScreen({super.key});

  @override
  State<SavedRecipesScreen> createState() => _SavedRecipesScreenState();
}

class _SavedRecipesScreenState extends State<SavedRecipesScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<RecipeProvider>().ensureLoaded();
    });
  }

  void _retry() {
    final recipes = context.read<RecipeProvider>();
    if (recipes.status == RecipeStatus.error) recipes.load();
    if (recipes.savedError != null) recipes.retrySaved();
  }

  Future<void> _remove(Recipe recipe) async {
    final provider = context.read<RecipeProvider>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await provider.toggleSaved(recipe.id);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text('${recipe.title} removed from saved recipes'),
          persist: false,
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              try {
                if (!provider.isSaved(recipe.id)) await provider.toggleSaved(recipe.id);
              } on RecipeLoadException catch (e) {
                messenger.showSnackBar(SnackBar(content: Text(e.message)));
              }
            },
          ),
        ));
    } on RecipeLoadException catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final recipes = context.watch<RecipeProvider>();
    final inventory = context.watch<InventoryProvider>();
    final error = recipes.error ?? recipes.savedError;
    final loading = recipes.isLoading || recipes.savedLoading;
    final saved = recipes.savedRecipes;

    Widget body;
    if (error != null) {
      body = _Message(
        icon: Icons.cloud_off_rounded,
        failed: true,
        title: 'Saved recipes could not be loaded',
        text: error,
        onRetry: _retry,
      );
    } else if (loading) {
      body = const Padding(
        padding: EdgeInsets.symmetric(vertical: 64),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (saved.isEmpty) {
      body = const _Message(
        icon: Icons.bookmark_outline_rounded,
        title: 'No saved recipes yet',
        text: 'Open a recipe and tap the bookmark to keep it here.',
      );
    } else {
      body = Column(
        children: [
          for (final recipe in saved)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Dismissible(
                key: ValueKey('saved-${recipe.id}'),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: AppSpacing.lg),
                  decoration: BoxDecoration(
                    color: AppColors.red,
                    borderRadius: BorderRadius.circular(AppRadius.card),
                  ),
                  child: const Icon(Icons.bookmark_remove_outlined, color: Colors.white),
                ),
                onDismissed: (_) => _remove(recipe),
                child: RecipeCard(
                  match: RecipeAssistant.instance.match(recipe, inventory.items),
                  onTap: () => Navigator.of(context).pushNamed(AppRoutes.recipeDetail, arguments: recipe),
                ),
              ),
            ),
          const Padding(
            padding: EdgeInsets.only(top: AppSpacing.xs),
            child: Text('Swipe left to remove a recipe.', style: AppTextStyles.caption),
          ),
        ],
      );
    }

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.screen, 0, AppSpacing.screen, AppSpacing.xl),
          children: [
            const ScreenHeader(title: 'Saved recipes'),
            const SizedBox(height: AppSpacing.sm),
            body,
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final bool failed;
  final VoidCallback? onRetry;

  const _Message({
    required this.icon,
    required this.title,
    required this.text,
    this.failed = false,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: failed ? AppColors.redSoft : AppColors.primarySoft,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Icon(icon, size: 30, color: failed ? AppColors.red : AppColors.primary),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(title, style: AppTextStyles.title.copyWith(fontSize: 18), textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.xs),
          Text(text, style: AppTextStyles.bodyMuted, textAlign: TextAlign.center),
          if (onRetry != null) ...[
            const SizedBox(height: AppSpacing.lg),
            AppButton(label: 'Try again', icon: Icons.refresh_rounded, onPressed: onRetry, expand: false),
          ],
        ],
      ),
    );
  }
}
