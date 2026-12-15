import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../data/formatters.dart';
import '../../providers/expense_provider.dart';
import '../../providers/household_provider.dart';
import '../../providers/shopping_provider.dart';
import '../../services/expense_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/bottom_actions.dart';
import '../../widgets/feedback_widgets.dart';
import '../../widgets/headers.dart';
import '../../widgets/inputs.dart';
import '../../widgets/member_avatar.dart';
import '../expenses/expense_helpers.dart';

/// S10 · Confirm purchase – records WHO bought the selected items and WHEN.
/// Optionally the amount paid is added to Expenses at the same time.
///
/// Both happen in one Firestore transaction (ExpenseRepository.confirmPurchase):
/// either the items are marked AND the expense is created, or nothing is saved.
/// The transaction also stops the same items from being bought twice.
class ConfirmPurchaseScreen extends StatefulWidget {
  final List<String> itemIds;

  const ConfirmPurchaseScreen({super.key, required this.itemIds});

  @override
  State<ConfirmPurchaseScreen> createState() => _ConfirmPurchaseScreenState();
}

class _ConfirmPurchaseScreenState extends State<ConfirmPurchaseScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  late String _buyerId;
  DateTime _date = Fmt.today();
  bool _addExpense = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // The signed-in user is the buyer by default.
    _buyerId = context.read<HouseholdProvider>().userId ?? '';
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: Fmt.today().subtract(const Duration(days: 30)),
      lastDate: Fmt.today(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  /// A short expense title from the item names, e.g. "Shopping: Milk, Eggs".
  String _expenseTitle(List<String> names) {
    final title = 'Shopping: ${names.join(', ')}';
    return title.length <= 40 ? title : '${title.substring(0, 39)}…';
  }

  Future<void> _confirm(List<String> names) async {
    if (_saving || !_formKey.currentState!.validate()) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    try {
      await context.read<ExpenseProvider>().confirmPurchase(
            itemIds: widget.itemIds,
            buyerId: _buyerId,
            date: _date,
            amount: _addExpense
                ? double.parse(_amount.text.replaceAll(',', '.'))
                : null,
            title: _expenseTitle(names),
          );
      if (_addExpense) {
        messenger.showSnackBar(const SnackBar(
          content: Text('Expense added to Expenses'),
          behavior: SnackBarBehavior.floating,
        ));
      }
      // S08 shows "… marked as purchased" when it gets `true` back.
      navigator.pop(true);
    } on ExpenseRepositoryException catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text(e.message),
        behavior: SnackBarBehavior.floating,
      ));
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shopping = context.watch<ShoppingProvider>();
    final homes = context.watch<HouseholdProvider>();
    // Only items that are still on the list and not bought yet.
    final items = shopping.shoppingItems
        .where((i) => widget.itemIds.contains(i.id) && !i.isPurchased)
        .toList();

    return Scaffold(
      body: SafeArea(
        child: shopping.isLoading
            ? const Center(child: CircularProgressIndicator())
            : Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
                  children: [
                    const ScreenHeader(title: 'Confirm purchase'),
                    SectionHeader(title: '${items.length} item${items.length == 1 ? '' : 's'}'),
                    if (items.isEmpty)
                      const InfoNote(
                        tone: NoteTone.warning,
                        text: 'These items were already bought or removed from the list.',
                      )
                    else
                      AppCard(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.xs),
                        child: Column(
                          children: [
                            for (int i = 0; i < items.length; i++) ...[
                              if (i > 0) const RowDivider(),
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                child: Row(
                                  children: [
                                    const Icon(Icons.check_circle_rounded, color: AppColors.primary, size: 24),
                                    const SizedBox(width: AppSpacing.md),
                                    Expanded(
                                      child: Text(items[i].name,
                                          maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyles.bodyStrong),
                                    ),
                                    Text('${Fmt.qty(items[i].quantity)} ${items[i].unit}', style: AppTextStyles.label),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    const SectionHeader(title: 'Who bought these?'),
                    Wrap(
                      spacing: AppSpacing.lg,
                      runSpacing: AppSpacing.md,
                      children: [
                        for (final m in homes.members)
                          GestureDetector(
                            onTap: () => setState(() => _buyerId = m.id),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                MemberAvatar(member: m, size: 46, selected: m.id == _buyerId),
                                const SizedBox(height: 6),
                                Text(
                                  m.id == homes.userId ? 'You' : m.name,
                                  style: AppTextStyles.caption.copyWith(
                                    color: m.id == _buyerId ? AppColors.ink : AppColors.muted,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    PickerField(label: 'Date', value: Fmt.friendlyDay(_date), onTap: _pickDate),
                    // Optional: log the cost as a shared expense in the same step.
                    AppCard(
                      child: Row(
                        children: [
                          const Icon(Icons.receipt_long_outlined, color: AppColors.indigo),
                          const SizedBox(width: AppSpacing.md),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Add as expense', style: AppTextStyles.bodyStrong),
                                Text('Split equally between all members', style: AppTextStyles.caption),
                              ],
                            ),
                          ),
                          Switch(
                            value: _addExpense,
                            onChanged: _saving ? null : (v) => setState(() => _addExpense = v),
                          ),
                        ],
                      ),
                    ),
                    if (_addExpense) ...[
                      const SizedBox(height: AppSpacing.md),
                      AppTextField(
                        label: 'Amount paid',
                        controller: _amount,
                        hint: '0.00',
                        prefixText: '${homes.currency} ',
                        icon: Icons.payments_outlined,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                        validator: (v) {
                          if (!_addExpense) return null;
                          final value = double.tryParse((v ?? '').replaceAll(',', '.'));
                          if (value == null) return 'Enter the amount';
                          if (value <= 0) return 'Amount must be more than 0';
                          if (value > 1000000) return 'Amount is too large';
                          return null;
                        },
                      ),
                    ] else
                      const Padding(
                        padding: EdgeInsets.only(top: AppSpacing.md),
                        child: InfoNote(
                          tone: NoteTone.info,
                          text: 'Turn on "Add as expense" to log the cost in Expenses too. Inventory is updated separately.',
                        ),
                      ),
                    const SizedBox(height: AppSpacing.xl),
                  ],
                ),
              ),
      ),
      bottomNavigationBar: BottomActions(
        children: [
          Expanded(
            child: AppButton(
              label: _saving ? 'Saving…' : 'Mark as purchased',
              icon: Icons.check_rounded,
              onPressed: items.isEmpty || _saving
                  ? null
                  : () => _confirm([for (final i in items) i.name]),
            ),
          ),
        ],
      ),
    );
  }
}
