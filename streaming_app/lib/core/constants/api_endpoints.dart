class ApiEndpoints {
  // Base URL configuration for the Live Server
  static const String liveDomain = 'https://admin.spynigerianews.com';

  static String get baseUrl => '$liveDomain/api/';
  static String get webBaseUrl => '$liveDomain/api/';

  static String get serverUrl => '$liveDomain/';

  static String? buildImageUrl(String? path) {
    if (path == null || path.isEmpty) return null;

    final String normalized = _normalizeThumbnailUrl(path);

    if (normalized.startsWith('http://') ||
        normalized.startsWith('https://')) {
      return normalized;
    }
    if (normalized.startsWith('file://')) return normalized;

    // Remove leading slash if present
    String cleanPath =
        normalized.startsWith('/') ? normalized.substring(1) : normalized;

    // If it's a raw filename or doesn't include storage, assume it's in Laravel's storage folder
    if (!cleanPath.startsWith('storage/')) {
      cleanPath = 'storage/$cleanPath';
    }

    return '$serverUrl$cleanPath';
  }

  /// Fixes known-broken poster URLs returned by the API (dead TMDB paths,
  /// Google sample images on the blocked `commondatastorage` host).
  static String _normalizeThumbnailUrl(String path) {
    const brokenInterstellar =
        'image.tmdb.org/t/p/w500/gEU2QniE6E77NI6lCU6MvrIdlsR.jpg';
    const fixedInterstellar =
        'https://image.tmdb.org/t/p/w500/yQvGrMoipbRoddT0ZR8tPoR7NfX.jpg';

    if (path.contains(brokenInterstellar)) {
      return fixedInterstellar;
    }

    // Same files; `commondatastorage.googleapis.com` now returns 403.
    // NOTE: `storage.cloud.google.com` is the Cloud Console UI (requires Google
    // login) and returns an HTML page, not image bytes — never use it as a
    // direct image URL. `storage.googleapis.com` is the correct public REST
    // endpoint for public GCS objects.
    return path
        .replaceFirst(
          'http://commondatastorage.googleapis.com/',
          'https://storage.googleapis.com/',
        )
        .replaceFirst(
          'https://commondatastorage.googleapis.com/',
          'https://storage.googleapis.com/',
        )
        .replaceFirst(
          'https://storage.cloud.google.com/',
          'https://storage.googleapis.com/',
        );
  }

  /// Resolves relative video/stream paths the same way as images,
  /// and rewrites blocked Google sample MP4 hosts to working sources.
  static String buildMediaUrl(String? path) {
    if (path == null || path.isEmpty) return '';
    if (path.startsWith('file://')) return path;
    return buildImageUrl(_normalizePlayableUrl(path)) ?? '';
  }

  static bool isHlsUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('.m3u8') ||
        lower.contains('m3u8') ||
        lower.contains('application/vnd.apple.mpegurl');
  }

  /// True for single-file progressive media (not adaptive playlists).
  static bool isProgressiveMediaUrl(String url) {
    if (url.isEmpty || isHlsUrl(url)) return false;
    final path = url.toLowerCase().split('?').first;
    return path.endsWith('.mp4') ||
        path.endsWith('.mkv') ||
        path.endsWith('.webm') ||
        path.endsWith('.mov') ||
        path.endsWith('.m4v') ||
        path.endsWith('.avi') ||
        path.endsWith('.ts');
  }

  /// Turns relative/storage paths into absolute http(s) URLs. Keeps file:// as-is.
  static String? absolutizeMediaUrl(String? path) {
    if (path == null || path.isEmpty) return null;
    if (path.startsWith('file://')) return path;
    if (path.startsWith('http://') || path.startsWith('https://')) return path;

    String cleanPath = path.startsWith('/') ? path.substring(1) : path;
    if (!cleanPath.startsWith('storage/')) {
      cleanPath = 'storage/$cleanPath';
    }
    return '$serverUrl$cleanPath';
  }

  /// Real offline source for the title — never substitutes a demo file.
  ///
  /// Prefers a progressive MP4/MKV among [playUrl] + [alternateUrls], otherwise
  /// returns the best HLS (or any http) URL so the client can package segments.
  static String? resolveOfflineDownloadUrl(
    String playUrl, {
    List<String> alternateUrls = const [],
  }) {
    final candidates = <String>[
      if (playUrl.isNotEmpty) playUrl,
      ...alternateUrls.where((u) => u.isNotEmpty),
    ];

    final absolute = <String>[];
    for (final raw in candidates) {
      final abs = absolutizeMediaUrl(raw);
      if (abs != null && abs.isNotEmpty) absolute.add(abs);
    }
    if (absolute.isEmpty) return null;

    // 1) Prefer progressive single-file media (true offline file).
    for (final url in absolute) {
      if (isProgressiveMediaUrl(url)) return url;
    }

    // 2) Prefer HLS so we can download the real adaptive pack offline.
    for (final url in absolute) {
      if (isHlsUrl(url)) return url;
    }

    // 3) Any absolute URL (server may omit extension).
    return absolute.first;
  }

  /// Prefer adaptive HLS over huge progressive downloads (those stutter).
  static String _normalizePlayableUrl(String path) {
    const hlsFeature = 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8';
    const hlsAlt = 'https://test-streams.mux.dev/test_001/stream.m3u8';

    if (path.contains('download.blender.org/') ||
        path.contains('ftp.nluug.nl/') ||
        path.contains('archive.org/download/') ||
        path.contains('Sintel.2010.1080p.mkv') ||
        path.contains('tears_of_steel') ||
        path.contains('media.w3.org/2010/05/bunny/movie.mp4') ||
        path.contains('media.w3.org/2010/05/bunny/trailer.mp4')) {
      return hlsFeature;
    }

    const sampleMap = <String, String>{
      'Sintel.mp4': hlsFeature,
      'BigBuckBunny.mp4': hlsFeature,
      'TearsOfSteel.mp4': hlsAlt,
      'ElephantsDream.mp4': hlsAlt,
      'ForBiggerBlazes.mp4':
          'https://samplelib.com/lib/preview/mp4/sample-10s.mp4',
      'ForBiggerEscapes.mp4':
          'https://samplelib.com/lib/preview/mp4/sample-15s.mp4',
      'ForBiggerFun.mp4':
          'https://samplelib.com/lib/preview/mp4/sample-20s.mp4',
      'ForBiggerJoyrides.mp4':
          'https://samplelib.com/lib/preview/mp4/sample-15s.mp4',
      'ForBiggerMeltdowns.mp4':
          'https://samplelib.com/lib/preview/mp4/sample-10s.mp4',
      'SubaruOutbackOnStreetAndDirt.mp4':
          'https://samplelib.com/lib/preview/mp4/sample-30s.mp4',
    };

    if (path.contains('gtv-videos-bucket/sample/')) {
      for (final entry in sampleMap.entries) {
        if (path.endsWith(entry.key) || path.contains('/${entry.key}')) {
          return entry.value;
        }
      }
      // Host blocked on many networks — try public GCS endpoint for raw MP4.
      return path
          .replaceFirst(
            'https://commondatastorage.googleapis.com/',
            'https://storage.googleapis.com/',
          )
          .replaceFirst(
            'http://commondatastorage.googleapis.com/',
            'https://storage.googleapis.com/',
          );
    }

    return path
        .replaceFirst(
          'https://commondatastorage.googleapis.com/',
          'https://storage.googleapis.com/',
        );
  }

  // API Endpoints
  static const String homeMedia = 'v1/media/home';
  static const String clipsMedia = 'v1/media/clips';
  static const String banners = 'v1/banners';
  static const String adsConfig = 'v1/ads-config';
  // Clips screen — maps to movie-type categories in DB (e.g. "Trending Movies")
  static const String clipsCategory = 'v1/categories/clips';
  static const String search = 'v1/search';
  static const String watchHistory = 'v1/watch-history';
  static const String favorites = 'v1/favorites';
  static const String user = 'v1/user';
  static const String iapPlans = 'v1/iap/plans';
  static const String iapStatus = 'v1/iap/status';
  static const String iapVerify = 'v1/iap/verify';
  static const String iapRestore = 'v1/iap/restore';

  // Live TV (Laravel LiveChannelApiController)
  static const String liveHome = 'v1/live/home';
  static const String liveChannels = 'v1/live/channels';
  /// Dio encodes the path; keep the raw slug (spaces included). Do not
  /// pre-encode or `%20` becomes `%2520` and Laravel 404s.
  static String liveChannelDetail(String slug) => 'v1/live/channels/$slug';
  static String liveChannelEpg(String slug) => 'v1/live/channels/$slug/epg';
}
