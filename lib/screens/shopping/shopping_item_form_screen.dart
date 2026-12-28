import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../data/formatters.dart';
import '../../models/shopping_item.dart';
import '../../providers/shopping_provider.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/bottom_actions.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/feedback_widgets.dart';
import '../../widgets/headers.dart';
import '../../widgets/inputs.dart';
import '../../widgets/load_states.dart';
import '../../widgets/offline_banner.dart';

/// S09 · Add / edit shopping item.
/// Form with two text fields + inline validation, and a confirmation dialog
/// after a valid submission (Step 2.2 form requirement).
/// Step 3: the form creates or updates the item in Firestore through
/// ShoppingProvider, and "Delete item" deletes it there.
class ShoppingItemFormScreen extends StatefulWidget {
  /// null = add a new item, otherwise edit this item.
  final ShoppingItem? item;

  const ShoppingItemFormScreen({super.key, this.item});

  @override
  State<ShoppingItemFormScreen> createState() => _ShoppingItemFormScreenState();
}

class _ShoppingItemFormScreenState extends State<ShoppingItemFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _quantity;
  late String _unit;
  bool _saving = false;

  bool get _isEdit => widget.item != null;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.item?.name ?? '');
    _quantity = TextEditingController(text: widget.item == null ? '1' : Fmt.qty(widget.item!.quantity));
    _unit = widget.item?.unit ?? 'pcs';
  }

  @override
  void dispose() {
    _name.dispose();
    _quantity.dispose();
    super.dispose();
  }

  String? _validateName(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Enter an item name';
    if (v.length > 40) return 'Use 40 characters or fewer';
    return null;
  }

  String? _validateQuantity(String? value) {
    final v = double.tryParse((value ?? '').replaceAll(',', '.'));
    if (v == null) return 'Enter a number';
    if (v <= 0) return 'Quantity must be more than 0';
    if (v > 999) return 'That is a lot – use 999 or less';
    return null;
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    final shopping = context.read<ShoppingProvider>();
    final name = _name.text.trim();
    final qty = double.parse(_quantity.text.replaceAll(',', '.'));

    setState(() => _saving = true);
    bool synced = true;
    try {
      if (_isEdit) {
        synced = await shopping.updateItem(widget.item!, name, qty, _unit);
      } else {
        synced = await shopping.addItem(name, qty, _unit);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showErrorSnackBar(context, 'Could not save $name. Check your connection and try again.');
      return;
    }
    if (!mounted) return;
    setState(() => _saving = false);
    await showSuccessDialog(
      context,
      title: _isEdit ? 'Item updated' : 'Item added',
      message: '$name (${Fmt.qty(qty)} $_unit) is on the shared list. Everyone in the household can see it.',
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(withSyncNote(_isEdit ? '$name updated' : '$name added to the list', synced))),
    );
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Delete ${widget.item!.name}?',
      message: 'The item will be removed from everyone\'s shopping list.',
      confirmLabel: 'Delete',
      danger: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!ok || !mounted) return;
    final name = widget.item!.name;
    try {
      await context.read<ShoppingProvider>().removeItem(widget.item!);
    } catch (e) {
      if (mounted) showErrorSnackBar(context, 'Could not delete $name. Try again.');
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$name deleted')));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
            children: [
              ScreenHeader(title: _isEdit ? 'Edit item' : 'Add item', leadingIcon: Icons.close_rounded),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Item name',
                controller: _name,
                hint: 'e.g. Olive oil',
                icon: Icons.inventory_2_outlined,
                textInputAction: TextInputAction.next,
                validator: _validateName,
              ),
              AppTextField(
                label: 'Quantity',
                controller: _quantity,
                hint: '1',
                icon: Icons.numbers_rounded,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                validator: _validateQuantity,
              ),
              const FieldLabel('Unit'),
              ChoiceChipsField<String>(
                options: ShoppingItem.units,
                selected: _unit,
                labelOf: (u) => u,
                onChanged: (u) => setState(() => _unit = u),
              ),
              const SizedBox(height: AppSpacing.xl),
              const InfoNote(text: 'Everyone in the household will see this item right away.'),
              if (_isEdit) ...[
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  label: 'Delete item',
                  icon: Icons.delete_outline_rounded,
                  style: AppButtonStyle.dangerSoft,
                  onPressed: _delete,
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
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
          Expanded(child: AppButton(label: _saving ? 'Saving…' : 'Save', onPressed: _saving ? null : _save)),
        ],
      ),
    );
  }
}
