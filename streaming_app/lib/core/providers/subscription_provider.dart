import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../ads/ads_service.dart';
import '../providers/auth_provider.dart';
import '../services/iap_service.dart';
import '../services/subscription_repository.dart';
import '../subscription/subscription_entitlement.dart';
import '../subscription/subscription_plan.dart';
import '../subscription/subscription_product_ids.dart';

final iapServiceProvider = Provider<IapService>((ref) {
  final service = IapService();
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});

final subscriptionRepositoryProvider = Provider<SubscriptionRepository>((ref) {
  return SubscriptionRepository(ref.watch(apiClientProvider));
});

class SubscriptionState {
  const SubscriptionState({
    this.initialized = false,
    this.billingAvailable = false,
    this.loading = false,
    this.purchasing = false,
    this.plans = const [],
    this.entitlement = SubscriptionEntitlement.free,
    this.error,
    this.statusMessage,
  });

  final bool initialized;
  final bool billingAvailable;
  final bool loading;
  final bool purchasing;
  final List<SubscriptionPlan> plans;
  final SubscriptionEntitlement entitlement;
  final String? error;
  final String? statusMessage;

  bool get isSubscribed => entitlement.isActive;
  bool get adFree => entitlement.isActive && entitlement.adFree;
  int get maxHeightCap => entitlement.maxHeightCap;

  SubscriptionState copyWith({
    bool? initialized,
    bool? billingAvailable,
    bool? loading,
    bool? purchasing,
    List<SubscriptionPlan>? plans,
    SubscriptionEntitlement? entitlement,
    Object? error = _unset,
    Object? statusMessage = _unset,
  }) {
    return SubscriptionState(
      initialized: initialized ?? this.initialized,
      billingAvailable: billingAvailable ?? this.billingAvailable,
      loading: loading ?? this.loading,
      purchasing: purchasing ?? this.purchasing,
      plans: plans ?? this.plans,
      entitlement: entitlement ?? this.entitlement,
      error: identical(error, _unset) ? this.error : error as String?,
      statusMessage: identical(statusMessage, _unset)
          ? this.statusMessage
          : statusMessage as String?,
    );
  }
}

const Object _unset = Object();

class SubscriptionNotifier extends StateNotifier<SubscriptionState> {
  SubscriptionNotifier(this._ref) : super(const SubscriptionState()) {
    _ref.listen<AuthState>(authProvider, (previous, next) {
      if (next.isAuthenticated && !(previous?.isAuthenticated ?? false)) {
        unawaited(refreshEntitlement());
      }
      if (!next.isAuthenticated && (previous?.isAuthenticated ?? false)) {
        unawaited(clearLocalOnLogout());
      }
    });
    unawaited(initialize());
  }

  final Ref _ref;
  final Set<String> _processedPurchaseIds = {};
  PurchaseDetails? _activePurchase;

  IapService get _iap => _ref.read(iapServiceProvider);
  SubscriptionRepository get _repo =>
      _ref.read(subscriptionRepositoryProvider);

  Future<void> initialize() async {
    if (state.initialized) return;
    state = state.copyWith(loading: true, error: null);

    final cached = await SubscriptionEntitlement.loadCached();
    AdsService.instance.adFreeUnlocked = cached.isActive && cached.adFree;
    state = state.copyWith(entitlement: cached);

    final available = await _iap.initialize(
      onPurchases: (purchases) => unawaited(_onPurchaseUpdates(purchases)),
    );

    var plans = await _repo.fetchPlans();

    if (available) {
      final storeProducts = await _iap.queryProducts(
        productIds: {
          ...SubscriptionProductIds.all,
          ...plans.map((p) => p.playProductId),
        },
      );
      final priceById = {
        for (final p in storeProducts) p.id: p.price,
      };
      plans = plans
          .map((plan) => plan.copyWithStorePrice(priceById[plan.playProductId]))
          .toList();
    }

    final auth = _ref.read(authProvider);
    if (auth.isAuthenticated) {
      final remote = await _repo.fetchStatus();
      await remote.saveCached();
      AdsService.instance.adFreeUnlocked = remote.isActive && remote.adFree;
      state = state.copyWith(
        initialized: true,
        billingAvailable: available,
        loading: false,
        plans: plans,
        entitlement: remote,
      );
    } else {
      state = state.copyWith(
        initialized: true,
        billingAvailable: available,
        loading: false,
        plans: plans,
      );
    }
  }

  Future<void> refreshEntitlement() async {
    final auth = _ref.read(authProvider);
    if (!auth.isAuthenticated) return;
    final remote = await _repo.fetchStatus();
    await remote.saveCached();
    AdsService.instance.adFreeUnlocked = remote.isActive && remote.adFree;
    state = state.copyWith(entitlement: remote);
  }

  Future<void> buyPlan(SubscriptionPlan plan) async {
    final auth = _ref.read(authProvider);
    if (!auth.isAuthenticated) {
      state = state.copyWith(
        error: 'Please sign in before subscribing.',
      );
      return;
    }

    state = state.copyWith(
      purchasing: true,
      error: null,
      statusMessage: 'Opening Google Play…',
    );

    if (!state.billingAvailable) {
      state = state.copyWith(
        purchasing: false,
        error: 'Google Play billing is not available on this device.',
        statusMessage: null,
      );
      return;
    }

    if (_iap.productsById[plan.playProductId] == null) {
      state = state.copyWith(
        purchasing: false,
        error:
            'This plan is not available in Google Play. '
            'Confirm the subscription products are Active in Play Console.',
        statusMessage: null,
      );
      return;
    }

    final launched = await _iap.buy(
      plan.playProductId,
      oldPurchase: state.entitlement.isActive ? _activePurchase : null,
    );
    if (!launched) {
      state = state.copyWith(
        purchasing: false,
        error: 'Could not start the purchase. Try again.',
        statusMessage: null,
      );
    }
  }

  Future<void> restore() async {
    state = state.copyWith(
      purchasing: true,
      error: null,
      statusMessage: 'Restoring purchases…',
    );
    try {
      if (state.billingAvailable) {
        await _iap.restorePurchases();
      } else {
        await refreshEntitlement();
      }
      state = state.copyWith(
        purchasing: false,
        statusMessage: 'Restore complete.',
      );
    } catch (e) {
      state = state.copyWith(
        purchasing: false,
        error: e.toString(),
        statusMessage: null,
      );
    }
  }

  Future<void> _onPurchaseUpdates(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      if (purchase.status == PurchaseStatus.pending) {
        state = state.copyWith(
          purchasing: true,
          statusMessage: 'Payment pending…',
        );
        continue;
      }

      if (purchase.status == PurchaseStatus.error) {
        state = state.copyWith(
          purchasing: false,
          error: purchase.error?.message ?? 'Purchase failed.',
          statusMessage: null,
        );
        continue;
      }

      if (purchase.status == PurchaseStatus.canceled) {
        state = state.copyWith(
          purchasing: false,
          statusMessage: null,
          error: null,
        );
        continue;
      }

      if (purchase.status == PurchaseStatus.purchased ||
          purchase.status == PurchaseStatus.restored) {
        final dedupeKey =
            '${purchase.purchaseID ?? ''}_${purchase.verificationData.serverVerificationData}';
        if (_processedPurchaseIds.contains(dedupeKey)) continue;
        _processedPurchaseIds.add(dedupeKey);

        try {
          state = state.copyWith(statusMessage: 'Verifying with Palm TV…');
          final entitlement = await _repo.verifyPurchase(
            productId: purchase.productID,
            purchaseToken:
                purchase.verificationData.serverVerificationData,
            orderId: purchase.purchaseID,
          );

          if (entitlement == null || !entitlement.isActive) {
            state = state.copyWith(
              purchasing: false,
              error: 'Purchase could not be verified. Contact support.',
              statusMessage: null,
            );
            continue;
          }

          // Server already verified + acknowledged with Google Play API.
          // This only clears the local billing queue in the Play Billing client.
          await _iap.finishLocalPurchase(purchase);
          _activePurchase = purchase;
          await entitlement.saveCached();
          AdsService.instance.adFreeUnlocked =
              entitlement.isActive && entitlement.adFree;
          state = state.copyWith(
            purchasing: false,
            entitlement: entitlement,
            statusMessage: 'Subscription active.',
            error: null,
          );
          await _ref.read(authProvider.notifier).checkAuthStatus();
        } catch (e) {
          state = state.copyWith(
            purchasing: false,
            error: e.toString(),
            statusMessage: null,
          );
        }
      }
    }
  }

  Future<void> clearLocalOnLogout() async {
    _activePurchase = null;
    await SubscriptionEntitlement.clearCached();
    AdsService.instance.adFreeUnlocked = false;
    state = state.copyWith(entitlement: SubscriptionEntitlement.free);
  }
}

final subscriptionProvider =
    StateNotifierProvider<SubscriptionNotifier, SubscriptionState>((ref) {
  return SubscriptionNotifier(ref);
});
