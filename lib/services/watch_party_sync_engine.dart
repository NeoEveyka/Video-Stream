import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';
import '../models/watch_party_room_model.dart';

class WatchPartySyncEngine {
  final double driftThresholdSeconds;
  Timer? _driftCheckTimer;
  bool _isSeeking = false;
  int _lastSeekTimestamp = 0;
  bool _isCatchingUp = false;

  WatchPartySyncEngine({this.driftThresholdSeconds = 0.8});

  bool get isCatchingUp => _isCatchingUp;

  /// Calculate the expected position of the video based on last action time & playback state
  double calculateExpectedPosition(WatchPartyRoomModel room) {
    if (!room.isPlaying) {
      return room.currentPositionSeconds.clamp(0.0, double.infinity);
    }
    final int nowMs = DateTime.now().millisecondsSinceEpoch;
    final int elapsedMs = nowMs - room.lastActionTimestamp;
    // Guard against negative clock skew or unrealistic elapsed time
    final double elapsedSeconds = (elapsedMs > 0 && elapsedMs < 86400000)
        ? elapsedMs / 1000.0
        : 0.0;
    return (room.currentPositionSeconds + elapsedSeconds).clamp(0.0, double.infinity);
  }

  /// Check drift against VideoPlayerController and smoothly correct if out of sync
  void checkAndCorrectDrift({
    required VideoPlayerController controller,
    required WatchPartyRoomModel room,
    required Function(String status) onSyncLog,
  }) {
    if (!controller.value.isInitialized || _isSeeking) return;

    final int now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastSeekTimestamp < 1200) return; // Prevent seek storms

    final double expectedPos = calculateExpectedPosition(room);
    final double currentPos = controller.value.position.inMilliseconds / 1000.0;
    final double diff = expectedPos - currentPos; // Positive = we are behind
    final double drift = diff.abs();

    // 1. Check Play / Pause alignment first
    if (room.isPlaying && !controller.value.isPlaying) {
      controller.play();
      onSyncLog("Aligned play state -> Playing");
    } else if (!room.isPlaying && controller.value.isPlaying) {
      controller.pause();
      if (_isCatchingUp) {
        _isCatchingUp = false;
        controller.setPlaybackSpeed(1.0);
      }
      onSyncLog("Aligned pause state -> Paused");
    }

    // 2. Micro-Drift Smooth Catch-up (0.35s - 1.8s) via 1.12x playback speed
    if (room.isPlaying && drift >= 0.35 && drift <= 1.8) {
      if (diff > 0) {
        // Behind: speed up slightly
        if (!_isCatchingUp) {
          _isCatchingUp = true;
          controller.setPlaybackSpeed(1.12);
          onSyncLog("⚡ Smooth Catch-up (1.12x)");
        }
      } else {
        // Ahead: slow down slightly
        if (!_isCatchingUp) {
          _isCatchingUp = true;
          controller.setPlaybackSpeed(0.92);
          onSyncLog("⚡ Smooth Catch-up (0.92x)");
        }
      }
      return;
    } else if (drift < 0.25 && _isCatchingUp) {
      _isCatchingUp = false;
      controller.setPlaybackSpeed(1.0);
      onSyncLog("Synced • Live");
    }

    // 3. Major Drift Hard Seek (> 1.8s)
    if (drift > 1.8) {
      _isSeeking = true;
      _lastSeekTimestamp = now;
      if (_isCatchingUp) {
        _isCatchingUp = false;
        controller.setPlaybackSpeed(1.0);
      }

      final totalDurationMs = controller.value.duration.inMilliseconds;
      final targetMs = totalDurationMs > 0
          ? (expectedPos * 1000).toInt().clamp(0, totalDurationMs)
          : (expectedPos * 1000).toInt().clamp(0, 86400000);

      final targetDuration = Duration(milliseconds: targetMs);
      onSyncLog("Syncing -> Jump to ${(targetMs / 1000.0).toStringAsFixed(1)}s");

      controller.seekTo(targetDuration).then((_) {
        if (room.isPlaying && !controller.value.isPlaying) {
          controller.play();
        }
        _isSeeking = false;
      }).catchError((e) {
        _isSeeking = false;
        debugPrint("Error during drift seek: $e");
      });
    }
  }

  /// Start periodic heartbeat check to maintain continuous drift alignment
  void startHeartbeat({
    required VideoPlayerController Function() getController,
    required WatchPartyRoomModel Function() getRoom,
    required Function(String status) onSyncLog,
    Duration interval = const Duration(seconds: 3),
  }) {
    stopHeartbeat();
    _driftCheckTimer = Timer.periodic(interval, (_) {
      try {
        final controller = getController();
        final room = getRoom();
        checkAndCorrectDrift(
          controller: controller,
          room: room,
          onSyncLog: onSyncLog,
        );
      } catch (e) {
        debugPrint("Sync Heartbeat note: $e");
      }
    });
  }

  void stopHeartbeat() {
    _driftCheckTimer?.cancel();
    _driftCheckTimer = null;
    _isCatchingUp = false;
  }

  void dispose() {
    stopHeartbeat();
  }
}
