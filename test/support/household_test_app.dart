import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:homeloop/main.dart';
import 'package:homeloop/models/household.dart';
import 'package:homeloop/providers/auth_provider.dart';
import 'package:homeloop/providers/expense_provider.dart';
import 'package:homeloop/providers/household_provider.dart';
import 'package:homeloop/providers/inventory_provider.dart';
import 'package:homeloop/providers/shopping_provider.dart';
import 'package:homeloop/services/auth_service.dart';
import 'package:homeloop/services/expense_repository.dart';
import 'package:homeloop/services/household_repository.dart';
import 'package:homeloop/services/household_session.dart';
import 'package:homeloop/services/inventory_repository.dart';
import 'package:homeloop/services/shopping_repository.dart';

/// Login and sign-up read AuthProvider. Tests use no real Firebase Auth, so
/// this service never reports a signed-in user and is never asked to sign in.
class _TestAuthService implements AuthService {
  @override
  Stream<User?> get authStateChanges => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class TestHouseholdSession implements HouseholdSession {
  String? uid;
  bool unsentChanges = false;
  final events = StreamController<String?>.broadcast();
  TestHouseholdSession(this.uid);
  @override
  Stream<String?> get userIds async* {
    yield uid;
    yield* events.stream;
  }

  void signIn(String value) {
    uid = value;
    events.add(value);
  }

  @override
  Future<bool> hasUnsentChanges() async => unsentChanges;

  @override
  Future<void> signOut() async {
    uid = null;
    events.add(null);
  }
}

class HouseholdTestApp {
  static const invite = 'SunnyFlatInviteCode00000000000001';
  final FakeFirebaseFirestore db;
  final HouseholdRepository repository;
  final HouseholdProvider provider;
  final TestHouseholdSession session;
  final String firstId;
  HouseholdTestApp._(
      this.db, this.repository, this.provider, this.session, this.firstId);

  static Future<HouseholdTestApp> create(
      {bool joined = true, bool owner = true}) async {
    final db = FakeFirebaseFirestore();
    for (final entry in {'sena': 'Sena', 'zisan': 'Zişan'}.entries) {
      await db.doc('users/${entry.key}').set({
        'name': entry.value,
        'email': '${entry.key}@example.com',
        'colorHex': 'E07A5F',
        'activeHouseholdId': null,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    final codes = [
      invite,
      'SecondHomeInviteCode0000000000002',
      'RefreshedInviteCode00000000000003',
      'AnotherInviteCode000000000000004'
    ].iterator;
    final repo = HouseholdRepository(
        firestore: db,
        inviteCode: () {
          codes.moveNext();
          return codes.current;
        });
    final firstOwner = owner && joined ? 'sena' : 'zisan';
    final id = await repo.createHousehold(
        firstOwner, 'Sunny Flat', Currency.all.first);
    if (joined) {
      await repo.joinHousehold(firstOwner == 'sena' ? 'zisan' : 'sena', invite);
    }
    return HouseholdTestApp._(db, repo, HouseholdProvider(repository: repo),
        TestHouseholdSession('sena'), id);
  }

  Future<void> pump(WidgetTester tester,
      {double width = 390, ExpenseRepository? expenseRepository}) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // Inventory and shopping read the same fake Firestore as the households.
    final inventory =
        InventoryProvider(repository: InventoryRepository(firestore: db));
    final shopping =
        ShoppingProvider(repository: ShoppingRepository(firestore: db));
    // Expenses too; the app's ChangeNotifierProxyProvider disposes it.
    final expenses =
        ExpenseProvider(
            repository: expenseRepository ?? ExpenseRepository(firestore: db));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      provider.dispose();
      inventory.dispose();
      shopping.dispose();
      await session.events.close();
    });
    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
        create: (_) => AuthProvider(_TestAuthService()),
        child: HomeLoopApp(
            households: provider,
            session: session,
            inventory: inventory,
            shopping: shopping,
            expenses: expenses)));
    await tester.pumpAndSettle();
  }
}
