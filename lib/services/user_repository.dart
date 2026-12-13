import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/firestore_paths.dart';
import '../models/user_profile.dart';

/// Reads and writes the signed-in user's profile document, users/{uid}.
///
/// Only this class reads or writes users/{uid} for the auth and profile
/// features; widgets go through AuthService or ProfileProvider.
///
/// The fields written here must match `profileOK` in firestore.rules exactly:
/// name, email, colorHex, activeHouseholdId and createdAt. Any extra field
/// makes the security rules reject the write.
class UserRepository {
  UserRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Avatar colours a new user can get. The same palette the members used
  /// in the Step 2 demo data, so new accounts fit the existing design.
  static const List<String> avatarColors = [
    'E07A5F',
    '3D7DD8',
    '8E6CCF',
    '2A9D8F',
    'C08A3E',
    '646A9E',
  ];

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _db.doc(FirestorePaths.user(uid));

  /// Creates users/{uid} right after sign-up.
  ///
  /// [email] must be the address stored in Firebase Auth, because the rules
  /// compare it with the email in the user's auth token. The user has no
  /// household yet, so activeHouseholdId starts as null.
  Future<void> createProfile({
    required String uid,
    required String name,
    required String email,
  }) {
    return _userDoc(uid).set({
      'name': name,
      'email': email,
      'colorHex': avatarColors[Random().nextInt(avatarColors.length)],
      'activeHouseholdId': null,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// Live updates of users/{uid}. Emits null while the document does not
  /// exist yet (for example in the moment right after sign-up).
  Stream<UserProfile?> watchProfile(String uid) {
    return _userDoc(uid).snapshots().map((snapshot) {
      final data = snapshot.data();
      return data == null ? null : UserProfile.fromMap(uid, data);
    });
  }

  /// Saves a new name and avatar colour.
  ///
  /// Every household the user belongs to keeps a copy of the name and colour
  /// in households/{hid}/members/{uid}, and firestore.rules require that copy
  /// to match users/{uid} (displayMatches). So the profile and all member
  /// copies are written in one batch: either all of them change or none.
  Future<void> updateProfile(UserProfile profile) async {
    final uid = profile.id;
    final fields = profile.toEditableMap();

    // The user's private household index lists the households they are in.
    final index =
        await _db.collection(FirestorePaths.userHouseholds(uid)).get();

    final batch = _db.batch();
    batch.update(_userDoc(uid), fields);
    for (final home in index.docs) {
      batch.update(
        _db.doc(FirestorePaths.householdMember(home.id, uid)),
        fields,
      );
    }
    await batch.commit();
  }

  /// Whether users/{uid} exists, e.g. to repair an account whose profile
  /// was never written.
  Future<bool> profileExists(String uid) async {
    final snapshot = await _userDoc(uid).get();
    return snapshot.exists;
  }
}
