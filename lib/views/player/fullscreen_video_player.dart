import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../services/playback_settings_service.dart';
import '../../services/app_media_kit_video_player.dart';
import '../../utils/string_utils.dart';
import '../../utils/fullscreen_system_ui_helper.dart';

class FullScreenVideoPlayer extends StatefulWidget {
  final VideoPlayerController controller;
  final bool isPortrait;
  final double aspectRatio;
  final String title;
  final Map<String, String> qualities;
  final String selectedQuality;
  final Function(String label, String url)? onQualityChanged;
  final Map<String, String> subtitles;
  final String selectedSubtitle;
  final Function(String lang, String url)? onSubtitleChanged;
  final String activeSubtitleText;
  final List<String> audioTracks;
  final String selectedAudioTrack;
  final Function(String track)? onAudioTrackChanged;
  final bool hasNext;
  final bool hasPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onPrevious;
  final Duration? fallbackDuration;
  final String? thumbnailUrl;
  final bool ambientModeEnabled;

  const FullScreenVideoPlayer({
    super.key,
    required this.controller,
    required this.isPortrait,
    this.aspectRatio = 16 / 9,
    this.title = '',
    this.thumbnailUrl,
    this.ambientModeEnabled = true,
    this.qualities = const {},
    this.selectedQuality = 'Auto (Adaptive)',
    this.onQualityChanged,
    this.subtitles = const {},
    this.selectedSubtitle = 'Off',
    this.onSubtitleChanged,
    this.activeSubtitleText = '',
    this.audioTracks = const [],
    this.selectedAudioTrack = 'Default',
    this.onAudioTrackChanged,
    this.hasNext = false,
    this.hasPrevious = false,
    this.onNext,
    this.onPrevious,
    this.fallbackDuration,
  });

  @visibleForTesting
  static bool shouldTriggerFullscreenNearEnd({
    required bool isInitialized,
    required bool isCompleted,
    required Duration position,
    required Duration duration,
    required bool isPlaying,
    required bool isBuffering,
    required bool isSeeking,
    required bool isScrubbing,
    required DateTime? lastUserSeekAt,
    required bool autoPlayNext,
    DateTime? now,
  }) {
    if (!isInitialized || !autoPlayNext || isSeeking || isScrubbing) {
      return false;
    }
    if (lastUserSeekAt != null &&
        (now ?? DateTime.now()).difference(lastUserSeekAt).inMilliseconds <=
            1500) {
      return false;
    }
    final isNearEnd =
        isCompleted ||
        (duration > Duration.zero &&
            (position >= duration ||
                (duration.inMilliseconds - position.inMilliseconds).abs() <=
                    800));
    return isNearEnd &&
        (!isPlaying ||
            isCompleted ||
            (duration > Duration.zero && position >= duration)) &&
        !isBuffering;
  }

  @override
  State<FullScreenVideoPlayer> createState() => _FullScreenVideoPlayerState();
}

class _FullScreenVideoPlayerState extends State<FullScreenVideoPlayer> {
  Duration get _effectiveDuration {
    if (widget.controller.value.isInitialized &&
        widget.controller.value.duration > Duration.zero) {
      return widget.controller.value.duration;
    }
    final liveDur = AppMediaKitVideoPlayer.getLiveDuration(widget.controller);
    if (liveDur != null && liveDur > Duration.zero) {
      return liveDur;
    }
    if (widget.fallbackDuration != null &&
        widget.fallbackDuration! > Duration.zero) {
      return widget.fallbackDuration!;
    }
    return Duration.zero;
  }

  DateTime? _lastUserSeekAt;
  bool _isSeeking = false;
  Duration? _seekTargetPosition;
  Duration? _seekAnchorPosition;
  Timer? _seekStallWatchdog;
  bool _userPaused = false;

  void _cancelSeekStallWatchdog() {
    _seekStallWatchdog?.cancel();
    _seekStallWatchdog = null;
    _seekTargetPosition = null;
    _seekAnchorPosition = null;
    _isSeeking = false;
  }

  void _startSeekStallWatchdog(
    VideoPlayerController controller,
    Duration target,
  ) {
    _seekStallWatchdog?.cancel();
    _seekStallWatchdog = Timer(const Duration(seconds: 5), () async {
      if (!mounted || _userPaused || widget.controller != controller) {
        return;
      }
      final player = AppMediaKitVideoPlayer.getPlayer(controller);
      if (player == null) return;

      final currentPos = player.state.position;
      final anchor = _seekAnchorPosition;
      final bool hasAdvanced =
          !player.state.buffering &&
          player.state.playing &&
          anchor != null &&
          currentPos > anchor + const Duration(milliseconds: 350);

      if (hasAdvanced) {
        _cancelSeekStallWatchdog();
        return;
      }

      // Soft recovery: re-seek to target and resume play if not user-paused
      try {
        _seekAnchorPosition = currentPos;
        _lastUserSeekAt = DateTime.now();
        await AppMediaKitVideoPlayer.seek(controller, target);
        if (mounted &&
            !_userPaused &&
            widget.controller == controller &&
            !player.state.playing) {
          await player.play();
        }
      } catch (_) {}
    });
  }

  void _safeSeekTo(Duration target, [Duration? knownDuration]) {
    final controller = widget.controller;
    if (!controller.value.isInitialized) return;
    _lastUserSeekAt = DateTime.now();

    final dur = (knownDuration != null && knownDuration > Duration.zero)
        ? knownDuration
        : _effectiveDuration;
    var clamped = target < Duration.zero
        ? Duration.zero
        : (dur > Duration.zero && target > dur ? dur : target);
    if (dur > const Duration(seconds: 1) &&
        clamped >= dur - const Duration(milliseconds: 300)) {
      clamped = dur - const Duration(milliseconds: 300);
    }

    if (dur > Duration.zero && controller.value.duration <= Duration.zero) {
      try {
        controller.value = controller.value.copyWith(duration: dur);
      } catch (_) {}
    }

    // Only update UI position optimistically when safely away from EOF so isNearEnd never misfires
    if (dur <= Duration.zero ||
        clamped < dur - const Duration(milliseconds: 700)) {
      try {
        controller.value = controller.value.copyWith(position: clamped);
      } catch (_) {}
    }

    _isSeeking = true;
    _seekTargetPosition = clamped;
    _seekAnchorPosition = null;
    _startSeekStallWatchdog(controller, clamped);

    AppMediaKitVideoPlayer.seek(controller, clamped).whenComplete(() {
      if (!mounted || widget.controller != controller) return;
      final livePos = AppMediaKitVideoPlayer.getLivePosition(controller);
      if (livePos != null && _seekTargetPosition == clamped) {
        _seekAnchorPosition ??= livePos;
      }
      _isSeeking = false;
    });
  }

  static const MethodChannel _platformChannel = MethodChannel(
    'video.play.in.link_saver/media_scanner',
  );

  static final ThemeData _fullscreenDarkTheme = ThemeData.dark(
    useMaterial3: true,
  ).copyWith(scaffoldBackgroundColor: Colors.black, canvasColor: Colors.black);

  bool _isSystemUiRestored = false;
  late final TransformationController _transformationController;
  late final FocusNode _focusNode;

  bool get _isDesktop =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  bool _showControls = true;
  Timer? _controlsHideTimer;
  double _zoomScale = 1.0;
  BoxFit _videoFit = BoxFit.contain;

  // Desktop Mouse Cursor Auto-Hide
  bool _isMouseCursorHidden = false;
  Timer? _mouseHideTimer;
  double _lastUnmutedVolume = 0.5;

  // Screen Lock State
  bool _isLocked = false;
  bool _showLockOverlay = false;
  Timer? _lockOverlayTimer;

  // Scrubbing & Seeking Tooltip
  bool _isScrubbing = false;
  double _scrubValue = 0.0;
  Duration _scrubTargetDuration = Duration.zero;
  Duration _scrubStartPosition = Duration.zero;
  DateTime _lastScrubFastSeek = DateTime.fromMillisecondsSinceEpoch(0);
  Uint8List? _currentPreviewFrame;
  final Map<int, Uint8List> _previewFrameCache = {};
  bool _isCapturingFrame = false;
  bool _isScrubSeekInFlight = false;
  DateTime _lastPreviewCaptureAt = DateTime.fromMillisecondsSinceEpoch(0);

  void _capturePreviewFrame(Duration target) {
    // Repeated screenshot calls during network stream scrubbing stall Android hardware decoders
    final ds = widget.controller.dataSource.trim().toLowerCase();
    if (ds.startsWith('http://') || ds.startsWith('https://')) {
      return;
    }

    final secondKey = target.inSeconds;
    if (_previewFrameCache.containsKey(secondKey)) {
      final cached = _previewFrameCache[secondKey];
      if (_currentPreviewFrame != cached) {
        _safeSetState(() {
          _currentPreviewFrame = cached;
        });
      }
      return;
    }

    if (_isCapturingFrame || _isScrubSeekInFlight) return;
    final now = DateTime.now();
    if (now.difference(_lastPreviewCaptureAt).inMilliseconds < 600) return;

    _lastPreviewCaptureAt = now;
    _isCapturingFrame = true;

    AppMediaKitVideoPlayer.captureFrame(widget.controller).then((bytes) {
      _isCapturingFrame = false;
      if (bytes != null && bytes.isNotEmpty && mounted && _isScrubbing) {
        _previewFrameCache[secondKey] = bytes;
        if (_previewFrameCache.length > 80) {
          _previewFrameCache.remove(_previewFrameCache.keys.first);
        }
        _safeSetState(() {
          _currentPreviewFrame = bytes;
        });
      }
    }).catchError((_) {
      _isCapturingFrame = false;
    });
  }

  void _performScrubFastSeek(Duration target) {
    final now = DateTime.now();
    if (now.difference(_lastScrubFastSeek).inMilliseconds >= 40) {
      _lastScrubFastSeek = now;
      _lastUserSeekAt = now;
      _isScrubSeekInFlight = true;
      AppMediaKitVideoPlayer.seekFast(widget.controller, target).whenComplete(() {
        _isScrubSeekInFlight = false;
      });
      _capturePreviewFrame(target);
    }
  }

  // Horizontal Drag Seeking HUD
  double _dragAccumulator = 0.0;
  Duration _dragStartPosition = Duration.zero;
  Duration _dragTargetPosition = Duration.zero;
  Duration _dragTotalDuration = Duration.zero;
  bool _showSwipeHUD = false;
  String _swipeHUDText = "";
  String _swipeHUDSubtext = "";
  IconData _swipeHUDIcon = Icons.fast_forward_rounded;
  Timer? _swipeHUDTimer;
  Timer? _doubleTapSeekDebounceTimer;

  // Vertical Drag Brightness & Volume HUD
  double _brightness = 0.5;
  double _volume = 0.5;
  bool _isDraggingLeft = true;
  bool _showBrightnessHUD = false;
  bool _showVolumeHUD = false;
  Timer? _verticalHUDTimer;

  // Lock / Unlock Toast HUD
  bool _showToastHUD = false;
  String _toastHUDText = "";
  IconData _toastHUDIcon = Icons.lock_rounded;
  Timer? _toastHUDTimer;

  // YouTube Style Double Tap Seeking State
  bool _showDoubleTapLeft = false;
  bool _showDoubleTapRight = false;
  Timer? _doubleTapTimer;
  int _doubleTapAccumulatedSeconds = 0;
  Duration? _doubleTapBasePosition;

  // ðŸš€ Playback Speed & 2X Long Press Boost System
  double _currentPlaybackSpeed = 1.0;
  bool _isLongPressBoosting = false;
  late String _activeQuality;
  late String _activeSubtitle;
  late String _activeAudioTrack;

  void _safeSetState(VoidCallback fn) {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase != SchedulerPhase.idle) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(fn);
      });
    } else {
      setState(fn);
    }
  }

  void _zoomByStep(double delta) {
    if (_isLocked) return;
    final newScale = (_zoomScale + delta).clamp(1.0, 5.0);
    if ((newScale - _zoomScale).abs() < 0.01) return;

    setState(() {
      _zoomScale = newScale;
      if (_zoomScale <= 1.0) {
        _transformationController.value = Matrix4.identity();
        _showToast("Zoom: 1.0x (Original)", Icons.zoom_out_rounded);
      } else {
        _transformationController.value = Matrix4.diagonal3Values(
          _zoomScale,
          _zoomScale,
          1.0,
        );
        _showToast(
          "Zoom: ${_zoomScale.toStringAsFixed(1)}x",
          Icons.zoom_in_rounded,
        );
      }
    });
  }

  void _resetZoom() {
    if (_isLocked) return;
    setState(() {
      _zoomScale = 1.0;
      _transformationController.value = Matrix4.identity();
      _showToast("Zoom: 1.0x (Reset)", Icons.zoom_out_rounded);
    });
  }

  void _adjustVolumeDesktop(double delta) {
    if (_isLocked) return;
    final newVol = (_volume + delta).clamp(0.0, 1.0);
    _volume = newVol;
    widget.controller.setVolume(_volume);
    _verticalHUDTimer?.cancel();
    setState(() {
      _showVolumeHUD = true;
      _showBrightnessHUD = false;
    });
    _verticalHUDTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) {
        setState(() {
          _showVolumeHUD = false;
        });
      }
    });
  }

  void _toggleMuteDesktop() {
    if (_isLocked) return;
    if (_volume > 0) {
      _lastUnmutedVolume = _volume;
      _volume = 0.0;
      widget.controller.setVolume(0.0);
      _showToast("Muted", Icons.volume_off_rounded);
    } else {
      _volume = _lastUnmutedVolume > 0 ? _lastUnmutedVolume : 0.5;
      widget.controller.setVolume(_volume);
      _showToast(
        "Unmuted (${(_volume * 100).toInt()}%)",
        Icons.volume_up_rounded,
      );
    }
    _verticalHUDTimer?.cancel();
    setState(() {
      _showVolumeHUD = true;
      _showBrightnessHUD = false;
    });
    _verticalHUDTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) {
        setState(() {
          _showVolumeHUD = false;
        });
      }
    });
  }

  void _seekRelative(int seconds) {
    if (_isLocked) return;
    final val = widget.controller.value;
    if (!val.isInitialized) return;
    final dur = _effectiveDuration;

    final isSessionActive = _doubleTapTimer?.isActive == true && _doubleTapBasePosition != null;
    if (!isSessionActive) {
      final livePos = AppMediaKitVideoPlayer.getLivePosition(widget.controller);
      _doubleTapBasePosition = (livePos != null && livePos > Duration.zero)
          ? livePos
          : val.position;
      _doubleTapAccumulatedSeconds = 0;
    }

    _doubleTapAccumulatedSeconds += seconds;
    final target = _doubleTapBasePosition! + Duration(seconds: _doubleTapAccumulatedSeconds);
    final clamped = target < Duration.zero
        ? Duration.zero
        : (dur > Duration.zero && target > dur ? dur : target);
    _safeSeekTo(clamped, dur);

    _doubleTapTimer?.cancel();
    if (_doubleTapAccumulatedSeconds < 0) {
      setState(() {
        _showDoubleTapLeft = true;
        _showDoubleTapRight = false;
      });
    } else {
      setState(() {
        _showDoubleTapRight = true;
        _showDoubleTapLeft = false;
      });
    }
    _doubleTapTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) {
        setState(() {
          _showDoubleTapLeft = false;
          _showDoubleTapRight = false;
          _doubleTapAccumulatedSeconds = 0;
          _doubleTapBasePosition = null;
        });
      }
    });
  }

  KeyEventResult _handleDesktopKeyEvent(KeyDownEvent event) {
    final key = event.logicalKey;

    // If locked, only allow 'L' or 'Escape' to unlock
    if (_isLocked) {
      if (key == LogicalKeyboardKey.keyL || key == LogicalKeyboardKey.escape) {
        _toggleLock();
        return KeyEventResult.handled;
      }
      _showToast(
        "Screen is locked. Press 'L' to unlock.",
        Icons.lock_outline_rounded,
      );
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.keyK) {
      _togglePlay();
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.keyF ||
        key == LogicalKeyboardKey.f11) {
      _exitFullScreen(context);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.escape) {
      _exitFullScreen(context);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.keyJ) {
      _seekRelative(-10);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _seekRelative(10);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _adjustVolumeDesktop(0.05);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _adjustVolumeDesktop(-0.05);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.keyM) {
      _toggleMuteDesktop();
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.keyL) {
      _toggleLock();
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.keyC ||
        key == LogicalKeyboardKey.keyZ) {
      _cycleFitMode();
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.equal ||
        key == LogicalKeyboardKey.numpadAdd ||
        key == LogicalKeyboardKey.add) {
      _zoomByStep(0.25);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract) {
      _zoomByStep(-0.25);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.digit0 ||
        key == LogicalKeyboardKey.numpad0) {
      _resetZoom();
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.keyN && widget.hasNext) {
      widget.onNext?.call();
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.keyP && widget.hasPrevious) {
      widget.onPrevious?.call();
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.slash ||
        key == LogicalKeyboardKey.keyH) {
      _showShortcutsDialog();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  void _onMouseMove() {
    if (_isMouseCursorHidden || !_showControls) {
      setState(() {
        _isMouseCursorHidden = false;
        _showControls = true;
      });
    }
    _resetMouseHideTimer();
  }

  void _resetMouseHideTimer() {
    _mouseHideTimer?.cancel();
    if (widget.controller.value.isPlaying && !_isLocked) {
      _mouseHideTimer = Timer(const Duration(milliseconds: 2800), () {
        if (mounted &&
            widget.controller.value.isPlaying &&
            !widget.controller.value.isBuffering &&
            !_isLocked) {
          setState(() {
            _showControls = false;
            _isMouseCursorHidden = true;
          });
        }
      });
    }
  }

  void _showShortcutsDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.black.withValues(alpha: 0.88),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
        ),
          title: Row(
            children: const [
              Icon(Icons.keyboard_rounded, color: Colors.tealAccent, size: 24),
              SizedBox(width: 10),
              Text(
                "Keyboard Shortcuts (PC)",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildShortcutRow("Space / K", "Play / Pause"),
                  _buildShortcutRow("F / F11", "Toggle Fullscreen"),
                  _buildShortcutRow("Esc", "Exit Fullscreen / Unlock"),
                  _buildShortcutRow("L", "Lock / Unlock Controls"),
                  _buildShortcutRow("â† / â†’ (or J / L)", "Seek -10s / +10s"),
                  _buildShortcutRow("â†‘ / â†“", "Volume Up / Down (5%)"),
                  _buildShortcutRow("M", "Mute / Unmute"),
                  _buildShortcutRow(
                    "Ctrl + Scroll / (+ / -)",
                    "Zoom In / Out (Pinch)",
                  ),
                  _buildShortcutRow("0", "Reset Zoom (1.0x)"),
                  _buildShortcutRow(
                    "C / Z",
                    "Cycle Fit Mode (Fit/Stretch/Fill)",
                  ),
                  _buildShortcutRow("N / P", "Next / Previous Video"),
                  _buildShortcutRow("Double Click", "Toggle Fullscreen"),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                "Got It",
                style: TextStyle(
                  color: Colors.tealAccent,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
    );
  }

  Widget _buildShortcutRow(String keyCombo, String description) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
            ),
            child: Text(
              keyCombo,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                fontFamily: 'monospace',
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              description,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  bool? _lastAppliedIsPortrait;

  void _onControllerInitCheck() {
    // Keep sensor mode active so device auto-rotates freely in all directions
    if (widget.controller.value.isInitialized && mounted) {
      widget.controller.removeListener(_onControllerInitCheck);
    }
  }

  void _onVideoControllerOrientationCheck() {
    if (_isDesktop || !widget.controller.value.isInitialized) {
      return;
    }
    final isPort = FullscreenSystemUiHelper.isPortraitVideo(
      widget.controller,
      isPortraitHint: widget.isPortrait,
      title: widget.title,
    );
    if (_lastAppliedIsPortrait == isPort) {
      return;
    }
    _lastAppliedIsPortrait = isPort;
    final orientations = isPort
        ? const [DeviceOrientation.portraitUp]
        : const [
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ];
    FullscreenSystemUiHelper.setPreferredOrientations(orientations);
  }

  void _onDoubleTapDown(TapDownDetails details, double screenWidth) {
    if (_isLocked) return;

    final dx = details.globalPosition.dx;
    final val = widget.controller.value;
    if (!val.isInitialized) return;

    final isLeft = dx < (screenWidth * 0.42);
    final isRight = dx > (screenWidth * 0.58);
    if (!isLeft && !isRight) return;

    _lastUserSeekAt = DateTime.now();
    final duration = _effectiveDuration;
    final isSessionActive = _doubleTapTimer?.isActive == true && _doubleTapBasePosition != null;

    if (!isSessionActive) {
      final livePos = AppMediaKitVideoPlayer.getLivePosition(widget.controller);
      _doubleTapBasePosition = (livePos != null && livePos > Duration.zero)
          ? livePos
          : val.position;
      _doubleTapAccumulatedSeconds = 0;
    }

    _doubleTapTimer?.cancel();

    if (isLeft) {
      if (_doubleTapAccumulatedSeconds > 0) {
        final livePos = AppMediaKitVideoPlayer.getLivePosition(widget.controller);
        _doubleTapBasePosition = (livePos != null && livePos > Duration.zero)
            ? livePos
            : val.position;
        _doubleTapAccumulatedSeconds = -10;
      } else {
        _doubleTapAccumulatedSeconds -= 10;
      }
      final target = _doubleTapBasePosition! + Duration(seconds: _doubleTapAccumulatedSeconds);
      final clamped = target < Duration.zero ? Duration.zero : target;
      if (duration <= Duration.zero ||
          clamped < duration - const Duration(milliseconds: 700)) {
        try {
          widget.controller.value = widget.controller.value.copyWith(position: clamped);
        } catch (_) {}
      }
      _doubleTapSeekDebounceTimer?.cancel();
      _doubleTapSeekDebounceTimer = Timer(const Duration(milliseconds: 220), () {
        if (mounted) {
          _safeSeekTo(clamped, duration);
        }
      });

      setState(() {
        _showDoubleTapLeft = true;
        _showDoubleTapRight = false;
      });
    } else {
      if (_doubleTapAccumulatedSeconds < 0) {
        final livePos = AppMediaKitVideoPlayer.getLivePosition(widget.controller);
        _doubleTapBasePosition = (livePos != null && livePos > Duration.zero)
            ? livePos
            : val.position;
        _doubleTapAccumulatedSeconds = 10;
      } else {
        _doubleTapAccumulatedSeconds += 10;
      }
      final target = _doubleTapBasePosition! + Duration(seconds: _doubleTapAccumulatedSeconds);
      final clamped = duration > Duration.zero
          ? (target >= duration
                ? (duration > const Duration(seconds: 1)
                      ? duration - const Duration(milliseconds: 300)
                      : duration)
                : target)
          : target;
      if (duration <= Duration.zero ||
          clamped < duration - const Duration(milliseconds: 700)) {
        try {
          widget.controller.value = widget.controller.value.copyWith(position: clamped);
        } catch (_) {}
      }
      _doubleTapSeekDebounceTimer?.cancel();
      _doubleTapSeekDebounceTimer = Timer(const Duration(milliseconds: 220), () {
        if (mounted) {
          _safeSeekTo(clamped, duration);
        }
      });

      setState(() {
        _showDoubleTapRight = true;
        _showDoubleTapLeft = false;
      });
    }

    _doubleTapTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) {
        setState(() {
          _showDoubleTapLeft = false;
          _showDoubleTapRight = false;
          _doubleTapAccumulatedSeconds = 0;
          _doubleTapBasePosition = null;
        });
      }
    });
  }

  // â”€â”€ Long Press 2X Speed Boost â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  void _onLongPressStart(LongPressStartDetails details) {
    if (_isLocked) return;
    if (!widget.controller.value.isInitialized) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _isLongPressBoosting = true;
    });
    widget.controller.setPlaybackSpeed(2.0);
  }

  void _onLongPressEnd(LongPressEndDetails details) {
    if (_isLocked) return;
    if (!_isLongPressBoosting) return;
    setState(() {
      _isLongPressBoosting = false;
    });
    widget.controller.setPlaybackSpeed(_currentPlaybackSpeed);
  }

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode();
    try {
      WakelockPlus.enable();
    } catch (_) {}
    _activeQuality = widget.selectedQuality;
    _activeSubtitle = widget.selectedSubtitle;
    _activeAudioTrack = widget.selectedAudioTrack;
    _transformationController = TransformationController();

    final bool isPortrait = widget.aspectRatio <= 1.01 ||
        FullscreenSystemUiHelper.isPortraitVideo(
          widget.controller,
          isPortraitHint: widget.isPortrait,
          title: widget.title,
        );
    _lastAppliedIsPortrait = isPortrait;
    if (!_isDesktop) {
      FullscreenSystemUiHelper.enterFullscreen(isPortrait: isPortrait);
    }

    // Apply persisted preferred playback speed
    _currentPlaybackSpeed = PlaybackSettingsService.preferredPlaybackSpeed;
    if ((_currentPlaybackSpeed - 1.0).abs() > 0.01) {
      widget.controller.setPlaybackSpeed(_currentPlaybackSpeed);
    }

    widget.controller.addListener(_checkFullscreenVideoCompletion);
    widget.controller.addListener(_onVideoControllerOrientationCheck);

    // Defer platform channel calls to next frame so transition is butter smooth
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _initSystemLevels();
        _resetMouseHideTimer();
        _startControlsHideTimer();
      }
    });
  }

  @override
  void didUpdateWidget(covariant FullScreenVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      oldWidget.controller.removeListener(_checkFullscreenVideoCompletion);
      oldWidget.controller.removeListener(_onVideoControllerOrientationCheck);
      widget.controller.addListener(_checkFullscreenVideoCompletion);
      widget.controller.addListener(_onVideoControllerOrientationCheck);
      _lastAppliedIsPortrait = null;
      _hasTriggeredAutoNext = false;
      _isScrubbing = false;
      _scrubTargetDuration = Duration.zero;
      _userPaused = !widget.controller.value.isPlaying;
      _lastUserSeekAt = null;
      _doubleTapSeekDebounceTimer?.cancel();
      _cancelSeekStallWatchdog();
      _initSystemLevels();
    }
    if (widget.selectedAudioTrack != oldWidget.selectedAudioTrack) {
      _activeAudioTrack = widget.selectedAudioTrack;
    }
    if (widget.selectedSubtitle != oldWidget.selectedSubtitle) {
      _activeSubtitle = widget.selectedSubtitle;
    }
    if (widget.selectedQuality != oldWidget.selectedQuality) {
      _activeQuality = widget.selectedQuality;
    }
  }

  Future<void> _initSystemLevels() async {
    try {
      final double? b = await _platformChannel.invokeMethod<double>(
        'getBrightness',
      );
      if (b != null && b > 0 && mounted) {
        _brightness = b.clamp(0.01, 1.0);
      }
    } catch (_) {}

    try {
      final double? v = await _platformChannel.invokeMethod<double>(
        'getVolume',
      );
      if (v != null && mounted) {
        _volume = v.clamp(0.0, 1.0);
      } else if (mounted) {
        _volume = widget.controller.value.volume.clamp(0.0, 1.0);
      }
    } catch (_) {
      if (mounted) _volume = widget.controller.value.volume.clamp(0.0, 1.0);
    }
  }

  void _restoreNormalScreenSystemUi() {
    if (_isSystemUiRestored) return;
    _isSystemUiRestored = true;
    try {
      if (!widget.controller.value.isPlaying) {
        WakelockPlus.disable();
      }
    } catch (_) {}
    try {
      if (!kIsWeb && Platform.isAndroid) {
        _platformChannel
            .invokeMethod('resetBrightness')
            .catchError((_) => null);
      }
    } catch (_) {}
    try {
      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        FullscreenSystemUiHelper.exitFullscreen();
      }
    } catch (_) {}
  }

  bool _hasTriggeredAutoNext = false;

  void _checkFullscreenVideoCompletion() {
    if (!mounted || _hasTriggeredAutoNext) return;
    final val = widget.controller.value;
    if (!val.isInitialized) return;

    final liveDur = AppMediaKitVideoPlayer.getLiveDuration(widget.controller);
    final dur = (liveDur != null && liveDur > Duration.zero)
        ? liveDur
        : val.duration;
    final livePos = AppMediaKitVideoPlayer.getLivePosition(widget.controller);
    final pos = (livePos != null && livePos > Duration.zero)
        ? livePos
        : val.position;

    if (_seekTargetPosition != null) {
      if (_userPaused || val.hasError || val.isCompleted) {
        _cancelSeekStallWatchdog();
      } else if ((_seekTargetPosition! - pos).abs() <=
          const Duration(seconds: 15)) {
        if (_seekAnchorPosition == null) {
          _seekAnchorPosition = pos;
        } else if (!val.isBuffering &&
            pos > _seekAnchorPosition! + const Duration(milliseconds: 350)) {
          _cancelSeekStallWatchdog();
        }
      }
    }

    if (FullScreenVideoPlayer.shouldTriggerFullscreenNearEnd(
      isInitialized: val.isInitialized,
      isCompleted: val.isCompleted,
      position: pos,
      duration: dur,
      isPlaying: val.isPlaying,
      isBuffering: val.isBuffering,
      isSeeking: _isSeeking,
      isScrubbing: _isScrubbing,
      lastUserSeekAt: _lastUserSeekAt,
      autoPlayNext: PlaybackSettingsService.autoPlayNext,
    )) {
      if (widget.hasNext) {
        _hasTriggeredAutoNext = true;
        _showToast("Playing next video...", Icons.skip_next_rounded);
        widget.onNext?.call();
      }
    }
  }

  void _exitFullScreen(BuildContext context) {
    if (_isLocked) {
      _showToast(
        "Screen is locked. Press 'L' to unlock.",
        Icons.lock_outline_rounded,
      );
      return;
    }
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    }
    _restoreNormalScreenSystemUi();
  }

  @override
  void dispose() {
    try {
      widget.controller.removeListener(_checkFullscreenVideoCompletion);
      widget.controller.removeListener(_onVideoControllerOrientationCheck);
      widget.controller.removeListener(_onControllerInitCheck);
    } catch (_) {}
    _focusNode.dispose();
    _transformationController.dispose();
    _mouseHideTimer?.cancel();
    _swipeHUDTimer?.cancel();
    _verticalHUDTimer?.cancel();
    _lockOverlayTimer?.cancel();
    _toastHUDTimer?.cancel();
    _doubleTapTimer?.cancel();
    _doubleTapSeekDebounceTimer?.cancel();
    _seekStallWatchdog?.cancel();
    _controlsHideTimer?.cancel();

    _restoreNormalScreenSystemUi();
    super.dispose();
  }

  void _togglePlay() {
    if (_isLocked) return;
    setState(() {
      if (widget.controller.value.isPlaying) {
        _userPaused = true;
        _cancelSeekStallWatchdog();
        widget.controller.pause();
        _cancelControlsHideTimer();
      } else {
        _userPaused = false;
        widget.controller.play();
        _startControlsHideTimer();
      }
    });
  }

  void _cycleFitMode() {
    if (_isLocked) return;
    _transformationController.value = Matrix4.identity();
    setState(() {
      _zoomScale = 1.0;
      if (_videoFit == BoxFit.contain) {
        _videoFit = BoxFit.fill;
      } else if (_videoFit == BoxFit.fill) {
        _videoFit = BoxFit.cover;
      } else {
        _videoFit = BoxFit.contain;
      }
    });
    final label = _videoFit == BoxFit.contain
        ? "Original Fit (Contain)"
        : _videoFit == BoxFit.fill
        ? "Stretch to Screen"
        : "Zoom (Cover Screen)";
    _showToast(label, Icons.aspect_ratio_rounded);
  }

  void _toggleLock() {
    setState(() {
      _isLocked = !_isLocked;
      if (_isLocked) {
        _showControls = false;
        _showLockOverlay = true;
        _startLockOverlayTimer();
        _showToast("Screen Locked", Icons.lock_rounded);
      } else {
        _showControls = true;
        _showLockOverlay = false;
        _lockOverlayTimer?.cancel();
        _showToast("Screen Unlocked", Icons.lock_open_rounded);
      }
    });
  }

  void _startLockOverlayTimer() {
    _lockOverlayTimer?.cancel();
    _lockOverlayTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _isLocked) {
        setState(() {
          _showLockOverlay = false;
        });
      }
    });
  }

  void _startControlsHideTimer() {
    _controlsHideTimer?.cancel();
    if (_showControls && !_isLocked) {
      _controlsHideTimer = Timer(const Duration(milliseconds: 3500), () {
        if (mounted &&
            _showControls &&
            !_isLocked &&
            widget.controller.value.isPlaying &&
            !widget.controller.value.isBuffering &&
            !_isScrubbing) {
          setState(() {
            _showControls = false;
          });
        }
      });
    }
  }

  void _cancelControlsHideTimer() {
    _controlsHideTimer?.cancel();
  }

  void _onScreenTap() {
    if (_isLocked) {
      setState(() {
        _showLockOverlay = !_showLockOverlay;
      });
      if (_showLockOverlay) {
        _startLockOverlayTimer();
      } else {
        _lockOverlayTimer?.cancel();
      }
    } else {
      _cancelControlsHideTimer();
      setState(() {
        _showControls = !_showControls;
      });
      if (_showControls) {
        _startControlsHideTimer();
      }
    }
  }

  void _showToast(String text, IconData icon) {
    _toastHUDTimer?.cancel();
    setState(() {
      _toastHUDText = text;
      _toastHUDIcon = icon;
      _showToastHUD = true;
    });
    _toastHUDTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) {
        setState(() {
          _showToastHUD = false;
        });
      }
    });
  }

  String _formatDuration(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes % 60;
    final seconds = d.inSeconds % 60;
    if (hours > 0) {
      return "$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}";
    }
    return "${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}";
  }

  // â”€â”€ Horizontal Drag (Seek) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  void _onHorizontalDragStart(DragStartDetails details) {
    if (_isLocked) return;
    _dragAccumulator = 0.0;
    _swipeHUDTimer?.cancel();
    final val = widget.controller.value;
    if (val.isInitialized) {
      final livePos = AppMediaKitVideoPlayer.getLivePosition(widget.controller);
      _dragStartPosition = (livePos != null && livePos > Duration.zero)
          ? livePos
          : val.position;
      _dragTargetPosition = _dragStartPosition;
      _dragTotalDuration =
          val.duration > Duration.zero ? val.duration : _effectiveDuration;
    } else {
      _dragStartPosition = Duration.zero;
      _dragTargetPosition = Duration.zero;
      _dragTotalDuration = Duration.zero;
    }
  }

  Duration _computeDragTarget(
    Duration duration,
    int secondsDelta,
  ) {
    final newPos = _dragStartPosition + Duration(seconds: secondsDelta);
    if (newPos < Duration.zero) return Duration.zero;
    if (duration > Duration.zero && newPos >= duration) {
      return duration > const Duration(seconds: 1)
          ? duration - const Duration(milliseconds: 300)
          : duration;
    }
    return newPos;
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    if (_isLocked) return;
    _dragAccumulator += details.primaryDelta ?? 0;

    final val = widget.controller.value;
    if (!val.isInitialized) return;

    final duration = _dragTotalDuration > Duration.zero
        ? _dragTotalDuration
        : (val.duration > Duration.zero ? val.duration : _effectiveDuration);
    if (duration <= Duration.zero) return;

    final secondsDelta = (_dragAccumulator / 65.0 * 10).round();
    final clampedPos = _computeDragTarget(duration, secondsDelta);
    _dragTargetPosition = clampedPos;
    _dragTotalDuration = duration;

    _swipeHUDTimer?.cancel();
    setState(() {
      _showSwipeHUD = true;
      _swipeHUDIcon = secondsDelta >= 0
          ? Icons.fast_forward_rounded
          : Icons.fast_rewind_rounded;
      _swipeHUDText =
          secondsDelta == 0 ? "0s" : "${secondsDelta > 0 ? '+' : ''}${secondsDelta}s";
      _swipeHUDSubtext =
          "${_formatDuration(clampedPos)} / ${_formatDuration(duration)}";
    });
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    if (_isLocked) return;
    if (_dragAccumulator.abs() < 20) {
      _dragAccumulator = 0.0;
      _swipeHUDTimer?.cancel();
      _swipeHUDTimer = Timer(const Duration(milliseconds: 500), () {
        if (mounted) {
          setState(() {
            _showSwipeHUD = false;
          });
        }
      });
      return;
    }

    final val = widget.controller.value;
    if (!val.isInitialized) return;

    final duration = _dragTotalDuration > Duration.zero
        ? _dragTotalDuration
        : (val.duration > Duration.zero ? val.duration : _effectiveDuration);
    if (duration <= Duration.zero) return;

    final secondsDelta = (_dragAccumulator / 65.0 * 10).round();
    if (secondsDelta != 0) {
      _safeSeekTo(_dragTargetPosition, duration);
    }

    _swipeHUDTimer?.cancel();
    _swipeHUDTimer = Timer(const Duration(milliseconds: 850), () {
      if (mounted) {
        setState(() {
          _showSwipeHUD = false;
        });
      }
    });

    _dragAccumulator = 0.0;
  }

  // â”€â”€ Vertical Drag (Left = Brightness, Right = Volume) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  double _lastSentBrightness = -1.0;
  double _lastSentVolume = -1.0;

  void _onVerticalDragStart(DragStartDetails details, double screenWidth) {
    if (_isLocked) return;
    _verticalHUDTimer?.cancel();
    _isDraggingLeft = details.globalPosition.dx < (screenWidth / 2);
  }

  void _onVerticalDragUpdate(DragUpdateDetails details, double screenHeight) {
    if (_isLocked) return;
    final primaryDelta = details.primaryDelta ?? 0.0;
    if (primaryDelta == 0.0) return;
    final delta = -primaryDelta / (screenHeight * 0.6);

    _verticalHUDTimer?.cancel();
    setState(() {
      if (_isDraggingLeft) {
        _brightness = (_brightness + delta).clamp(0.01, 1.0);
        _showBrightnessHUD = true;
        _showVolumeHUD = false;
        if ((_brightness - _lastSentBrightness).abs() >= 0.01 ||
            _brightness <= 0.02 ||
            _brightness >= 0.99) {
          _lastSentBrightness = _brightness;
          _platformChannel.invokeMethod('setBrightness', {
            'brightness': _brightness,
          });
        }
      } else {
        _volume = (_volume + delta).clamp(0.0, 1.0);
        _showVolumeHUD = true;
        _showBrightnessHUD = false;
        if ((_volume - _lastSentVolume).abs() >= 0.01 ||
            _volume <= 0.01 ||
            _volume >= 0.99) {
          _lastSentVolume = _volume;
          if (!kIsWeb && Platform.isAndroid) {
            _platformChannel.invokeMethod('setVolume', {'volume': _volume});
          } else {
            widget.controller.setVolume(_volume);
          }
        }
      }
    });
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    if (_isLocked) return;
    _verticalHUDTimer?.cancel();
    _verticalHUDTimer = Timer(const Duration(milliseconds: 1000), () {
      if (mounted) {
        setState(() {
          _showBrightnessHUD = false;
          _showVolumeHUD = false;
        });
      }
    });
  }

  // â”€â”€ Modal Sheets for Controls (Speed, Quality, Language) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  void _showSpeedSelector(BuildContext context) {
    final speeds = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final screenHeight = MediaQuery.of(context).size.height;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Center(
          child: Container(
            constraints: BoxConstraints(
              maxHeight: isLandscape
                  ? screenHeight * 0.75
                  : screenHeight * 0.55,
              maxWidth: 420,
            ),
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF14141E).withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white24, width: 1.0),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.6),
                  blurRadius: 20,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 6),
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white30,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.speed_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        "Playback Speed",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Colors.white70,
                          size: 18,
                        ),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                const Divider(color: Colors.white12, height: 1),
                Flexible(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: speeds.map((speed) {
                        final isSelected =
                            (_currentPlaybackSpeed - speed).abs() < 0.01;
                        return ChoiceChip(
                          label: Text(
                            speed == 1.0 ? "1.0x (Normal)" : "${speed}x",
                            style: TextStyle(
                              color: isSelected ? Colors.black : Colors.white,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              fontSize: 12.5,
                            ),
                          ),
                          selected: isSelected,
                          selectedColor: Colors.white,
                          backgroundColor: Colors.white.withValues(alpha: 0.1),
                          side: BorderSide(
                            color: isSelected ? Colors.white : Colors.white24,
                            width: 1.0,
                          ),
                          onSelected: (selected) {
                            if (selected) {
                              Navigator.pop(ctx);
                              setState(() {
                                _currentPlaybackSpeed = speed;
                              });
                              widget.controller.setPlaybackSpeed(speed);
                              PlaybackSettingsService.setPreferredPlaybackSpeed(
                                speed,
                              );
                              _showToast(
                                "Speed: ${speed}x",
                                Icons.speed_rounded,
                              );
                            }
                          },
                        );
                      }).toList(),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showQualitySelector(BuildContext context) {
    if (widget.qualities.isEmpty) {
      _showToast("Auto Quality Stream", Icons.hd_rounded);
      return;
    }

    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final screenHeight = MediaQuery.of(context).size.height;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Center(
          child: Container(
            constraints: BoxConstraints(
              maxHeight: isLandscape
                  ? screenHeight * 0.75
                  : screenHeight * 0.55,
              maxWidth: 420,
            ),
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF14141E).withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white24, width: 1.0),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.6),
                  blurRadius: 20,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 6),
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white30,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.hd_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        "Playback Quality",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Colors.white70,
                          size: 18,
                        ),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                const Divider(color: Colors.white12, height: 1),
                Flexible(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: widget.qualities.entries.map((entry) {
                        final isSelected = _activeQuality == entry.key;
                        return InkWell(
                          onTap: () {
                            Navigator.pop(ctx);
                            setState(() => _activeQuality = entry.key);
                            widget.onQualityChanged?.call(
                              entry.key,
                              entry.value,
                            );
                            _showToast(
                              "Quality: ${entry.key}",
                              Icons.hd_rounded,
                            );
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 2.5),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? Colors.white.withValues(alpha: 0.14)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              border: isSelected
                                  ? Border.all(
                                      color: Colors.white38,
                                      width: 1.0,
                                    )
                                  : Border.all(
                                      color: Colors.transparent,
                                      width: 1.0,
                                    ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isSelected
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  color: isSelected
                                      ? Colors.white
                                      : Colors.white38,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    entry.key,
                                    style: TextStyle(
                                      color: isSelected
                                          ? Colors.white
                                          : Colors.white70,
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.w500,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                ),
                                if (isSelected)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.2,
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      "Active",
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showAudioTrackSelector(BuildContext context) {
    if (widget.audioTracks.isEmpty) {
      _showToast("Default Audio Track Active", Icons.translate_rounded);
      return;
    }

    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final screenHeight = MediaQuery.of(context).size.height;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Center(
          child: Container(
            constraints: BoxConstraints(
              maxHeight: isLandscape
                  ? screenHeight * 0.75
                  : screenHeight * 0.55,
              maxWidth: 420,
            ),
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF14141E).withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white24, width: 1.0),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.6),
                  blurRadius: 20,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 6),
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white30,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.translate_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        "Audio Language / Track",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Colors.white70,
                          size: 18,
                        ),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                const Divider(color: Colors.white12, height: 1),
                Flexible(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: widget.audioTracks.map((track) {
                        final isSelected = _activeAudioTrack == track;
                        return InkWell(
                          onTap: () {
                            Navigator.pop(ctx);
                            setState(() => _activeAudioTrack = track);
                            widget.onAudioTrackChanged?.call(track);
                            _showToast(
                              "Audio: $track",
                              Icons.translate_rounded,
                            );
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 2.5),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? Colors.white.withValues(alpha: 0.14)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              border: isSelected
                                  ? Border.all(
                                      color: Colors.white38,
                                      width: 1.0,
                                    )
                                  : Border.all(
                                      color: Colors.transparent,
                                      width: 1.0,
                                    ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isSelected
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  color: isSelected
                                      ? Colors.white
                                      : Colors.white38,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    track,
                                    style: TextStyle(
                                      color: isSelected
                                          ? Colors.white
                                          : Colors.white70,
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.w500,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showSubtitleSelector(BuildContext context) {
    if (widget.subtitles.isEmpty) {
      _showToast(
        "No Subtitles Available",
        Icons.closed_caption_disabled_rounded,
      );
      return;
    }

    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final screenHeight = MediaQuery.of(context).size.height;

    final allSubs = <String, String>{'Off': '', ...widget.subtitles};

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Center(
          child: Container(
            constraints: BoxConstraints(
              maxHeight: isLandscape
                  ? screenHeight * 0.75
                  : screenHeight * 0.55,
              maxWidth: 420,
            ),
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF14141E).withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white24, width: 1.0),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.6),
                  blurRadius: 20,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 6),
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white30,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.closed_caption_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        "Subtitles / Closed Captions",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Colors.white70,
                          size: 18,
                        ),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                const Divider(color: Colors.white12, height: 1),
                Flexible(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: allSubs.entries.map((entry) {
                        final isSelected =
                            _activeSubtitle.toLowerCase() ==
                            entry.key.toLowerCase();
                        return InkWell(
                          onTap: () {
                            Navigator.pop(ctx);
                            setState(() => _activeSubtitle = entry.key);
                            widget.onSubtitleChanged?.call(
                              entry.key,
                              entry.value,
                            );
                            _showToast(
                              entry.key == 'Off'
                                  ? "Subtitles: Off"
                                  : "Subtitles: ${entry.key}",
                              Icons.closed_caption_rounded,
                            );
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 2.5),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? Colors.white.withValues(alpha: 0.14)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              border: isSelected
                                  ? Border.all(
                                      color: Colors.white38,
                                      width: 1.0,
                                    )
                                  : Border.all(
                                      color: Colors.transparent,
                                      width: 1.0,
                                    ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isSelected
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  color: isSelected
                                      ? Colors.redAccent
                                      : Colors.white38,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    entry.key,
                                    style: TextStyle(
                                      color: isSelected
                                          ? Colors.white
                                          : Colors.white70,
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.w500,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                ),
                                if (isSelected && entry.key != 'Off')
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.redAccent.withValues(
                                        alpha: 0.3,
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      "Active",
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;

    return PopScope(
      canPop: !_isLocked,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _isLocked) {
          _showToast(
            "Screen is locked. Press 'L' to unlock.",
            Icons.lock_outline_rounded,
          );
          return;
        }
        if (didPop) {
          _restoreNormalScreenSystemUi();
        }
      },
      child: Focus(
        autofocus: true,
        focusNode: _focusNode,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent) {
            return _handleDesktopKeyEvent(event);
          }
          return KeyEventResult.ignored;
        },
        child: MouseRegion(
          cursor: (_isDesktop && _isMouseCursorHidden && !_showControls)
              ? SystemMouseCursors.none
              : SystemMouseCursors.basic,
          onHover: (_) => _onMouseMove(),
          child: Listener(
            onPointerSignal: (pointerSignal) {
              if (pointerSignal is PointerScrollEvent) {
                if (HardwareKeyboard.instance.isControlPressed) {
                  // Ctrl + Mouse Wheel = Smooth Zoom In / Out
                  if (pointerSignal.scrollDelta.dy < 0) {
                    _zoomByStep(0.25);
                  } else if (pointerSignal.scrollDelta.dy > 0) {
                    _zoomByStep(-0.25);
                  }
                } else {
                  // Regular Mouse Wheel = Volume Up / Down
                  if (pointerSignal.scrollDelta.dy < 0) {
                    _adjustVolumeDesktop(0.05);
                  } else if (pointerSignal.scrollDelta.dy > 0) {
                    _adjustVolumeDesktop(-0.05);
                  }
                }
              }
            },
            child: Theme(
              data: _fullscreenDarkTheme,
              child: Scaffold(
                backgroundColor: Colors.black,
                body: Container(
                  color: Colors.black,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: _onScreenTap,
                    onDoubleTap: () {
                      if (_isDesktop) {
                        _exitFullScreen(context);
                      }
                    },
                    onLongPressStart: _onLongPressStart,
                    onLongPressEnd: _onLongPressEnd,
                    onDoubleTapDown: (details) {
                      if (!_isDesktop) {
                        _onDoubleTapDown(details, screenSize.width);
                      }
                    },
                    onHorizontalDragStart: _onHorizontalDragStart,
                    onHorizontalDragUpdate: _onHorizontalDragUpdate,
                    onHorizontalDragEnd: _onHorizontalDragEnd,
                    onVerticalDragStart: (details) =>
                        _onVerticalDragStart(details, screenSize.width),
                    onVerticalDragUpdate: (details) =>
                        _onVerticalDragUpdate(details, screenSize.height),
                    onVerticalDragEnd: _onVerticalDragEnd,
                    child: Stack(
                      children: [
                        // â”€â”€ Video Stream Surface â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                        Center(
                          child: Container(
                            color: Colors.black,
                            child: SizedBox.expand(
                              child: InteractiveViewer(
                                transformationController:
                                    _transformationController,
                                clipBehavior: Clip.none,
                                minScale: 1.0,
                                maxScale: 5.0,
                                panEnabled: !_isLocked && _zoomScale > 1.02,
                                scaleEnabled: !_isLocked,
                                onInteractionUpdate: (details) {
                                  if (!_isLocked) {
                                    final currentScale =
                                        _transformationController.value
                                            .getMaxScaleOnAxis();
                                    if ((currentScale - _zoomScale).abs() >
                                        0.08) {
                                      _zoomScale = currentScale;
                                      if (_zoomScale > 1.08) {
                                        _showToast(
                                          "Zoom ${_zoomScale.toStringAsFixed(1)}x",
                                          Icons.zoom_in_rounded,
                                        );
                                      } else if ((_zoomScale - 1.0).abs() <=
                                          0.05) {
                                        _showToast(
                                          "Original Size (1.0x)",
                                          Icons.zoom_out_rounded,
                                        );
                                      }
                                    }
                                  }
                                },
                                child: _FullscreenVideoRenderer(
                                  controller: widget.controller,
                                  aspectRatio: widget.aspectRatio,
                                  fit: _videoFit,
                                  ambientModeEnabled: widget.ambientModeEnabled,
                                ),
                              ),
                            ),
                          ),
                        ),

                        // â”€â”€ ðŸš€ 2X Fast Forward Glowing Badge (On Long Press) â”€â”€â”€â”€â”€â”€â”€â”€â”€
                        if (_isLongPressBoosting)
                          Positioned(
                            top: 40,
                            left: 0,
                            right: 0,
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.65),
                                  borderRadius: BorderRadius.circular(28),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.25),
                                    width: 1.0,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.25,
                                      ),
                                      blurRadius: 16,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.fast_forward_rounded,
                                      color: Colors.white.withValues(
                                        alpha: 0.95,
                                      ),
                                      size: 18,
                                    ),
                                    const SizedBox(width: 7),
                                    const Text(
                                      "2X Speed",
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                        // â”€â”€ YouTube Style Left Double-Tap Ripple Overlay (-10s) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                        if (_showDoubleTapLeft && !_isLocked)
                          Positioned(
                            left: 0,
                            top: 0,
                            bottom: 0,
                            width: screenSize.width * 0.45,
                            child: IgnorePointer(
                              child: AnimatedOpacity(
                                opacity: _showDoubleTapLeft ? 1.0 : 0.0,
                                duration: const Duration(milliseconds: 150),
                                child: Container(
                                  decoration: const BoxDecoration(
                                    color: Colors.transparent,
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(
                                        Icons.fast_rewind_rounded,
                                        color: Colors.white,
                                        size: 44,
                                        shadows: [
                                          Shadow(
                                            color: Colors.black54,
                                            blurRadius: 10,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        "-${_doubleTapAccumulatedSeconds != 0 ? _doubleTapAccumulatedSeconds.abs() : 10} Seconds",
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0.5,
                                          shadows: [
                                            Shadow(
                                              color: Colors.black87,
                                              blurRadius: 8,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),

                        // â”€â”€ YouTube Style Right Double-Tap Ripple Overlay (+10s) â”€â”€â”€â”€â”€â”€â”€â”€â”€
                        if (_showDoubleTapRight && !_isLocked)
                          Positioned(
                            right: 0,
                            top: 0,
                            bottom: 0,
                            width: screenSize.width * 0.45,
                            child: IgnorePointer(
                              child: AnimatedOpacity(
                                opacity: _showDoubleTapRight ? 1.0 : 0.0,
                                duration: const Duration(milliseconds: 150),
                                child: Container(
                                  decoration: const BoxDecoration(
                                    color: Colors.transparent,
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(
                                        Icons.fast_forward_rounded,
                                        color: Colors.white,
                                        size: 44,
                                        shadows: [
                                          Shadow(
                                            color: Colors.black54,
                                            blurRadius: 10,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        "+${_doubleTapAccumulatedSeconds != 0 ? _doubleTapAccumulatedSeconds.abs() : 10} Seconds",
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0.5,
                                          shadows: [
                                            Shadow(
                                              color: Colors.black87,
                                              blurRadius: 8,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),

                        // â”€â”€ Horizontal Drag Seeking Overlay HUD â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                        if (_showSwipeHUD && !_isLocked)
                          Center(
                            child: IgnorePointer(
                              child: AnimatedOpacity(
                                opacity: _showSwipeHUD ? 1.0 : 0.0,
                                duration: const Duration(milliseconds: 140),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(
                                      alpha: 0.65,
                                    ),
                                    borderRadius: BorderRadius.circular(22),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.18,
                                      ),
                                      width: 1.0,
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            _swipeHUDIcon,
                                            color: Colors.white,
                                            size: 22,
                                          ),
                                          const SizedBox(width: 7),
                                          Text(
                                            _swipeHUDText,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 17,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.4,
                                              shadows: [
                                                Shadow(
                                                  color: Colors.black54,
                                                  blurRadius: 6,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (_swipeHUDSubtext.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          _swipeHUDSubtext,
                                          style: TextStyle(
                                            color: Colors.white.withValues(
                                              alpha: 0.9,
                                            ),
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            shadows: const [
                                              Shadow(
                                                color: Colors.black54,
                                                blurRadius: 4,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                      if (_dragTotalDuration >
                                          Duration.zero) ...[
                                        const SizedBox(height: 7),
                                        SizedBox(
                                          width: 148,
                                          height: 3.5,
                                          child: ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(2),
                                            child: LinearProgressIndicator(
                                              value: (_dragTargetPosition
                                                          .inMilliseconds /
                                                      _dragTotalDuration
                                                          .inMilliseconds)
                                                  .clamp(0.0, 1.0),
                                              backgroundColor: Colors.white
                                                  .withValues(alpha: 0.2),
                                              valueColor:
                                                  const AlwaysStoppedAnimation<
                                                    Color
                                                  >(Color(0xFFFF3B30)),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),

                        // â”€â”€ Left Side Vertical Drag Brightness Overlay HUD â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                        if (_showBrightnessHUD && !_isLocked)
                          Positioned(
                            left: 32,
                            top: 0,
                            bottom: 0,
                            child: Center(
                              child: AnimatedOpacity(
                                opacity: _showBrightnessHUD ? 1.0 : 0.0,
                                duration: const Duration(milliseconds: 180),
                                child: Container(
                                  width: 46,
                                  height: 165,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                    horizontal: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.65),
                                    borderRadius: BorderRadius.circular(23),
                                    border: Border.all(
                                      color: Colors.white
                                          .withValues(alpha: 0.16),
                                      width: 1.0,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: 0.45),
                                        blurRadius: 18,
                                        spreadRadius: 2,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Icon(
                                        _brightness > 0.6
                                            ? Icons.brightness_7_rounded
                                            : (_brightness > 0.3
                                                ? Icons.brightness_6_rounded
                                                : Icons.brightness_4_rounded),
                                        color: const Color(0xFFFFB300),
                                        size: 21,
                                        shadows: const [
                                          Shadow(
                                            color: Colors.black45,
                                            blurRadius: 6,
                                          ),
                                        ],
                                      ),
                                      Expanded(
                                        child: Padding(
                                          padding:
                                              const EdgeInsets.symmetric(
                                            vertical: 10,
                                          ),
                                          child: Stack(
                                            alignment:
                                                Alignment.bottomCenter,
                                            children: [
                                              Container(
                                                width: 7,
                                                decoration: BoxDecoration(
                                                  color: Colors.white
                                                      .withValues(
                                                          alpha: 0.15),
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          4),
                                                ),
                                              ),
                                              FractionallySizedBox(
                                                heightFactor: _brightness
                                                    .clamp(0.01, 1.0),
                                                child: Container(
                                                  width: 7,
                                                  decoration: BoxDecoration(
                                                    gradient:
                                                        const LinearGradient(
                                                      begin: Alignment
                                                          .bottomCenter,
                                                      end: Alignment
                                                          .topCenter,
                                                      colors: [
                                                        Color(0xFFFF8F00),
                                                        Color(0xFFFFE082),
                                                      ],
                                                    ),
                                                    borderRadius:
                                                        BorderRadius
                                                            .circular(4),
                                                    boxShadow: [
                                                      BoxShadow(
                                                        color: const Color(
                                                                0xFFFFB300)
                                                            .withValues(
                                                                alpha: 0.4),
                                                        blurRadius: 6,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      Text(
                                        "${(_brightness * 100).toInt()}%",
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0.3,
                                          shadows: [
                                            Shadow(
                                              color: Colors.black87,
                                              blurRadius: 6,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),

                        // Right Side Vertical Drag Volume Overlay HUD
                        if (_showVolumeHUD && !_isLocked)
                          Positioned(
                            right: 32,
                            top: 0,
                            bottom: 0,
                            child: Center(
                              child: AnimatedOpacity(
                                opacity: _showVolumeHUD ? 1.0 : 0.0,
                                duration: const Duration(milliseconds: 180),
                                child: Container(
                                  width: 46,
                                  height: 165,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                    horizontal: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.65),
                                    borderRadius: BorderRadius.circular(23),
                                    border: Border.all(
                                      color: Colors.white
                                          .withValues(alpha: 0.16),
                                      width: 1.0,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: 0.45),
                                        blurRadius: 18,
                                        spreadRadius: 2,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Icon(
                                        _volume == 0
                                            ? Icons.volume_off_rounded
                                            : (_volume < 0.35
                                                ? Icons.volume_mute_rounded
                                                : (_volume < 0.7
                                                    ? Icons
                                                        .volume_down_rounded
                                                    : Icons
                                                        .volume_up_rounded)),
                                        color: const Color(0xFF29B6F6),
                                        size: 21,
                                        shadows: const [
                                          Shadow(
                                            color: Colors.black45,
                                            blurRadius: 6,
                                          ),
                                        ],
                                      ),
                                      Expanded(
                                        child: Padding(
                                          padding:
                                              const EdgeInsets.symmetric(
                                            vertical: 10,
                                          ),
                                          child: Stack(
                                            alignment:
                                                Alignment.bottomCenter,
                                            children: [
                                              Container(
                                                width: 7,
                                                decoration: BoxDecoration(
                                                  color: Colors.white
                                                      .withValues(
                                                          alpha: 0.15),
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          4),
                                                ),
                                              ),
                                              FractionallySizedBox(
                                                heightFactor:
                                                    _volume.clamp(0.0, 1.0),
                                                child: Container(
                                                  width: 7,
                                                  decoration: BoxDecoration(
                                                    gradient:
                                                        const LinearGradient(
                                                      begin: Alignment
                                                          .bottomCenter,
                                                      end: Alignment
                                                          .topCenter,
                                                      colors: [
                                                        Color(0xFF0288D1),
                                                        Color(0xFF81D4FA),
                                                      ],
                                                    ),
                                                    borderRadius:
                                                        BorderRadius
                                                            .circular(4),
                                                    boxShadow: [
                                                      BoxShadow(
                                                        color: const Color(
                                                                0xFF29B6F6)
                                                            .withValues(
                                                                alpha: 0.4),
                                                        blurRadius: 6,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      Text(
                                        "${(_volume * 100).toInt()}%",
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0.3,
                                          shadows: [
                                            Shadow(
                                              color: Colors.black87,
                                              blurRadius: 6,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),

                        // â”€â”€ Lock / Unlock State Change Toast HUD â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                        if (_showToastHUD)
                          Center(
                            child: AnimatedOpacity(
                              opacity: _showToastHUD ? 1.0 : 0.0,
                              duration: const Duration(milliseconds: 150),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black87,
                                  borderRadius: BorderRadius.circular(25),
                                  border: Border.all(
                                    color: Colors.white30,
                                    width: 1.0,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.6,
                                      ),
                                      blurRadius: 14,
                                      spreadRadius: 2,
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _toastHUDIcon,
                                      color: Colors.white,
                                      size: 22,
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      _toastHUDText,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 0.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                        // â”€â”€ ðŸ’¬ Subtitle / Closed Caption Overlay â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                        if (widget.activeSubtitleText.isNotEmpty &&
                            _activeSubtitle != "Off")
                          Positioned(
                            bottom: _showControls ? 95 : 36,
                            left: 32,
                            right: 32,
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.78),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: Colors.white12,
                                    width: 0.5,
                                  ),
                                ),
                                child: Text(
                                  widget.activeSubtitleText,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16.0,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.3,
                                    shadows: [
                                      Shadow(
                                        color: Colors.black,
                                        blurRadius: 4,
                                        offset: Offset(1, 1),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),

                        // â”€â”€ Floating Unlock Button (Visible when locked and screen tapped)
                        if (_isLocked && _showLockOverlay)
                          Positioned(
                            left: 32,
                            bottom: 40,
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: _toggleLock,
                                borderRadius: BorderRadius.circular(30),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.25),
                                    borderRadius: BorderRadius.circular(30),
                                    border: Border.all(
                                      color: Colors.white60,
                                      width: 1.0,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.5,
                                        ),
                                        blurRadius: 12,
                                        spreadRadius: 2,
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: const [
                                      Icon(
                                        Icons.lock_open_rounded,
                                        color: Colors.white,
                                        size: 20,
                                      ),
                                      SizedBox(width: 8),
                                      Text(
                                        "UNLOCK",
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 13,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),

                        // â”€â”€ Full Player Controls Overlay (Active when NOT locked & controls visible)
                        // Persistent Buffering Indicator (Always visible in center when buffering, even if controls hide or screen is locked)
                        ValueListenableBuilder<VideoPlayerValue>(
                          valueListenable: widget.controller,
                          builder: (context, value, child) {
                            final isBuffering =
                                (!value.isInitialized ||
                                    (value.isBuffering && !value.isPlaying)) &&
                                !_isScrubbing;
                            if (!isBuffering || (_showControls && !_isLocked)) {
                              return const SizedBox.shrink();
                            }
                            return Center(
                              child: IgnorePointer(
                                child: Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: const BoxDecoration(
                                    color: Colors.black45,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const SizedBox(
                                    width: 36,
                                    height: 36,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 3.0,
                                      valueColor:
                                          AlwaysStoppedAnimation<Color>(
                                        Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),

                        if (_showControls && !_isLocked) ...[
                          Positioned.fill(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: _onScreenTap,
                              child: Container(
                                color: Colors.black.withValues(alpha: 0.38),
                              ),
                            ),
                          ),
                          // Top Header Bar (Full responsive layout with Gradient Scrim)
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            child: Container(
                              padding: EdgeInsets.only(
                                top: MediaQuery.of(context).padding.top + 6,
                                left: 12,
                                right: 12,
                                bottom: 10,
                              ),
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.black87,
                                    Colors.black54,
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Row 1: Back Button, Title (Expanded), Lock Button
                                  Row(
                                    children: [
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(
                                          Icons.arrow_back_rounded,
                                          color: Colors.white,
                                          size: 24,
                                        ),
                                        onPressed: () =>
                                            _exitFullScreen(context),
                                        tooltip: "Back",
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          StringUtils.cleanMediaTitle(
                                            widget.title,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                            shadows: [
                                              Shadow(
                                                color: Colors.black87,
                                                blurRadius: 4,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      // Quick Screen Lock Button
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(
                                          Icons.lock_outline_rounded,
                                          color: Colors.white,
                                          size: 22,
                                        ),
                                        tooltip: "Lock Screen",
                                        onPressed: _toggleLock,
                                      ),
                                    ],
                                  ),

                                  const SizedBox(height: 6),

                                  // Row 2: Smooth Horizontal Scrollable Action Badges / Chips
                                  SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    physics: const BouncingScrollPhysics(),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        // 1. Audio Track / Language Selector
                                        if (widget.audioTracks.isNotEmpty) ...[
                                          InkWell(
                                            onTap: () =>
                                                _showAudioTrackSelector(
                                                  context,
                                                ),
                                            borderRadius: BorderRadius.circular(
                                              16,
                                            ),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 5,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: Colors.white.withValues(
                                                  alpha: 0.18,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(16),
                                                border: Border.all(
                                                  color: Colors.white24,
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(
                                                    Icons.translate_rounded,
                                                    color: Colors.white,
                                                    size: 14,
                                                  ),
                                                  const SizedBox(width: 5),
                                                  Text(
                                                    _activeAudioTrack.length >
                                                            10
                                                        ? "${_activeAudioTrack.substring(0, 9)}.."
                                                        : _activeAudioTrack,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                        ],

                                        // 2. HD Quality Selector
                                        InkWell(
                                          onTap: () =>
                                              _showQualitySelector(context),
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.white.withValues(
                                                alpha: 0.18,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                              border: Border.all(
                                                color: Colors.white24,
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                  Icons.hd_rounded,
                                                  color: Colors.white,
                                                  size: 15,
                                                ),
                                                const SizedBox(width: 5),
                                                Text(
                                                  _activeQuality.contains(
                                                        "Auto",
                                                      )
                                                      ? "Auto"
                                                      : (_activeQuality
                                                                .contains(
                                                                  "1080",
                                                                )
                                                            ? "1080p"
                                                            : (_activeQuality
                                                                      .contains(
                                                                        "720",
                                                                      )
                                                                  ? "720p"
                                                                  : (_activeQuality.contains(
                                                                          "480",
                                                                        )
                                                                        ? "480p"
                                                                        : _activeQuality))),
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),

                                        // 2b. Subtitles / CC Selector Chip
                                        if (widget.subtitles.isNotEmpty) ...[
                                          InkWell(
                                            onTap: () =>
                                                _showSubtitleSelector(context),
                                            borderRadius: BorderRadius.circular(
                                              16,
                                            ),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 5,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: _activeSubtitle != "Off"
                                                    ? Colors.redAccent
                                                          .withValues(
                                                            alpha: 0.35,
                                                          )
                                                    : Colors.white.withValues(
                                                        alpha: 0.18,
                                                      ),
                                                borderRadius:
                                                    BorderRadius.circular(16),
                                                border: Border.all(
                                                  color:
                                                      _activeSubtitle != "Off"
                                                      ? Colors.redAccent
                                                      : Colors.white24,
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    _activeSubtitle != "Off"
                                                        ? Icons
                                                              .closed_caption_rounded
                                                        : Icons
                                                              .closed_caption_outlined,
                                                    color: Colors.white,
                                                    size: 15,
                                                  ),
                                                  const SizedBox(width: 5),
                                                  Text(
                                                    _activeSubtitle != "Off"
                                                        ? _activeSubtitle
                                                        : "CC",
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                        ],

                                        // 3. Playback Speed Selector
                                        InkWell(
                                          onTap: () =>
                                              _showSpeedSelector(context),
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.white.withValues(
                                                alpha: 0.18,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                              border: Border.all(
                                                color: Colors.white24,
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                  Icons.speed_rounded,
                                                  color: Colors.white,
                                                  size: 14,
                                                ),
                                                const SizedBox(width: 5),
                                                Text(
                                                  "${_currentPlaybackSpeed}x",
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),

                                        // 4. Video Aspect Ratio Fit Button (FIT / ZOOM / STRETCH)
                                        GestureDetector(
                                          onTap: _cycleFitMode,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.white.withValues(
                                                alpha: 0.18,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                              border: Border.all(
                                                color: Colors.white24,
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                  Icons.aspect_ratio_rounded,
                                                  color: Colors.white,
                                                  size: 14,
                                                ),
                                                const SizedBox(width: 5),
                                                Text(
                                                  _videoFit == BoxFit.contain
                                                      ? "FIT"
                                                      : _videoFit == BoxFit.fill
                                                      ? "STRETCH"
                                                      : "ZOOM",
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),

                                        // 5. Interactive Zoom Controls (Pinch to Zoom & Clickable Levels)
                                        GestureDetector(
                                          onTap: () {
                                            if (_zoomScale > 1.05) {
                                              _resetZoom();
                                            } else {
                                              _zoomByStep(0.5);
                                            }
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: _zoomScale > 1.05
                                                  ? Colors.deepOrangeAccent
                                                        .withValues(alpha: 0.35)
                                                  : Colors.white.withValues(
                                                      alpha: 0.18,
                                                    ),
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                              border: Border.all(
                                                color: _zoomScale > 1.05
                                                    ? Colors.deepOrangeAccent
                                                    : Colors.white24,
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  _zoomScale > 1.05
                                                      ? Icons
                                                            .zoom_out_map_rounded
                                                      : Icons.zoom_in_rounded,
                                                  color: Colors.white,
                                                  size: 14,
                                                ),
                                                const SizedBox(width: 5),
                                                Text(
                                                  "${_zoomScale.toStringAsFixed(1)}x",
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                                if (_zoomScale > 1.05) ...[
                                                  const SizedBox(width: 4),
                                                  GestureDetector(
                                                    onTap: _resetZoom,
                                                    child: const Icon(
                                                      Icons.close_rounded,
                                                      color: Colors.white70,
                                                      size: 13,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ),

                                        // 7. PC Shortcuts Guide Chip
                                        if (_isDesktop) ...[
                                          const SizedBox(width: 6),
                                          GestureDetector(
                                            onTap: _showShortcutsDialog,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 5,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: Colors.white.withValues(
                                                  alpha: 0.18,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(16),
                                                border: Border.all(
                                                  color: Colors.white24,
                                                ),
                                              ),
                                              child: const Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.keyboard_rounded,
                                                    color: Colors.white,
                                                    size: 14,
                                                  ),
                                                  SizedBox(width: 5),
                                                  Text(
                                                    "KEYS",
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // Play / Pause / Replay Center Controls
                          Align(
                            alignment: Alignment.center,
                            child: ValueListenableBuilder<VideoPlayerValue>(
                              valueListenable: widget.controller,
                              builder: (context, value, child) {
                                final isBuffering = !value.isInitialized ||
                                    (value.isBuffering && !value.isPlaying);
                                final isPlaying = value.isPlaying;
                                final hasPrev =
                                    widget.hasPrevious && widget.onPrevious != null;
                                final hasNxt =
                                    widget.hasNext && widget.onNext != null;

                                return Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    // PREVIOUS VIDEO BUTTON
                                    IconButton(
                                      padding: const EdgeInsets.all(12),
                                      icon: Icon(
                                        Icons.skip_previous_rounded,
                                        color: hasPrev
                                            ? Colors.white
                                            : Colors.white.withValues(alpha: 0.30),
                                        size: 40,
                                      ),
                                      tooltip: hasPrev ? "Previous Video" : null,
                                      onPressed: hasPrev
                                          ? () {
                                              _startControlsHideTimer();
                                              widget.onPrevious?.call();
                                            }
                                          : null,
                                    ),
                                    const SizedBox(width: 44),

                                    // PLAY / PAUSE / BUFFERING CENTER BUTTON
                                    CircleAvatar(
                                      radius: 32,
                                      backgroundColor: Colors.white24,
                                      child: isBuffering
                                          ? const SizedBox(
                                              width: 26,
                                              height: 26,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2.5,
                                                valueColor:
                                                    AlwaysStoppedAnimation<Color>(
                                                  Colors.white,
                                                ),
                                              ),
                                            )
                                          : IconButton(
                                              icon: Icon(
                                                isPlaying
                                                    ? Icons.pause_rounded
                                                    : Icons.play_arrow_rounded,
                                                color: Colors.white,
                                                size: 38,
                                              ),
                                              onPressed: () {
                                                _startControlsHideTimer();
                                                _togglePlay();
                                              },
                                            ),
                                    ),
                                    const SizedBox(width: 44),

                                    // NEXT VIDEO BUTTON
                                    IconButton(
                                      padding: const EdgeInsets.all(12),
                                      icon: Icon(
                                        Icons.skip_next_rounded,
                                        color: hasNxt
                                            ? Colors.white
                                            : Colors.white.withValues(alpha: 0.30),
                                        size: 40,
                                      ),
                                      tooltip: hasNxt ? "Next Video" : null,
                                      onPressed: hasNxt
                                          ? () {
                                              _startControlsHideTimer();
                                              widget.onNext?.call();
                                            }
                                          : null,
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),

                          // Zoom Scale Indicator Badge
                          Positioned(
                            bottom: 76,
                            left: 0,
                            right: 0,
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  "Pinch Zoom: ${(_zoomScale * 100).toInt()}% â€¢ Hold screen for 2X Speed",
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),

                          // Interactive Timeline Seek Bar
                          Positioned(
                            bottom: 16,
                            left: 20,
                            right: 20,
                            child: Row(
                              children: [
                                ValueListenableBuilder<VideoPlayerValue>(
                                  valueListenable: widget.controller,
                                  builder: (context, value, child) {
                                    final position = _isScrubbing
                                        ? _scrubTargetDuration
                                        : value.position;
                                    final duration =
                                        value.duration > Duration.zero
                                        ? value.duration
                                        : _effectiveDuration;

                                    return Text(
                                      "${_formatDuration(position)} / ${_formatDuration(duration)}",
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    );
                                  },
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ValueListenableBuilder<VideoPlayerValue>(
                                    valueListenable: widget.controller,
                                    builder: (context, value, child) {
                                      final totalDur =
                                          value.duration > Duration.zero
                                          ? value.duration
                                          : _effectiveDuration;
                                      final duration = totalDur.inMilliseconds
                                          .toDouble();
                                      final position = value
                                          .position
                                          .inMilliseconds
                                          .toDouble();
                                      final maxVal = duration > 0
                                          ? duration
                                          : 1.0;
                                      final currentVal = _isScrubbing
                                          ? _scrubValue.clamp(0.0, maxVal)
                                          : position.clamp(0.0, maxVal);

                                      return LayoutBuilder(
                                        builder: (context, constraints) {
                                          final scrubFraction = maxVal > 0
                                              ? (currentVal / maxVal).clamp(
                                                  0.0,
                                                  1.0,
                                                )
                                              : 0.0;
                                          final thumbX =
                                              scrubFraction *
                                              constraints.maxWidth;
                                          const cardWidth = 154.0;
                                          final cardLeft =
                                              (thumbX - cardWidth / 2).clamp(
                                                0.0,
                                                (constraints.maxWidth -
                                                        cardWidth)
                                                    .clamp(
                                                      0.0,
                                                      double.infinity,
                                                    ),
                                              );

                                          return Stack(
                                            clipBehavior: Clip.none,
                                            alignment: Alignment.centerLeft,
                                            children: [
                                              // Floating YouTube-Style Preview Card above thumb
                                              if (_isScrubbing)
                                                Positioned(
                                                  left: cardLeft,
                                                  bottom: 42,
                                                  child: _buildTimelinePreviewCard(
                                                    targetDuration:
                                                        _scrubTargetDuration,
                                                    totalDuration: totalDur,
                                                    delta:
                                                        _scrubTargetDuration -
                                                        _scrubStartPosition,
                                                    thumbnailUrl:
                                                        widget.thumbnailUrl,
                                                  ),
                                                ),

                                              SliderTheme(
                                                data: SliderThemeData(
                                                  trackHeight: 3.5,
                                                  activeTrackColor:
                                                      Colors.white,
                                                  inactiveTrackColor:
                                                      Colors.white24,
                                                  thumbColor: Colors.white,
                                                  overlayColor: Colors.white
                                                      .withValues(alpha: 0.2),
                                                  thumbShape:
                                                      const RoundSliderThumbShape(
                                                        enabledThumbRadius: 6.0,
                                                      ),
                                                  overlayShape:
                                                      const RoundSliderOverlayShape(
                                                        overlayRadius: 14.0,
                                                      ),
                                                ),
                                                child: Slider(
                                                  value: currentVal,
                                                  min: 0.0,
                                                  max: maxVal,
                                                  onChangeStart: (val) {
                                                    _cancelControlsHideTimer();
                                                    final currentLive =
                                                        AppMediaKitVideoPlayer.getLivePosition(
                                                          widget.controller,
                                                        ) ??
                                                        widget
                                                            .controller
                                                            .value
                                                            .position;
                                                    _safeSetState(() {
                                                      _isScrubbing = true;
                                                      _scrubValue = val;
                                                      _scrubStartPosition =
                                                          currentLive;
                                                      _scrubTargetDuration =
                                                          Duration(
                                                            milliseconds: val
                                                                .toInt(),
                                                          );
                                                    });
                                                    HapticFeedback.selectionClick();
                                                    _performScrubFastSeek(
                                                      _scrubTargetDuration,
                                                    );
                                                  },
                                                  onChanged: (val) {
                                                    final target = Duration(
                                                      milliseconds: val.toInt(),
                                                    );
                                                    _safeSetState(() {
                                                      _scrubValue = val;
                                                      _scrubTargetDuration =
                                                          target;
                                                    });
                                                    _performScrubFastSeek(
                                                      target,
                                                    );
                                                  },
                                                  onChangeEnd: (val) {
                                                    final target = Duration(
                                                      milliseconds: val.toInt(),
                                                    );
                                                    _safeSeekTo(
                                                      target,
                                                      _effectiveDuration,
                                                    );
                                                    _safeSetState(() {
                                                      _isScrubbing = false;
                                                      _currentPreviewFrame = null;
                                                    });
                                                    _startControlsHideTimer();
                                                  },
                                                ),
                                              ),
                                            ],
                                          );
                                        },
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                IconButton(
                                  icon: const Icon(
                                    Icons.fullscreen_exit_rounded,
                                    color: Colors.white,
                                    size: 24,
                                  ),
                                  onPressed: () => _exitFullScreen(context),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTimelinePreviewCard({
    required Duration targetDuration,
    required Duration totalDuration,
    required Duration delta,
    String? thumbnailUrl,
  }) {
    final isForward = delta.inMilliseconds >= 0;
    final absDelta = Duration(milliseconds: delta.inMilliseconds.abs());
    final deltaText = "${isForward ? '+' : '-'}${_formatDuration(absDelta)}";

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 164,
          decoration: BoxDecoration(
            color: const Color(0xF2121216),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.30),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.80),
                blurRadius: 20,
                spreadRadius: 2,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 16:9 Live frame / Thumbnail preview viewport (Clean YouTube style without play button)
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (_currentPreviewFrame != null)
                      Image.memory(
                        _currentPreviewFrame!,
                        gaplessPlayback: true,
                        fit: BoxFit.cover,
                      )
                    else if (thumbnailUrl != null && thumbnailUrl.isNotEmpty)
                      CachedNetworkImage(
                        imageUrl: thumbnailUrl,
                        fit: BoxFit.cover,
                        memCacheWidth: 320,
                        placeholder: (context, url) =>
                            _buildPreviewPlaceholder(),
                        errorWidget: (context, url, error) =>
                            _buildPreviewPlaceholder(),
                      )
                    else
                      _buildPreviewPlaceholder(),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.55),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 5,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.70),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.25),
                            width: 0.6,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 5,
                              height: 5,
                              decoration: const BoxDecoration(
                                color: Color(0xFFFF0055),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Text(
                              "PREVIEW",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 8.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Target time & delta indicator
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _formatDuration(targetDuration),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          isForward
                              ? Icons.fast_forward_rounded
                              : Icons.fast_rewind_rounded,
                          size: 11,
                          color: isForward
                              ? const Color(0xFF00E676)
                              : const Color(0xFFFF9100),
                        ),
                        const SizedBox(width: 3),
                        Text(
                          "$deltaText (${_formatDuration(totalDuration)})",
                          style: TextStyle(
                            color: isForward
                                ? const Color(0xFF00E676)
                                : const Color(0xFFFF9100),
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        CustomPaint(
          size: const Size(12, 6),
          painter: _TrianglePointerPainter(color: const Color(0xF2121216)),
        ),
      ],
    );
  }

  Widget _buildPreviewPlaceholder() {
    return Container(
      color: const Color(0xFF1E1E24),
      child: Center(
        child: Icon(
          Icons.movie_filter_rounded,
          color: Colors.white.withValues(alpha: 0.35),
          size: 26,
        ),
      ),
    );
  }
}

/// ðŸš€ Isolated high-performance video surface for fullscreen rendering.
/// Only rebuilds when initialization status, aspect ratio, or error changes,
/// eliminating all 60fps frame-tick rebuild overhead during smooth playback.
class _FullscreenVideoRenderer extends StatefulWidget {
  final VideoPlayerController controller;
  final BoxFit fit;
  final double aspectRatio;
  final bool ambientModeEnabled;

  const _FullscreenVideoRenderer({
    required this.controller,
    required this.fit,
    required this.aspectRatio,
    this.ambientModeEnabled = true,
  });

  @override
  State<_FullscreenVideoRenderer> createState() =>
      _FullscreenVideoRendererState();
}

class _FullscreenVideoRendererState extends State<_FullscreenVideoRenderer> {
  bool _isInitialized = false;
  bool _hasError = false;
  late double _aspectRatio;
  Size _size = Size.zero;

  @override
  void initState() {
    super.initState();
    _aspectRatio = widget.aspectRatio;
    _syncState();
    widget.controller.addListener(_checkStateChanges);
  }

  @override
  void didUpdateWidget(covariant _FullscreenVideoRenderer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_checkStateChanges);
      _syncState();
      widget.controller.addListener(_checkStateChanges);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_checkStateChanges);
    super.dispose();
  }

  void _syncState() {
    final val = widget.controller.value;
    _isInitialized = val.isInitialized;
    _hasError = val.hasError;

    // Check underlying MPV Native Player state directly for real decoded stream width & height
    double? realW;
    double? realH;
    try {
      final mpv = AppMediaKitVideoPlayer.getPlayer(widget.controller);
      if (mpv != null) {
        final w = mpv.state.width ?? mpv.state.videoParams.dw ?? mpv.state.videoParams.w;
        final h = mpv.state.height ?? mpv.state.videoParams.dh ?? mpv.state.videoParams.h;
        if (w != null && h != null && w > 0 && h > 0) {
          realW = w.toDouble();
          realH = h.toDouble();
        }
      }
    } catch (_) {}

    if (realW != null && realH != null && realW > 0 && realH > 0) {
      _size = Size(realW, realH);
      _aspectRatio = realW / realH;
    } else if (val.size.width > 0 && val.size.height > 0) {
      _size = val.size;
      _aspectRatio = val.size.width / val.size.height;
    } else if (val.aspectRatio > 0) {
      _aspectRatio = val.aspectRatio;
      _size = Size(_aspectRatio * 1080, 1080);
    } else {
      _aspectRatio = widget.aspectRatio;
      _size = Size(_aspectRatio * 1080, 1080);
    }
  }

  void _checkStateChanges() {
    final val = widget.controller.value;
    final newInit = val.isInitialized;
    final newError = val.hasError;

    double? realW;
    double? realH;
    try {
      final mpv = AppMediaKitVideoPlayer.getPlayer(widget.controller);
      if (mpv != null) {
        final w = mpv.state.width ?? mpv.state.videoParams.dw ?? mpv.state.videoParams.w;
        final h = mpv.state.height ?? mpv.state.videoParams.dh ?? mpv.state.videoParams.h;
        if (w != null && h != null && w > 0 && h > 0) {
          realW = w.toDouble();
          realH = h.toDouble();
        }
      }
    } catch (_) {}

    final Size newSize;
    final double newAspect;
    if (realW != null && realH != null && realW > 0 && realH > 0) {
      newSize = Size(realW, realH);
      newAspect = realW / realH;
    } else if (val.size.width > 0 && val.size.height > 0) {
      newSize = val.size;
      newAspect = val.size.width / val.size.height;
    } else if (val.aspectRatio > 0) {
      newAspect = val.aspectRatio;
      newSize = Size(newAspect * 1080, 1080);
    } else {
      newAspect = 16 / 9;
      newSize = const Size(1920, 1080);
    }

    if (newInit != _isInitialized ||
        newError != _hasError ||
        (newAspect - _aspectRatio).abs() > 0.01 ||
        newSize != _size) {
      if (mounted) {
        setState(() {
          _isInitialized = newInit;
          _hasError = newError;
          _size = newSize;
          _aspectRatio = newAspect;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized || _hasError) {
      return Container(
        color: Colors.black,
        alignment: Alignment.center,
        child: const CircularProgressIndicator(
          strokeWidth: 2.5,
          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
        ),
      );
    }

    final double effectiveAspect = (_size.width > 0 && _size.height > 0)
        ? (_size.width / _size.height)
        : (_aspectRatio > 0 ? _aspectRatio : widget.aspectRatio);

    // Standard Fit (BoxFit.contain) - perfectly fills the screen with genuine natural aspect ratio,
    // and fills any extra letterbox/pillarbox space with Live Ambient Spill.
    if (widget.fit == BoxFit.contain) {
      return Container(
        color: Colors.black,
        alignment: Alignment.center,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (widget.ambientModeEnabled)
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: ClipRect(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Opacity(
                            opacity: 0.90,
                            child: ColorFiltered(
                              colorFilter: const ColorFilter.matrix(<double>[
                                1.25, -0.12, -0.12, 0, 8,
                                -0.12, 1.25, -0.12, 0, 8,
                                -0.12, -0.12, 1.25, 0, 8,
                                0, 0, 0, 1, 0,
                              ]),
                              child: ImageFiltered(
                                imageFilter: ImageFilter.blur(
                                  sigmaX: 30.0,
                                  sigmaY: 30.0,
                                  tileMode: TileMode.clamp,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.cover,
                                  clipBehavior: Clip.hardEdge,
                                  child: SizedBox(
                                    width: 320 * effectiveAspect,
                                    height: 320,
                                    child: VideoPlayer(widget.controller),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Container(color: Colors.black.withValues(alpha: 0.20)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            Center(
              child: AspectRatio(
                aspectRatio: effectiveAspect,
                child: RepaintBoundary(child: VideoPlayer(widget.controller)),
              ),
            ),
          ],
        ),
      );
    }

    // Zoom (BoxFit.cover) or Stretch (BoxFit.fill) - scales cleanly to fill screen
    final double renderW = effectiveAspect >= 1.0 ? 1920.0 : 1080.0;
    final double renderH = renderW / effectiveAspect;

    return Container(
      color: Colors.black,
      alignment: Alignment.center,
      child: SizedBox.expand(
        child: FittedBox(
          fit: widget.fit,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(
            width: renderW,
            height: renderH,
            child: AspectRatio(
              aspectRatio: effectiveAspect,
              child: RepaintBoundary(child: VideoPlayer(widget.controller)),
            ),
          ),
        ),
      ),
    );
  }
}

class _TrianglePointerPainter extends CustomPainter {
  final Color color;
  const _TrianglePointerPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _TrianglePointerPainter oldDelegate) =>
      oldDelegate.color != color;
}
