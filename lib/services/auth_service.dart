import 'package:firebase_auth/firebase_auth.dart';

import 'local_cache_cleaner.dart';
import 'user_repository.dart';

/// A sign-up, login or logout failure with a message that can be shown to
/// the user as it is.
class AuthException implements Exception {
  const AuthException(this.message, {this.code});

  final String message;

  /// The Firebase error code, if there was one (for logs and debugging).
  final String? code;

  @override
  String toString() => 'AuthException($code): $message';
}

/// Email and password authentication with Firebase Auth.
///
/// This is the only class that talks to FirebaseAuth. Widgets use it through
/// AuthProvider and never call Firebase directly.
class AuthService {
  AuthService(
      {FirebaseAuth? auth, UserRepository? users, LocalCacheCleaner? cache})
      : _auth = auth ?? FirebaseAuth.instance,
        _users = users ?? UserRepository(),
        _cache = cache ?? LocalCacheCleaner();

  final FirebaseAuth _auth;
  final UserRepository _users;
  final LocalCacheCleaner _cache;

  /// Emits the signed-in user, or null after logout. Firebase restores the
  /// saved session on app start, so a returning user stays signed in.
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  User? get currentUser => _auth.currentUser;

  /// Creates the Auth account and the users/{uid} profile document.
  ///
  /// If the profile cannot be written, the new Auth account is deleted again
  /// so the user is not left with an account that has no profile.
  Future<User> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    await clearLocalData(); // finish the previous user's logout first
    final UserCredential credential;
    try {
      credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw AuthException(_messageFor(e.code), code: e.code);
    }

    final user = credential.user!;
    try {
      await user.updateDisplayName(name.trim());
      await _users.createProfile(
        uid: user.uid,
        name: name.trim(),
        email: user.email ?? email.trim(),
      );
      return user;
    } catch (_) {
      try {
        await user.delete();
      } catch (_) {
        await _auth.signOut();
      }
      throw const AuthException(
        'Your account could not be set up. Please check your connection and try again.',
        code: 'profile-create-failed',
      );
    }
  }

  Future<User> signIn({
    required String email,
    required String password,
  }) async {
    await clearLocalData(); // finish the previous user's logout first
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      return credential.user!;
    } on FirebaseAuthException catch (e) {
      throw AuthException(_messageFor(e.code), code: e.code);
    }
  }

  /// Ends the session and marks the device's Firestore cache for clearing.
  /// Call [clearLocalData] once the app has stopped showing the user's data.
  Future<void> signOut() async {
    await _cache.markForClearing();
    try {
      await _auth.signOut();
    } catch (_) {
      await _cache.cancelClearing();
      rethrow;
    }
  }

  /// Deletes the signed-out user's cached data. Does nothing without a logout.
  Future<void> clearLocalData() => _cache.clearIfMarked();

  /// Whether changes made offline would be lost by logging out now.
  Future<bool> hasUnsentChanges() => _cache.hasUnsentChanges();

  /// Turns Firebase Auth error codes into short, clear messages.
  ///
  /// With email enumeration protection (on by default for new projects),
  /// a wrong password and an unknown email both arrive as
  /// 'invalid-credential', so they share one message.
  static String _messageFor(String code) {
    switch (code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return 'The email or password is incorrect.';
      case 'email-already-in-use':
        return 'An account already exists with this email.';
      case 'weak-password':
        return 'The password is too weak. Please choose a stronger one.';
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      case 'network-request-failed':
        return 'No internet connection. Please try again.';
      case 'operation-not-allowed':
        return 'Email sign-in is not enabled for this app.';
      default:
        return 'Something went wrong. Please try again.';
    }
  }
}
