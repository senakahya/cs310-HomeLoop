import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';

import 'firebase_options.dart';
import 'providers/auth_provider.dart';
import 'providers/expense_provider.dart';
import 'providers/household_provider.dart';
import 'providers/inventory_provider.dart';
import 'providers/profile_provider.dart';
import 'providers/recipe_provider.dart';
import 'providers/shopping_provider.dart';
import 'routes/app_routes.dart';
import 'screens/household/household_gate.dart';
import 'services/household_session.dart';
import 'services/auth_service.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  final authService = AuthService();
  // Finish a logout that was interrupted before its cached data was deleted.
  await authService
      .clearLocalData()
      .timeout(const Duration(seconds: 5), onTimeout: () {});
  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => AuthProvider(authService)),
      // Follows the signed-in user and loads users/{uid} for the Profile.
      ChangeNotifierProxyProvider<AuthProvider, ProfileProvider>(
        create: (_) => ProfileProvider(),
        update: (_, auth, profile) => profile!..bind(auth.uid),
      ),
    ],
    child: const HomeLoopApp(),
  ));
}

class HomeLoopApp extends StatefulWidget {
  final HouseholdProvider? households;
  final HouseholdSession? session;

  /// Inventory (S11–S14) and shopping list (S08–S09). Tests pass providers
  /// that use a fake Firestore; the app creates its own.
  final InventoryProvider? inventory;
  final ShoppingProvider? shopping;

  /// Expenses and balances (S15–S19). Tests pass a provider that uses a fake
  /// Firestore; the app creates its own.
  final ExpenseProvider? expenses;

  /// Recipe catalog and saved recipes (S20, S21). Tests pass a provider that
  /// uses a fake Firestore; the app creates its own.
  final RecipeProvider? recipes;
  const HomeLoopApp(
      {super.key,
      this.households,
      this.session,
      this.inventory,
      this.shopping,
      this.expenses,
      this.recipes});
  @override
  State<HomeLoopApp> createState() => _HomeLoopAppState();
}

class _HomeLoopAppState extends State<HomeLoopApp> {
  late final HouseholdProvider _homes;
  late final InventoryProvider _inventory;
  late final ShoppingProvider _shopping;
  late final HouseholdSession _session;
  StreamSubscription<String?>? _sessionSubscription;
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  bool _sessionReady = false;
  String? _sessionError;
  String? _displayedId;

  @override
  void initState() {
    super.initState();
    _homes = widget.households ?? HouseholdProvider();
    _inventory = widget.inventory ?? InventoryProvider();
    _shopping = widget.shopping ?? ShoppingProvider();
    _session =
        widget.session ?? AuthHouseholdSession(context.read<AuthProvider>());
    _homes.addListener(_changed);
    _changed();
    _sessionSubscription = _session.userIds.listen((uid) {
      _homes.bind(userId: uid);
      if (mounted) {
        setState(() {
          _sessionReady = true;
          _sessionError = null;
        });
      }
    }, onError: (Object error) {
      _homes.bind(userId: null);
      if (mounted) {
        setState(() {
          _sessionReady = true;
          _sessionError =
              'Could not restore your session. Please reopen the app.';
        });
      }
    });
  }

  void _changed() {
    if (_displayedId != _homes.householdId || _homes.userId == null) {
      _displayedId = _homes.householdId;
      _messenger.currentState?.clearSnackBars();
      _messenger.currentState?.removeCurrentSnackBar();
    }
    // Inventory and shopping follow the signed-in user's active household.
    _inventory.bind(
        householdId: _homes.householdId, userId: _homes.userId);
    _shopping.bind(
        householdId: _homes.householdId, currentUserId: _homes.userId ?? '');
    final notice = _homes.takeNotice();
    final uid = _homes.userId;
    if (notice != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || uid != _homes.userId) return;
        _messenger.currentState?.showSnackBar(SnackBar(
            content: Text(notice),
            behavior: SnackBarBehavior.floating,
            margin: EdgeInsets.fromLTRB(
                16, 0, 16, _homes.household == null ? 16 : 110)));
      });
    }
  }

  @override
  void dispose() {
    unawaited(_sessionSubscription?.cancel());
    _homes.removeListener(_changed);
    if (widget.households == null) _homes.dispose();
    if (widget.inventory == null) _inventory.dispose();
    if (widget.shopping == null) _shopping.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: _homes),
          ChangeNotifierProvider<InventoryProvider>.value(value: _inventory),
          ChangeNotifierProvider<ShoppingProvider>.value(value: _shopping),
          Provider<HouseholdSession>.value(value: _session),
          // Expenses follow the signed-in user and the selected household:
          // whenever HouseholdProvider changes, ExpenseProvider is re-bound.
          ChangeNotifierProxyProvider<HouseholdProvider, ExpenseProvider>(
            create: (_) => widget.expenses ?? ExpenseProvider(),
            update: (_, homes, expenses) => (expenses ?? ExpenseProvider())
              ..bind(
                householdId: homes.householdId,
                currentUserId: homes.userId ?? '',
                memberIds: [for (final m in homes.members) m.id],
              ),
          ),
          // Recipes: the catalog is shared, saved recipes belong to the
          // signed-in user, so the provider follows HouseholdProvider.userId.
          ChangeNotifierProxyProvider<HouseholdProvider, RecipeProvider>(
            create: (_) => widget.recipes ?? RecipeProvider(),
            update: (_, homes, recipes) =>
                (recipes ?? RecipeProvider())..bindUser(homes.userId),
          ),
        ],
        child: ListenableBuilder(
            listenable: _homes,
            builder: (context, _) {
              final routes = <String, WidgetBuilder>{
                ...AppRoutes.householdRoutes,
                ...AppRoutes.authRoutes,
                ...AppRoutes.shoppingRoutes,
                ...AppRoutes.expenseRoutes,
                ...AppRoutes.inventoryRoutes,
                ...AppRoutes.mainRoutes,
                ...AppRoutes.recipeRoutes,
              };
              return MaterialApp(
                key: ValueKey('${_homes.userId}:${_homes.householdId}'),
                scaffoldMessengerKey: _messenger,
                title: 'HomeLoop',
                theme: AppTheme.light,
                builder: (context, child) {
                  if (!_sessionReady) {
                    return const Scaffold(
                        body: Center(child: CircularProgressIndicator()));
                  }
                  if (_sessionError != null) {
                    return Scaffold(body: Center(child: Text(_sessionError!)));
                  }
                  return child!;
                },
                routes: {
                  for (final entry in routes.entries)
                    entry.key: entry.key == AppRoutes.signup
                        ? entry.value
                        : (context) => HouseholdGate(
                              root: entry.key == AppRoutes.login,
                              requireHousehold: !{
                                AppRoutes.chooseHousehold,
                                AppRoutes.createHousehold,
                                AppRoutes.joinHousehold,
                                AppRoutes.profile
                              }.contains(entry.key),
                              builder: entry.value,
                            ),
                },
              );
            }),
      );
}
