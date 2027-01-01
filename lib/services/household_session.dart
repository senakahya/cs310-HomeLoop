import '../providers/auth_provider.dart';

/// Session bridge only. Signup/login and profile creation belong to the auth
/// module; households consume the Firebase UID and clear their state on logout.
abstract class HouseholdSession {
  Stream<String?> get userIds;
  Future<void> signOut();

  /// Whether changes made offline would be lost by signing out now.
  Future<bool> hasUnsentChanges();
}

class AuthHouseholdSession implements HouseholdSession {
  final AuthProvider _auth;
  AuthHouseholdSession(this._auth);
  @override
  Stream<String?> get userIds => Stream<String?>.multi((controller) {
        var sent = false;
        String? previous;
        void emit() {
          if (!_auth.isInitialized) return;
          final uid = _auth.uid;
          if (!sent || previous != uid) {
            sent = true;
            previous = uid;
            controller.add(uid);
          }
        }

        _auth.addListener(emit);
        emit();
        controller.onCancel = () => _auth.removeListener(emit);
      });
  @override
  Future<void> signOut() => _auth.signOut();
  @override
  Future<bool> hasUnsentChanges() => _auth.hasUnsentChanges();
}
