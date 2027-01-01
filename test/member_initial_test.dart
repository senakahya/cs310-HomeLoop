import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeloop/models/member.dart';
import 'package:homeloop/widgets/member_avatar.dart';

void main() {
  Member named(String name) =>
      Member(id: 'ada', name: name, colorHex: '3D7DD8');

  test('The initial works for normal, empty and emoji names', () {
    expect(named('ada').initial, 'A');
    expect(named('  ada').initial, 'A');
    expect(named('   ').initial, '?');
    expect(named('😀 Ada').initial, '😀');
  });

  testWidgets('The avatar of a name starting with an emoji is drawn',
      (tester) async {
    // Network images fail in tests, so the avatar shows the initial.
    await tester
        .pumpWidget(MaterialApp(home: MemberAvatar(member: named('😀 Ada'))));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('😀'), findsOneWidget);
  });
}
