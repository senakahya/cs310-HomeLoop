import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';

import 'data/home_store.dart';
import 'firebase_options.dart';
import 'providers/auth_provider.dart';
import 'providers/expense_provider.dart';
import 'providers/household_provider.dart';
import 'providers/profile_provider.dart';
import 'routes/app_routes.dart';
import 'screens/household/household_gate.dart';
import 'services/household_session.dart';
import 'services/auth_service.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => AuthProvider(AuthService())),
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
  const HomeLoopApp({super.key, this.households, this.session});
  @override
  State<HomeLoopApp> createState() => _HomeLoopAppState();
}

class _HomeLoopAppState extends State<HomeLoopApp> {
  late final HouseholdProvider _homes;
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
    HomeStore.instance.syncHouseholds(_homes.userId, _homes.account,
        _homes.households, _homes.household, _homes.members);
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: _homes),
          Provider<HouseholdSession>.value(value: _session),
          // Expenses follow the signed-in user and the selected household:
          // whenever HouseholdProvider changes, ExpenseProvider is re-bound.
          ChangeNotifierProxyProvider<HouseholdProvider, ExpenseProvider>(
            create: (_) => ExpenseProvider(),
            update: (_, homes, expenses) => (expenses ?? ExpenseProvider())
              ..bind(
                householdId: homes.householdId,
                currentUserId: homes.userId ?? '',
                memberIds: [for (final m in homes.members) m.id],
              ),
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
