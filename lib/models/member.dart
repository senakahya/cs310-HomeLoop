import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// A person who lives in the household.
class Member {
  final String id;
  final String name;

  /// Colour as a 6-digit hex string, e.g. 'E07A5F'.
  final String colorHex;
  final bool isOwner;
  final DateTime? joinedAt;
  final String? joinCode;

  const Member({
    required this.id,
    required this.name,
    required this.colorHex,
    this.isOwner = false,
    this.joinedAt,
    this.joinCode,
  });

  factory Member.fromMap(String id, Map<String, dynamic> data,
          {String? ownerId}) =>
      Member(
        id: id,
        name: data['name'] is String ? data['name'] as String : 'Housemate',
        colorHex: validColor(data['colorHex']),
        isOwner: ownerId != null ? ownerId == id : data['isOwner'] == true,
        joinedAt: data['joinedAt'] is Timestamp
            ? (data['joinedAt'] as Timestamp).toDate()
            : null,
        joinCode:
            data['joinCode'] is String ? data['joinCode'] as String : null,
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'colorHex': validColor(colorHex),
        'isOwner': isOwner,
        'joinedAt': joinedAt == null
            ? FieldValue.serverTimestamp()
            : Timestamp.fromDate(joinedAt!),
        if (joinCode != null) 'joinCode': joinCode,
      };

  static String validColor(Object? value) =>
      value is String && RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(value)
          ? value
          : '9DA49F';

  Color get color => Color(int.parse('FF${validColor(colorHex)}', radix: 16));

  /// First visible character of the name. Uses `characters`, because cutting an
  /// emoji in half with substring makes Flutter throw while drawing the text.
  String get initial {
    final trimmed = name.trim();
    return trimmed.isEmpty ? '?' : trimmed.characters.first.toUpperCase();
  }

  /// Avatar loaded from the network (Step 2.2 requirement: network image).
  /// ui-avatars.com draws the member's initial on the member's colour.
  String get avatarUrl =>
      'https://ui-avatars.com/api/?name=${Uri.encodeComponent(name)}'
      '&background=$colorHex&color=ffffff&bold=true&size=128&length=1';
}
