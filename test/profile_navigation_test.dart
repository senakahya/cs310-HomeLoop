import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeloop/data/home_store.dart';
import 'package:homeloop/screens/shell/main_shell.dart';
import 'support/household_test_app.dart';

void main() {
  testWidgets(
      'Session restoration and logout reset protected navigation without deleting memberships',
      (tester) async {
    final app = await HouseholdTestApp.create();
    await app.pump(tester);
    expect(find.byType(MainShell), findsOneWidget);
    await tester.tap(find.byTooltip('Profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);
    expect(HomeStore.instance.currentUserId, isEmpty);
    expect(Navigator.of(tester.element(find.text('Welcome back'))).canPop(),
        false);
    expect(
        (await app.db.doc('users/sena/households/${app.firstId}').get()).exists,
        true);
    app.session.signIn('sena');
    await tester.pumpAndSettle();
    expect(find.text('Sunny Flat'), findsOneWidget);
  });

  testWidgets(
      'Member leave requires confirmation, clears both memberships and keeps the session',
      (tester) async {
    final app = await HouseholdTestApp.create(owner: false);
    await app.pump(tester);
    await tester.tap(find.byTooltip('View household'));
    await tester.pumpAndSettle();
    final leave = find.text('Leave household');
    await tester.scrollUntilVisible(leave, 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(leave);
    await tester.pumpAndSettle();
    expect(find.textContaining('You will stay signed in'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(app.provider.householdId, app.firstId);
    await tester.tap(leave);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(Dialog), matching: leave));
    await tester.pumpAndSettle();
    expect(find.text('Set up your home'), findsOneWidget);
    expect(app.provider.userId, 'sena');
    expect(
        (await app.db.doc('households/${app.firstId}/members/sena').get())
            .exists,
        false);
    expect(
        (await app.db.doc('users/sena/households/${app.firstId}').get()).exists,
        false);
    expect(
        (await app.db.doc('households/${app.firstId}').get())
            .data()!['ownerId'],
        'zisan');
    expect(Navigator.of(tester.element(find.text('Set up your home'))).canPop(),
        false);
  });

  testWidgets(
      'Owner removal updates the roster; owner leave is disabled by policy',
      (tester) async {
    final app = await HouseholdTestApp.create();
    await app.pump(tester);
    await tester.tap(find.byTooltip('View household'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Member options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from household'));
    await tester.pumpAndSettle();
    expect(app.provider.members, hasLength(2));
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(app.provider.members.map((member) => member.id), ['sena']);
    expect(
        (await app.db.doc('users/zisan/households/${app.firstId}').get())
            .exists,
        false);
    final leave = find.text('Leave household');
    await tester.scrollUntilVisible(leave, 200, scrollable: find.byType(Scrollable).first);
    expect(
        tester
            .widget<TextButton>(
                find.ancestor(of: leave, matching: find.byType(TextButton)))
            .onPressed,
        isNull);
    expect(find.textContaining('owner cannot leave'), findsOneWidget);
  });
}
