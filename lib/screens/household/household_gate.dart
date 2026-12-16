import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/household_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/household_session.dart';
import '../../widgets/app_button.dart';
import '../../widgets/feedback_widgets.dart';
import '../auth/login_screen.dart';
import '../shell/main_shell.dart';
import 'choose_household_screen.dart';

/// Protects household routes and waits for the restored Firebase session's data.
class HouseholdGate extends StatelessWidget {
  final WidgetBuilder? builder;
  final bool root;
  final bool requireHousehold;
  const HouseholdGate(
      {super.key,
      this.builder,
      this.root = false,
      this.requireHousehold = true});
  @override
  Widget build(BuildContext context) {
    final homes = context.watch<HouseholdProvider>();
    if (homes.userId == null) {
      if (root) return const LoginScreen();
      return _Problem(
          title: 'Sign in required',
          message: 'Please sign in to manage your household.',
          onRetry: () => Navigator.of(context)
              .pushNamedAndRemoveUntil(AppRoutes.login, (route) => false),
          label: 'Go to login');
    }
    if (homes.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (homes.error != null) {
      return _Problem(
          title: 'Unable to load households',
          message: homes.error!,
          onRetry: homes.retry);
    }
    if ((root || requireHousehold) && homes.household == null) {
      return const ChooseHouseholdScreen();
    }
    if ((root || requireHousehold) && homes.membersLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if ((root || requireHousehold) && homes.membersError != null) {
      return _Problem(
          title: 'Unable to load members',
          message: homes.membersError!,
          onRetry: homes.retryMembers);
    }
    return root ? const MainShell() : builder!(context);
  }
}

class _Problem extends StatelessWidget {
  final String title;
  final String message;
  final VoidCallback onRetry;
  final String label;
  const _Problem(
      {required this.title,
      required this.message,
      required this.onRetry,
      this.label = 'Retry'});
  @override
  Widget build(BuildContext context) => Scaffold(
          body: SafeArea(
              child: Center(
                  child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          InfoNote(title: title, text: message, tone: NoteTone.error),
          const SizedBox(height: 16),
          AppButton(label: label, onPressed: onRetry),
          TextButton(
              onPressed: () async {
                try {
                  await context.read<HouseholdSession>().signOut();
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content:
                            Text('Could not sign out. Please try again.')));
                  }
                }
              },
              child: const Text('Sign out')),
        ]),
      ))));
}
