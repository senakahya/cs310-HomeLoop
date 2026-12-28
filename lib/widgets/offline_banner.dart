import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

/// Shared banner shown at the top of a list when its data comes from the
/// device's cache instead of the server ("Offline · showing saved data").
///
/// Every screen uses it the same way: its provider exposes `isOffline`
/// (from Firestore's `isFromCache`, see services/cached_list.dart) and the
/// screen adds `OfflineBanner(visible: provider.isOffline)` under its header.
/// When [visible] is false it takes no space.
class OfflineBanner extends StatelessWidget {
  final bool visible;
  final String message;

  const OfflineBanner({
    super.key,
    required this.visible,
    this.message = 'Offline · showing saved data',
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      alignment: Alignment.topCenter,
      child: visible
          ? Semantics(
              liveRegion: true,
              child: Container(
                key: const ValueKey('offline-banner'),
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.amberSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.cloud_off_rounded, size: 18, color: AppColors.amberText),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        message,
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.amberText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : const SizedBox(width: double.infinity),
    );
  }
}

/// Added to a success message when a save was only stored on this device
/// because the app is offline. Firestore sends it when the connection is back.
String withSyncNote(String message, bool synced) =>
    synced ? message : '$message · will sync when online';
