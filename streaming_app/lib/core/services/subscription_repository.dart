import 'package:dio/dio.dart';

import '../network/api_client.dart';
import '../subscription/subscription_entitlement.dart';
import '../subscription/subscription_plan.dart';
import '../subscription/subscription_product_ids.dart';

class SubscriptionRepository {
  SubscriptionRepository(this._client);

  final ApiClient _client;

  Future<List<SubscriptionPlan>> fetchPlans() async {
    try {
      final response = await _client.dio.get('v1/iap/plans');
      final body = response.data;
      if (body is Map && body['success'] == true) {
        final data = body['data'] as Map<String, dynamic>? ?? {};
        final raw = data['plans'];
        final plans = raw is List
            ? raw
                .whereType<Map>()
                .map((e) => SubscriptionPlan.fromJson(
                      Map<String, dynamic>.from(e),
                    ))
                .toList()
            : <SubscriptionPlan>[];
        if (plans.isNotEmpty) return plans;
      }
    } catch (_) {}
    return SubscriptionPlan.fallbackCatalog();
  }

  Future<SubscriptionEntitlement> fetchStatus() async {
    try {
      final response = await _client.dio.get('v1/iap/status');
      final body = response.data;
      if (body is Map && body['success'] == true) {
        final data = body['data'];
        if (data is Map) {
          return SubscriptionEntitlement.fromJson(
            Map<String, dynamic>.from(data),
          );
        }
      }
    } catch (_) {}
    return SubscriptionEntitlement.free;
  }

  Future<SubscriptionEntitlement?> verifyPurchase({
    required String productId,
    required String purchaseToken,
    String? orderId,
    String packageName = SubscriptionProductIds.packageName,
  }) async {
    try {
      final response = await _client.dio.post(
        'v1/iap/verify',
        data: {
          'platform': 'android',
          'product_id': productId,
          'purchase_token': purchaseToken,
          'package_name': packageName,
          if (orderId != null && orderId.isNotEmpty) 'order_id': orderId,
        },
      );
      final body = response.data;
      if (body is Map &&
          (body['verified'] == true || body['success'] == true)) {
        final data = body['data'];
        if (data is Map) {
          return SubscriptionEntitlement.fromJson(
            Map<String, dynamic>.from(data),
          );
        }
      }
    } on DioException catch (e) {
      final data = e.response?.data;
      if (data is Map && data['message'] != null) {
        throw Exception(data['message'].toString());
      }
      rethrow;
    }
    return null;
  }

  Future<SubscriptionEntitlement?> restorePurchase({
    required String productId,
    required String purchaseToken,
    String? orderId,
  }) {
    return verifyPurchase(
      productId: productId,
      purchaseToken: purchaseToken,
      orderId: orderId,
    );
  }
}
