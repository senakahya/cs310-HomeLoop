
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';

import 'firebase_options.dart';
import 'routes/app_routes.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  runApp(const HomeLoopApp());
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
