import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/player_state.dart';
import '../../../models/video_model.dart';

final playerStateProvider =
    StateNotifierProvider<PlayerStateNotifier, PlayerState?>((ref) {
      return PlayerStateNotifier();
    });

class PlayerStateNotifier extends StateNotifier<PlayerState?> {
  PlayerStateNotifier() : super(null);

  void initializePlayer(VideoModel video) {
    final primaryStream = video.streams.isNotEmpty ? video.streams.first : null;
    if (primaryStream != null) {
      state = PlayerState(
        videoUrl: primaryStream.url,
        videoTitle: video.title,
        selectedQuality: primaryStream.resolution,
      );
    }
  }

  void switchQuality(String newQuality) {
    if (state != null) {
      state = state!.copyWith(selectedQuality: newQuality);
    }
  }

  void updatePlaybackPosition(int position) {
    if (state != null) {
      state = state!.copyWith(playbackPosition: position);
    }
  }

  void toggleFullscreen() {
    if (state != null) {
      state = state!.copyWith(isFullscreen: !state!.isFullscreen);
    }
  }

  void togglePiP() {
    if (state != null) {
      state = state!.copyWith(isPiPEnabled: !state!.isPiPEnabled);
    }
  }

  @override
  void dispose() {
    state = null;
    super.dispose();
  }
}
