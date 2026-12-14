import '../../providers/household_provider.dart';

/// Small helpers shared by the expense screens. Names and the currency come
/// from the household data in Firestore (HouseholdProvider), not demo data.
extension ExpenseHouseholdX on HouseholdProvider {
  /// Currency symbol of the selected household, e.g. ₺.
  String get currency => household?.currencySymbol ?? '₺';

  /// "you" for the signed-in user, otherwise the member's name.
  /// Former members (who left the household) are shown as "Former member".
  String displayName(String memberId) {
    if (memberId == userId) return 'you';
    for (final m in members) {
      if (m.id == memberId) return m.name;
    }
    return 'Former member';
  }
}
