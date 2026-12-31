import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:homeloop/models/expense.dart';
import 'package:homeloop/services/cached_list.dart';
import 'package:homeloop/services/expense_repository.dart';
import 'package:homeloop/services/expense_draft_store.dart';
import 'package:homeloop/widgets/floating_tab_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/household_test_app.dart';

/// Reads the fake Firestore but reports every list as coming from the
/// device's cache, like Firestore does without a connection.
class _OfflineRepository extends ExpenseRepository {
  _OfflineRepository(FakeFirebaseFirestore db) : super(firestore: db);

  @override
  Stream<CachedList<Expense>> watchExpenses(String householdId) => super
      .watchExpenses(householdId)
      .map((list) => CachedList(list.items, isFromCache: true));

  @override
  Stream<CachedList<Settlement>> watchSettlements(String householdId) => super
      .watchSettlements(householdId)
      .map((list) => CachedList(list.items, isFromCache: true));
}

/// Widget tests for the Expenses tab (S15) and the expense form (S16).
void main() {
  // Every test starts with nothing saved on the device.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> openExpenses(WidgetTester tester) async {
    final bar = find.byType(FloatingTabBar);
    await tester.tap(find.descendant(
        of: bar, matching: find.byIcon(Icons.account_balance_wallet_outlined)));
    await tester.pumpAndSettle();
  }

  testWidgets('S15 shows the empty state when there are no expenses',
      (tester) async {
    final app = await HouseholdTestApp.create();
    await app.pump(tester);
    await openExpenses(tester);

    expect(find.text('No expenses yet'), findsOneWidget);
    expect(find.text('Add first expense'), findsOneWidget);
  });

  testWidgets('S15 lists an expense saved in Firestore', (tester) async {
    final app = await HouseholdTestApp.create();
    await app.db.collection('households/${app.firstId}/expenses').add({
      'title': 'Water delivery',
      'amount': 80,
      'paidById': 'sena',
      'date': DateTime.now(),
      'category': 'bills',
      'addedById': 'sena',
      'participantIds': ['sena', 'zisan'],
    });
    await app.pump(tester);
    await openExpenses(tester);

    expect(find.text('No expenses yet'), findsNothing);
    expect(find.text('Water delivery'), findsOneWidget);
  });

  testWidgets('S15 shows saved expenses with an offline banner',
      (tester) async {
    final app = await HouseholdTestApp.create();
    await app.db.collection('households/${app.firstId}/expenses').add({
      'title': 'Water delivery',
      'amount': 80,
      'paidById': 'sena',
      'date': DateTime.now(),
      'category': 'bills',
      'addedById': 'sena',
      'participantIds': ['sena', 'zisan'],
    });
    await app.pump(tester, expenseRepository: _OfflineRepository(app.db));
    await openExpenses(tester);
    await tester.pump(const Duration(seconds: 3)); // past the offline delay

    expect(find.text('Offline · showing saved data'), findsOneWidget);
    expect(find.text('Water delivery'), findsOneWidget);
  });

  testWidgets('S16 brings back an expense that was typed but not saved',
      (tester) async {
    final app = await HouseholdTestApp.create();
    SharedPreferences.setMockInitialValues({
      ExpenseDraftStore.keyFor('sena', app.firstId):
          '{"amount":"45","title":"Taxi home"}',
    });
    await app.pump(tester);
    await openExpenses(tester);

    await tester.tap(find.text('Add first expense'));
    await tester.pumpAndSettle();

    expect(find.text('Taxi home'), findsOneWidget);
    expect(find.text('45'), findsOneWidget);
    expect(find.text('Your unsaved expense was restored'), findsOneWidget);
  });

  testWidgets('S17 offers a way back when the open expense is deleted',
      (tester) async {
    final app = await HouseholdTestApp.create();
    final doc =
        await app.db.collection('households/${app.firstId}/expenses').add({
      'title': 'Water delivery',
      'amount': 80,
      'paidById': 'sena',
      'date': DateTime.now(),
      'category': 'bills',
      'addedById': 'sena',
      'participantIds': ['sena', 'zisan'],
    });
    await app.pump(tester);
    await openExpenses(tester);
    await tester.tap(find.text('Water delivery'));
    await tester.pumpAndSettle();

    await doc.delete(); // deleted by another member on their phone
    await tester.pumpAndSettle();

    expect(find.text('This expense was deleted'), findsOneWidget);
    await tester.tap(find.text('Back to expenses'));
    await tester.pumpAndSettle();
    expect(find.text('No expenses yet'), findsOneWidget);
  });

  testWidgets('S16 refuses an amount with more than 2 decimals',
      (tester) async {
    final app = await HouseholdTestApp.create();
    await app.pump(tester);
    await openExpenses(tester);
    await tester.tap(find.text('Add first expense'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), '10.999');
    await tester.enterText(find.byType(TextFormField).at(1), 'Taxi');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Use at most 2 decimals'), findsOneWidget);
    final saved =
        await app.db.collection('households/${app.firstId}/expenses').get();
    expect(saved.docs, isEmpty); // nothing was written
  });

  testWidgets('S16 shows inline errors when the form is empty',
      (tester) async {
    final app = await HouseholdTestApp.create();
    await app.pump(tester);
    await openExpenses(tester);

    await tester.tap(find.text('Add first expense'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Enter the amount'), findsOneWidget);
    expect(find.text('Add a short description'), findsOneWidget);
    // Nothing was written to Firestore.
    final saved = await app.db
        .collection('households/${app.firstId}/expenses')
        .get();
    expect(saved.docs, isEmpty);
  });
}
