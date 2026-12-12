import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/household_provider.dart';
import '../../services/household_repository.dart';
import '../../routes/app_routes.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/bottom_actions.dart';
import '../../widgets/feedback_widgets.dart';
import '../../widgets/headers.dart';

/// S05: paste the complete, case-sensitive invitation token.
class JoinHouseholdScreen extends StatefulWidget {
  const JoinHouseholdScreen({super.key});
  @override
  State<JoinHouseholdScreen> createState() => _JoinHouseholdScreenState();
}

class _JoinHouseholdScreenState extends State<JoinHouseholdScreen> {
  final _controller = TextEditingController();
  String? _error;
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final homes = context.read<HouseholdProvider>();
    if (homes.isBusy) return;
    final ok = await homes.joinHousehold(_controller.text);
    if (!mounted) return;
    if (!ok) {
      setState(() => _error = homes.actionError);
      return;
    }
    Navigator.of(context)
        .pushNamedAndRemoveUntil(AppRoutes.main, (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    final homes = context.watch<HouseholdProvider>();
    final valid = HouseholdRepository.validInviteCode(_controller.text.trim());
    return Scaffold(
      body: SafeArea(
          child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
        children: [
          const ScreenHeader(),
          const SizedBox(height: AppSpacing.sm),
          const Text('Join a household', style: AppTextStyles.display),
          const SizedBox(height: AppSpacing.sm),
          const Text(
              'Paste the full invite code shared by the household owner.',
              style: AppTextStyles.bodyMuted),
          const SizedBox(height: AppSpacing.xxl),
          TextField(
              controller: _controller,
              autofocus: true,
              enabled: !homes.isBusy,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.none,
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() => _error = null),
              onSubmitted: (_) {
                if (HouseholdRepository.validInviteCode(
                        _controller.text.trim()) &&
                    !homes.isBusy) {
                  _join();
                }
              },
              decoration: const InputDecoration(
                  labelText: 'Invite code', hintText: 'Paste invite code')),
          const SizedBox(height: AppSpacing.md),
          if (_error != null)
            InfoNote(text: _error!, tone: NoteTone.error)
          else
            const Text(
                'Codes are case-sensitive and expire. Ask the owner for a fresh code if yours no longer works.',
                style: AppTextStyles.caption),
        ],
      )),
      bottomNavigationBar: BottomActions(children: [
        Expanded(
            child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppButton(
                label: homes.isBusy ? 'Joining…' : 'Join household',
                onPressed: valid && !homes.isBusy ? _join : null),
            const SizedBox(height: AppSpacing.xs),
            AppButton(
                label: 'Cancel',
                style: AppButtonStyle.text,
                onPressed:
                    homes.isBusy ? null : () => Navigator.of(context).pop()),
          ],
        ))
      ]),
    );
  }
}
