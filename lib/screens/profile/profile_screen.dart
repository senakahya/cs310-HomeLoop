import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/member.dart';
import '../../models/user_profile.dart';
import '../../providers/household_provider.dart';
import '../../providers/profile_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/household_session.dart';
import '../../services/user_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/feedback_widgets.dart';
import '../../widgets/headers.dart';
import '../../widgets/member_avatar.dart';

/// Account details, profile editing and sign out, separate from household
/// management (S07).
///
/// The name and avatar colour come from users/{uid} through ProfileProvider.
/// Saving writes them back to Firestore (and to the user's member records in
/// every household), so the new name appears on every screen right away.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Nullable lookups: widget tests that only check navigation may build
    // this screen without these providers.
    final profiles = context.watch<ProfileProvider?>();
    final household = context.watch<HouseholdProvider?>()?.household;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
          children: [
            const ScreenHeader(title: 'Profile'),
            const SizedBox(height: AppSpacing.sm),
            if (profiles != null) _ProfileSection(profiles: profiles),
            const SectionHeader(title: 'Your household'),
            AppCard(
              onTap: () => Navigator.of(context).pushNamed(
                household == null
                    ? AppRoutes.chooseHousehold
                    : AppRoutes.household,
              ),
              child: Row(
                children: [
                  const Icon(Icons.home_outlined, color: AppColors.primary),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(household?.name ?? 'Set up your home',
                            style: AppTextStyles.bodyStrong),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          household == null
                              ? 'Create a household or join with a code.'
                              : 'View members and household settings.',
                          style: AppTextStyles.caption,
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded,
                      color: AppColors.muted),
                ],
              ),
            ),
            const SectionHeader(title: 'Account'),
            const Text(
              'Signing out keeps your household membership and shared data. '
              'Log in again to return to your household.',
              style: AppTextStyles.bodyMuted,
            ),
            const SizedBox(height: AppSpacing.lg),
            AppButton(
              label: 'Sign out',
              icon: Icons.logout_rounded,
              style: AppButtonStyle.secondary,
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
            ),
            const SizedBox(height: AppSpacing.xxl),
          ],
        ),
      ),
    );
  }
}

/// Profile card and edit form, with loading and error states.
class _ProfileSection extends StatelessWidget {
  final ProfileProvider profiles;
  const _ProfileSection({required this.profiles});

  @override
  Widget build(BuildContext context) {
    final profile = profiles.profile;

    if (profiles.isLoading) {
      return const AppCard(
        child: SizedBox(
          height: 56,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (profile == null) {
      return Column(
        children: [
          InfoNote(
            tone: NoteTone.error,
            title: 'Profile not available',
            text: profiles.error ?? 'Your profile could not be loaded.',
          ),
          const SizedBox(height: AppSpacing.md),
          AppButton(
            label: 'Try again',
            icon: Icons.refresh_rounded,
            style: AppButtonStyle.secondary,
            onPressed: profiles.retry,
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Row(
            children: [
              MemberAvatar(member: profile.toMember(), size: 56),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(profile.name, style: AppTextStyles.title),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      profile.email.isEmpty ? 'Your account' : profile.email,
                      style: AppTextStyles.caption,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SectionHeader(title: 'Edit profile'),
        // Keyed by the saved values so the form resets when they change.
        _EditProfileForm(
          key: ValueKey('${profile.id}:${profile.name}:${profile.colorHex}'),
          profile: profile,
        ),
      ],
    );
  }
}

/// Name field and avatar colour picker. Text and the selected colour are
/// local to this form (setState); the saved profile lives in ProfileProvider.
class _EditProfileForm extends StatefulWidget {
  final UserProfile profile;
  const _EditProfileForm({super.key, required this.profile});

  @override
  State<_EditProfileForm> createState() => _EditProfileFormState();
}

class _EditProfileFormState extends State<_EditProfileForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name =
      TextEditingController(text: widget.profile.name);
  late String _colorHex = widget.profile.colorHex.toUpperCase();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _hasChanges =>
      _name.text.trim() != widget.profile.name ||
      _colorHex != widget.profile.colorHex.toUpperCase();

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final messenger = ScaffoldMessenger.of(context);
    final ok = await context
        .read<ProfileProvider>()
        .save(name: _name.text, colorHex: _colorHex);
    messenger.showSnackBar(SnackBar(
      content: Text(ok
          ? 'Profile saved.'
          : 'Could not save your profile. Please try again.'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final isSaving = context.watch<ProfileProvider>().isSaving;
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppTextField(
            label: 'Name',
            controller: _name,
            hint: 'Your name',
            icon: Icons.person_outline_rounded,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
            validator: (v) {
              final name = v?.trim() ?? '';
              if (name.isEmpty) return 'Name is required';
              if (name.length > 120) return 'Use at most 120 characters';
              return null;
            },
          ),
          const Text('Avatar colour', style: AppTextStyles.label),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            children: [
              for (final hex in UserRepository.avatarColors)
                _ColorDot(
                  hex: hex,
                  selected: hex == _colorHex,
                  onTap: () => setState(() => _colorHex = hex),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          AppButton(
            label: isSaving ? 'Saving…' : 'Save changes',
            onPressed: isSaving || !_hasChanges ? null : _save,
          ),
        ],
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  final String hex;
  final bool selected;
  final VoidCallback onTap;
  const _ColorDot(
      {required this.hex, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = Member(id: '', name: '', colorHex: hex).color;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Colour $hex',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? AppColors.ink : Colors.transparent,
              width: 3,
            ),
          ),
          child: selected
              ? const Icon(Icons.check_rounded, color: Colors.white, size: 20)
              : null,
        ),
      ),
    );
  }
}
