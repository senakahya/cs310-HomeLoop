import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// What was typed into the Add expense form (S16) but not saved yet.
class ExpenseDraft {
  final String amount;
  final String title;
  final String? paidById;
  final DateTime? date;

  const ExpenseDraft({
    this.amount = '',
    this.title = '',
    this.paidById,
    this.date,
  });

  bool get isEmpty => amount.trim().isEmpty && title.trim().isEmpty;

  Map<String, dynamic> toMap() => {
        'amount': amount,
        'title': title,
        if (paidById != null) 'paidById': paidById,
        if (date != null) 'date': date!.toIso8601String(),
      };

  /// Returns null when the saved data is not a draft we understand, so a
  /// broken or old value never crashes the form.
  static ExpenseDraft? fromMap(Object? map) {
    if (map is! Map) return null;
    final amount = map['amount'];
    final title = map['title'];
    if (amount is! String || title is! String) return null;
    final paidById = map['paidById'];
    final date = map['date'];
    return ExpenseDraft(
      amount: amount,
      title: title,
      paidById: paidById is String ? paidById : null,
      date: date is String ? DateTime.tryParse(date) : null,
    );
  }
}

/// Keeps an unfinished Add expense form on the device with SharedPreferences,
/// so it comes back after the form is closed or the app is restarted.
///
/// The key includes the user and the household: another account on the same
/// phone never sees someone else's draft. Nothing private (no passwords or
/// keys) is stored. Errors and broken saved values are ignored: the form then
/// simply starts empty.
class ExpenseDraftStore {
  const ExpenseDraftStore();

  static String keyFor(String userId, String householdId) =>
      'expense_draft_${userId}_$householdId';

  Future<ExpenseDraft?> load(String userId, String householdId) async {
    final key = keyFor(userId, householdId);
    final SharedPreferences prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {
      return null; // storage not available
    }
    try {
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return null;
      final draft = ExpenseDraft.fromMap(jsonDecode(raw));
      if (draft != null && !draft.isEmpty) return draft;
    } catch (_) {
      // Not valid JSON, or not a string: treated as broken below.
    }
    try {
      await prefs.remove(key); // broken or empty: drop it
    } catch (_) {}
    return null;
  }

  /// Saves [draft]; an empty draft removes the saved one.
  Future<void> save(
      String userId, String householdId, ExpenseDraft draft) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (draft.isEmpty) {
        await prefs.remove(keyFor(userId, householdId));
      } else {
        await prefs.setString(
            keyFor(userId, householdId), jsonEncode(draft.toMap()));
      }
    } catch (_) {
      // Not being able to keep a draft must never stop the user.
    }
  }

  /// Called after the expense was saved.
  Future<void> clear(String userId, String householdId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(keyFor(userId, householdId));
    } catch (_) {}
  }
}
