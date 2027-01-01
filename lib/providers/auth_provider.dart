import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter/foundation.dart';

import '../services/auth_service.dart';

/// Shared sign-in state for the whole app.
///
/// Screens read the signed-in user from here (for example `uid` to load
/// household data) and call signUp / signIn / signOut. Only AuthService
/// talks to Firebase.
///
/// Note: firebase_auth also has a class named AuthProvider. A file that
/// imports both should use
/// `import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;`.
class AuthProvider extends ChangeNotifier {
  AuthProvider(this._service) {
    _subscription = _service.authStateChanges.listen((user) {
      _user = user;
      _isInitialized = true;
      notifyListeners();
    });
  }

  final AuthService _service;
  StreamSubscription<User?>? _subscription;

  User? _user;
  bool _isInitialized = false;
  bool _isLoading = false;
  String? _errorMessage;

  /// The signed-in Firebase user, or null when signed out.
  User? get user => _user;

  /// The signed-in user's ID, used for users/{uid} and household data.
  String? get uid => _user?.uid;

  bool get isSignedIn => _user != null;

  /// False until Firebase has reported whether a saved session exists.
  /// The start-up screen waits for this before choosing Login or Home.
  bool get isInitialized => _isInitialized;

  /// True while a sign-up or login request is running.
  bool get isLoading => _isLoading;

  /// The last error message to show on the login or sign-up screen.
  String? get errorMessage => _errorMessage;

  /// Returns true when the account was created.
  Future<bool> signUp({
    required String name,
    required String email,
    required String password,
  }) {
    return _run(
      () => _service.signUp(name: name, email: email, password: password),
    );
  }

  /// Returns true when the user is signed in.
  Future<bool> signIn({required String email, required String password}) {
    return _run(() => _service.signIn(email: email, password: password));
  }

  /// Signs out, lets every provider drop the user's data and stop listening,
  /// and then deletes the data Firestore cached on the device.
  Future<void> signOut() async {
    _errorMessage = null;
    await _service.signOut();
    _user = null;
    notifyListeners();
    await _service.clearLocalData();
  }

  /// Whether changes made offline would be lost by logging out now.
  Future<bool> hasUnsentChanges() => _service.hasUnsentChanges();

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    notifyListeners();
  }

  /// Runs one login or sign-up request at a time. A second quick tap can
  /// arrive before the button is disabled, so it is ignored here.
  Future<bool> _run(Future<void> Function() action) async {
    if (_isLoading) return false;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await action();
      return true;
    } on AuthException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (_) {
      _errorMessage = 'Something went wrong. Please try again.';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
