class SubscriptionPlan {
  const SubscriptionPlan({
    required this.id,
    required this.name,
    required this.tierKey,
    required this.playProductId,
    required this.description,
    required this.price,
    required this.currency,
    required this.maxQuality,
    required this.adFree,
    required this.concurrentScreens,
    required this.downloadsEnabled,
    required this.features,
    required this.sortOrder,
    this.storePriceLabel,
  });

  final int id;
  final String name;
  final String tierKey;
  final String playProductId;
  final String description;
  final double price;
  final String currency;
  final String maxQuality;
  final bool adFree;
  final int concurrentScreens;
  final bool downloadsEnabled;
  final List<String> features;
  final int sortOrder;

  /// Localized price string from Google Play when available (e.g. "₦4,500.00").
  final String? storePriceLabel;

  bool get isPremiumTier => tierKey == 'premium';
  bool get isRecommended => tierKey == 'premium';

  String get displayPrice {
    if (storePriceLabel != null && storePriceLabel!.isNotEmpty) {
      return storePriceLabel!;
    }
    return '\$${price.toStringAsFixed(2)}/mo';
  }

  SubscriptionPlan copyWithStorePrice(String? label) {
    return SubscriptionPlan(
      id: id,
      name: name,
      tierKey: tierKey,
      playProductId: playProductId,
      description: description,
      price: price,
      currency: currency,
      maxQuality: maxQuality,
      adFree: adFree,
      concurrentScreens: concurrentScreens,
      downloadsEnabled: downloadsEnabled,
      features: features,
      sortOrder: sortOrder,
      storePriceLabel: label ?? storePriceLabel,
    );
  }

  factory SubscriptionPlan.fromJson(Map<String, dynamic> json) {
    final featuresRaw = json['features'];
    final features = featuresRaw is List
        ? featuresRaw.map((e) => e.toString()).toList()
        : <String>[];

    return SubscriptionPlan(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: (json['name'] ?? '').toString(),
      tierKey: (json['tier_key'] ?? '').toString(),
      playProductId: (json['play_product_id'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      price: (json['price'] as num?)?.toDouble() ?? 0,
      currency: (json['currency'] ?? 'USD').toString(),
      maxQuality: (json['max_quality'] ?? '720p').toString(),
      adFree: json['ad_free'] == true,
      concurrentScreens: (json['concurrent_screens'] as num?)?.toInt() ?? 1,
      downloadsEnabled: json['downloads_enabled'] == true,
      features: features,
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
    );
  }

  /// Offline fallback catalog while API / Play Console products are pending.
  static List<SubscriptionPlan> fallbackCatalog() => const [
        SubscriptionPlan(
          id: 1,
          name: 'Basic',
          tierKey: 'basic',
          playProductId: 'palm_tv_monthly_basic',
          description: '720p HD streaming with ads on Live TV',
          price: 2.00,
          currency: 'USD',
          maxQuality: '720p',
          adFree: false,
          concurrentScreens: 1,
          downloadsEnabled: false,
          features: [
            'Video quality up to 720p HD',
            'Full VOD library',
            'Live TV with ads',
            '1 screen at a time',
          ],
          sortOrder: 1,
        ),
        SubscriptionPlan(
          id: 2,
          name: 'Standard',
          tierKey: 'standard',
          playProductId: 'palm_tv_monthly_standard',
          description: '1080p Full HD with ads on Live TV',
          price: 4.00,
          currency: 'USD',
          maxQuality: '1080p',
          adFree: false,
          concurrentScreens: 2,
          downloadsEnabled: false,
          features: [
            'Video quality up to 1080p Full HD',
            'Full VOD library',
            'Live TV with ads',
            '2 screens at a time',
          ],
          sortOrder: 2,
        ),
        SubscriptionPlan(
          id: 3,
          name: 'Premium',
          tierKey: 'premium',
          playProductId: 'palm_tv_monthly_premium',
          description: '1080p Full HD + ad-free Live TV',
          price: 6.00,
          currency: 'USD',
          maxQuality: '1080p',
          adFree: true,
          concurrentScreens: 2,
          downloadsEnabled: true,
          features: [
            'Video quality up to 1080p Full HD',
            'Ad-free Live TV',
            'Full VOD library',
            'Offline downloads',
            '2 screens at a time',
          ],
          sortOrder: 3,
        ),
      ];
}
