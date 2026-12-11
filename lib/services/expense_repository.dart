import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/expense.dart';

/// Thrown when a Firestore call for expenses fails.
/// [message] is short and safe to show to the user (for example in a SnackBar).
class ExpenseRepositoryException implements Exception {
  final String message;
  const ExpenseRepositoryException(this.message);

  @override
  String toString() => message;
}

/// All Firestore access for expenses (S15–S17) and settlements (S18–S19)
/// lives here.
/// Widgets never call Firestore directly: they go through ExpenseProvider,
/// which uses this repository.
///
/// Data layout:
///   households/{householdId}/expenses/{expenseId}
///   households/{householdId}/settlements/{settlementId}
class ExpenseRepository {
  ExpenseRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _expenses(String householdId) =>
      _db.collection('households').doc(householdId).collection('expenses');

  CollectionReference<Map<String, dynamic>> _settlements(String householdId) =>
      _db.collection('households').doc(householdId).collection('settlements');

  /// READ – a live list of the household's expenses, newest first.
  /// The stream sends a new list every time any member adds, edits or
  /// deletes an expense, so every screen stays up to date without refreshing.
  Stream<List<Expense>> watchExpenses(String householdId) {
    return _expenses(householdId)
        .orderBy('date', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => Expense.fromMap(doc.id, doc.data()))
            .toList());
  }

  /// READ – one expense (used by the detail screen, S17).
  /// Returns null if it was deleted in the meantime.
  Future<Expense?> getExpense(String householdId, String expenseId) async {
    try {
      final doc = await _expenses(householdId).doc(expenseId).get();
      if (!doc.exists) return null;
      return Expense.fromMap(doc.id, doc.data());
    } on FirebaseException catch (e) {
      throw ExpenseRepositoryException(_friendly(e, 'load the expense'));
    }
  }

  /// CREATE – saves a new expense (S16 form) and returns its new id.
  /// The id inside [expense] is ignored; Firestore creates one.
  Future<String> addExpense(String householdId, Expense expense) async {
    try {
      final ref = await _expenses(householdId).add({
        ...expense.toMap(),
        'createdAt': FieldValue.serverTimestamp(),
      });
      return ref.id;
    } on FirebaseException catch (e) {
      throw ExpenseRepositoryException(_friendly(e, 'save the expense'));
    }
  }

  /// UPDATE – saves the changes made to an existing expense (S16 in edit mode).
  Future<void> updateExpense(String householdId, Expense expense) async {
    try {
      await _expenses(householdId).doc(expense.id).update({
        ...expense.toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      throw ExpenseRepositoryException(_friendly(e, 'update the expense'));
    }
  }

  /// DELETE – removes an expense (S17 delete action).
  Future<void> deleteExpense(String householdId, String expenseId) async {
    try {
      await _expenses(householdId).doc(expenseId).delete();
    } on FirebaseException catch (e) {
      throw ExpenseRepositoryException(_friendly(e, 'delete the expense'));
    }
  }

  // ---------------------------------------------------------------------
  // Settlements: payments made outside the app (cash, bank transfer).
  // HomeLoop only records them; balances are then computed from
  // expenses minus settlements.
  // ---------------------------------------------------------------------

  /// READ – a live list of the household's recorded payments, newest first
  /// (used by Balances, S18). Updates automatically like [watchExpenses].
  Stream<List<Settlement>> watchSettlements(String householdId) {
    return _settlements(householdId)
        .orderBy('date', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => Settlement.fromMap(doc.id, doc.data()))
            .toList());
  }

  /// CREATE – records a payment from one member to another (Record payment,
  /// S19) and returns its new id.
  Future<String> addSettlement(String householdId, Settlement settlement) async {
    try {
      final ref = await _settlements(householdId).add({
        ...settlement.toMap(),
        'createdAt': FieldValue.serverTimestamp(),
      });
      return ref.id;
    } on FirebaseException catch (e) {
      throw ExpenseRepositoryException(_friendly(e, 'record the payment'));
    }
  }

  /// DELETE – removes a payment that was recorded by mistake.
  Future<void> deleteSettlement(String householdId, String settlementId) async {
    try {
      await _settlements(householdId).doc(settlementId).delete();
    } on FirebaseException catch (e) {
      throw ExpenseRepositoryException(_friendly(e, 'delete the payment'));
    }
  }

  /// Turns a Firestore error code into a short message for the user.
  String _friendly(FirebaseException e, String action) {
    switch (e.code) {
      case 'permission-denied':
        return "You don't have permission to $action.";
      case 'unavailable':
        return 'No connection. Could not $action, please try again.';
      case 'not-found':
        return 'This record no longer exists.';
      default:
        return 'Could not $action. Please try again.';
    }
  }
}
