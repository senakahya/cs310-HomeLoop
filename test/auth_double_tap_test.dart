import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeloop/providers/auth_provider.dart';
import 'package:homeloop/screens/auth/login_screen.dart';
import 'package:homeloop/services/auth_service.dart';
import 'package:provider/provider.dart';

/// Counts the requests and keeps each one running until the test finishes it,
/// like a slow connection. No Firebase is used.
class _SlowAuthService implements AuthService {
  int signInCalls = 0;
  int signUpCalls = 0;
  Completer<User> request = Completer<User>();

  @override
  Stream<User?> get authStateChanges => const Stream.empty();

  @override
  Future<User> signIn({required String email, required String password}) {
    signInCalls++;
    return request.future;
  }

  @override
  Future<User> signUp(
      {required String name, required String email, required String password}) {
    signUpCalls++;
    return request.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('A second login while one is running sends no second request', () async {
    final service = _SlowAuthService();
    final auth = AuthProvider(service);
    addTearDown(auth.dispose);

    final first = auth.signIn(email: 'a@example.com', password: 'password');
    final second = auth.signIn(email: 'a@example.com', password: 'password');
    expect(service.signInCalls, 1);
    expect(await second, false);
    expect(auth.isLoading, true, reason: 'the first request still runs');

    service.request.completeError(const AuthException('Wrong password'));
    expect(await first, false);
    expect(auth.isLoading, false);
    expect(auth.errorMessage, 'Wrong password');

    // After a failed login the user can try again.
    service.request = Completer<User>();
    unawaited(auth.signIn(email: 'a@example.com', password: 'password'));
    expect(service.signInCalls, 2);
    service.request.completeError(const AuthException('Wrong password'));
    await pumpEventQueue();
  });

  test('A second sign-up while one is running sends no second request',
      () async {
    final service = _SlowAuthService();
    final auth = AuthProvider(service);
    addTearDown(auth.dispose);

    Future<bool> signUp() => auth.signUp(
        name: 'Ada', email: 'a@example.com', password: 'password');
    final first = signUp();
    final second = signUp();
    expect(service.signUpCalls, 1);
    service.request.completeError(const AuthException('Failed'));
    expect(await first, false);
    expect(await second, false);
  });

  testWidgets('Tapping Log in twice quickly sends one request', (tester) async {
    final service = _SlowAuthService();
    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
      create: (_) => AuthProvider(service),
      child: const MaterialApp(home: LoginScreen()),
    ));
    await tester.enterText(find.byType(TextFormField).at(0), 'a@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'password');

    // Both taps arrive before the screen is rebuilt with a disabled button.
    await tester.tap(find.text('Log in'));
    await tester.tap(find.text('Log in'));
    await tester.pump();
    expect(service.signInCalls, 1);
    expect(find.text('Logging in…'), findsOneWidget);

    service.request.completeError(const AuthException('Wrong password'));
    await tester.pumpAndSettle();
    expect(find.text('Wrong password'), findsOneWidget);
  });
}
