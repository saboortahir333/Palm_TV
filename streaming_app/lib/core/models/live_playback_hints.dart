/// Server-provided tuning for live HLS playback (slow-network friendly).
class LivePlaybackHints {
  final int bufferSecs;
  final int stallRecoverySecs;
  final int recoveryCooldownSecs;
  final Map<int, int> recoveryFloorsByTarget;

  const LivePlaybackHints({
    this.bufferSecs = 14,
    this.stallRecoverySecs = 22,
    this.recoveryCooldownSecs = 8,
    this.recoveryFloorsByTarget = const {
      1080: 480,
      720: 360,
      480: 240,
      360: 240,
    },
  });

  int recoveryFloorForTarget(int targetHeight) {
    if (recoveryFloorsByTarget.containsKey(targetHeight)) {
      return recoveryFloorsByTarget[targetHeight]!;
    }
    const ladder = [1080, 720, 480, 360, 240, 140];
    for (final rung in ladder) {
      if (targetHeight >= rung && recoveryFloorsByTarget.containsKey(rung)) {
        return recoveryFloorsByTarget[rung]!;
      }
    }
    return 240;
  }

  factory LivePlaybackHints.fromJson(Map<String, dynamic>? json) {
    if (json == null || json.isEmpty) return const LivePlaybackHints();

    final rawFloors = json['recovery_floors'];
    final floors = <int, int>{};
    if (rawFloors is Map) {
      rawFloors.forEach((key, value) {
        final target = int.tryParse(key.toString());
        final floor = int.tryParse(value.toString());
        if (target != null && floor != null) {
          floors[target] = floor;
        }
      });
    }

    return LivePlaybackHints(
      bufferSecs: _int(json['buffer_secs'], 14),
      stallRecoverySecs: _int(json['stall_recovery_secs'], 22),
      recoveryCooldownSecs: _int(json['recovery_cooldown_secs'], 8),
      recoveryFloorsByTarget:
          floors.isEmpty ? const LivePlaybackHints().recoveryFloorsByTarget : floors,
    );
  }

  static int _int(dynamic raw, int fallback) {
    if (raw is int) return raw;
    return int.tryParse(raw?.toString() ?? '') ?? fallback;
  }
}
