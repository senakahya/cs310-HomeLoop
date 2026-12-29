import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../data/formatters.dart';
import '../../models/expense.dart';
import '../../providers/expense_provider.dart';
import '../../providers/household_provider.dart';
import '../../services/expense_draft_store.dart';
import '../../services/expense_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/bottom_actions.dart';
import '../../widgets/headers.dart';
import '../../widgets/inputs.dart';
import '../../widgets/member_avatar.dart';
import 'expense_helpers.dart';

/// S16 · Add / edit a shared expense. It is always split equally.
class ExpenseFormScreen extends StatefulWidget {
  /// null = new expense, otherwise edit this expense.
  final String? expenseId;
  const ExpenseFormScreen({super.key, this.expenseId});

  @override
  State<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends State<ExpenseFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _title = TextEditingController();
  late String _paidById;
  DateTime _date = Fmt.today();
  Expense? _editing;
  bool _saving = false;

  /// An unfinished new expense is kept on the device (see ExpenseDraftStore),
  /// per user and household. Not used when editing an existing expense.
  static const _drafts = ExpenseDraftStore();
  String? _draftUser;
  String? _draftHome;

  @override
  void initState() {
    super.initState();
    // The signed-in user pays by default.
    _paidById = context.read<HouseholdProvider>().userId ?? '';
    final id = widget.expenseId;
    if (id != null) {
      // Editing: start from the expense loaded from Firestore.
      _editing = context.read<ExpenseProvider>().expenseById(id);
      final e = _editing;
      if (e != null) {
        _amount.text = e.amount.toStringAsFixed(2);
        _title.text = e.title;
        _paidById = e.paidById;
        _date = e.date;
      }
    }
    _amount.addListener(() => setState(() {}));

    if (id == null) {
      final homes = context.read<HouseholdProvider>();
      _draftUser = homes.userId;
      _draftHome = homes.householdId;
      _restoreDraft();
      _amount.addListener(_saveDraft);
      _title.addListener(_saveDraft);
    }
  }

  /// Puts back what was typed last time, unless the user already started typing.
  Future<void> _restoreDraft() async {
    final user = _draftUser;
    final home = _draftHome;
    if (user == null || home == null) return;
    final draft = await _drafts.load(user, home);
    if (draft == null || !mounted) return;
    if (_amount.text.isNotEmpty || _title.text.isNotEmpty) return;
    final members = context.read<HouseholdProvider>().members;
    final earliest = Fmt.today().subtract(const Duration(days: 365));
    final date = draft.date;
    setState(() {
      _amount.text = draft.amount;
      _title.text = draft.title;
      if (members.any((m) => m.id == draft.paidById)) _paidById = draft.paidById!;
      if (date != null && !date.isBefore(earliest) && !date.isAfter(Fmt.today())) {
        _date = date;
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Your unsaved expense was restored'),
      behavior: SnackBarBehavior.floating,
    ));
  }

  void _saveDraft() {
    final user = _draftUser;
    final home = _draftHome;
    if (user == null || home == null) return;
    unawaited(_drafts.save(
      user,
      home,
      ExpenseDraft(
        amount: _amount.text,
        title: _title.text,
        paidById: _paidById,
        date: _date,
      ),
    ));
  }

  @override
  void dispose() {
    _amount.dispose();
    _title.dispose();
    super.dispose();
  }

  double get _amountValue => double.tryParse(_amount.text.replaceAll(',', '.')) ?? 0;

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: Fmt.today().subtract(const Duration(days: 365)),
      lastDate: Fmt.today(),
    );
    if (picked != null) {
      setState(() => _date = picked);
      _saveDraft();
    }
  }

  /// Validates the form, then creates or updates the expense in Firestore
  /// through ExpenseProvider. The list (S15) and Balances (S18) update by
  /// themselves when Firestore sends the new data.
  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    final provider = context.read<ExpenseProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final title = _title.text.trim();
    final editing = _editing;

    setState(() => _saving = true);
    try {
      final SaveResult result;
      if (editing != null) {
        result = await provider.updateExpense(Expense(
          id: editing.id,
          title: title,
          amount: _amountValue,
          paidById: _paidById,
          date: _date,
          category: editing.category,
          addedById: editing.addedById,
          participantIds: editing.participantIds,
        ));
      } else {
        result = await provider.addExpense(
          title: title,
          amount: _amountValue,
          paidById: _paidById,
          date: _date,
        );
      }
      messenger.showSnackBar(SnackBar(
        content: Text(saveMessage(
            result, editing == null ? 'Expense saved' : 'Expense updated')),
        behavior: SnackBarBehavior.floating,
      ));
      if (editing == null && _draftUser != null && _draftHome != null) {
        unawaited(_drafts.clear(_draftUser!, _draftHome!)); // saved: no draft
      }
      navigator.pop();
    } on ExpenseRepositoryException catch (e) {
      // Stay on the form so nothing typed is lost; explain what went wrong.
      messenger.showSnackBar(SnackBar(
        content: Text(e.message),
        behavior: SnackBarBehavior.floating,
      ));
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final homes = context.watch<HouseholdProvider>();
    final members = homes.members;
    final expenses = context.watch<ExpenseProvider>();
    final editing = _editing;
    // Who shares this expense: everyone for a new one; for an edited one,
    // the members saved with it (old expenses keep their split).
    final splitMembers = editing == null
        ? members
        : [for (final id in expenses.participantsOf(editing)) homes.memberById(id)];
    final splitAll = splitMembers.length == members.length &&
        members.every((m) => splitMembers.any((p) => p.id == m.id));
    final share = expenses.shareOfAmount(_amountValue, expense: editing);
    // Who can be the payer: any member for a new expense; for an edited one
    // only the people who share it (Firestore rejects any other payer).
    // Someone who joined later is not offered. The saved payer always stays
    // in the list, even if they have left the household since.
    final payerOptions = editing == null
        ? members
        : [
            for (final p in splitMembers)
              if (p.id == _paidById || members.any((m) => m.id == p.id)) p,
          ];
    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
            children: [
              ScreenHeader(
                title: _editing == null ? 'Add expense' : 'Edit expense',
                leadingIcon: Icons.close_rounded,
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Amount',
                controller: _amount,
                hint: '0.00',
                prefixText: '${homes.currency} ',
                icon: Icons.payments_outlined,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                validator: (v) {
                  final value = double.tryParse((v ?? '').replaceAll(',', '.'));
                  if (value == null) return 'Enter the amount';
                  if (value <= 0) return 'Amount must be more than 0';
                  if (value > 1000000) return 'Amount is too large';
                  return null;
                },
              ),
              AppTextField(
                label: 'Description',
                controller: _title,
                hint: 'e.g. Water delivery',
                icon: Icons.receipt_long_outlined,
                validator: (v) {
                  final value = v?.trim() ?? '';
                  if (value.isEmpty) return 'Add a short description';
                  if (value.length > 40) return 'Use 40 characters or fewer';
                  return null;
                },
              ),
              PickerField(label: 'Date', value: Fmt.friendlyDay(_date), onTap: _pickDate),
              const FieldLabel('Paid by'),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final m in payerOptions)
                    PillChip(
                      label: m.id == homes.userId ? 'You' : m.name,
                      selected: m.id == _paidById,
                      leading: MemberAvatar(member: m, size: 24),
                      onTap: () {
                        setState(() => _paidById = m.id);
                        _saveDraft();
                      },
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Split equally', style: AppTextStyles.bodyStrong),
                              Text(
                                splitAll
                                    ? 'Between all ${splitMembers.length} members'
                                    : 'Between ${splitMembers.length} members',
                                style: AppTextStyles.caption,
                              ),
                            ],
                          ),
                        ),
                        Text(Fmt.money(share, homes.currency), style: AppTextStyles.number.copyWith(fontSize: 17)),
                        const Text(' each', style: AppTextStyles.caption),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AvatarStack(members: splitMembers),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              const Padding(
                padding: EdgeInsets.only(left: AppSpacing.xs, bottom: AppSpacing.xl),
                child: Text('Uneven splits are an optional extension (not in the core scope).',
                    style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: BottomActions(
        children: [
          Expanded(
            child: AppButton(
              label: 'Cancel',
              style: AppButtonStyle.secondary,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: AppButton(
              label: _saving ? 'Saving…' : 'Save',
              onPressed: _saving ? null : _save,
            ),
          ),
        ],
      ),
    );
  }
}
