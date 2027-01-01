import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeloop/models/user_profile.dart';

void main() {
  void expectDefaults(UserProfile profile) {
    expect(profile.id, 'ada');
    expect(profile.name, '');
    expect(profile.email, '');
    expect(profile.colorHex, '9DA49F');
    expect(profile.activeHouseholdId, isNull);
    expect(profile.createdAt, isNull);
    expect(profile.toMember().initial, '?');
  }

  test('A profile with missing fields uses default values', () {
    expectDefaults(UserProfile.fromMap('ada', const {}));
  });

  test('A profile with wrongly typed fields uses default values', () {
    expectDefaults(UserProfile.fromMap('ada', const {
      'name': 42,
      'email': true,
      'colorHex': 'not a colour',
      'activeHouseholdId': 7,
      'createdAt': 'yesterday',
    }));
  });

  test('A complete profile keeps its values', () {
    final created = DateTime(2026, 12, 30);
    final profile = UserProfile.fromMap('ada', {
      'name': 'Ada',
      'email': 'ada@example.com',
      'colorHex': '3D7DD8',
      'activeHouseholdId': 'home',
      'createdAt': Timestamp.fromDate(created),
    });
    expect(profile.name, 'Ada');
    expect(profile.email, 'ada@example.com');
    expect(profile.colorHex, '3D7DD8');
    expect(profile.activeHouseholdId, 'home');
    expect(profile.createdAt, created);
  });
}
