import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/household_session.dart';
import 'app_button.dart';
import 'dialogs.dart';

/// Signs the user out. If changes made offline were not sent yet, it asks
/// first, because logout deletes the data saved on this device.
class SignOutButton extends StatefulWidget {
  final AppButtonStyle style;
  const SignOutButton({super.key, this.style = AppButtonStyle.secondary});

  @override
  State<SignOutButton> createState() => _SignOutButtonState();
}

class _SignOutButtonState extends State<SignOutButton> {
  bool _busy = false;

  Future<void> _signOut() async {
    if (_busy) return;
    setState(() => _busy = true);
    final session = context.read<HouseholdSession>();
    try {
      if (await session.hasUnsentChanges()) {
        if (!mounted) return;
        final confirmed = await showConfirmDialog(
          context,
          title: 'Sign out without syncing?',
          message: 'Some changes are not synced yet. If you sign out now, '
              'they will be lost. Connect to the internet to keep them.',
          confirmLabel: 'Sign out',
          danger: true,
          icon: Icons.cloud_off_rounded,
        );
        if (!confirmed) return;
      }
      await session.signOut();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not sign out. Please try again.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppButton(
        label: _busy ? 'Signing out…' : 'Sign out',
        icon: Icons.logout_rounded,
        style: widget.style,
        onPressed: _busy ? null : _signOut,
      );
}
