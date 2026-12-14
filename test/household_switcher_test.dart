import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeloop/models/household.dart';
import 'support/household_test_app.dart';

void main() {
  testWidgets(
      'Name opens settings; arrow creates and switches homes with persisted selection',
      (tester) async {
    final app = await HouseholdTestApp.create();
    await app.pump(tester);
    await tester.tap(find.byTooltip('View household'));
    await tester.pumpAndSettle();
    expect(find.text('Invite code'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Switch household'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create a household'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Weekend Home');
    await tester.tap(find.text('Create household'));
    await tester.pumpAndSettle();
    expect(app.provider.households, hasLength(2));
    expect(app.provider.household?.name, 'Weekend Home');
    await tester.tap(find.byTooltip('Switch household'));
    await tester.pumpAndSettle();
    await tester.tap(find.byWidgetPredicate((widget) =>
        widget is CheckedPopupMenuItem<String> && widget.value == app.firstId));
    await tester.pumpAndSettle();
    expect(app.provider.householdId, app.firstId);
    expect((await app.db.doc('users/sena').get()).data()!['activeHouseholdId'],
        app.firstId);
    expect(
        Navigator.of(tester.element(find.byTooltip('View household'))).canPop(),
        false);
  });

  testWidgets(
      'Remote removal drops the old Undo action and returns to another joined home at 320px',
      (tester) async {
    final app = await HouseholdTestApp.create();
    final second = await app.repository.createHousehold(
        'zisan', 'A household with a long name', Currency.all[1]);
    await app.repository
        .joinHousehold('sena', 'SecondHomeInviteCode0000000000002');
    await app.pump(tester, width: 320);
    expect(app.provider.householdId, second);
    ScaffoldMessenger.of(tester.element(find.byTooltip('View household')))
        .showSnackBar(SnackBar(
            content: const Text('Old home action'),
            action: SnackBarAction(label: 'Undo', onPressed: () {})));
    await tester.pumpAndSettle();
    await app.repository.removeMember('zisan', second, 'sena');
    await tester.pumpAndSettle();
    expect(app.provider.householdId, app.firstId);
    expect(find.text('Old home action'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
