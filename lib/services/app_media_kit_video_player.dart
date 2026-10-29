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
  final _fallbackTimers = HashMap<int, Timer?>();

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

  /// Get the underlying media_kit [Player] for a given [VideoPlayerController] or playerId [int].
  static Player? getPlayer([dynamic idOrController]) {
    if (idOrController != null) {
      if (idOrController is int) {
        if (instance._players.containsKey(idOrController)) {
          return instance._players[idOrController];
        }
      }
      try {
        final dynamic id = (idOrController as dynamic).playerId;
        if (id is int && instance._players.containsKey(id)) {
          return instance._players[id];
        }
      } catch (_) {}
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

    for (final t in _fallbackTimers.values) {
      t?.cancel();
    }
    _fallbackTimers.clear();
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

    _fallbackTimers[textureId]?.cancel();
    _fallbackTimers.remove(textureId);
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
        pitch: true,
        bufferSize: 32 * 1024 * 1024,
      ),
    );

    final completer = Completer<void>();
    final videoController = VideoController(
      player,
      configuration: const VideoControllerConfiguration(
        enableHardwareAcceleration: true,
      ),
    );
    final streamController = StreamController<VideoEvent>();
    final streamSubscriptions = <StreamSubscription>[];

    final textureId = player.hashCode;

    _players[textureId] = player;
    _completers[textureId] = completer;
    _videoControllers[textureId] = videoController;
    _streamControllers[textureId] = streamController;
    _streamSubscriptions[textureId] = streamSubscriptions;

    _initialize(textureId);

    final String resource;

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

    final Map<String, String> httpHeaders = Map.from(dataSource.httpHeaders);
    final lowerResource = resource.toLowerCase();
    if (lowerResource.contains('googleusercontent.com') ||
        lowerResource.contains('video-downloads') ||
        lowerResource.contains('.r2.cloudflarestorage.com') ||
        lowerResource.contains('x-amz-signature')) {
      httpHeaders.remove('Referer');
      httpHeaders.remove('Origin');
      httpHeaders.remove('Cookie');
    }

    // ⚡ High-performance seeking & demuxer caching options for network video streams
    try {
      final dynamic plat = player.platform;
      if (plat != null) {
        await plat.setProperty('force-seekable', 'yes');
        await plat.setProperty('demuxer-seekable-cache', 'yes');
        await plat.setProperty('hr-seek', 'default');
        await plat.setProperty('hr-seek-framedrop', 'yes');
        await plat.setProperty('cache', 'yes');
        await plat.setProperty('cache-secs', '15');
        await plat.setProperty('demuxer-max-bytes', '33554432');
        await plat.setProperty('demuxer-max-back-bytes', '16777216');
        await plat.setProperty('demuxer-readahead-secs', '5');
        await plat.setProperty('network-timeout', '30');
      }
    } catch (_) {}

    await player.open(
      Media(
        resource,
        httpHeaders: httpHeaders,
      ),
      play: false,
    );

    // Reaffirm force-seekable on loaded network media
    try {
      final dynamic plat = player.platform;
      if (plat != null) {
        await plat.setProperty('force-seekable', 'yes');
        await plat.setProperty('hr-seek', 'default');
        await plat.setProperty('hr-seek-framedrop', 'yes');
      }
    } catch (_) {}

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
          if (entry.value.state.playing) {
            entry.value.pause();
          }
        } catch (_) {}
      }
    }
  }

  /// Pauses ALL active MPV player instances immediately.
  static void pauseAllPlayers([int? exceptTextureId]) {
    for (final entry in instance._players.entries) {
      if (entry.key != exceptTextureId) {
        try {
          if (entry.value.state.playing) {
            entry.value.pause();
          }
        } catch (_) {}
      }
    }
  }

  /// Starts the video playback.
  @override
  Future<void> play(int textureId) async {
    final player = _players[textureId];
    if (player != null) {
      _lastActivePlayer = player;
      pauseAllOtherPlayers(textureId);
      if (!player.state.playing) {
        return player.play();
      }
    }
  }

  /// Stops the video playback.
  @override
  Future<void> pause(int textureId) async {
    final player = _players[textureId];
    if (player != null && player.state.playing) {
      return player.pause();
    }
  }

  /// Sets the volume to a range between 0.0 and 1.0.
  @override
  Future<void> setVolume(int textureId, double volume) async {
    return _players[textureId]?.setVolume(volume * 100);
  }

  /// Sets the video position to a [Duration] from the start.
  @override
  Future<void> seekTo(int textureId, Duration position) async {
    final player = _players[textureId];
    if (player == null) return;

    try {
      final dynamic plat = player.platform;
      if (plat != null) {
        // Ensure stream is force-seekable and framedrop is permitted for instantaneous jumping
        await plat.setProperty('force-seekable', 'yes');
        await plat.setProperty('hr-seek', 'default');
        await plat.setProperty('hr-seek-framedrop', 'yes');

        // ⚡ Fast keyframe seek allows jumping directly to the middle or skipping large amounts instantaneously
        final seconds = (position.inMilliseconds / 1000).toStringAsFixed(4);
        await plat.command([
          'seek',
          seconds,
          'absolute+keyframes',
        ]);
        return;
      }
    } catch (_) {}

    return player.seek(position);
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
      Timer? fallbackTimer;

      void notify({bool force = false}) {
        if (!completer.isCompleted) {
          final effectiveDuration = duration ?? (player.state.duration > Duration.zero ? player.state.duration : Duration.zero);
          final hasDimensions = (width != null && height != null && (width! > 0 || height! > 0));
          final hasDuration = effectiveDuration > Duration.zero;

          if ((hasDimensions && hasDuration) || force || (hasDimensions && effectiveDuration >= Duration.zero)) {
            fallbackTimer?.cancel();
            fallbackTimer = null;
            _fallbackTimers.remove(textureId);

            final effWidth = (width != null && width! > 0) ? width! : 1920;
            final effHeight = (height != null && height! > 0) ? height! : 1080;

            if (!streamController.isClosed) {
              streamController.add(
                VideoEvent(
                  eventType: VideoEventType.initialized,
                  size: Size(effWidth * 1.0, effHeight * 1.0),
                  duration: effectiveDuration,
                ),
              );
            }
            completer.complete();
          }
        }
      }

      // Fast-start grace timer: if probe takes > 800ms, force initialization so video starts playing immediately!
      fallbackTimer = Timer(const Duration(milliseconds: 800), () {
        if (!completer.isCompleted) {
          notify(force: true);
        }
      });
      _fallbackTimers[textureId] = fallbackTimer;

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
              if (completer.isCompleted) {
                if (!streamController.isClosed) {
                  streamController.add(
                    VideoEvent(
                      eventType: VideoEventType.initialized,
                      size: Size((width ?? 0) * 1.0, (height ?? 0) * 1.0),
                      duration: duration ?? player.state.duration,
                    ),
                  );
                }
              } else {
                notify();
              }
            }
          },
        ),
      );
      streamSubscriptions.add(
        player.stream.tracks.listen(
          (event) {
            // No video track is available i.e. audio-only media
            if (event.video.length <= 2 && event.audio.length > 2) {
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
