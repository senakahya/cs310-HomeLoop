import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/firestore_paths.dart';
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
/// Documents are written exactly as the models' toMap() returns them:
/// firestore.rules only accept the agreed fields, so no extra fields
/// (such as timestamps) are added here. Settlements can only be created;
/// the rules do not allow editing or deleting them.
///
/// Data layout:
///   households/{householdId}/expenses/{expenseId}
///   households/{householdId}/settlements/{settlementId}
class ExpenseRepository {
  ExpenseRepository({FirebaseFirestore? firestore}) : _firestore = firestore;

  final FirebaseFirestore? _firestore;

  /// Looked up on first use, not when the repository is created, so the
  /// provider can be built without a Firebase app (for example in widget
  /// tests, which pass a fake Firestore instead).
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _expenses(String householdId) =>
      _db
          .collection(FirestorePaths.households)
          .doc(householdId)
          .collection(FirestorePaths.expenses);

  CollectionReference<Map<String, dynamic>> _settlements(String householdId) =>
      _db
          .collection(FirestorePaths.households)
          .doc(householdId)
          .collection(FirestorePaths.settlements);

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
      final ref = await _expenses(householdId).add(expense.toMap());
      return ref.id;
    } on FirebaseException catch (e) {
      throw ExpenseRepositoryException(_friendly(e, 'save the expense'));
    }
  }

  /// UPDATE – saves the changes made to an existing expense (S16 in edit mode).
  Future<void> updateExpense(String householdId, Expense expense) async {
    try {
      await _expenses(householdId).doc(expense.id).update(expense.toMap());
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
      final ref = await _settlements(householdId).add(settlement.toMap());
      return ref.id;
    } on FirebaseException catch (e) {
      throw ExpenseRepositoryException(_friendly(e, 'record the payment'));
    }
  }

  // ---------------------------------------------------------------------
  // Purchase confirmation (S10)
  // ---------------------------------------------------------------------

  /// Marks shopping items as bought and, if [expense] is given, records what
  /// was paid as an expense – all in ONE Firestore transaction, so either
  /// everything is saved or nothing is.
  ///
  /// The transaction first reads every item. If one was deleted or already
  /// bought by someone else in the meantime, nothing is written, so the same
  /// purchase can never be marked (or charged) twice.
  Future<void> confirmPurchase(
    String householdId, {
    required List<String> itemIds,
    required String buyerId,
    required DateTime date,
    Expense? expense,
  }) async {
    final itemRefs = [
      for (final id in itemIds)
        _db.doc(FirestorePaths.shoppingItem(householdId, id)),
    ];
    try {
      await _db.runTransaction((tx) async {
        // 1. Read first: a transaction must do all reads before any write.
        for (final ref in itemRefs) {
          final snap = await tx.get(ref);
          final data = snap.data();
          if (!snap.exists || data == null) {
            throw const ExpenseRepositoryException(
                'An item was removed from the list. Go back and try again.');
          }
          if (data['isPurchased'] == true) {
            throw const ExpenseRepositoryException(
                'Someone already bought one of these items. Check the list again.');
          }
        }

        // 2. Optional expense, with an id created here so items can link to it.
        String? expenseId;
        if (expense != null) {
          final expenseRef = _expenses(householdId).doc();
          tx.set(expenseRef, expense.toMap());
          expenseId = expenseRef.id;
        }

        // 3. Mark every item as bought (fields allowed by firestore.rules).
        for (final ref in itemRefs) {
          tx.update(ref, {
            'isPurchased': true,
            'boughtById': buyerId,
            'purchasedOn': date,
            if (expenseId != null) 'purchaseExpenseId': expenseId,
          });
        }
      });
    } on ExpenseRepositoryException {
      rethrow;
    } on FirebaseException catch (e) {
      throw ExpenseRepositoryException(_friendly(e, 'confirm the purchase'));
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
