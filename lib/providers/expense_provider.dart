import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/expense.dart';
import '../services/cached_list.dart';
import '../services/expense_repository.dart';

/// Shared state for expenses and balances (S15–S19).
///
/// Data flow:
///   Firestore → ExpenseRepository (streams) → Expense / Settlement models
///   → ExpenseProvider (this class) → screens (Consumer / context.watch)
///
/// The provider listens to two live Firestore streams (expenses and
/// settlements). Whenever any member adds, edits or deletes something, the
/// lists here are replaced and notifyListeners() rebuilds every screen that
/// uses them, so Expenses (S15) and Balances (S18) stay in sync without a
/// manual refresh.
class ExpenseProvider extends ChangeNotifier {
  ExpenseProvider({
    ExpenseRepository? repository,
    this.offlineDelay = const Duration(seconds: 2),
  }) : _repo = repository ?? ExpenseRepository();

  /// How long the data must keep coming from the device's cache before the
  /// screens say "Offline". When the app starts, Firestore often answers from
  /// the cache for a moment before the server does; this avoids a flashing
  /// banner (same rule as the inventory and shopping lists).
  final Duration offlineDelay;

  final ExpenseRepository _repo;

  String? _householdId;
  String _currentUserId = '';
  List<String> _memberIds = const [];

  List<Expense> _expenses = [];
  List<Settlement> _settlements = [];
  bool _expensesLoaded = false;
  bool _settlementsLoaded = false;
  String? _error;

  StreamSubscription<CachedList<Expense>>? _expenseSub;
  StreamSubscription<CachedList<Settlement>>? _settlementSub;
  bool _expensesFromCache = false;
  bool _settlementsFromCache = false;
  bool _isOffline = false;
  Timer? _offlineTimer;
  bool _disposed = false;

  /// bind() runs while Flutter is building the widget tree (from the proxy
  /// provider in main.dart), where notifyListeners() is not allowed.
  /// This waits until the current build has finished.
  void _notifyLater() => scheduleMicrotask(() {
        if (!_disposed) notifyListeners();
      });

  // ----------------------------------------------------------------- binding

  /// Tells the provider which household and user it works for.
  /// Called whenever the signed-in user, the selected household or its
  /// member list changes (from the household provider, e.g. with a
  /// ChangeNotifierProxyProvider in main.dart).
  void bind({
    required String? householdId,
    required String currentUserId,
    required List<String> memberIds,
  }) {
    _currentUserId = currentUserId;
    _memberIds = List.unmodifiable(memberIds);
    if (householdId == _householdId) {
      _notifyLater(); // members may have changed → balances change
      return;
    }
    _householdId = householdId;
    _listen();
  }

  /// Starts listening again after a loading error ("Try again" button).
  void retry() => _listen();

  void _listen() {
    _expenseSub?.cancel();
    _settlementSub?.cancel();
    _offlineTimer?.cancel();
    _offlineTimer = null;
    _expensesFromCache = false;
    _settlementsFromCache = false;
    _isOffline = false;
    _expenses = [];
    _settlements = [];
    _expensesLoaded = false;
    _settlementsLoaded = false;
    _error = null;

    final householdId = _householdId;
    if (householdId == null) {
      _notifyLater();
      return;
    }

    _expenseSub = _repo.watchExpenses(householdId).listen(
      (result) {
        _expenses = result.items;
        _expensesFromCache = result.isFromCache;
        _updateOffline();
        _expensesLoaded = true;
        _error = null;
        notifyListeners();
      },
      onError: (Object e) {
        _error = 'Could not load expenses. Check your connection and try again.';
        notifyListeners();
      },
    );

    _settlementSub = _repo.watchSettlements(householdId).listen(
      (result) {
        _settlements = result.items;
        _settlementsFromCache = result.isFromCache;
        _updateOffline();
        _settlementsLoaded = true;
        notifyListeners();
      },
      onError: (Object e) {
        _error = 'Could not load payments. Check your connection and try again.';
        notifyListeners();
      },
    );
    _notifyLater();
  }

  /// Shows "Offline" only after the data has come from the cache for
  /// [offlineDelay]; hides it as soon as the server answers again.
  void _updateOffline() {
    final fromCache = _expensesFromCache || _settlementsFromCache;
    if (!fromCache) {
      _offlineTimer?.cancel();
      _offlineTimer = null;
      _isOffline = false;
      return;
    }
    if (_isOffline || _offlineTimer != null) return;
    _offlineTimer = Timer(offlineDelay, () {
      _offlineTimer = null;
      if (_disposed) return;
      _isOffline = true;
      notifyListeners();
    });
  }

  // ------------------------------------------------------------------ status

  /// True when the lists on screen come from the device's cache because the
  /// server cannot be reached. S15 and S18 then show the OfflineBanner.
  bool get isOffline => _isOffline;

  bool get hasHousehold => _householdId != null;

  /// True while the first data has not arrived yet → show a loading indicator.
  bool get isLoading =>
      hasHousehold && _error == null && !(_expensesLoaded && _settlementsLoaded);

  /// A message to show when loading failed, otherwise null.
  String? get error => _error;

  /// True when loading finished and there are no expenses → show empty state.
  bool get isEmpty => !isLoading && _error == null && _expenses.isEmpty;

  // ------------------------------------------------------------------- reads

  /// Newest first (the Firestore query is ordered by date).
  List<Expense> get expenses => List.unmodifiable(_expenses);
  List<Settlement> get settlements => List.unmodifiable(_settlements);
  String get currentUserId => _currentUserId;

  Expense? expenseById(String id) {
    for (final e in _expenses) {
      if (e.id == id) return e;
    }
    return null;
  }

  double get totalExpenses =>
      _expenses.fold(0.0, (total, e) => total + e.amount);

  double paidBy(String memberId) => _expenses
      .where((e) => e.paidById == memberId)
      .fold(0.0, (total, e) => total + e.amount);

  /// Members who share an expense: its saved participant list, or everyone
  /// in the household for old records without one.
  List<String> _participants(Expense e) =>
      e.participantIds.isEmpty ? _memberIds : e.participantIds;

  /// One person's share of an expense (equal split).
  double shareOf(Expense e) {
    final people = _participants(e);
    return people.isEmpty ? 0 : e.amount / people.length;
  }

  /// Who shares [expense]: its saved participants (see [_participants]).
  List<String> participantsOf(Expense expense) => _participants(expense);

  /// An equal share of [amount] (form preview, summary card).
  /// A new expense is split between all current members. When an existing
  /// [expense] is edited, it stays split between its own participants, even
  /// if members joined or left after it was created.
  double shareOfAmount(double amount, {Expense? expense}) {
    final people = expense == null ? _memberIds : _participants(expense);
    return people.isEmpty ? 0 : amount / people.length;
  }

  /// The signed-in user's share of one expense (0 if they are not in it).
  double myShareOf(Expense e) =>
      _participants(e).contains(_currentUserId) ? shareOf(e) : 0;

  /// The signed-in user's share of all expenses.
  double get myTotalShare =>
      _expenses.fold(0.0, (total, e) => total + myShareOf(e));

  /// Net balance of each member: positive = gets money back, negative = owes.
  /// expenses paid − own shares + payments sent − payments received.
  Map<String, double> get balances {
    final result = {for (final id in _memberIds) id: 0.0};
    for (final e in _expenses) {
      final share = shareOf(e);
      for (final id in _participants(e)) {
        if (result.containsKey(id)) result[id] = result[id]! - share;
      }
      if (result.containsKey(e.paidById)) {
        result[e.paidById] = result[e.paidById]! + e.amount;
      }
    }
    for (final s in _settlements) {
      if (result.containsKey(s.fromId)) {
        result[s.fromId] = result[s.fromId]! + s.amount;
      }
      if (result.containsKey(s.toId)) {
        result[s.toId] = result[s.toId]! - s.amount;
      }
    }
    result.updateAll((_, value) => (value * 100).roundToDouble() / 100);
    return result;
  }

  /// A simple way to settle up with few payments: the member who owes the
  /// most pays the member who gets back the most, and so on.
  List<SuggestedPayment> get suggestedPayments {
    final debtors = <MapEntry<String, double>>[];
    final creditors = <MapEntry<String, double>>[];
    balances.forEach((id, value) {
      if (value < -0.009) debtors.add(MapEntry(id, -value));
      if (value > 0.009) creditors.add(MapEntry(id, value));
    });
    debtors.sort((a, b) => b.value.compareTo(a.value));
    creditors.sort((a, b) => b.value.compareTo(a.value));

    final payments = <SuggestedPayment>[];
    final debt = debtors.map((e) => e.value).toList();
    final credit = creditors.map((e) => e.value).toList();
    var d = 0;
    var c = 0;
    while (d < debtors.length && c < creditors.length) {
      final amount = debt[d] < credit[c] ? debt[d] : credit[c];
      payments.add(SuggestedPayment(
        fromId: debtors[d].key,
        toId: creditors[c].key,
        amount: (amount * 100).roundToDouble() / 100,
      ));
      debt[d] -= amount;
      credit[c] -= amount;
      if (debt[d] < 0.01) d++;
      if (credit[c] < 0.01) c++;
    }
    return payments;
  }

  // ----------------------------------------------------------------- actions
  // Each action writes to Firestore through the repository. The lists above
  // update by themselves when the stream sends the new data.
  // On failure an ExpenseRepositoryException is thrown; screens catch it and
  // show its message in a SnackBar. A SaveResult with synced == false means
  // there was no connection: the change is saved on this device and is sent
  // to Firestore when the connection is back.

  String _requireHousehold() {
    final id = _householdId;
    if (id == null) {
      throw const ExpenseRepositoryException('Choose a household first.');
    }
    return id;
  }

  /// CREATE (S16).
  Future<SaveResult> addExpense({
    required String title,
    required double amount,
    required String paidById,
    required DateTime date,
    ExpenseCategory category = ExpenseCategory.other,
    List<String>? participantIds,
  }) async {
    // Snapshot of who shares this expense; the payer must be included.
    final participants = <String>{
      ...(participantIds ?? _memberIds),
      paidById,
    }.toList();
    final expense = Expense(
      id: '',
      title: title,
      amount: amount,
      paidById: paidById,
      date: date,
      category: category,
      addedById: _currentUserId,
      participantIds: participants,
    );
    return _repo.addExpense(_requireHousehold(), expense);
  }

  /// UPDATE (S16 in edit mode).
  /// The payer must be one of the people who share the expense (Firestore
  /// rules check this too); otherwise nothing is written.
  Future<SaveResult> updateExpense(Expense expense) async {
    final householdId = _requireHousehold();
    if (expense.participantIds.isNotEmpty &&
        !expense.participantIds.contains(expense.paidById)) {
      throw const ExpenseRepositoryException(
          'The payer must be one of the people sharing this expense.');
    }
    return _repo.updateExpense(householdId, expense);
  }

  /// DELETE (S17).
  Future<SaveResult> deleteExpense(Expense expense) =>
      _repo.deleteExpense(_requireHousehold(), expense.id);

  /// S10: marks shopping items as bought and, when [amount] is given, adds
  /// the cost as a groceries expense paid by the buyer – in one transaction.
  Future<void> confirmPurchase({
    required List<String> itemIds,
    required String buyerId,
    required DateTime date,
    double? amount,
    String title = 'Shopping',
  }) {
    final householdId = _requireHousehold();
    Expense? expense;
    if (amount != null) {
      expense = Expense(
        id: '',
        title: title,
        amount: amount,
        paidById: buyerId,
        date: date,
        category: ExpenseCategory.groceries,
        addedById: _currentUserId,
        // Everyone in the household shares it; the buyer must be included.
        participantIds: <String>{..._memberIds, buyerId}.toList(),
      );
    }
    return _repo.confirmPurchase(
      householdId,
      itemIds: itemIds,
      buyerId: buyerId,
      date: date,
      expense: expense,
    );
  }

  /// S19: records a payment that was made outside the app.
  Future<SaveResult> recordPayment({
    required String fromId,
    required String toId,
    required double amount,
    required DateTime date,
  }) =>
      _repo.addSettlement(
        _requireHousehold(),
        Settlement(fromId: fromId, toId: toId, amount: amount, date: date),
      );

  @override
  void dispose() {
    _disposed = true;
    _offlineTimer?.cancel();
    _expenseSub?.cancel();
    _settlementSub?.cancel();
    super.dispose();
  }
}
