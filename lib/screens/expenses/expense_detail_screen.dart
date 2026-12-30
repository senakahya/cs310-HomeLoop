import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/formatters.dart';
import '../../models/expense.dart';
import '../../providers/expense_provider.dart';
import '../../providers/household_provider.dart';
import '../../services/expense_repository.dart';
import '../../routes/app_routes.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/bottom_actions.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/feedback_widgets.dart';
import '../../widgets/headers.dart';
import '../../widgets/member_avatar.dart';
import '../../widgets/status_badge.dart';
import 'expense_helpers.dart';

/// S17 · Expense detail – who paid and each member's equal share.
class ExpenseDetailScreen extends StatefulWidget {
  final String expenseId;
  const ExpenseDetailScreen({super.key, required this.expenseId});

  @override
  State<ExpenseDetailScreen> createState() => _ExpenseDetailScreenState();
}

class _ExpenseDetailScreenState extends State<ExpenseDetailScreen> {
  /// True while a delete is being confirmed or saved: a second quick tap on
  /// Delete is ignored, so the expense is not deleted (and the screen not
  /// closed) twice.
  bool _deleting = false;

  Future<void> _delete(BuildContext context, Expense expense) async {
    if (_deleting) return;
    _deleting = true;
    try {
      await _confirmAndDelete(context, expense);
    } finally {
      if (mounted) _deleting = false;
    }
  }

  Future<void> _confirmAndDelete(BuildContext context, Expense expense) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Delete this expense?',
      message: '${expense.title} will be removed and everyone\'s balances will be recalculated.',
      confirmLabel: 'Delete',
      danger: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!ok || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      // DELETE in Firestore; the list and balances update by themselves.
      final result =
          await context.read<ExpenseProvider>().deleteExpense(expense);
      messenger.showSnackBar(SnackBar(
        content: Text(saveMessage(result, 'Expense deleted')),
        behavior: SnackBarBehavior.floating,
      ));
      navigator.pop();
    } on ExpenseRepositoryException catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text(e.message),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ExpenseProvider>();
    final homes = context.watch<HouseholdProvider>();
    return Builder(
      builder: (context) {
        if (provider.isLoading) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final expense = provider.expenseById(widget.expenseId);
        if (expense == null) {
          // Someone (maybe on another phone) deleted it while it was open:
          // say so and offer a way back instead of a dead end.
          return Scaffold(
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
                children: [
                  const ScreenHeader(title: 'Expense'),
                  EmptyState(
                    icon: Icons.receipt_long_outlined,
                    color: AppColors.indigo,
                    background: AppColors.indigoSoft,
                    title: 'This expense was deleted',
                    message: 'It is no longer in your household. Balances are already updated.',
                    buttonLabel: 'Back to expenses',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
          );
        }
        final share = provider.shareOf(expense);
        final payer = homes.memberById(expense.paidById);
        // Everyone who shares this expense (saved when it was created).
        final people = [
          for (final id in expense.participantIds.isEmpty
              ? [for (final m in homes.members) m.id]
              : expense.participantIds)
            homes.memberById(id),
        ];
        return Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
              children: [
                ScreenHeader(
                  title: 'Expense',
                  actions: [
                    CircleIconButton(
                      icon: Icons.edit_outlined,
                      tooltip: 'Edit',
                      onTap: () => Navigator.of(context).pushNamed(AppRoutes.expenseForm, arguments: expense.id),
                    ),
                    CircleIconButton(
                      icon: Icons.delete_outline_rounded,
                      iconColor: AppColors.red,
                      tooltip: 'Delete',
                      onTap: () => _delete(context, expense),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Center(
                  child: IconTile(
                    icon: expense.category.icon,
                    size: 54,
                    background: AppColors.indigoSoft,
                    foreground: AppColors.indigo,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(expense.title, textAlign: TextAlign.center, style: AppTextStyles.bodyStrong.copyWith(fontSize: 16)),
                Text(Fmt.money(expense.amount, homes.currency),
                    textAlign: TextAlign.center, style: AppTextStyles.amount.copyWith(fontSize: 34)),
                Text(
                  '${Fmt.dayYear(expense.date)} · added by ${homes.memberById(expense.addedById).name}',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.caption,
                ),
                const SizedBox(height: AppSpacing.xl),
                AppCard(
                  child: Row(
                    children: [
                      MemberAvatar(member: payer, size: 38),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Paid by', style: AppTextStyles.caption),
                            Text(
                              payer.id == homes.userId ? '${payer.name} (you)' : payer.name,
                              style: AppTextStyles.bodyStrong,
                            ),
                          ],
                        ),
                      ),
                      Text(Fmt.moneyShort(expense.amount, homes.currency), style: AppTextStyles.bodyStrong),
                    ],
                  ),
                ),
                SectionHeader(
                  title: 'Split equally · ${people.length} × ${Fmt.moneyShort(share, homes.currency)}',
                ),
                AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.xs),
                  child: Column(
                    children: [
                      for (int i = 0; i < people.length; i++) ...[
                        if (i > 0) const RowDivider(),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              MemberAvatar(member: people[i], size: 32),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Text(
                                  people[i].id == homes.userId
                                      ? '${people[i].name} (you)'
                                      : people[i].name,
                                  style: AppTextStyles.bodyStrong,
                                ),
                              ),
                              StatusBadge(
                                text: people[i].id == expense.paidById ? 'paid' : 'owes ${payer.name}',
                                tone: people[i].id == expense.paidById ? BadgeTone.success : BadgeTone.warning,
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Text(Fmt.moneyShort(share, homes.currency), style: AppTextStyles.bodyStrong),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
              ],
            ),
          ),
          bottomNavigationBar: BottomActions(
            children: [
              Expanded(
                child: AppButton(
                  label: 'View balances',
                  icon: Icons.balance_rounded,
                  style: AppButtonStyle.secondary,
                  onPressed: () => Navigator.of(context).pushNamed(AppRoutes.balances),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
