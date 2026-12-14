import 'package:cloud_firestore/cloud_firestore.dart';

/// Household metadata. IDs and invite codes are separate in the shared schema.
class Household {
  final String id;
  final String ownerId;
  final DateTime? createdAt;
  String name;
  String currencyCode;
  String currencySymbol;
  final String inviteCode;

  Household(
      {this.id = '',
      this.ownerId = '',
      this.createdAt,
      required this.name,
      required this.currencyCode,
      required this.currencySymbol,
      required this.inviteCode});

  factory Household.fromMap(String id, Map<String, dynamic> data) {
    final code = data['currencyCode'];
    final currency = Currency.all
        .firstWhere((c) => c.code == code, orElse: () => Currency.all.first);
    return Household(
        id: id,
        ownerId: data['ownerId'] is String ? data['ownerId'] as String : '',
        name: data['name'] is String ? data['name'] as String : 'Household',
        currencyCode: currency.code,
        currencySymbol: currency.symbol,
        inviteCode:
            data['inviteCode'] is String ? data['inviteCode'] as String : '',
        createdAt: data['createdAt'] is Timestamp
            ? (data['createdAt'] as Timestamp).toDate()
            : null);
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'currencyCode': currencyCode,
        'currencySymbol': currencySymbol,
        'inviteCode': inviteCode,
        'ownerId': ownerId,
        'createdAt': createdAt == null
            ? FieldValue.serverTimestamp()
            : Timestamp.fromDate(createdAt!),
      };
}

class Currency {
  final String code;
  final String symbol;
  final String name;
  const Currency(this.code, this.symbol, this.name);
  static const List<Currency> all = [
    Currency('TRY', '₺', 'Turkish lira'),
    Currency('EUR', '€', 'Euro'),
    Currency('USD', r'$', 'US dollar'),
    Currency('GBP', '£', 'British pound'),
  ];
}
