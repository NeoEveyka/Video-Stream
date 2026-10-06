import 'package:flutter/foundation.dart';
import 'app_media_kit_video_player.dart';
import 'pip_service.dart';

/// Central singleton coordinator that enforces single-playback authority
/// across the entire application. When ANY video starts playing (from recommendation,
/// feed, user folder, history, etc.), any previously playing video is guaranteed
/// to stop and release audio output immediately.
class GlobalPlaybackManager {
  static final GlobalPlaybackManager instance = GlobalPlaybackManager._();
  GlobalPlaybackManager._();

  String? _activeSessionId;
  VoidCallback? _activeStopCallback;
  VoidCallback? _miniPlayerDismissCallback;

  /// Returns the ID of the currently authorized playing session.
  String? get activeSessionId => _activeSessionId;

  /// Registers a hook to dismiss the in-app mini player whenever a new full-screen video starts.
  void registerMiniPlayerDismissCallback(VoidCallback callback) {
    _miniPlayerDismissCallback = callback;
  }

  /// Requests exclusive playback authority for [sessionId].
  /// If another video was playing, its [onStopRequested] callback is immediately executed,
  /// all other MPV native players are paused, PIP is halted, and the mini player is dismissed.
  void requestPlaybackAuthority({
    required String sessionId,
    required VoidCallback onStopRequested,
  }) {
    if (_activeSessionId == sessionId) {
      // Re-register callback for the same session
      _activeStopCallback = onStopRequested;
      return;
    }

    debugPrint("⚡ [GlobalPlaybackManager] Authority transferred from '$_activeSessionId' to '$sessionId'");

    // 1. Halt previous active player screen or controller
    if (_activeStopCallback != null) {
      try {
        _activeStopCallback!.call();
      } catch (e) {
        debugPrint("GlobalPlaybackManager: error calling stop on previous player: $e");
      }
    }

    // 2. Dismiss any in-app mini player bar
    try {
      _miniPlayerDismissCallback?.call();
    } catch (e) {
      debugPrint("GlobalPlaybackManager: error dismissing mini player: $e");
    }

    // 3. Pause all underlying MPV / MediaKit player instances on native threads
    try {
      AppMediaKitVideoPlayer.pauseAllPlayers();
    } catch (_) {}

    // 4. Disable native PIP so background PIP video stops
    try {
      PipService.setPipEnabled(enabled: false, isPlaying: false);
    } catch (_) {}

    _activeSessionId = sessionId;
    _activeStopCallback = onStopRequested;
  }

  /// Releases authority when a player is completely closed.
  void releasePlaybackAuthority(String? sessionId) {
    if (sessionId != null && _activeSessionId == sessionId) {
      debugPrint("⚡ [GlobalPlaybackManager] Authority released for '$sessionId'");
      _activeSessionId = null;
      _activeStopCallback = null;
    }
  }

  /// Emergency kill-switch to immediately pause and stop all video & audio across the entire app.
  void stopAllPlayback() {
    debugPrint("🛑 [GlobalPlaybackManager] stopAllPlayback requested universally");
    try {
      _activeStopCallback?.call();
    } catch (_) {}
    _activeSessionId = null;
    _activeStopCallback = null;

    try {
      _miniPlayerDismissCallback?.call();
    } catch (_) {}

    try {
      AppMediaKitVideoPlayer.pauseAllPlayers();
    } catch (_) {}

    try {
      PipService.setPipEnabled(enabled: false, isPlaying: false);
    } catch (_) {}
  }
}
