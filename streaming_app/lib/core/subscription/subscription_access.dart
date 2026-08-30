import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/app_colors.dart';
import '../constants/theme_extension.dart';
import '../models/video_quality_preference.dart';
import '../providers/subscription_provider.dart';
import '../../features/subscription/presentation/subscription_screen.dart';

/// Opens the plan selection screen.
Future<void> openSubscriptionScreen(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => const SubscriptionScreen()),
  );
}

/// True when [quality] exceeds the active plan's max height (explicit picks only).
bool qualityExceedsPlan(VideoQualityPreference quality, int maxHeightCap) {
  if (quality == VideoQualityPreference.auto) return false;
  return quality.targetHeight > maxHeightCap;
}

/// Modern upgrade prompt when a locked quality rung is tapped.
Future<void> showQualityUpgradeDialog(
  BuildContext context, {
  required VideoQualityPreference requestedQuality,
  required String planMaxQuality,
  String? planName,
}) async {
  final tierLabel = planName?.trim().isNotEmpty == true
      ? planName!.trim()
      : 'your current plan';

  final goUpgrade = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) {
      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                const Color(0xFF1E1B4B),
                AppColors.secondaryBg,
                const Color(0xFF0F172A),
              ],
            ),
            border: Border.all(
              color: AppColors.primaryAccent.withValues(alpha: 0.45),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primaryAccent.withValues(alpha: 0.18),
                blurRadius: 32,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [
                      AppColors.primaryAccent,
                      AppColors.secondaryAccent,
                    ],
                  ),
                ),
                child: const Icon(
                  Icons.workspace_premium_rounded,
                  color: Colors.white,
                  size: 34,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Upgrade to unlock ${requestedQuality.label}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '$tierLabel includes up to $planMaxQuality. '
                'Move to Standard or Premium for higher quality streaming.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.72),
                  fontSize: 14,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryAccent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'View upgrade options',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(
                  'Not now',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.65),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  if (goUpgrade == true && context.mounted) {
    await openSubscriptionScreen(context);
  }
}

/// Shows a short paywall sheet then optionally navigates to plans.
Future<void> showPremiumRequiredSheet(
  BuildContext context, {
  String message = 'A Palm TV subscription is required to continue.',
}) async {
  final go = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: const Color(0xFF1E293B),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 16),
            const Icon(Icons.lock_rounded, color: Color(0xFF8B5CF6), size: 36),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 15),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF8B5CF6),
                ),
                child: const Text('View plans'),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Not now', style: TextStyle(color: Colors.white70)),
            ),
          ],
        ),
      );
    },
  );

  if (go == true && context.mounted) {
    await openSubscriptionScreen(context);
  }
}

/// Caps a user-selected height by the active subscription entitlement.
int entitlementCappedHeight(WidgetRef ref, int requestedHeight) {
  final cap = ref.read(subscriptionProvider).maxHeightCap;
  return requestedHeight < cap ? requestedHeight : cap;
}

bool isAdFreeSubscriber(WidgetRef ref) {
  return ref.read(subscriptionProvider).adFree;
}

/// Shared quality row for Profile / Live player pickers.
class SubscriptionQualityTile extends StatelessWidget {
  const SubscriptionQualityTile({
    super.key,
    required this.quality,
    required this.maxHeightCap,
    required this.planMaxQuality,
    required this.planName,
    required this.isSelected,
    required this.onSelectUnlocked,
    required this.onLockedTap,
    this.label,
  });

  final VideoQualityPreference quality;
  final int maxHeightCap;
  final String planMaxQuality;
  final String? planName;
  final bool isSelected;
  final VoidCallback onSelectUnlocked;
  final VoidCallback onLockedTap;
  final String? label;

  bool get locked => qualityExceedsPlan(quality, maxHeightCap);

  @override
  Widget build(BuildContext context) {
    final display = label ?? quality.label;

    return ListTile(
      title: Text(
        display,
        style: TextStyle(
          color: locked ? context.textTertiary : context.textPrimary,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
        ),
      ),
      trailing: locked
          ? Icon(
              Icons.workspace_premium_rounded,
              color: AppColors.secondaryAccent,
              size: 22,
            )
          : (isSelected
              ? Icon(Icons.check_rounded, color: AppColors.primaryAccent)
              : null),
      onTap: locked ? onLockedTap : onSelectUnlocked,
    );
  }
}
