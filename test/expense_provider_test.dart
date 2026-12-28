import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeloop/models/expense.dart';
import 'package:homeloop/providers/expense_provider.dart';
import 'package:homeloop/services/cached_list.dart';
import 'package:homeloop/services/expense_repository.dart';

/// A repository whose lists are sent by the test, to act out Firestore
/// answering from the device's cache (offline) or from the server.
class _ControlledRepository extends ExpenseRepository {
  _ControlledRepository() : super(firestore: FakeFirebaseFirestore());
  final expenses = StreamController<CachedList<Expense>>();
  final settlements = StreamController<CachedList<Settlement>>();

  @override
  Stream<CachedList<Expense>> watchExpenses(String householdId) =>
      expenses.stream;

  @override
  Stream<CachedList<Settlement>> watchSettlements(String householdId) =>
      settlements.stream;
}

/// Unit tests for the expenses module (S10, S15–S19).
/// They use a fake Firestore, so no Firebase project or internet is needed.
void main() {
  const home = 'home';
  late FakeFirebaseFirestore db;
  late ExpenseProvider provider;

  setUp(() async {
    db = FakeFirebaseFirestore();
    provider = ExpenseProvider(repository: ExpenseRepository(firestore: db));
    provider.bind(
        householdId: home, currentUserId: 'a', memberIds: ['a', 'b', 'c']);
    await pumpEventQueue();
  });

  tearDown(() => provider.dispose());

  Future<String> add(String payer, double amount) async {
    final result = await provider.addExpense(
      title: 'Test',
      amount: amount,
      paidById: payer,
      date: DateTime(2026, 12, 20),
    );
    await pumpEventQueue();
    return result.id;
  }

  test('An expense is split equally and balances add up to zero', () async {
    await add('a', 90); // a: +60, b: -30, c: -30
    await add('b', 30); // each share is 10

    expect(provider.balances, {'a': 50.0, 'b': -10.0, 'c': -40.0});
    expect(provider.totalExpenses, 120);
    expect(provider.myTotalShare, 40); // signed in as a: 30 + 10
    final sum = provider.balances.values.fold(0.0, (s, v) => s + v);
    expect(sum, closeTo(0, 0.001));
  });

  test('Suggested payments pay the biggest debt first', () async {
    await add('a', 90);
    await add('b', 30);

    final payments = provider.suggestedPayments;
    expect(payments.length, 2);
    expect(payments[0].fromId, 'c');
    expect(payments[0].toId, 'a');
    expect(payments[0].amount, 40);
    expect(payments[1].fromId, 'b');
    expect(payments[1].amount, 10);
  });

  test('Recording a payment updates the balances', () async {
    await add('a', 90);
    await add('b', 30);

    await provider.recordPayment(
        fromId: 'c', toId: 'a', amount: 40, date: DateTime(2026, 12, 20));
    await pumpEventQueue();

    expect(provider.balances, {'a': 10.0, 'b': -10.0, 'c': 0.0});
    expect(provider.suggestedPayments.single.fromId, 'b');
  });

  test('Editing and deleting an expense change the balances', () async {
    final id = await add('a', 30);
    expect(provider.balances['a'], 20);

    final expense = provider.expenseById(id)!;
    expense.amount = 60;
    await provider.updateExpense(expense);
    await pumpEventQueue();
    expect(provider.balances['a'], 40);

    await provider.deleteExpense(provider.expenseById(id)!);
    await pumpEventQueue();
    expect(provider.isEmpty, true);
    expect(provider.balances, {'a': 0.0, 'b': 0.0, 'c': 0.0});
  });

  test('An old expense keeps its split when a new member joins', () async {
    provider.bind(householdId: home, currentUserId: 'a', memberIds: ['a', 'b']);
    await add('a', 50);

    // c joins later
    provider.bind(
        householdId: home, currentUserId: 'a', memberIds: ['a', 'b', 'c']);
    await pumpEventQueue();

    expect(provider.balances, {'a': 25.0, 'b': -25.0, 'c': 0.0});
  });

  test('Confirm purchase marks items bought and adds one expense', () async {
    final items = db.collection('households/$home/shoppingItems');
    await items.doc('milk').set({'name': 'Milk', 'isPurchased': false});

    await provider.confirmPurchase(
      itemIds: ['milk'],
      buyerId: 'b',
      date: DateTime(2026, 12, 20),
      amount: 60,
      title: 'Shopping: Milk',
    );
    await pumpEventQueue();

    final item = (await items.doc('milk').get()).data()!;
    expect(item['isPurchased'], true);
    expect(item['boughtById'], 'b');
    expect(provider.expenses.single.id, item['purchaseExpenseId']);
    expect(provider.expenses.single.category, ExpenseCategory.groceries);
    expect(provider.balances['b'], 40);
  });

  test('Editing an old expense keeps its own split in the preview', () async {
    // Created when only a and b lived in the house.
    provider.bind(householdId: home, currentUserId: 'a', memberIds: ['a', 'b']);
    final id = await add('a', 100);

    // c joins later.
    provider.bind(
        householdId: home, currentUserId: 'a', memberIds: ['a', 'b', 'c']);
    await pumpEventQueue();
    final old = provider.expenseById(id)!;

    expect(provider.participantsOf(old), ['a', 'b']);
    expect(provider.shareOfAmount(100, expense: old), 50); // its own 2 people
    expect(provider.shareOfAmount(90), 30); // a new expense: all 3 members
  });

  test('An expense cannot be given a payer who does not share it', () async {
    provider.bind(householdId: home, currentUserId: 'a', memberIds: ['a', 'b']);
    final id = await add('a', 100);
    provider.bind(
        householdId: home, currentUserId: 'a', memberIds: ['a', 'b', 'c']);
    await pumpEventQueue();

    final old = provider.expenseById(id)!;
    final changed = Expense(
      id: old.id,
      title: old.title,
      amount: old.amount,
      paidById: 'c', // c joined after the expense was created
      date: old.date,
      addedById: old.addedById,
      participantIds: old.participantIds,
    );

    await expectLater(provider.updateExpense(changed),
        throwsA(isA<ExpenseRepositoryException>()));
    final saved = await db.doc('households/$home/expenses/$id').get();
    expect(saved.data()!['paidById'], 'a'); // nothing was written
  });

  test('Cached data stays on screen and is marked offline after a moment',
      () async {
    final repo = _ControlledRepository();
    final offline = ExpenseProvider(
        repository: repo, offlineDelay: const Duration(milliseconds: 30));
    offline.bind(householdId: home, currentUserId: 'a', memberIds: ['a', 'b']);
    final saved = Expense(
      id: 'e1',
      title: 'Water',
      amount: 40,
      paidById: 'a',
      date: DateTime(2026, 12, 20),
      addedById: 'a',
      participantIds: ['a', 'b'],
    );

    // No connection: Firestore answers from the copy on the device.
    repo.expenses.add(CachedList([saved], isFromCache: true));
    repo.settlements.add(const CachedList([], isFromCache: true));
    await pumpEventQueue();
    expect(offline.expenses.single.title, 'Water'); // saved data is shown
    expect(offline.isOffline, false); // not yet: avoids a flashing banner

    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(offline.isOffline, true);

    // The connection is back: the server answers and the banner goes away.
    repo.expenses.add(CachedList([saved], isFromCache: false));
    repo.settlements.add(const CachedList([], isFromCache: false));
    await pumpEventQueue();
    expect(offline.isOffline, false);

    offline.dispose();
    await repo.expenses.close();
    await repo.settlements.close();
  });

  test('A save that reaches the server is reported as synced', () async {
    final result = await provider.addExpense(
      title: 'Water',
      amount: 30,
      paidById: 'a',
      date: DateTime(2026, 12, 20),
    );
    expect(result.synced, true);
    expect(result.id, isNotEmpty);
  });

  test('Without a connection a save stops waiting instead of loading forever',
      () async {
    // A write the server never confirms, like Firestore offline.
    final neverConfirmed = Completer<void>().future;

    final synced = await ExpenseRepository.waitForServer(
        neverConfirmed, const Duration(milliseconds: 50));

    expect(synced, false); // the screen shows "… offline" and closes
  });

  test('A confirmed write counts as synced', () async {
    final synced = await ExpenseRepository.waitForServer(
        Future<void>.value(), const Duration(seconds: 1));
    expect(synced, true);
  });

  test('The same item cannot be bought twice', () async {
    final items = db.collection('households/$home/shoppingItems');
    await items.doc('milk').set({'name': 'Milk', 'isPurchased': false});
    await provider.confirmPurchase(
        itemIds: ['milk'], buyerId: 'a', date: DateTime(2026, 12, 20));

    await expectLater(
      provider.confirmPurchase(
          itemIds: ['milk'], buyerId: 'b', date: DateTime(2026, 12, 20)),
      throwsA(isA<ExpenseRepositoryException>()),
    );
  });
}
