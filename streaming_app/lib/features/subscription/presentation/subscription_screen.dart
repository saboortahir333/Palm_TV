import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/theme_extension.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/subscription_provider.dart';
import '../../../core/subscription/subscription_plan.dart';
import '../../auth/presentation/login_screen.dart';

/// Netflix-style plan comparison + Google Play purchase entry point.
class SubscriptionScreen extends ConsumerWidget {
  const SubscriptionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(subscriptionProvider);
    final auth = ref.watch(authProvider);

    ref.listen<SubscriptionState>(subscriptionProvider, (prev, next) {
      final msg = next.statusMessage;
      if (msg != null && msg.isNotEmpty && msg != prev?.statusMessage) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
        );
      }
      final err = next.error;
      if (err != null && err.isNotEmpty && err != prev?.error) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(err),
            backgroundColor: AppColors.accentRed,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('Choose your plan'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      extendBodyBehindAppBar: true,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [context.primaryBg, context.secondaryBg],
          ),
        ),
        child: SafeArea(
          child: state.loading && state.plans.isEmpty
              ? const Center(
                  child: CircularProgressIndicator(
                    color: AppColors.primaryAccent,
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    Text(
                      'Palm TV Subscriptions',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: context.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Unlock higher quality, more screens, and ad-free Live TV. '
                      'Cancel anytime from Google Play.',
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.45,
                        color: context.textSecondary,
                      ),
                    ),
                    if (state.entitlement.isActive) ...[
                      const SizedBox(height: 16),
                      _ActiveBanner(state: state),
                    ],
                    const SizedBox(height: 20),
                    ...state.plans.map(
                      (plan) => Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: _PlanCard(
                          plan: plan,
                          selected:
                              state.entitlement.tier == plan.tierKey &&
                                  state.entitlement.isActive,
                          busy: state.purchasing,
                          onSubscribe: () async {
                            if (!auth.isAuthenticated) {
                              await Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const LoginScreen(),
                                ),
                              );
                              return;
                            }
                            await ref
                                .read(subscriptionProvider.notifier)
                                .buyPlan(plan);
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: state.purchasing
                          ? null
                          : () => ref
                              .read(subscriptionProvider.notifier)
                              .restore(),
                      child: Text(
                        'Restore purchases',
                        style: TextStyle(color: context.textSecondary),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Payments are processed by Google Play. Palm TV never '
                      'sees your card details.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        color: context.textTertiary,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _ActiveBanner extends StatelessWidget {
  const _ActiveBanner({required this.state});
  final SubscriptionState state;

  @override
  Widget build(BuildContext context) {
    final exp = state.entitlement.expiresAt;
    final expLabel = exp == null
        ? ''
        : ' · renews/ends ${exp.day}/${exp.month}/${exp.year}';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primaryAccent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.primaryAccent.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.verified_rounded, color: AppColors.primaryAccent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${state.entitlement.badgeLabel}$expLabel',
              style: TextStyle(
                color: context.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.selected,
    required this.busy,
    required this.onSubscribe,
  });

  final SubscriptionPlan plan;
  final bool selected;
  final bool busy;
  final VoidCallback onSubscribe;

  @override
  Widget build(BuildContext context) {
    final accent = plan.isRecommended
        ? AppColors.primaryAccent
        : context.borderDark;

    return Container(
      decoration: BoxDecoration(
        color: context.secondaryBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: selected ? AppColors.primaryAccent : accent,
          width: selected || plan.isRecommended ? 1.6 : 1,
        ),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  plan.name,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: context.textPrimary,
                  ),
                ),
              ),
              if (plan.isRecommended)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.primaryAccent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'BEST VALUE',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            plan.displayPrice,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: AppColors.secondaryAccent,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            plan.description,
            style: TextStyle(fontSize: 13, color: context.textSecondary),
          ),
          const SizedBox(height: 14),
          _FeatureChip(
            icon: Icons.hd_rounded,
            label: 'Up to ${plan.maxQuality}',
          ),
          _FeatureChip(
            icon: plan.adFree
                ? Icons.block_rounded
                : Icons.ads_click_rounded,
            label: plan.adFree ? 'Ad-free Live TV' : 'Live TV with ads',
          ),
          _FeatureChip(
            icon: Icons.devices_rounded,
            label: '${plan.concurrentScreens} screen'
                '${plan.concurrentScreens == 1 ? '' : 's'}',
          ),
          _FeatureChip(
            icon: Icons.download_rounded,
            label: plan.downloadsEnabled
                ? 'Offline downloads'
                : 'No offline downloads',
            muted: !plan.downloadsEnabled,
          ),
          const SizedBox(height: 8),
          ...plan.features.map(
            (f) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: AppColors.secondaryAccent.withValues(alpha: 0.9),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      f,
                      style: TextStyle(
                        fontSize: 13,
                        color: context.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: busy || selected ? null : onSubscribe,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryAccent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                selected
                    ? 'Current plan'
                    : busy
                        ? 'Please wait…'
                        : 'Subscribe',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FeatureChip extends StatelessWidget {
  const _FeatureChip({
    required this.icon,
    required this.label,
    this.muted = false,
  });

  final IconData icon;
  final String label;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(
            icon,
            size: 18,
            color: muted
                ? context.textTertiary
                : AppColors.primaryAccent.withValues(alpha: 0.9),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: muted ? context.textTertiary : context.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
