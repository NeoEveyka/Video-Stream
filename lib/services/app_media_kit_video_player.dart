import 'dart:async';
import 'dart:collection';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

// ignore_for_file: close_sinks

/// High-performance package:media_kit implementation of [VideoPlayerPlatform]
/// with direct access to MPV Player instances for seamless audio/subtitle track switching.
class AppMediaKitVideoPlayer extends VideoPlayerPlatform {
  static final AppMediaKitVideoPlayer instance = AppMediaKitVideoPlayer._();
  AppMediaKitVideoPlayer._();

  static Player? _lastActivePlayer;

  /// Returns the most recently active or playing MPV Player instance.
  static Player? get activePlayer => _lastActivePlayer;

  final _players = HashMap<int, Player>();
  final _completers = HashMap<int, Completer<void>>();
  final _videoControllers = HashMap<int, VideoController>();
  final _streamControllers = HashMap<int, StreamController<VideoEvent>>();
  final _streamSubscriptions = HashMap<int, List<StreamSubscription>>();

  /// Registers this class as the default instance of [VideoPlayerPlatform].
  static void registerWith() {
    VideoPlayerPlatform.instance = instance;
  }

  /// Initializes MediaKit and registers the custom VideoPlayerPlatform.
  static void ensureInitialized({
    bool android = true,
    bool iOS = true,
    bool macOS = true,
    bool windows = true,
    bool linux = true,
    bool web = true,
  }) {
    if (kIsWeb) {
      if (web) {
        MediaKit.ensureInitialized();
        registerWith();
      }
      return;
    }

    if ((Platform.isAndroid && android) ||
        (Platform.isIOS && iOS) ||
        (Platform.isMacOS && macOS) ||
        (Platform.isWindows && windows) ||
        (Platform.isLinux && linux)) {
      MediaKit.ensureInitialized();
      registerWith();
    }
  }

  /// Get the underlying media_kit [Player] for a given [VideoPlayerController.playerId].
  static Player? getPlayer([int? playerId]) {
    if (playerId != null && instance._players.containsKey(playerId)) {
      return instance._players[playerId];
    }
    return _lastActivePlayer ?? (instance._players.isNotEmpty ? instance._players.values.last : null);
  }

  /// Switches audio track on the underlying MPV player instantly.
  static Future<void> setAudioTrack(int textureId, AudioTrack track) async {
    final player = instance._players[textureId];
    if (player != null) {
      await player.setAudioTrack(track);
    }
  }

  /// Switches subtitle track on the underlying MPV player instantly.
  static Future<void> setSubtitleTrack(int textureId, SubtitleTrack track) async {
    final player = instance._players[textureId];
    if (player != null) {
      await player.setSubtitleTrack(track);
    }
  }

  /// Initializes the platform interface and disposes all existing players.
  @override
  Future<void> init() async {
    for (final textureId in _players.keys) {
      await dispose(textureId);
    }

    _players.clear();
    _videoControllers.clear();
    _streamControllers.clear();
    _streamSubscriptions.clear();
  }

  /// Clears one video.
  @override
  Future<void> dispose(int textureId) async {
    await _players[textureId]?.dispose();

    await _streamControllers[textureId]?.close();
    await Future.wait(
      _streamSubscriptions[textureId]?.map((e) => e.cancel()) ?? [],
    );

    _players.remove(textureId);
    _videoControllers.remove(textureId);
    _streamControllers.remove(textureId);
    _streamSubscriptions.remove(textureId);
  }

  /// Creates an instance of a video player and returns its textureId.
  @override
  Future<int?> create(DataSource dataSource) async {
    final player = Player(
      configuration: const PlayerConfiguration(
        pitch: false, // Prevents audio/video desync and stuttering during playback
        bufferSize: 128 * 1024 * 1024, // 128 MB high-bitrate streaming buffer
      ),
    );
    final completer = Completer<void>();
    final videoController = VideoController(
      player,
      configuration: VideoControllerConfiguration(
        enableHardwareAcceleration: true,
        hwdec: Platform.isAndroid ? 'auto-safe' : 'auto',
      ),
    );
    final streamController = StreamController<VideoEvent>();
    final streamSubscriptions = <StreamSubscription>[];

    // Tune mpv core playback properties for butter-smooth seeking and instant startup
    try {
      final dynamic plat = player.platform;
      plat?.command(['set', 'hr-seek', 'yes']);
      plat?.command(['set', 'hr-seek-framedrop', 'yes']);
      plat?.command(['set', 'demuxer-max-bytes', '134217728']); // 128 MB
      plat?.command(['set', 'demuxer-max-back-bytes', '67108864']); // 64 MB
      plat?.command(['set', 'cache-secs', '120']);
      plat?.command(['set', 'force-seekable', 'yes']);
      plat?.command(['set', 'network-timeout', '10']);
    } catch (_) {}

    final textureId = player.hashCode;

    _lastActivePlayer = player;
    _players[textureId] = player;
    _completers[textureId] = completer;
    _videoControllers[textureId] = videoController;
    _streamControllers[textureId] = streamController;
    _streamSubscriptions[textureId] = streamSubscriptions;

    _initialize(textureId);

    final String resource;
    final Map<String, String> httpHeaders = dataSource.httpHeaders;

    switch (dataSource.sourceType) {
      case DataSourceType.asset:
        final String? asset;
        if (dataSource.package == null) {
          asset = dataSource.asset;
        } else {
          asset = 'packages/${dataSource.package}/${dataSource.asset}';
        }
        resource = 'asset:///$asset';
        break;

      case DataSourceType.network:
      case DataSourceType.file:
      case DataSourceType.contentUri:
        if (dataSource.uri == null) {
          throw ArgumentError('uri must not be null');
        }
        resource = dataSource.uri!;
        break;
    }

    await player.open(
      Media(
        resource,
        httpHeaders: httpHeaders,
      ),
      play: false,
    );

    return textureId;
  }

  /// Returns a Stream of [VideoEventType]s.
  @override
  Stream<VideoEvent> videoEventsFor(int textureId) {
    if (_streamControllers[textureId] == null) {
      throw StateError(
          'VideoPlayer for textureId $textureId is not found, Check if its disposed.');
    }
    return _streamControllers[textureId]!.stream;
  }

  /// Sets the looping attribute of the video.
  @override
  Future<void> setLooping(int textureId, bool looping) async {
    final playlistMode = looping ? PlaylistMode.single : PlaylistMode.none;
    return _players[textureId]?.setPlaylistMode(playlistMode);
  }

  /// Ensures only this player is playing; pauses all other active MPV instances.
  static void pauseAllOtherPlayers([int? exceptTextureId]) {
    for (final entry in instance._players.entries) {
      if (entry.key != exceptTextureId) {
        try {
          entry.value.pause();
        } catch (_) {}
      }
    }
  }

  /// Pauses ALL active MPV player instances immediately.
  static void pauseAllPlayers() {
    for (final player in instance._players.values) {
      try {
        player.pause();
      } catch (_) {}
    }
  }

  /// Starts the video playback.
  @override
  Future<void> play(int textureId) async {
    pauseAllOtherPlayers(textureId);
    return _players[textureId]?.play();
  }

  /// Stops the video playback.
  @override
  Future<void> pause(int textureId) async {
    return _players[textureId]?.pause();
  }

  /// Sets the volume to a range between 0.0 and 1.0.
  @override
  Future<void> setVolume(int textureId, double volume) async {
    return _players[textureId]?.setVolume(volume * 100);
  }

  /// Sets the video position to a [Duration] from the start.
  @override
  Future<void> seekTo(int textureId, Duration position) async {
    return _players[textureId]?.seek(position);
  }

  /// Sets the playback speed to a [speed] value indicating the playback rate.
  @override
  Future<void> setPlaybackSpeed(int textureId, double speed) async {
    return _players[textureId]?.setRate(speed);
  }

  /// Gets the video position as [Duration] from the start.
  @override
  Future<Duration> getPosition(int textureId) async {
    return _players[textureId]?.platform?.state.position ?? Duration.zero;
  }

  /// Returns a widget displaying the video with a given textureId.
  @override
  Widget buildView(int textureId) {
    if (_videoControllers[textureId] == null) {
      throw StateError(
          'VideoPlayer for textureId $textureId is not found, Check if its disposed.');
    }
    return Video(
      key: ValueKey(_videoControllers[textureId]!),
      controller: _videoControllers[textureId]!,
      wakelock: false,
      controls: NoVideoControls,
      fill: const Color(0x00000000),
      pauseUponEnteringBackgroundMode: false,
      resumeUponEnteringForegroundMode: false,
    );
  }

  /// Sets the audio mode to mix with other sources.
  @override
  Future<void> setMixWithOthers(bool mixWithOthers) => Future.value();

  /// Sets additional options on web.
  @override
  Future<void> setWebOptions(int textureId, VideoPlayerWebOptions options) =>
      Future.value();

  /// Initialize the [Stream]s for a given textureId.
  void _initialize(int textureId) {
    if (_streamSubscriptions[textureId]?.isNotEmpty ?? false) {
      return;
    }

    final player = _players[textureId];
    final completer = _completers[textureId];
    final streamController = _streamControllers[textureId];
    final streamSubscriptions = _streamSubscriptions[textureId];

    if (player != null &&
        completer != null &&
        streamController != null &&
        streamSubscriptions != null) {
      int? width;
      int? height;
      Duration? duration;

      void notify() {
        if (!completer.isCompleted) {
          if (width != null && height != null && duration != null) {
            streamController.add(
              VideoEvent(
                eventType: VideoEventType.initialized,
                size: Size(
                  (width ?? 0) * 1.0,
                  (height ?? 0) * 1.0,
                ),
                duration: player.state.duration,
              ),
            );
            completer.complete();
          }
        }
      }

      // Fast-path initialization fallback: ensure stream initializes swiftly without hanging on slow headers
      Timer(const Duration(milliseconds: 1600), () {
        if (!completer.isCompleted) {
          width ??= 1920;
          height ??= 1080;
          duration ??= (player.state.duration > Duration.zero ? player.state.duration : const Duration(seconds: 1));
          notify();
        }
      });

      streamSubscriptions.add(
        player.stream.duration.listen(
          (event) {
            if (event > Duration.zero) {
              duration = event;
              notify();
            }
          },
        ),
      );
      streamSubscriptions.add(
        player.stream.videoParams.listen(
          (event) {
            width = event.dw;
            height = event.dh;
            if ((width ?? 0) > 0 && (height ?? 0) > 0) {
              notify();
            }
          },
        ),
      );
      streamSubscriptions.add(
        player.stream.tracks.listen(
          (event) {
            if (event.video.length == 2 && event.audio.length > 2) {
              width = 0;
              height = 0;
              notify();
            }
          },
        ),
      );
      streamSubscriptions.add(
        player.stream.playing.listen(
          (event) async {
            await completer.future;
            if (!streamController.isClosed) {
              streamController.add(
                VideoEvent(
                  eventType: VideoEventType.isPlayingStateUpdate,
                  isPlaying: event,
                ),
              );
            }
          },
        ),
      );
      streamSubscriptions.add(
        player.stream.completed.listen(
          (event) async {
            await completer.future;
            if (event && !streamController.isClosed) {
              streamController.add(
                VideoEvent(
                  eventType: VideoEventType.completed,
                ),
              );
            }
          },
        ),
      );
      streamSubscriptions.add(
        player.stream.buffering.listen(
          (event) async {
            await completer.future;
            if (!streamController.isClosed) {
              streamController.add(
                VideoEvent(
                  eventType: event
                      ? VideoEventType.bufferingStart
                      : VideoEventType.bufferingEnd,
                ),
              );
            }
          },
        ),
      );
      streamSubscriptions.add(
        player.stream.buffer.listen(
          (event) async {
            await completer.future;
            if (!streamController.isClosed) {
              streamController.add(
                VideoEvent(
                  eventType: VideoEventType.bufferingUpdate,
                  buffered: [
                    DurationRange(
                      Duration.zero,
                      event,
                    ),
                  ],
                ),
              );
            }
          },
        ),
      );
      streamSubscriptions.add(
        player.stream.error.listen(
          (event) async {
            await completer.future;
            if (!streamController.isClosed) {
              streamController.addError(
                PlatformException(
                  code: '',
                  message: event,
                ),
              );
            }
          },
        ),
      );
    }
  }
}
