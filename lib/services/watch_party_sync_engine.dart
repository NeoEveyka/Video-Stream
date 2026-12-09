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
    bool isHost = false,
  }) {
    if (!controller.value.isInitialized || _isSeeking) return;

    final int now = DateTime.now().millisecondsSinceEpoch;
    // Grace period after a local Play/Pause/Seek so in-flight network updates aren't reverted
    if (now - _lastLocalActionTimestamp < 1800) return;

    // Host is the playback source of truth: never drift-seek or speed-warp the host,
    // otherwise any host buffer causes an infinite seek -> re-buffer stutter loop.
    if (isHost) {
      if (_isCatchingUp) {
        _isCatchingUp = false;
        controller.setPlaybackSpeed(1.0);
      }
      if (room.isPlaying && !controller.value.isPlaying && !controller.value.isBuffering) {
        final totalDur = controller.value.duration.inMilliseconds / 1000.0;
        final curPos = controller.value.position.inMilliseconds / 1000.0;
        if (!(totalDur > 0 && curPos >= totalDur - 0.5)) {
          controller.play();
        }
      } else if (!room.isPlaying && controller.value.isPlaying) {
        controller.pause();
      }
      onSyncLog(room.isPlaying ? "Hosting • Live" : "Hosting • Paused");
      return;
    }

    final double totalDurationSec = controller.value.duration.inMilliseconds > 0
        ? controller.value.duration.inMilliseconds / 1000.0
        : double.infinity;
    final double expectedPos = calculateExpectedPosition(room).clamp(0.0, totalDurationSec);
    final double currentPos = controller.value.position.inMilliseconds / 1000.0;
    final double diff = expectedPos - currentPos; // Positive = we are behind host
    final double drift = diff.abs();

    // 1. Check Play / Pause alignment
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
      if (drift > 3.0 && (now - _lastSeekTimestamp > 4000)) {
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
      if (drift > 2.0 && (now - _lastSeekTimestamp > 2500)) {
        _lastSeekTimestamp = now;
        final targetMs = (room.currentPositionSeconds * 1000).toInt();
        controller.seekTo(Duration(milliseconds: targetMs));
      }
      onSyncLog("Aligned pause -> Paused");
      return;
    }

    // Never interrupt active buffering with repeated seeks or speed warps
    if (controller.value.isBuffering) {
      if (_isCatchingUp) {
        _isCatchingUp = false;
        controller.setPlaybackSpeed(1.0);
      }
      return;
    }

    if (now - _lastSeekTimestamp < 4000) return; // Prevent seek storms

    // 2. Large Drift Correction (> 3.0s):
    // Snap-seek only when significantly out of sync so normal jitter never flushes the buffer
    if (drift > 3.0) {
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
      onSyncLog("Syncing -> ${(targetMs / 1000.0).toStringAsFixed(1)}s");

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

    // 3. Gentle Smooth Catch-up (0.8s - 3.0s) via subtle 1.06x / 0.94x speed tuning
    if (room.isPlaying && drift >= 0.8 && drift <= 3.0) {
      if (diff > 0) {
        if (!_isCatchingUp) {
          _isCatchingUp = true;
          controller.setPlaybackSpeed(1.06);
          onSyncLog("Catching up (1.06x)");
        }
      } else {
        if (!_isCatchingUp) {
          _isCatchingUp = true;
          controller.setPlaybackSpeed(0.94);
          onSyncLog("Aligning (0.94x)");
        }
      }
    } else if (drift < 0.35 && _isCatchingUp) {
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
    bool Function()? isHost,
    Duration interval = const Duration(milliseconds: 2500),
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
          isHost: isHost?.call() ?? false,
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
