import 'member.dart';

/// Read-only projection of Zişan's private user profile for household operations.
/// This module never creates/replaces users/{uid} or changes profile fields.
class HouseholdAccount {
  final String id;
  final String name;
  final String colorHex;
  final String? activeHouseholdId;
  const HouseholdAccount(
      {required this.id,
      required this.name,
      required this.colorHex,
      this.activeHouseholdId});

  factory HouseholdAccount.fromMap(String id, Map<String, dynamic> data) =>
      HouseholdAccount(
        id: id,
        name: data['name'] is String ? data['name'] as String : '',
        colorHex: Member.validColor(data['colorHex']),
        activeHouseholdId: data['activeHouseholdId'] is String
            ? data['activeHouseholdId'] as String
            : null,
      );
}
