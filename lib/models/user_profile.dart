import 'package:cloud_firestore/cloud_firestore.dart';

import 'member.dart';

/// The signed-in user's own profile, stored in users/{uid}.
///
/// Fields: name, email, colorHex, activeHouseholdId, createdAt.
/// Missing or wrongly typed fields fall back to safe defaults, so an
/// incomplete document never crashes the app.
class UserProfile {
  final String id;
  final String name;
  final String email;

  /// Avatar colour as a 6-digit hex string, e.g. 'E07A5F'.
  final String colorHex;

  /// The household the user last opened, or null before joining one.
  final String? activeHouseholdId;

  final DateTime? createdAt;

  const UserProfile({
    required this.id,
    required this.name,
    required this.email,
    required this.colorHex,
    this.activeHouseholdId,
    this.createdAt,
  });

  factory UserProfile.fromMap(String id, Map<String, dynamic> data) {
    return UserProfile(
      id: id,
      name: data['name'] is String ? data['name'] as String : '',
      email: data['email'] is String ? data['email'] as String : '',
      colorHex: Member.validColor(data['colorHex']),
      activeHouseholdId: data['activeHouseholdId'] is String
          ? data['activeHouseholdId'] as String
          : null,
      createdAt: data['createdAt'] is Timestamp
          ? (data['createdAt'] as Timestamp).toDate()
          : null,
    );
  }

  /// The fields the user can edit on the Profile screen.
  /// Other fields are owned by sign-up (email, createdAt) or by the
  /// household module (activeHouseholdId).
  Map<String, dynamic> toEditableMap() => {
        'name': name.trim(),
        'colorHex': Member.validColor(colorHex),
      };

  UserProfile copyWith({String? name, String? colorHex}) => UserProfile(
        id: id,
        name: name ?? this.name,
        email: email,
        colorHex: colorHex ?? this.colorHex,
        activeHouseholdId: activeHouseholdId,
        createdAt: createdAt,
      );

  /// The profile as a Member, so existing widgets such as MemberAvatar
  /// can show it.
  Member toMember() => Member(id: id, name: name, colorHex: colorHex);
}
