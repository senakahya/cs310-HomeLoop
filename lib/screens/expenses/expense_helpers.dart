import '../../models/member.dart';
import '../../providers/household_provider.dart';
import '../../services/expense_repository.dart';

/// Reads an amount typed by the user ("12.50" or "12,50"); null if it is not
/// a plain number.
double? parseAmount(String? input) {
  final text = (input ?? '').trim().replaceAll(',', '.');
  if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(text)) return null;
  return double.tryParse(text);
}

/// Checks an amount field (S10, S16, S19). Returns the error to show under
/// the field, or null when the amount is fine. Money has at most 2 decimals,
/// so "10.999" or "1.2.3" are refused instead of being saved wrongly.
String? validateAmount(String? input, {double max = 1000000}) {
  final text = (input ?? '').trim().replaceAll(',', '.');
  if (text.isEmpty) return 'Enter the amount';
  if (RegExp(r'^\d+\.\d{3,}$').hasMatch(text)) return 'Use at most 2 decimals';
  final value = parseAmount(text);
  if (value == null) return 'Enter a valid amount, like 12.50';
  if (value <= 0) return 'Amount must be more than 0';
  if (value > max) return 'Amount is too large';
  return null;
}

/// SnackBar text after a save. [done] is the normal message ("Expense saved");
/// without a connection the change is kept on the phone and synced later.
String saveMessage(SaveResult result, String done) => result.synced
    ? done
    : "$done offline. It will sync when you're back online.";

/// Small helpers shared by the expense screens. Names and the currency come
/// from the household data in Firestore (HouseholdProvider), not demo data.
extension ExpenseHouseholdX on HouseholdProvider {
  /// Currency symbol of the selected household, e.g. ₺.
  String get currency => household?.currencySymbol ?? '₺';

  /// The member with this id. Someone who has left the household is still
  /// shown in old expenses, as "Former member".
  Member memberById(String memberId) {
    for (final m in members) {
      if (m.id == memberId) return m;
    }
    return Member(id: memberId, name: 'Former member', colorHex: '9AA09A');
  }

  /// "you" for the signed-in user, otherwise the member's name.
  String displayName(String memberId) =>
      memberId == userId ? 'you' : memberById(memberId).name;
}
