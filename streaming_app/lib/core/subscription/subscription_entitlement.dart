import 'package:shared_preferences/shared_preferences.dart';

/// Local entitlement snapshot used to lock/unlock features without hitting
/// Google on every app open (server remains source of truth on refresh).
class SubscriptionEntitlement {
  const SubscriptionEntitlement({
    required this.isPremium,
    this.tier,
    this.planName,
    this.expiresAt,
    this.adFree = false,
    this.maxQuality = '480p',
    this.downloadsEnabled = false,
    this.concurrentScreens = 1,
  });

  final bool isPremium;
  final String? tier;
  final String? planName;
  final DateTime? expiresAt;
  final bool adFree;
  final String maxQuality;
  final bool downloadsEnabled;
  final int concurrentScreens;

  static const free = SubscriptionEntitlement(isPremium: false);

  bool get isActive {
    if (!isPremium) return false;
    if (expiresAt == null) return true;
    return expiresAt!.isAfter(DateTime.now());
  }

  /// Max allowed playback height from entitlement (ignores user preference).
  int get maxHeightCap {
    switch (maxQuality.toLowerCase()) {
      case '1080p':
      case '1080':
        return 1080;
      case '720p':
      case '720':
        return 720;
      case '480p':
      case '480':
        return 480;
      default:
        return isActive ? 720 : 480;
    }
  }

  String get badgeLabel {
    if (!isActive) return 'Free';
    final name = planName?.trim();
    if (name != null && name.isNotEmpty) return '$name Member';
    final t = tier?.trim();
    if (t != null && t.isNotEmpty) {
      return '${t[0].toUpperCase()}${t.substring(1)} Member';
    }
    return 'Subscriber';
  }

  factory SubscriptionEntitlement.fromJson(Map<String, dynamic>? json) {
    if (json == null) return free;
    final expiresRaw = json['subscription_expires_at']?.toString();
    return SubscriptionEntitlement(
      isPremium: json['is_premium'] == true,
      tier: json['subscription_tier']?.toString(),
      planName: json['subscription_plan']?.toString(),
      expiresAt: expiresRaw == null || expiresRaw.isEmpty
          ? null
          : DateTime.tryParse(expiresRaw)?.toLocal(),
      adFree: json['ad_free'] == true,
      maxQuality: (json['max_quality'] ?? '480p').toString(),
      downloadsEnabled: json['downloads_enabled'] == true,
      concurrentScreens: (json['concurrent_screens'] as num?)?.toInt() ?? 1,
    );
  }

  Map<String, dynamic> toJson() => {
        'is_premium': isPremium,
        'subscription_tier': tier,
        'subscription_plan': planName,
        'subscription_expires_at': expiresAt?.toUtc().toIso8601String(),
        'ad_free': adFree,
        'max_quality': maxQuality,
        'downloads_enabled': downloadsEnabled,
        'concurrent_screens': concurrentScreens,
      };

  static const _prefsKey = 'subscription_entitlement_v1';

  static Future<SubscriptionEntitlement> loadCached() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return free;
    try {
      // Lightweight parse without dart:convert dependency on nested maps —
      // stored as pipe-delimited for simplicity + robustness.
      final parts = raw.split('|');
      if (parts.length < 7) return free;
      return SubscriptionEntitlement(
        isPremium: parts[0] == '1',
        tier: parts[1].isEmpty ? null : parts[1],
        planName: parts[2].isEmpty ? null : parts[2],
        expiresAt: parts[3].isEmpty ? null : DateTime.tryParse(parts[3]),
        adFree: parts[4] == '1',
        maxQuality: parts[5].isEmpty ? '480p' : parts[5],
        downloadsEnabled: parts[6] == '1',
        concurrentScreens: int.tryParse(parts.length > 7 ? parts[7] : '1') ?? 1,
      );
    } catch (_) {
      return free;
    }
  }

  Future<void> saveCached() async {
    final prefs = await SharedPreferences.getInstance();
    final packed = [
      isPremium ? '1' : '0',
      tier ?? '',
      planName ?? '',
      expiresAt?.toUtc().toIso8601String() ?? '',
      adFree ? '1' : '0',
      maxQuality,
      downloadsEnabled ? '1' : '0',
      concurrentScreens.toString(),
    ].join('|');
    await prefs.setString(_prefsKey, packed);
  }

  static Future<void> clearCached() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
  }
}
