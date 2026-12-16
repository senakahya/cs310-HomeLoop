import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/formatters.dart';
import '../../models/member.dart';
import '../../providers/expense_provider.dart';
import '../../providers/household_provider.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/shopping_provider.dart';
import '../../routes/app_routes.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/headers.dart';
import '../../widgets/household_switcher.dart';

/// Loading state of one Home card.
enum _CardState { ready, loading, error }

/// S06 · Home – daily overview of the household.
///
/// Home keeps no data of its own (docs/firestore_schema.md, section 5): every
/// card reads a shared feature provider, so a change made on another screen
/// or by another member shows up here at once.
///   Balance          ← ExpenseProvider   (expenses + settlements)
///   Items to buy     ← ShoppingProvider  (shoppingItems)
///   Expiring soon    ← InventoryProvider (inventory)
///   Name and avatar  ← HouseholdProvider (members)
class HomeScreen extends StatelessWidget {
  /// Switches the bottom tab (1 = Shopping, 2 = Inventory, 3 = Expenses).
  final ValueChanged<int> onOpenTab;

  const HomeScreen({super.key, required this.onOpenTab});

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 18) return 'Good afternoon';
    return 'Good evening';
  }

  static _CardState _state(bool loading, String? error) => error != null
      ? _CardState.error
      : loading
          ? _CardState.loading
          : _CardState.ready;

  @override
  Widget build(BuildContext context) {
    final homes = context.watch<HouseholdProvider>();
    final shopping = context.watch<ShoppingProvider>();
    final inventory = context.watch<InventoryProvider>();
    final expenses = context.watch<ExpenseProvider>();

    final uid = homes.userId ?? '';
    Member? me;
    for (final m in homes.members) {
      if (m.id == uid) me = m;
    }
    final currency = homes.household?.currencySymbol ?? '';

    final toBuy = shopping.toBuy;
    final expiring = inventory.expiringSoon;
    final balance = expenses.balances[uid] ?? 0;
    final payments = expenses.suggestedPayments.length;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.screen, AppSpacing.sm,
            AppSpacing.screen, AppSpacing.tabBarSpace),
        children: [
          Row(
            children: [
              const Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: HouseholdSwitcher(),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              IconButton(
                tooltip: 'Profile',
                onPressed: () => Navigator.of(context).pushNamed(AppRoutes.profile),
                icon: me == null
                    ? const CircleAvatar(
                        radius: 21,
                        backgroundColor: AppColors.primarySoft,
                        child: Icon(Icons.person_outline_rounded, color: AppColors.primary),
                      )
                    // Initial on the member's colour. Home shows no network
                    // picture here, so leaving Home while it loads (e.g. sign
                    // out) never reports a failed download.
                    : CircleAvatar(
                        radius: 21,
                        backgroundColor: me.color,
                        child: Text(
                          me.initial,
                          style: AppTextStyles.number.copyWith(color: Colors.white, fontSize: 18),
                        ),
                      ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(me == null ? '${_greeting()}!' : '${_greeting()},\n${me.name}',
              style: AppTextStyles.display),
          const SizedBox(height: AppSpacing.lg),
          _BalanceHero(
            state: _state(expenses.isLoading, expenses.error),
            balance: balance,
            currency: currency,
            payments: payments,
            onSettle: () => Navigator.of(context).pushNamed(AppRoutes.balances),
            onRetry: expenses.retry,
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _SummaryTile(
                  state: _state(shopping.isLoading, shopping.error),
                  icon: Icons.shopping_cart_outlined,
                  color: AppColors.primary,
                  background: AppColors.primarySoft,
                  count: toBuy.length,
                  label: 'items to buy',
                  detail: toBuy.isEmpty
                      ? 'Nothing to buy right now'
                      : toBuy.take(3).map((i) => i.name).join(', ') +
                          (toBuy.length > 3 ? ' and ${toBuy.length - 3} more' : ''),
                  onTap: () => onOpenTab(1),
                  onRetry: shopping.retry,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: _SummaryTile(
                  state: _state(inventory.isLoading, inventory.error),
                  icon: Icons.kitchen_outlined,
                  color: AppColors.amber,
                  background: AppColors.amberSoft,
                  count: expiring.length,
                  label: 'expiring soon',
                  detail: expiring.isEmpty
                      ? 'Nothing expires in the next 3 days'
                      : expiring
                          .take(2)
                          .map((i) => '${i.name} ${Fmt.expiry(i.nextExpiry).toLowerCase()}')
                          .join(' · '),
                  onTap: () => onOpenTab(2),
                  onRetry: inventory.retry,
                ),
              ),
            ],
          ),
          const SectionHeader(title: 'Quick actions'),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _QuickAction(
                icon: Icons.add_rounded,
                label: 'Add to list',
                onTap: () => Navigator.of(context).pushNamed(AppRoutes.shoppingItem),
              ),
              _QuickAction(
                icon: Icons.kitchen_outlined,
                label: 'Add food',
                onTap: () => Navigator.of(context).pushNamed(AppRoutes.inventoryForm),
              ),
              _QuickAction(
                icon: Icons.receipt_long_outlined,
                label: 'Add expense',
                onTap: () => Navigator.of(context).pushNamed(AppRoutes.expenseForm),
              ),
              _QuickAction(
                icon: Icons.auto_awesome_outlined,
                label: 'Recipe ideas',
                onTap: () => Navigator.of(context).pushNamed(AppRoutes.recipeIdeas),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BalanceHero extends StatelessWidget {
  final _CardState state;
  final double balance;
  final String currency;
  final int payments;
  final VoidCallback onSettle;
  final VoidCallback onRetry;

  const _BalanceHero({
    required this.state,
    required this.balance,
    required this.currency,
    required this.payments,
    required this.onSettle,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    String amount;
    String detail;
    if (state == _CardState.loading) {
      amount = '—';
      detail = 'Loading your balance…';
    } else if (state == _CardState.error) {
      amount = '—';
      detail = 'Your balance could not be loaded';
    } else if (balance > 0.009) {
      amount = '+${Fmt.money(balance, currency)}';
      detail =
          "You're owed · $payments suggested payment${payments == 1 ? '' : 's'}";
    } else if (balance < -0.009) {
      amount = Fmt.money(balance, currency);
      detail =
          'You owe · $payments suggested payment${payments == 1 ? '' : 's'}';
    } else {
      amount = Fmt.money(0, currency);
      detail = 'All settled up';
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
          color: AppColors.ink,
          borderRadius: BorderRadius.circular(AppRadius.hero)),
      child: Stack(
        children: [
          Positioned(
            right: -50,
            top: -60,
            child: Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0x1AE6D8BC), width: 22),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Your balance',
                          style: AppTextStyles.caption
                              .copyWith(color: AppColors.whiteMuted)),
                      const SizedBox(height: AppSpacing.xs),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          amount,
                          style: AppTextStyles.amount.copyWith(
                            color: balance < -0.009
                                ? const Color(0xFFF0C4C8)
                                : AppColors.accent,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(detail,
                          style: AppTextStyles.caption
                              .copyWith(color: AppColors.whiteMuted)),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Material(
                  color: AppColors.accent,
                  shape: const StadiumBorder(),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: state == _CardState.error ? onRetry : onSettle,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      child: Text(state == _CardState.error ? 'Try again' : 'Settle up',
                          style: AppTextStyles.label.copyWith(
                              color: AppColors.ink,
                              fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  final _CardState state;
  final VoidCallback onRetry;
  final IconData icon;
  final Color color;
  final Color background;
  final int count;
  final String label;
  final String detail;
  final VoidCallback onTap;

  const _SummaryTile({
    required this.state,
    required this.onRetry,
    required this.icon,
    required this.color,
    required this.background,
    required this.count,
    required this.label,
    required this.detail,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final failed = state == _CardState.error;
    final loading = state == _CardState.loading;
    return Material(
      color: failed ? AppColors.redSoft : background,
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.card),
        onTap: failed ? onRetry : onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12)),
                    child: Icon(failed ? Icons.cloud_off_rounded : icon,
                        size: 18, color: failed ? AppColors.red : color),
                  ),
                  const Spacer(),
                  Icon(failed ? Icons.refresh_rounded : Icons.chevron_right_rounded,
                      color: failed ? AppColors.red : color),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(loading || failed ? '—' : '$count',
                  style: AppTextStyles.title.copyWith(fontSize: 24)),
              Text(label,
                  style: AppTextStyles.label.copyWith(
                      color: AppColors.ink, fontWeight: FontWeight.w700)),
              const SizedBox(height: AppSpacing.xs),
              Text(
                failed
                    ? 'Could not load. Tap to try again.'
                    : loading
                        ? 'Loading…'
                        : detail,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption
                    .copyWith(color: AppColors.ink2, height: 1.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickAction(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: const BoxDecoration(
                  color: AppColors.surface,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                        color: AppColors.shadow,
                        blurRadius: 18,
                        offset: Offset(0, 8),
                        spreadRadius: -10),
                  ],
                ),
                child: Icon(icon, color: AppColors.ink, size: 22),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(
                    color: AppColors.ink2,
                    fontWeight: FontWeight.w600,
                    fontSize: 11.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
