/// Disk cache + proxy tuning for clips/reels playback.
class ClipsCacheConfig {
  const ClipsCacheConfig._();

  /// ~20–30 short clips at ~3–5 MB each.
  static const int defaultMaxDiskBytes = 150 * 1024 * 1024;

  /// Minimum cached lead-in before we count a disk-cache hit.
  static const int minLeadInBytes = 128 * 1024;

  /// MP4 faststart moov detection window.
  static const int moovScanBytes = 256 * 1024;

  static const String proxyHost = '127.0.0.1';
  static const String cacheDirName = 'clips_disk_cache';
}
