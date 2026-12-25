import '../../models/member.dart';
import '../../providers/household_provider.dart';
import '../../services/expense_repository.dart';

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
