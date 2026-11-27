import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';
import '../models/watch_party_room_model.dart';

class WatchPartySyncEngine {
  final double driftThresholdSeconds;
  Timer? _driftCheckTimer;
  bool _isSeeking = false;
  int _lastSeekTimestamp = 0;
  int _lastLocalActionTimestamp = 0;
  bool _isCatchingUp = false;

  WatchPartySyncEngine({this.driftThresholdSeconds = 0.8});

  bool get isCatchingUp => _isCatchingUp;

  /// Marks a local user-initiated Play/Pause/Seek so stale snapshots or heartbeat
  /// ticks do not immediately revert the user's action while the network call is in flight.
  void markLocalAction() {
    _lastLocalActionTimestamp = DateTime.now().millisecondsSinceEpoch;
  }

  /// Calculate the expected position of the video based on last action time & playback state
  /// Includes +50ms Network Latency Compensation Offset to ensure Connected Users match Host frame-to-frame in real-time
  double calculateExpectedPosition(WatchPartyRoomModel room, {double latencyCompensationSeconds = 0.05}) {
    if (!room.isPlaying) {
      return room.currentPositionSeconds.clamp(0.0, double.infinity);
    }
    final int nowMs = DateTime.now().millisecondsSinceEpoch;
    final int elapsedMs = nowMs - room.lastActionTimestamp;
    // Guard against negative clock skew or unrealistic elapsed time
    final double elapsedSeconds = (elapsedMs > 0 && elapsedMs < 86400000)
        ? elapsedMs / 1000.0
        : 0.0;
    return (room.currentPositionSeconds + elapsedSeconds + latencyCompensationSeconds).clamp(0.0, double.infinity);
  }

  /// Check drift against VideoPlayerController and smoothly correct if out of sync
  void checkAndCorrectDrift({
    required VideoPlayerController controller,
    required WatchPartyRoomModel room,
    required Function(String status) onSyncLog,
  }) {
    if (!controller.value.isInitialized || _isSeeking) return;

    final int now = DateTime.now().millisecondsSinceEpoch;
    // Grace period after a local Play/Pause/Seek so in-flight network updates aren't reverted
    if (now - _lastLocalActionTimestamp < 1500) return;

    final double totalDurationSec = controller.value.duration.inMilliseconds > 0
        ? controller.value.duration.inMilliseconds / 1000.0
        : double.infinity;
    final double expectedPos = calculateExpectedPosition(room).clamp(0.0, totalDurationSec);
    final double currentPos = controller.value.position.inMilliseconds / 1000.0;
    final double diff = expectedPos - currentPos; // Positive = we are behind host
    final double drift = diff.abs();

    // 1. Check Play / Pause alignment with instant frame-snap
    if (room.isPlaying && !controller.value.isPlaying) {
      // If controller is currently buffering, allow it to fill buffer without seek interruption
      if (controller.value.isBuffering) {
        controller.play();
        return;
      }
      if (totalDurationSec.isFinite && currentPos >= totalDurationSec - 0.5 && expectedPos >= totalDurationSec - 0.5) {
        // Video already reached the end
        return;
      }
      if (drift > 1.2 && (now - _lastSeekTimestamp > 1500)) {
        _isSeeking = true;
        _lastSeekTimestamp = now;
        final targetMs = (expectedPos * 1000).toInt();
        controller.seekTo(Duration(milliseconds: targetMs)).then((_) {
          if (room.isPlaying && !controller.value.isPlaying) {
            controller.play();
          }
          _isSeeking = false;
        }).catchError((_) {
          _isSeeking = false;
        });
      } else {
        controller.play();
      }
      onSyncLog("Synced Play -> Live");
      return;
    } else if (!room.isPlaying && controller.value.isPlaying) {
      controller.pause();
      if (_isCatchingUp) {
        _isCatchingUp = false;
        controller.setPlaybackSpeed(1.0);
      }
      if (drift > 1.2 && (now - _lastSeekTimestamp > 1500)) {
        _lastSeekTimestamp = now;
        final targetMs = (room.currentPositionSeconds * 1000).toInt();
        controller.seekTo(Duration(milliseconds: targetMs));
      }
      onSyncLog("Aligned pause -> Paused");
      return;
    }

    // Never interrupt active buffering with repeated seeks
    if (controller.value.isBuffering) return;

    if (now - _lastSeekTimestamp < 1200) return; // Prevent seek storms

    // 2. Ultra-Tight Drift Correction:
    // If drift is > 1.2s, snap-seek to the exact expected position
    if (drift > 1.2) {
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
      onSyncLog("Lockstep Snap -> ${(targetMs / 1000.0).toStringAsFixed(1)}s");

      controller.seekTo(targetDuration).then((_) {
        if (room.isPlaying && !controller.value.isPlaying) {
          controller.play();
        }
        _isSeeking = false;
      }).catchError((e) {
        _isSeeking = false;
        debugPrint("Error during drift seek: $e");
      });
      return;
    }

    // 3. Micro-Drift Smooth Catch-up (0.25s - 1.2s) via subtle 1.10x / 0.90x speed tuning
    if (room.isPlaying && drift >= 0.25 && drift <= 1.2) {
      if (diff > 0) {
        // Behind host: speed up dynamically
        if (!_isCatchingUp) {
          _isCatchingUp = true;
          controller.setPlaybackSpeed(1.10);
          onSyncLog("⚡ Micro Catch-up (1.10x)");
        }
      } else {
        // Ahead of host: slow down slightly
        if (!_isCatchingUp) {
          _isCatchingUp = true;
          controller.setPlaybackSpeed(0.90);
          onSyncLog("⚡ Micro Catch-up (0.90x)");
        }
      }
    } else if (drift < 0.20 && _isCatchingUp) {
      _isCatchingUp = false;
      controller.setPlaybackSpeed(1.0);
      onSyncLog("Synced • Live");
    }
  }

  /// Start periodic heartbeat check to maintain continuous lockstep drift alignment
  void startHeartbeat({
    required VideoPlayerController Function() getController,
    required WatchPartyRoomModel Function() getRoom,
    required Function(String status) onSyncLog,
    Duration interval = const Duration(milliseconds: 1200),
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
