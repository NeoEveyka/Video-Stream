import 'dart:async';
import 'dart:collection';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart'
    hide VideoTrack;
import 'playback_settings_service.dart';

// ignore_for_file: close_sinks

/// A subclass of [NativePlayer] that guards against race conditions on Android/mobile,
/// where late-arriving surface teardown callbacks or controllers
/// invoke methods after [dispose] has already set [disposed = true].
class SafeNativePlayer extends NativePlayer {
  SafeNativePlayer({required super.configuration});

  @override
  Future<void> open(
    Playable playable, {
    bool play = true,
    bool synchronized = true,
  }) async {
    if (disposed) return;
    try {
      await super.open(playable, play: play, synchronized: synchronized);
    } on AssertionError catch (e) {
      if (e.message?.toString().contains('has been disposed') == true) return;
      rethrow;
    } catch (_) {}
  }

  @override
  Future<void> play({bool synchronized = true}) async {
    if (disposed) return;
    try {
      await super.play(synchronized: synchronized);
    } on AssertionError catch (e) {
      if (e.message?.toString().contains('has been disposed') == true) return;
      rethrow;
    } catch (_) {}
  }

  @override
  Future<void> pause({bool synchronized = true}) async {
    if (disposed) return;
    try {
      await super.pause(synchronized: synchronized);
    } on AssertionError catch (e) {
      if (e.message?.toString().contains('has been disposed') == true) return;
      rethrow;
    } catch (_) {}
  }

  @override
  Future<void> playOrPause({
    bool notify = true,
    bool synchronized = true,
  }) async {
    if (disposed) return;
    try {
      await super.playOrPause(notify: notify, synchronized: synchronized);
    } on AssertionError catch (e) {
      if (e.message?.toString().contains('has been disposed') == true) return;
      rethrow;
    } catch (_) {}
  }

  @override
  Future<void> stop({
    bool open = false,
    bool notify = true,
    bool synchronized = true,
  }) async {
    if (disposed) return;
    try {
      await super.stop(open: open, notify: notify, synchronized: synchronized);
    } on AssertionError catch (e) {
      if (e.message?.toString().contains('has been disposed') == true) return;
      rethrow;
    } catch (_) {}
  }

  @override
  Future<void> seek(Duration duration, {bool synchronized = true}) async {
    if (disposed) return;
    try {
      await super.seek(duration, synchronized: synchronized);
    } on AssertionError catch (e) {
      if (e.message?.toString().contains('has been disposed') == true) return;
      rethrow;
    } catch (_) {}
  }

  @override
  Future<void> setVolume(double volume, {bool synchronized = true}) async {
    if (disposed) return;
    try {
      await super.setVolume(volume, synchronized: synchronized);
    } on AssertionError catch (e) {
      if (e.message?.toString().contains('has been disposed') == true) return;
      rethrow;
    } catch (_) {}
  }

  @override
  Future<void> setRate(double rate, {bool synchronized = true}) async {
    if (disposed) return;
    try {
      await super.setRate(rate, synchronized: synchronized);
    } on AssertionError catch (e) {
      if (e.message?.toString().contains('has been disposed') == true) return;
      rethrow;
    } catch (_) {}
  }

  @override
  Future<void> setPitch(double pitch, {bool synchronized = true}) async {
    if (disposed) return;
    try {
      await super.setPitch(pitch, synchronized: synchronized);
    } on AssertionError catch (e) {
      if (e.message?.toString().contains('has been disposed') == true) return;
      rethrow;
    } catch (_) {}
  }

  @override
  Future<void> setAudioTrack(
    AudioTrack track, {
    bool synchronized = true,
  }) async {
    if (disposed) return;
    try {
      await super.setAudioTrack(track, synchronized: synchronized);
    } on AssertionError catch (e) {
      if (e.message?.toString().contains('has been disposed') == true) return;
      rethrow;
    } catch (_) {}
  }

  @override
  Future<void> setSubtitleTrack(
    SubtitleTrack track, {
    bool synchronized = true,
  }) async {
    if (disposed) return;
    try {
      await super.setSubtitleTrack(track, synchronized: synchronized);
    } on AssertionError catch (e) {
      if (e.message?.toString().contains('has been disposed') == true) return;
      rethrow;
    } catch (_) {}
  }

  @override
  Future<void> setVideoTrack(
    VideoTrack track, {
    bool synchronized = true,
  }) async {
    if (disposed) return;
    try {
      await super.setVideoTrack(track, synchronized: synchronized);
    } on AssertionError catch (e) {
      if (e.message?.toString().contains('has been disposed') == true) return;
      rethrow;
    } catch (_) {}
  }

  @override
  Future<void> setProperty(
    String property,
    String value, {
    bool waitForInitialization = true,
  }) async {
    if (disposed) return;
    try {
      await super.setProperty(
        property,
        value,
        waitForInitialization: waitForInitialization,
      );
    } on AssertionError catch (e) {
      if (e.message?.toString().contains('has been disposed') == true) return;
      rethrow;
    } catch (_) {}
  }

  @override
  Future<void> command(
    List<String> command, {
    bool waitForInitialization = true,
  }) async {
    if (disposed) return;
    try {
      await super.command(
        command,
        waitForInitialization: waitForInitialization,
      );
    } on AssertionError catch (e) {
      if (e.message?.toString().contains('has been disposed') == true) return;
      rethrow;
    } catch (_) {}
  }

  @override
  Future<Uint8List?> screenshot({
    String? format = 'image/jpeg',
    bool synchronized = true,
    bool includeLibassSubtitles = false,
  }) async {
    if (disposed) return null;
    try {
      return await super.screenshot(
        format: format,
        synchronized: synchronized,
        includeLibassSubtitles: includeLibassSubtitles,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> dispose({bool synchronized = true}) async {
    if (disposed) {
      return;
    }
    try {
      await super.dispose(synchronized: synchronized);
    } on AssertionError catch (e) {
      if (e.message?.toString().contains('has been disposed') == true) {
        return;
      }
      rethrow;
    } catch (_) {}
  }
}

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
  final _inFlightSeeks = HashMap<int, Future<void>>();
  final _pendingSeekTargets = HashMap<int, Duration>();
  static final Map<int, Duration> _liveDurations = HashMap<int, Duration>();

  /// Returns the live stream duration for a given texture/player id, if resolved.
  static Duration? getLiveDuration([dynamic idOrController]) {
    final player = getPlayer(idOrController);
    if (player != null && player.state.duration > Duration.zero) {
      return player.state.duration;
    }
    int? id;
    if (idOrController is int) {
      id = idOrController;
    } else if (idOrController != null) {
      try {
        id = (idOrController as dynamic).playerId as int?;
      } catch (_) {}
    }
    if (id != null && _liveDurations.containsKey(id)) {
      final d = _liveDurations[id];
      if (d != null && d > Duration.zero) return d;
    }
    return null;
  }

  /// Returns the live playback position for a given texture/player id.
  static Duration? getLivePosition([dynamic idOrController]) {
    final player = getPlayer(idOrController);
    if (player != null) {
      return player.state.position;
    }
    return null;
  }

  /// High-speed keyframe seek for instantaneous visual preview updates while scrubbing/holding the timeline.
  static Future<void> seekFast(
    dynamic idOrController,
    Duration position,
  ) async {
    return seek(idOrController, position);
  }

  /// Captures the currently decoded video frame as JPEG bytes for real-time timeline scrubbing previews.
  static Future<Uint8List?> captureFrame(dynamic idOrController) async {
    final player = getPlayer(idOrController);
    if (player == null) return null;
    try {
      return await player.screenshot(format: 'image/jpeg');
    } catch (_) {
      return null;
    }
  }

  static final Map<int, int> _lastSeekTimestamp = HashMap<int, int>();
  static final Map<int, int> _lastSeekTargetMs = HashMap<int, int>();

  /// Directly seeks the underlying MPV player through the serialized per-player seek queue.
  static Future<void> seek(dynamic idOrController, Duration position) async {
    final player = getPlayer(idOrController);
    if (player == null) return;
    return instance._enqueueSeek(player.hashCode, player, position);
  }

  /// Serializes seeks per [textureId] so at most one seek is in flight at a time,
  /// coalescing rapid double-taps/scrubs to the latest target and keeping MPV state in sync.
  Future<void> _enqueueSeek(
    int textureId,
    Player player,
    Duration position,
  ) {
    return enqueueSeekSerialized(
      textureId,
      position,
      hasActivePlayer: () => _players.containsKey(textureId),
      executeSeek: (target) => player.seek(target),
    );
  }

  /// Runs the per-[textureId] serialized, coalescing seek queue with a custom [executeSeek] callback.
  @visibleForTesting
  Future<void> enqueueSeekSerialized(
    int textureId,
    Duration position, {
    required bool Function() hasActivePlayer,
    required Future<void> Function(Duration target) executeSeek,
  }) {
    final clamped = position < Duration.zero ? Duration.zero : position;
    final inFlight = _inFlightSeeks[textureId];
    if (inFlight != null) {
      _pendingSeekTargets[textureId] = clamped;
      return inFlight;
    }

    final completer = Completer<void>();
    _inFlightSeeks[textureId] = completer.future;

    Future<void> drainQueue() async {
      Duration? nextTarget = clamped;
      try {
        while (nextTarget != null) {
          if (!hasActivePlayer()) break;
          final target = nextTarget;
          _pendingSeekTargets.remove(textureId);

          final nowMs = DateTime.now().millisecondsSinceEpoch;
          final targetMs = target.inMilliseconds;
          final isDuplicate =
              _lastSeekTargetMs[textureId] == targetMs &&
              (nowMs - (_lastSeekTimestamp[textureId] ?? 0)) < 60;

          if (!isDuplicate) {
            _lastSeekTimestamp[textureId] = nowMs;
            _lastSeekTargetMs[textureId] = targetMs;
            try {
              await executeSeek(target);
            } catch (_) {}
          }

          nextTarget = _pendingSeekTargets.remove(textureId);
        }
      } finally {
        _inFlightSeeks.remove(textureId);
        _pendingSeekTargets.remove(textureId);
        if (!completer.isCompleted) {
          completer.complete();
        }
      }
    }

    unawaited(drainQueue());
    return completer.future;
  }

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
    return _lastActivePlayer ??
        (instance._players.isNotEmpty ? instance._players.values.last : null);
  }

  /// Switches audio track on the underlying MPV player instantly.
  static Future<void> setAudioTrack(int textureId, AudioTrack track) async {
    final player = instance._players[textureId];
    if (player != null) {
      await player.setAudioTrack(track);
    }
  }

  /// Switches subtitle track on the underlying MPV player instantly.
  static Future<void> setSubtitleTrack(
    int textureId,
    SubtitleTrack track,
  ) async {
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
    _inFlightSeeks.clear();
    _pendingSeekTargets.clear();
    _players.clear();
    _videoControllers.clear();
    _streamControllers.clear();
    _streamSubscriptions.clear();
  }

  /// Clears one video.
  @override
  Future<void> dispose(int textureId) async {
    _liveDurations.remove(textureId);
    _inFlightSeeks.remove(textureId);
    _pendingSeekTargets.remove(textureId);
    await _players[textureId]?.dispose();

    await _streamControllers[textureId]?.close();
    await Future.wait(
      _streamSubscriptions[textureId]?.map((e) => e.cancel()) ?? [],
    );

    _fallbackTimers[textureId]?.cancel();
    _fallbackTimers.remove(textureId);
    _lastSeekTimestamp.remove(textureId);
    _lastSeekTargetMs.remove(textureId);
    _players.remove(textureId);
    _videoControllers.remove(textureId);
    _streamControllers.remove(textureId);
    _streamSubscriptions.remove(textureId);
  }

  /// Creates an instance of a video player and returns its textureId.
  @override
  Future<int?> create(DataSource dataSource) async {
    final bool useHwDec = PlaybackSettingsService.hardwareAccel;
    final player = Player(
      configuration: const PlayerConfiguration(
        pitch: true,
        bufferSize: 32 * 1024 * 1024,
      ),
    );

    final completer = Completer<void>();
    final videoController = VideoController(
      player,
      configuration: VideoControllerConfiguration(
        enableHardwareAcceleration: useHwDec,
        hwdec: useHwDec ? 'auto-safe' : 'no',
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

    // âš¡ High-performance seeking & demuxer caching options for network video streams
    try {
      final plat = player.platform;
      if (plat is NativePlayer) {
        await plat.waitForPlayerInitialization;
        await plat.waitForVideoControllerInitializationIfAttached;
        await Future.wait<void>([
          plat.setProperty('force-seekable', 'yes', waitForInitialization: false),
          plat.setProperty('demuxer-seekable-cache', 'yes', waitForInitialization: false),
          plat.setProperty('hr-seek', 'no', waitForInitialization: false),
          plat.setProperty('hr-seek-framedrop', 'yes', waitForInitialization: false),
          plat.setProperty('cache', 'yes', waitForInitialization: false),
          plat.setProperty('cache-secs', '30', waitForInitialization: false),
          plat.setProperty('demuxer-max-bytes', '33554432', waitForInitialization: false),
          plat.setProperty('demuxer-max-back-bytes', '16777216', waitForInitialization: false),
          plat.setProperty('demuxer-readahead-secs', '20', waitForInitialization: false),
          plat.setProperty('cache-pause', 'yes', waitForInitialization: false),
          plat.setProperty('cache-pause-wait', '0.5', waitForInitialization: false),
          plat.setProperty('cache-pause-initial', 'no', waitForInitialization: false),
          plat.setProperty('demuxer-lavf-probesize', '2097152', waitForInitialization: false),
          plat.setProperty('demuxer-lavf-analyzeduration', '2.0', waitForInitialization: false),
          plat.setProperty(
            'demuxer-lavf-o',
            'reconnect=1,reconnect_streamed=1,reconnect_on_network_error=1,reconnect_on_http_error=5xx,reconnect_delay_max=2,http_persistent=1,tcp_nodelay=1,rw_timeout=10000000',
            waitForInitialization: false,
          ),
          plat.setProperty('demuxer-lavf-buffersize', '262144', waitForInitialization: false),
          plat.setProperty('stream-buffer-size', '524288', waitForInitialization: false),
          plat.setProperty('network-timeout', '10', waitForInitialization: false),
          // Downmix 5.1/7.1 surround audio to stereo to prevent OpenSL ES crash on Vivo/Xiaomi/Samsung devices
          plat.setProperty('audio-channels', 'stereo', waitForInitialization: false),
          // Prioritize Hindi audio tracks if available in multi-audio containers/manifests
          plat.setProperty('alang', 'hin,hi,hindi,eng,en', waitForInitialization: false),
          // Safe hardware decoding with automatic fallback for 10-bit HEVC (x265)
          plat.setProperty('hwdec', useHwDec ? 'auto-safe' : 'no', waitForInitialization: false),
        ]);
      }
    } catch (_) {}

    await player.open(Media(resource, httpHeaders: httpHeaders), play: false);

    return textureId;
  }

  /// Returns a Stream of [VideoEventType]s.
  @override
  Stream<VideoEvent> videoEventsFor(int textureId) {
    if (_streamControllers[textureId] == null) {
      throw StateError(
        'VideoPlayer for textureId $textureId is not found, Check if its disposed.',
      );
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
    return _enqueueSeek(textureId, player, position);
  }

  /// Sets the playback speed to a [speed] value indicating the playback rate.
  @override
  Future<void> setPlaybackSpeed(int textureId, double speed) async {
    return _players[textureId]?.setRate(speed);
  }

  /// Gets the video position as [Duration] from the start.
  @override
  Future<Duration> getPosition(int textureId) async {
    final player = _players[textureId];
    if (player != null) {
      if (player.state.position > Duration.zero) {
        return player.state.position;
      }
      return player.platform?.state.position ?? Duration.zero;
    }
    return Duration.zero;
  }

  /// Returns a widget displaying the video with a given textureId.
  @override
  Widget buildView(int textureId) {
    if (_videoControllers[textureId] == null) {
      throw StateError(
        'VideoPlayer for textureId $textureId is not found, Check if its disposed.',
      );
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
      bool hasError = false;
      bool isCurrentlyBuffering = false;

      void notify({bool force = false}) {
        if (!completer.isCompleted) {
          if (hasError) {
            fallbackTimer?.cancel();
            fallbackTimer = null;
            _fallbackTimers.remove(textureId);
            completer.complete();
            return;
          }
          final effectiveDuration =
              duration ??
              (player.state.duration > Duration.zero
                  ? player.state.duration
                  : Duration.zero);
          final hasDimensions =
              (width != null && height != null && (width! > 0 || height! > 0));

          // Complete initialization immediately once dimensions are known (or forced by fallbackTimer)
          // rather than blocking time-to-first-frame on duration probing.
          if (hasDimensions || force) {
            fallbackTimer?.cancel();
            fallbackTimer = null;
            _fallbackTimers.remove(textureId);

            final stateW =
                player.state.width ??
                player.state.videoParams.dw ??
                player.state.videoParams.w;
            final stateH =
                player.state.height ??
                player.state.videoParams.dh ??
                player.state.videoParams.h;
            final effWidth = (width != null && width! > 0)
                ? width!
                : (stateW != null && stateW > 0 ? stateW : 1920);
            final effHeight = (height != null && height! > 0)
                ? height!
                : (stateH != null && stateH > 0 ? stateH : 1080);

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

      // Fast-start grace timer: if probe takes > 1800ms AND stream actually has tracks/buffer, force initialization.
      fallbackTimer = Timer(const Duration(milliseconds: 1800), () {
        if (!completer.isCompleted) {
          final hasMedia =
              player.state.tracks.video.length > 2 ||
              player.state.tracks.audio.length > 2 ||
              player.state.buffer > Duration.zero;
          if (hasMedia) {
            notify(force: true);
          }
        }
      });
      _fallbackTimers[textureId] = fallbackTimer;

      streamSubscriptions.add(
        player.stream.duration.listen((event) {
          if (event > Duration.zero) {
            duration = event;
            _liveDurations[textureId] = event;
            if (!completer.isCompleted) {
              notify();
            } else if (!streamController.isClosed) {
              // Notify controller listeners without emitting a duplicate initialized event
              streamController.add(
                VideoEvent(
                  eventType: VideoEventType.bufferingUpdate,
                  buffered: [DurationRange(Duration.zero, player.state.buffer)],
                ),
              );
            }
          }
        }),
      );
      streamSubscriptions.add(
        player.stream.videoParams.listen((event) {
          final int? w = (event.dw != null && event.dw! > 0)
              ? event.dw
              : event.w;
          final int? h = (event.dh != null && event.dh! > 0)
              ? event.dh
              : event.h;
          if (w != null && h != null && w > 0 && h > 0) {
            width = w;
            height = h;
            if (!completer.isCompleted) {
              notify();
            }
          }
        }),
      );
      streamSubscriptions.add(
        player.stream.tracks.listen((event) {
          // No video track is available i.e. audio-only media
          if (event.video.length <= 2 && event.audio.length > 2) {
            width = 0;
            height = 0;
            notify();
          }
        }),
      );
      streamSubscriptions.add(
        player.stream.playing.listen((event) async {
          await completer.future;
          if (!streamController.isClosed) {
            if (event && isCurrentlyBuffering && !player.state.buffering) {
              isCurrentlyBuffering = false;
              streamController.add(
                VideoEvent(eventType: VideoEventType.bufferingEnd),
              );
            }
            streamController.add(
              VideoEvent(
                eventType: VideoEventType.isPlayingStateUpdate,
                isPlaying: event,
              ),
            );
          }
        }),
      );
      streamSubscriptions.add(
        player.stream.completed.listen((event) async {
          await completer.future;
          if (event && !streamController.isClosed) {
            if (isCurrentlyBuffering) {
              isCurrentlyBuffering = false;
              streamController.add(
                VideoEvent(eventType: VideoEventType.bufferingEnd),
              );
            }
            streamController.add(
              VideoEvent(eventType: VideoEventType.completed),
            );
          }
        }),
      );
      streamSubscriptions.add(
        player.stream.buffering.listen((event) async {
          await completer.future;
          if (!streamController.isClosed) {
            if (isCurrentlyBuffering == event) return;
            isCurrentlyBuffering = event;
            streamController.add(
              VideoEvent(
                eventType: event
                    ? VideoEventType.bufferingStart
                    : VideoEventType.bufferingEnd,
              ),
            );
          }
        }),
      );
      streamSubscriptions.add(
        player.stream.buffer.listen((event) async {
          await completer.future;
          if (!streamController.isClosed) {
            streamController.add(
              VideoEvent(
                eventType: VideoEventType.bufferingUpdate,
                buffered: [DurationRange(Duration.zero, event)],
              ),
            );
          }
        }),
      );
      streamSubscriptions.add(
        player.stream.error.listen((event) {
          hasError = true;
          fallbackTimer?.cancel();
          fallbackTimer = null;
          _fallbackTimers.remove(textureId);

          if (!completer.isCompleted) {
            completer.complete();
          }

          if (!streamController.isClosed) {
            streamController.addError(
              PlatformException(code: 'MEDIA_KIT_ERROR', message: event),
            );
          }
        }),
      );
    }
  }
}
