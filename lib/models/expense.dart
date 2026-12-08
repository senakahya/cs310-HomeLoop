import 'package:flutter/material.dart';
import 'model_parsing.dart';

enum ExpenseCategory { groceries, bills, internet, cleaning, other }

extension ExpenseCategoryX on ExpenseCategory {
  IconData get icon {
    switch (this) {
      case ExpenseCategory.groceries:
        return Icons.shopping_basket_outlined;
      case ExpenseCategory.bills:
        return Icons.bolt_outlined;
      case ExpenseCategory.internet:
        return Icons.wifi_rounded;
      case ExpenseCategory.cleaning:
        return Icons.water_drop_outlined;
      case ExpenseCategory.other:
        return Icons.receipt_long_outlined;
    }
  }
}

/// A shared purchase or bill. It is always split equally between all members.
/// A shared purchase or bill. It is always split equally between all members.
class Expense {
  final String id;
  String title;
  double amount;
  String paidById;
  DateTime date;
  ExpenseCategory category;
  final String addedById;
  /// Member ids that share this expense. Empty means "all members".
  List<String> splitBetween;

  Expense({
    required this.id,
    required this.title,
    required this.amount,
    required this.paidById,
    required this.date,
    required this.addedById,
    this.category = ExpenseCategory.other,
    List<String>? splitBetween,
  }) : splitBetween = splitBetween ?? [];

  Map<String, dynamic> toMap() => {
    'description': title,
    'amount': amount,
    'paidBy': paidById,
    'date': date,
    'category': category.name,
    'addedBy': addedById,
    'splitBetween': splitBetween,
  };

  factory Expense.fromMap(String id, Map<String, dynamic>? map) {
    final data = map ?? const {};
    final rawSplit = data['splitBetween'];
    return Expense(
      id: id,
      title: parseString(data['description'], 'Expense'),
      amount: parseDouble(data['amount']),
      paidById: parseString(data['paidBy']),
      date: parseDate(data['date']) ?? DateTime.now(),
      addedById: parseString(data['addedBy']),
      category: ExpenseCategory.values.asNameMap()[data['category']] ??
          ExpenseCategory.other,
      splitBetween: rawSplit is List ? rawSplit.map((e) => '$e').toList() : [],
    );
  }
}

/// A payment that was made outside the app (cash, bank transfer).
/// HomeLoop only records it; it never moves money.
class Settlement {
  final String id;
  final String fromId;
  final String toId;
  final double amount;
  final DateTime date;

  const Settlement({
    this.id = '',
    required this.fromId,
    required this.toId,
    required this.amount,
    required this.date,
  });

  Map<String, dynamic> toMap() => {
    'fromId': fromId,
    'toId': toId,
    'amount': amount,
    'date': date,
  };

  factory Settlement.fromMap(String id, Map<String, dynamic>? map) {
    final data = map ?? const {};
    return Settlement(
      id: id,
      fromId: parseString(data['fromId']),
      toId: parseString(data['toId']),
      amount: parseDouble(data['amount']),
      date: parseDate(data['date']) ?? DateTime.now(),
    );
  }
}

/// A suggested payment shown on the Balances screen (S18).
class SuggestedPayment {
  final String fromId;
  final String toId;
  final double amount;

  const SuggestedPayment({
    required this.fromId,
    required this.toId,
    required this.amount,
  });
}
