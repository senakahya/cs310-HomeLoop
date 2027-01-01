import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeloop/providers/auth_provider.dart';
import 'package:homeloop/screens/auth/auth_validators.dart';
import 'package:homeloop/screens/auth/signup_screen.dart';
import 'package:provider/provider.dart';

class _IdleAuthProvider extends ChangeNotifier implements AuthProvider {
  @override
  bool get isLoading => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('A name needs 1 to 40 characters, not counting outer spaces', () {
    expect(AuthValidators.name(null), 'Name is required');
    expect(AuthValidators.name('   '), 'Name is required');
    expect(AuthValidators.name('a' * 40), isNull);
    expect(AuthValidators.name('  ${'a' * 40}  '), isNull);
    expect(AuthValidators.name('a' * 41), 'Use at most 40 characters');
  });

  testWidgets('The sign-up form shows an error for a too long name',
      (tester) async {
    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
      create: (_) => _IdleAuthProvider(),
      child: const MaterialApp(home: SignupScreen()),
    ));
    await tester.enterText(find.byType(TextFormField).first, 'a' * 41);
    await tester.pump();
    expect(find.text('Use at most 40 characters'), findsOneWidget);
  });
}
