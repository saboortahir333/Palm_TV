import 'dart:io';

import '../core/ads/ad_ids.dart';

/// Platform AdMob config from `GET /api/v1/ads-config`.
class AdsConfig {
  final String admobAppId;
  final String appOpenId;
  final String bannerId;
  final String interstitialId;
  final String rewardedId;
  final bool appOpenEnabled;
  final bool bannerEnabled;
  final bool interstitialEnabled;
  final bool rewardedEnabled;
  final int interstitialProbability;
  final int interstitialIntervalSeconds;

  const AdsConfig({
    required this.admobAppId,
    required this.appOpenId,
    required this.bannerId,
    required this.interstitialId,
    required this.rewardedId,
    required this.appOpenEnabled,
    required this.bannerEnabled,
    required this.interstitialEnabled,
    required this.rewardedEnabled,
    required this.interstitialProbability,
    required this.interstitialIntervalSeconds,
  });

  /// Built-in Palm TV Android IDs when API/cache unavailable.
  factory AdsConfig.fallback() {
    final isAndroid = Platform.isAndroid;
    return AdsConfig(
      admobAppId: isAndroid ? AdIds.androidAppId : '',
      appOpenId: isAndroid ? AdIds.appOpen : '',
      bannerId: isAndroid ? AdIds.banner : '',
      interstitialId: isAndroid ? AdIds.interstitial : '',
      rewardedId: isAndroid ? AdIds.rewarded : '',
      appOpenEnabled: isAndroid,
      bannerEnabled: isAndroid,
      interstitialEnabled: isAndroid,
      rewardedEnabled: isAndroid,
      interstitialProbability: 100,
      interstitialIntervalSeconds: 45,
    );
  }

  factory AdsConfig.fromJson(Map<String, dynamic> json) {
    final fallback = AdsConfig.fallback();
    String pick(String key, String fallbackValue) {
      final v = json[key];
      if (v is String && v.trim().isNotEmpty) return v.trim();
      return fallbackValue;
    }

    bool flag(String key, bool fallbackValue) {
      final v = json[key];
      if (v is bool) return v;
      if (v is num) return v != 0;
      if (v is String) {
        final lower = v.toLowerCase();
        if (lower == '1' || lower == 'true') return true;
        if (lower == '0' || lower == 'false') return false;
      }
      return fallbackValue;
    }

    int number(String key, int fallbackValue) {
      final v = json[key];
      if (v is int) return v;
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? fallbackValue;
      return fallbackValue;
    }

    return AdsConfig(
      admobAppId: pick('admob_app_id', fallback.admobAppId),
      appOpenId: pick('app_open_id', fallback.appOpenId),
      bannerId: pick('banner_id', fallback.bannerId),
      interstitialId: pick('interstitial_id', fallback.interstitialId),
      rewardedId: pick('rewarded_id', fallback.rewardedId),
      appOpenEnabled: flag('app_open_enabled', fallback.appOpenEnabled),
      bannerEnabled: flag('banner_enabled', fallback.bannerEnabled),
      interstitialEnabled:
          flag('interstitial_enabled', fallback.interstitialEnabled),
      rewardedEnabled: flag('rewarded_enabled', fallback.rewardedEnabled),
      interstitialProbability:
          number('interstitial_probability', fallback.interstitialProbability)
              .clamp(0, 100),
      interstitialIntervalSeconds: number(
        'interstitial_interval',
        fallback.interstitialIntervalSeconds,
      ).clamp(0, 3600),
    );
  }

  Map<String, dynamic> toJson() => {
        'admob_app_id': admobAppId,
        'app_open_id': appOpenId,
        'banner_id': bannerId,
        'interstitial_id': interstitialId,
        'rewarded_id': rewardedId,
        'app_open_enabled': appOpenEnabled,
        'banner_enabled': bannerEnabled,
        'interstitial_enabled': interstitialEnabled,
        'rewarded_enabled': rewardedEnabled,
        'interstitial_probability': interstitialProbability,
        'interstitial_interval': interstitialIntervalSeconds,
      };
}
