import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeloop/providers/auth_provider.dart';
import 'package:homeloop/services/household_session.dart';

class TestAuthProvider extends ChangeNotifier implements AuthProvider {
  @override
  String? uid;
  @override
  bool isInitialized = false;
  int signOutCalls = 0;
  bool get hasSessionListeners => hasListeners;
  @override
  Future<void> signOut() async {
    signOutCalls++;
    uid = null;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
      'Households wait for AuthProvider initialization and ignore unrelated notifications',
      () async {
    final auth = TestAuthProvider();
    final session = AuthHouseholdSession(auth);
    final events = <String?>[];
    final subscription = session.userIds.listen(events.add);
    await pumpEventQueue();
    expect(events, isEmpty);
    auth.isInitialized = true;
    auth.uid = 'first';
    auth.notifyListeners();
    await pumpEventQueue();
    expect(events, ['first']);
    auth.notifyListeners();
    await pumpEventQueue();
    expect(events, ['first']);
    auth.uid = 'second';
    auth.notifyListeners();
    await pumpEventQueue();
    expect(events, ['first', 'second']);
    await subscription.cancel();
    expect(auth.hasSessionListeners, false);
    auth.dispose();
  });

  test('Household sign-out delegates to the shared AuthProvider', () async {
    final auth = TestAuthProvider()
      ..isInitialized = true
      ..uid = 'uid';
    final session = AuthHouseholdSession(auth);
    final events = <String?>[];
    final subscription = session.userIds.listen(events.add);
    await pumpEventQueue();
    await session.signOut();
    await pumpEventQueue();
    expect(auth.signOutCalls, 1);
    expect(events, ['uid', null]);
    await subscription.cancel();
    auth.dispose();
  });
}
