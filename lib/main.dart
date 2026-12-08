import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';

import 'firebase_options.dart';
import 'providers/recipe_provider.dart';
import 'routes/app_routes.dart';
import 'services/recipe_repository.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  runApp(
    MultiProvider(
      // Shared app state (Step 3). Each module adds its own provider here,
      // one line per module.
      providers: [
        ChangeNotifierProvider(create: (_) => RecipeProvider(RecipeRepository())),
      ],
      child: const HomeLoopApp(),
    ),
  );
}

class HomeLoopApp extends StatelessWidget {
  const HomeLoopApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HomeLoop',
      theme: AppTheme.light,
      routes: {
        ...AppRoutes.householdRoutes,
        ...AppRoutes.authRoutes,
        ...AppRoutes.shoppingRoutes,
        ...AppRoutes.expenseRoutes,
        ...AppRoutes.inventoryRoutes,
        ...AppRoutes.mainRoutes,
        ...AppRoutes.recipeRoutes,
      },
    );
  }
}
