import 'package:flutter_test/flutter_test.dart';
import 'package:homeloop/screens/expenses/expense_helpers.dart';

/// Unit tests for the amount fields of S10, S16 and S19.
void main() {
  group('validateAmount', () {
    test('Accepts normal amounts with a dot or a comma', () {
      expect(validateAmount('12.50'), isNull);
      expect(validateAmount('12,5'), isNull);
      expect(validateAmount('300'), isNull);
    });

    test('Asks for an amount when the field is empty', () {
      expect(validateAmount(''), 'Enter the amount');
      expect(validateAmount('   '), 'Enter the amount');
    });

    test('Refuses more than 2 decimals and broken numbers', () {
      expect(validateAmount('10.999'), 'Use at most 2 decimals');
      expect(validateAmount('1.2.3'), 'Enter a valid amount, like 12.50');
      expect(validateAmount('.'), 'Enter a valid amount, like 12.50');
    });

    test('Refuses zero and amounts over the limit', () {
      expect(validateAmount('0'), 'Amount must be more than 0');
      expect(validateAmount('2000000'), 'Amount is too large');
      expect(validateAmount('60', max: 50), 'Amount is too large');
    });
  });

  test('parseAmount reads both decimal separators', () {
    expect(parseAmount('12,50'), 12.5);
    expect(parseAmount(' 7 '), 7);
    expect(parseAmount('1.2.3'), isNull);
  });
}
