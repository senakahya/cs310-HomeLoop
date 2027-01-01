import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/user_profile.dart';
import '../services/user_repository.dart';

/// Result of saving the profile. [savedOffline] means the change is on this
/// device and is sent to the server when the connection is back.
enum ProfileSaveResult { saved, savedOffline, failed }

/// Shared state for the signed-in user's profile (name and avatar colour).
///
/// It follows the signed-in user through [bind], which main.dart calls every
/// time AuthProvider changes. The Profile screen reads [profile] and calls
/// [save]; only UserRepository talks to Firestore.
class ProfileProvider extends ChangeNotifier {
  ProfileProvider({UserRepository? repository})
      : _repository = repository ?? UserRepository();

  final UserRepository _repository;
  StreamSubscription<UserProfile?>? _subscription;

  String? _uid;
  UserProfile? _profile;
  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;

  /// The signed-in user's profile, or null while loading or signed out.
  UserProfile? get profile => _profile;

  /// True until the first value of users/{uid} has arrived.
  bool get isLoading => _isLoading;

  /// True while a save is running, so the Save button can be disabled.
  bool get isSaving => _isSaving;

  /// Message to show when the profile could not be loaded.
  String? get error => _error;

  /// Starts listening to users/{uid} for [uid], or clears everything after
  /// logout. Does nothing if the user did not change.
  void bind(String? uid) {
    if (uid == _uid) return;
    _uid = uid;
    unawaited(_subscription?.cancel());
    _subscription = null;
    _profile = null;
    _error = null;
    _isLoading = uid != null;
    if (uid == null) {
      // Called from a provider update during build, so notify afterwards.
      scheduleMicrotask(notifyListeners);
      return;
    }
    _subscription = _repository.watchProfile(uid).listen(
      (profile) {
        if (uid != _uid) return;
        _profile = profile;
        _isLoading = false;
        _error = profile == null
            ? 'Your profile is not ready yet. Please try again in a moment.'
            : null;
        notifyListeners();
      },
      onError: (Object _) {
        if (uid != _uid) return;
        _isLoading = false;
        _error = 'Could not load your profile. Check your connection.';
        notifyListeners();
      },
    );
  }

  /// Listens again after a loading error.
  void retry() {
    final uid = _uid;
    _uid = null;
    bind(uid);
  }

  /// Saves a new name and colour. The screen shows a SnackBar for the result.
  Future<ProfileSaveResult> save(
      {required String name, required String colorHex}) async {
    final current = _profile;
    if (current == null || _isSaving) return ProfileSaveResult.failed;
    _isSaving = true;
    notifyListeners();
    try {
      final synced = await _repository.updateProfile(
        current.copyWith(name: name.trim(), colorHex: colorHex),
      );
      return synced ? ProfileSaveResult.saved : ProfileSaveResult.savedOffline;
    } catch (_) {
      return ProfileSaveResult.failed;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
