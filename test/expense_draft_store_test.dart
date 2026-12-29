import 'package:flutter_test/flutter_test.dart';
import 'package:homeloop/services/expense_draft_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Unit tests for keeping an unfinished Add expense form on the device
/// (local persistence with SharedPreferences, no Firebase needed).
void main() {
  const store = ExpenseDraftStore();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('A draft is saved and loaded again', () async {
    await store.save('sena', 'home',
        ExpenseDraft(amount: '45', title: 'Taxi', date: DateTime(2026, 12, 20)));

    final draft = await store.load('sena', 'home');

    expect(draft!.amount, '45');
    expect(draft.title, 'Taxi');
    expect(draft.date, DateTime(2026, 12, 20));
  });

  test('Another user on the same phone does not see the draft', () async {
    await store.save('sena', 'home', const ExpenseDraft(title: 'Taxi'));

    expect(await store.load('zisan', 'home'), isNull);
    expect(await store.load('sena', 'other-home'), isNull);
  });

  test('A broken saved value gives no draft and is removed', () async {
    SharedPreferences.setMockInitialValues(
        {ExpenseDraftStore.keyFor('sena', 'home'): '{not json'});

    expect(await store.load('sena', 'home'), isNull); // no crash

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(ExpenseDraftStore.keyFor('sena', 'home')), isNull);
  });

  test('Saving an empty form or clearing removes the draft', () async {
    await store.save('sena', 'home', const ExpenseDraft(title: 'Taxi'));
    await store.save('sena', 'home', const ExpenseDraft());
    expect(await store.load('sena', 'home'), isNull);

    await store.save('sena', 'home', const ExpenseDraft(amount: '10'));
    await store.clear('sena', 'home');
    expect(await store.load('sena', 'home'), isNull);
  });
}
