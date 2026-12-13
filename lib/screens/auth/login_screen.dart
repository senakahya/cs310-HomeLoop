import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../routes/app_routes.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/feedback_widgets.dart';
import 'auth_validators.dart';

/// S01 · Login with Firebase Auth (email and password).
///
/// The screen only calls AuthProvider.signIn. When the login succeeds, the
/// app's start-up gate sees the signed-in user and shows the household or
/// Home screen, so this screen does not navigate by itself. A failed login
/// shows the message from AuthService in an error banner (S01·a).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  /// Message of the last failed login, shown in the error banner.
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    final auth = context.read<AuthProvider>();
    final ok = await auth.signIn(email: _email.text, password: _password.text);
    if (!mounted || ok) return;
    setState(() => _error = auth.errorMessage); // S01·a
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.watch<AuthProvider>().isLoading;
    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
            children: [
              const SizedBox(height: AppSpacing.xxxl),
              const _Logo(),
              const SizedBox(height: 36),
              const Text('Welcome back', style: AppTextStyles.display),
              const SizedBox(height: AppSpacing.sm),
              const Text(
                'Log in to see your shared list, kitchen and expenses.',
                style: AppTextStyles.bodyMuted,
              ),
              const SizedBox(height: AppSpacing.xxl),
              if (_error != null) ...[
                InfoNote(
                  tone: NoteTone.error,
                  title: 'Could not log in',
                  text: _error!,
                ),
                const SizedBox(height: AppSpacing.lg),
              ],
              AppTextField(
                label: 'Email',
                controller: _email,
                hint: 'name@example.com',
                icon: Icons.mail_outline_rounded,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                validator: AuthValidators.email,
              ),
              AppTextField(
                label: 'Password',
                controller: _password,
                hint: 'Your password',
                icon: Icons.lock_outline_rounded,
                isPassword: true,
                textInputAction: TextInputAction.done,
                validator: (v) => (v == null || v.isEmpty) ? 'Enter your password' : null,
              ),
              const SizedBox(height: AppSpacing.sm),
              AppButton(
                label: isLoading ? 'Logging in…' : 'Log in',
                onPressed: isLoading ? null : _login,
              ),
              const SizedBox(height: 56),
              Center(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text("Don't have an account? ", style: AppTextStyles.bodyMuted),
                    GestureDetector(
                      onTap: () {
                        setState(() => _error = null);
                        Navigator.of(context).pushNamed(AppRoutes.signup);
                      },
                      child: Text(
                        'Sign up',
                        style: AppTextStyles.bodyStrong.copyWith(color: AppColors.primary),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xxl),
            ],
          ),
        ),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(14)),
          child: const Icon(Icons.home_rounded, color: AppColors.lime),
        ),
        const SizedBox(width: AppSpacing.md),
        Text('HomeLoop', style: AppTextStyles.title.copyWith(fontSize: 20)),
      ],
    );
  }
}
