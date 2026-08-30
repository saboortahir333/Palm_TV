import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import '../subscription/subscription_product_ids.dart';

/// Thin wrapper around the official `in_app_purchase` plugin.
///
/// Owns the Play Billing connection + purchase stream. Does **not** grant
/// entitlement — that happens only after [SubscriptionRepository.verifyPurchase].
class IapService {
  IapService();

  final InAppPurchase _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _subscription;

  bool _available = false;
  bool get isAvailable => _available;

  final Map<String, ProductDetails> _productsById = {};
  Map<String, ProductDetails> get productsById =>
      Map.unmodifiable(_productsById);

  Future<bool> initialize({
    required void Function(List<PurchaseDetails> purchases) onPurchases,
  }) async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) {
      _available = false;
      return false;
    }

    _available = await _iap.isAvailable();
    if (!_available) return false;

    await _subscription?.cancel();
    _subscription = _iap.purchaseStream.listen(
      onPurchases,
      onError: (Object error, StackTrace st) {
        debugPrint('IapService purchaseStream error: $error');
      },
    );

    return true;
  }

  Future<List<ProductDetails>> queryProducts({
    Set<String> productIds = SubscriptionProductIds.all,
  }) async {
    if (!_available) return const [];

    final response = await _iap.queryProductDetails(productIds);
    if (response.error != null) {
      debugPrint('IapService queryProductDetails: ${response.error}');
    }

    _productsById
      ..clear()
      ..addEntries(response.productDetails.map((p) => MapEntry(p.id, p)));

    return response.productDetails;
  }

  /// Launch the store purchase UI for [productId].
  /// Returns false if billing is unavailable or the product is missing.
  Future<bool> buy(String productId, {PurchaseDetails? oldPurchase}) async {
    if (!_available) return false;

    final product = _productsById[productId];
    if (product == null) {
      debugPrint('IapService.buy: product not found locally: $productId');
      return false;
    }

    PurchaseParam param;
    if (Platform.isAndroid) {
      final oldGoogle =
          oldPurchase is GooglePlayPurchaseDetails ? oldPurchase : null;
      param = GooglePlayPurchaseParam(
        productDetails: product,
        changeSubscriptionParam: oldGoogle != null
            ? ChangeSubscriptionParam(
                oldPurchaseDetails: oldGoogle,
                replacementMode: ReplacementMode.withTimeProration,
              )
            : null,
      );
    } else {
      param = PurchaseParam(productDetails: product);
    }

    // Subscriptions use buyNonConsumable in the official plugin.
    return _iap.buyNonConsumable(purchaseParam: param);
  }

  Future<void> restorePurchases() => _iap.restorePurchases();

  /// Finishes the local Play Billing transaction queue only.
  ///
  /// Google Play acknowledgment happens **server-side** in Laravel
  /// (`purchases.subscriptions:acknowledge`). Do not rely on the client
  /// for acknowledgment — that causes 3-day auto-refunds in production.
  Future<void> finishLocalPurchase(PurchaseDetails purchase) async {
    if (purchase.pendingCompletePurchase) {
      await _iap.completePurchase(purchase);
    }
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
  }
}
