import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'offline_write.dart';

/// Deletes the data Firestore keeps on the device, so after logout another
/// user of the same phone cannot see the previous user's data.
///
/// Logout first calls [markForClearing] and, once the screens have stopped
/// listening, [clearIfMarked]. The mark is saved with SharedPreferences: if the
/// app is closed halfway or clearing fails, it is done at the next app start or
/// before the next login.
class LocalCacheCleaner {
  LocalCacheCleaner({
    FirebaseFirestore? firestore,
    this.settleDelay = const Duration(milliseconds: 300),
  }) : _firestore = firestore;

  static const markKey = 'firestore_cache_clear_needed';

  final FirebaseFirestore? _firestore;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  /// Time for the providers to cancel their Firestore listeners after logout.
  final Duration settleDelay;

  bool _marked = false;
  Future<void>? _running;

  /// True when changes made offline have not reached the server yet. Clearing
  /// the cache would lose them, so the user is asked first.
  Future<bool> hasUnsentChanges(
      {Duration timeout = const Duration(seconds: 3)}) async {
    try {
      return !await waitForServer(_db.waitForPendingWrites(), timeout: timeout);
    } catch (_) {
      return true; // unknown: asking is safer than losing changes
    }
  }

  Future<void> markForClearing() => _setMark(true);

  /// Used when the logout itself failed and the user is still signed in.
  Future<void> cancelClearing() => _setMark(false);

  /// Clears the cache if a logout asked for it. Never throws: on failure the
  /// mark stays, so it is tried again later. Calls made while it is already
  /// running wait for the same run.
  Future<void> clearIfMarked() =>
      _running ??= _clearIfMarked().whenComplete(() => _running = null);

  Future<void> _clearIfMarked() async {
    if (!await _isMarked()) return;
    try {
      await Future<void>.delayed(settleDelay);
      // Firestore only allows clearing while it is stopped. It starts again by
      // itself the next time it is used.
      await _db.terminate();
      await _db.clearPersistence();
    } catch (_) {
      return;
    }
    await _setMark(false);
  }

  Future<bool> _isMarked() async {
    if (_marked) return true;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.get(markKey) == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _setMark(bool value) async {
    _marked = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (value) {
        await prefs.setBool(markKey, true);
      } else {
        await prefs.remove(markKey);
      }
    } catch (_) {
      // Storage not available: the value in memory is still used.
    }
  }
}
