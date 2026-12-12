import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeloop/widgets/floating_tab_bar.dart';
import 'support/household_test_app.dart';

void main() {
  testWidgets('Create writes a household and opens main with success feedback',
      (tester) async {
    final app = await HouseholdTestApp.create(joined: false);
    await app.pump(tester);
    expect(find.text('Set up your home'), findsOneWidget);
    await tester.tap(find.text('Create a household'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Test Flat');
    await tester.tap(find.text('Create household'));
    await tester.pumpAndSettle();
    expect(app.provider.household?.name, 'Test Flat');
    expect(find.text('Household created'), findsOneWidget);
    final bar = find.byType(FloatingTabBar);
    for (final (index, icon) in [
      (1, Icons.shopping_cart_outlined),
      (2, Icons.kitchen_outlined),
      (3, Icons.account_balance_wallet_outlined),
      (0, Icons.home_outlined)
    ]) {
      await tester.tap(find.descendant(of: bar, matching: find.byIcon(icon)));
      await tester.pumpAndSettle();
      expect(tester.widget<FloatingTabBar>(bar).currentIndex, index);
    }
  });

  testWidgets(
      'Join accepts long pasted codes, permits retry and grants only member controls',
      (tester) async {
    final app = await HouseholdTestApp.create(joined: false);
    await app.pump(tester);
    await tester.scrollUntilVisible(find.text('Join with a code'), 150);
    await tester.tap(find.text('Join with a code'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byType(TextField), 'InvalidInviteCode0000000000000000');
    await tester.pump();
    await tester.tap(find.text('Join household'));
    await tester.pumpAndSettle();
    expect(find.textContaining('invalid or expired'), findsOneWidget);
    expect(app.provider.household, isNull);
    await tester.enterText(find.byType(TextField), HouseholdTestApp.invite);
    await tester.pump();
    await tester.tap(find.text('Join household'));
    await tester.pumpAndSettle();
    expect(app.provider.householdId, app.firstId);
    await tester.tap(find.byTooltip('View household'));
    await tester.pumpAndSettle();
    expect(find.text('Invite code'), findsOneWidget);
    expect(find.byTooltip('Member options'), findsNothing);
    expect(find.byTooltip('Rename'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
