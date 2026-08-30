import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/api_endpoints.dart';
import '../debug/agent_startup_log.dart';
import '../network/api_client.dart';
import '../../models/ads_config.dart';

/// Loads AdMob IDs from Laravel `GET /v1/ads-config`, caches them, and falls
/// back to built-in Palm TV unit IDs if the API is unreachable.
class AdsService {
  AdsService._();
  static final AdsService instance = AdsService._();

  static const _cacheKey = 'ads_config_v1';

  AdsConfig _config = AdsConfig.fallback();
  bool _initialized = false;
  InterstitialAd? _interstitial;
  AppOpenAd? _appOpen;
  RewardedAd? _rewarded;
  bool _isShowingAppOpen = false;
  DateTime? _lastAppOpenShownAt;
  DateTime? _lastInterstitialShownAt;
  final _rng = Random();

  static const _appOpenCooldown = Duration(minutes: 4);

  AdsConfig get config => _config;

  /// Set by [subscriptionProvider] when entitlement changes. Premium ad-free
  /// subscribers skip interstitial / app-open / banner monetization.
  bool adFreeUnlocked = false;

  bool get isSupported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  bool get bannerEnabled =>
      isSupported &&
      !adFreeUnlocked &&
      _config.bannerEnabled &&
      _config.bannerId.isNotEmpty;

  Future<void> initialize({ApiClient? apiClient}) async {
    if (_initialized || !isSupported) return;

    // Android-only AdMob account for now (iOS units empty in DB).
    if (!Platform.isAndroid) {
      _initialized = true;
      return;
    }

    final cacheSw = Stopwatch()..start();
    await _loadCachedConfig();
    // #region agent log
    agentStartupLog(
      location: 'ads_service.dart:initialize',
      message: 'cache loaded',
      hypothesisId: 'A',
      data: {'cacheMs': cacheSw.elapsedMilliseconds},
    );
    // #endregion

    final mobileAdsSw = Stopwatch()..start();
    await MobileAds.instance.initialize();
    // #region agent log
    agentStartupLog(
      location: 'ads_service.dart:initialize',
      message: 'MobileAds.initialize completed',
      hypothesisId: 'A',
      data: {'mobileAdsInitMs': mobileAdsSw.elapsedMilliseconds},
    );
    // #endregion
    _initialized = true;

    // Refresh from API in background; keep showing with fallback/cache.
    unawaited(_fetchAndCacheConfig(apiClient ?? ApiClient.instance));

    // #region agent log
    agentStartupLog(
      location: 'ads_service.dart:initialize',
      message: 'starting ad preloads (interstitial/appOpen/rewarded)',
      hypothesisId: 'E',
      data: {
        'interstitialEnabled': _config.interstitialEnabled,
        'appOpenEnabled': _config.appOpenEnabled,
        'rewardedEnabled': _config.rewardedEnabled,
      },
    );
    // #endregion
    preloadInterstitial();
    preloadAppOpen();
    preloadRewarded();
  }

  Future<void> refreshConfig({ApiClient? apiClient}) async {
    await _fetchAndCacheConfig(apiClient ?? ApiClient.instance);
  }

  Future<void> _loadCachedConfig() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null || raw.isEmpty) return;
      final map = jsonDecode(raw);
      if (map is Map<String, dynamic>) {
        _config = AdsConfig.fromJson(map);
      } else if (map is Map) {
        _config = AdsConfig.fromJson(Map<String, dynamic>.from(map));
      }
    } catch (e) {
      debugPrint('Ads cache load failed: $e');
    }
  }

  Future<void> _fetchAndCacheConfig(ApiClient client) async {
    try {
      final Response response = await client.dio.get(ApiEndpoints.adsConfig);
      final body = response.data;
      if (body is! Map) return;

      final data = body['data'];
      if (data is! Map) return;

      final platformKey = Platform.isIOS ? 'ios' : 'android';
      final platform = data[platformKey];
      if (platform is! Map) return;

      final next = AdsConfig.fromJson(Map<String, dynamic>.from(platform));
      _config = next;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, jsonEncode(next.toJson()));

      // Reload ads with possibly updated unit IDs.
      if (_initialized) {
        preloadInterstitial();
        preloadAppOpen();
        preloadRewarded();
      }
    } catch (e) {
      debugPrint('Ads config fetch failed (using fallback/cache): $e');
    }
  }

  // ── Interstitial ──────────────────────────────────────────────────────────

  void preloadInterstitial() {
    if (!_initialized || !isSupported) return;
    if (!_config.interstitialEnabled || _config.interstitialId.isEmpty) return;

    InterstitialAd.load(
      adUnitId: _config.interstitialId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitial?.dispose();
          _interstitial = ad;
        },
        onAdFailedToLoad: (error) {
          debugPrint('Interstitial failed to load: $error');
          _interstitial = null;
        },
      ),
    );
  }

  /// Shows interstitial if enabled/loaded/cooldown/probability allow, then [onDone].
  Future<void> showInterstitial({VoidCallback? onDone}) async {
    void finish() => onDone?.call();

    if (adFreeUnlocked) {
      finish();
      return;
    }

    if (!_initialized ||
        !isSupported ||
        !_config.interstitialEnabled ||
        _config.interstitialId.isEmpty) {
      finish();
      return;
    }

    final cooldown =
        Duration(seconds: _config.interstitialIntervalSeconds.clamp(0, 3600));
    final last = _lastInterstitialShownAt;
    if (last != null && DateTime.now().difference(last) < cooldown) {
      finish();
      return;
    }

    final chance = _config.interstitialProbability.clamp(0, 100);
    if (chance < 100 && _rng.nextInt(100) >= chance) {
      finish();
      return;
    }

    final ad = _interstitial;
    if (ad == null) {
      preloadInterstitial();
      finish();
      return;
    }

    _interstitial = null;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        preloadInterstitial();
        finish();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint('Interstitial failed to show: $error');
        ad.dispose();
        preloadInterstitial();
        finish();
      },
    );

    _lastInterstitialShownAt = DateTime.now();
    await ad.show();
  }

  // ── App open ──────────────────────────────────────────────────────────────

  void preloadAppOpen() {
    if (!_initialized || !isSupported) return;
    if (!_config.appOpenEnabled || _config.appOpenId.isEmpty) return;

    AppOpenAd.load(
      adUnitId: _config.appOpenId,
      request: const AdRequest(),
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) {
          _appOpen?.dispose();
          _appOpen = ad;
        },
        onAdFailedToLoad: (error) {
          debugPrint('App open failed to load: $error');
          _appOpen = null;
        },
      ),
    );
  }

  Future<void> showAppOpenIfAvailable() async {
    if (adFreeUnlocked) return;

    if (!_initialized ||
        !isSupported ||
        _isShowingAppOpen ||
        !_config.appOpenEnabled ||
        _config.appOpenId.isEmpty) {
      return;
    }

    final last = _lastAppOpenShownAt;
    if (last != null && DateTime.now().difference(last) < _appOpenCooldown) {
      return;
    }

    final ad = _appOpen;
    if (ad == null) {
      preloadAppOpen();
      return;
    }

    _appOpen = null;
    _isShowingAppOpen = true;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _isShowingAppOpen = false;
        preloadAppOpen();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint('App open failed to show: $error');
        ad.dispose();
        _isShowingAppOpen = false;
        preloadAppOpen();
      },
    );

    _lastAppOpenShownAt = DateTime.now();
    await ad.show();
  }

  // ── Rewarded ──────────────────────────────────────────────────────────────

  void preloadRewarded() {
    if (!_initialized || !isSupported) return;
    if (!_config.rewardedEnabled || _config.rewardedId.isEmpty) return;

    RewardedAd.load(
      adUnitId: _config.rewardedId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _rewarded?.dispose();
          _rewarded = ad;
        },
        onAdFailedToLoad: (error) {
          debugPrint('Rewarded failed to load: $error');
          _rewarded = null;
        },
      ),
    );
  }

  Future<void> showRewarded({
    required void Function(RewardItem reward) onReward,
    VoidCallback? onDone,
  }) async {
    void finish() => onDone?.call();

    if (!_initialized ||
        !isSupported ||
        !_config.rewardedEnabled ||
        _config.rewardedId.isEmpty) {
      finish();
      return;
    }

    final ad = _rewarded;
    if (ad == null) {
      preloadRewarded();
      finish();
      return;
    }

    _rewarded = null;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        preloadRewarded();
        finish();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint('Rewarded failed to show: $error');
        ad.dispose();
        preloadRewarded();
        finish();
      },
    );

    await ad.show(onUserEarnedReward: (_, reward) => onReward(reward));
  }

  void dispose() {
    _interstitial?.dispose();
    _appOpen?.dispose();
    _rewarded?.dispose();
    _interstitial = null;
    _appOpen = null;
    _rewarded = null;
  }
}

void unawaited(Future<void> future) {
  future.catchError((Object e, StackTrace st) {
    debugPrint('AdsService unawaited error: $e\n$st');
  });
}
