import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'app_button.dart';

/// Loading state of a screen that reads data from Firestore.
class LoadingState extends StatelessWidget {
  final String message;
  const LoadingState({super.key, this.message = 'Loading…'});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 64),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 32,
            height: 32,
            child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.primary),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(message, style: AppTextStyles.bodyMuted, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

/// Error state with a "Try again" button, shown when loading fails.
class ErrorState extends StatelessWidget {
  final String title;
  final String message;
  final VoidCallback? onRetry;

  const ErrorState({
    super.key,
    this.title = 'Something went wrong',
    required this.message,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(color: AppColors.redSoft, borderRadius: BorderRadius.circular(32)),
            child: const Icon(Icons.cloud_off_rounded, size: 42, color: AppColors.red),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(title, style: AppTextStyles.title.copyWith(fontSize: 20), textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.sm),
          Text(message, style: AppTextStyles.bodyMuted, textAlign: TextAlign.center),
          if (onRetry != null) ...[
            const SizedBox(height: AppSpacing.xl),
            AppButton(
              label: 'Try again',
              icon: Icons.refresh_rounded,
              style: AppButtonStyle.secondary,
              expand: false,
              onPressed: onRetry,
            ),
          ],
        ],
      ),
    );
  }
}

/// Shown when the user has no household yet, so there is no list to load.
class NoHouseholdState extends StatelessWidget {
  const NoHouseholdState({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 64, horizontal: AppSpacing.lg),
      child: Text(
        'Create or join a household to see this list.',
        style: AppTextStyles.bodyMuted,
        textAlign: TextAlign.center,
      ),
    );
  }
}

/// Shows a short SnackBar with the error after a failed save or delete.
void showErrorSnackBar(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: AppColors.redText,
    ));
}
