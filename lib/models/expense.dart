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
class Expense {
  final String id;
  String title;
  double amount;
  String paidById;
  DateTime date;
  ExpenseCategory category;
  final String addedById;
  /// UIDs of the members who share this expense (a snapshot taken when the
  /// expense is created, so later joins/leaves do not change old expenses).
  /// Must include the payer (Firestore rules check this).
  List<String> participantIds;

  Expense({
    required this.id,
    required this.title,
    required this.amount,
    required this.paidById,
    required this.date,
    required this.addedById,
    this.category = ExpenseCategory.other,
    List<String>? participantIds,
  }) : participantIds = participantIds ?? [];

  /// Field names follow docs/firestore_schema.md and firestore.rules exactly;
  /// the rules reject documents with any other field.
  Map<String, dynamic> toMap() => {
    'title': title,
    'amount': amount,
    'paidById': paidById,
    'date': date,
    'category': category.name,
    'addedById': addedById,
    'participantIds': participantIds,
  };

  factory Expense.fromMap(String id, Map<String, dynamic>? map) {
    final data = map ?? const {};
    final rawParticipants = data['participantIds'];
    return Expense(
      id: id,
      title: parseString(data['title'], 'Expense'),
      amount: parseDouble(data['amount']),
      paidById: parseString(data['paidById']),
      date: parseDate(data['date']) ?? DateTime.now(),
      addedById: parseString(data['addedById']),
      category: ExpenseCategory.values.asNameMap()[data['category']] ??
          ExpenseCategory.other,
      participantIds: rawParticipants is List
          ? rawParticipants.map((e) => '$e').toList()
          : [],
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
