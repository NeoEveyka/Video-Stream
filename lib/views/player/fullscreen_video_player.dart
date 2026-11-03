import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../services/playback_settings_service.dart';
import '../../services/app_media_kit_video_player.dart';
import '../../utils/string_utils.dart';

enum FullScreenOrientationMode {
  sensor,
  landscape,
  landscapeLeft,
  landscapeRight,
  portrait,
}

class FullScreenVideoPlayer extends StatefulWidget {
  final VideoPlayerController controller;
  final bool isPortrait;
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

  const FullScreenVideoPlayer({
    super.key,
    required this.controller,
    required this.isPortrait,
    this.title = '',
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

  @override
  State<FullScreenVideoPlayer> createState() => _FullScreenVideoPlayerState();
}

class _FullScreenVideoPlayerState extends State<FullScreenVideoPlayer> {
  Duration get _effectiveDuration {
    if (widget.controller.value.isInitialized && widget.controller.value.duration > Duration.zero) {
      return widget.controller.value.duration;
    }
    final liveDur = AppMediaKitVideoPlayer.getLiveDuration(widget.controller);
    if (liveDur != null && liveDur > Duration.zero) {
      return liveDur;
    }
    if (widget.fallbackDuration != null && widget.fallbackDuration! > Duration.zero) {
      return widget.fallbackDuration!;
    }
    return Duration.zero;
  }

  void _safeSeekTo(Duration target, [Duration? knownDuration]) {
    final controller = widget.controller;
    if (!controller.value.isInitialized) return;
    final dur = (knownDuration != null && knownDuration > Duration.zero)
        ? knownDuration
        : _effectiveDuration;
    if (dur > Duration.zero && controller.value.duration <= Duration.zero) {
      try {
        controller.value = controller.value.copyWith(duration: dur);
      } catch (_) {}
    }
    AppMediaKitVideoPlayer.seek(controller, target);
    try {
      controller.seekTo(target);
    } catch (_) {}
  }

  static const MethodChannel _platformChannel =
      MethodChannel('video.play.in.link_saver/media_scanner');

  static final ThemeData _fullscreenDarkTheme = ThemeData.dark(useMaterial3: true).copyWith(
    scaffoldBackgroundColor: Colors.black,
    canvasColor: Colors.black,
  );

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

  // Horizontal Drag Seeking HUD
  double _dragAccumulator = 0.0;
  bool _showSwipeHUD = false;
  String _swipeHUDText = "";
  String _swipeHUDSubtext = "";
  IconData _swipeHUDIcon = Icons.fast_forward_rounded;
  Timer? _swipeHUDTimer;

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

  // 🚀 Playback Speed & 2X Long Press Boost System
  double _currentPlaybackSpeed = 1.0;
  bool _isLongPressBoosting = false;
  late String _activeQuality;
  late String _activeSubtitle;
  late String _activeAudioTrack;
  late FullScreenOrientationMode _orientationMode;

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

  bool _userOverrodeOrientation = false;

  void _applyOrientation(FullScreenOrientationMode mode) {
    _orientationMode = mode;
    if (_isDesktop) return; // Desktop window size is managed by OS windowing
    switch (mode) {
      case FullScreenOrientationMode.sensor:
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
        ]);
        break;
      case FullScreenOrientationMode.landscape:
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
        break;
      case FullScreenOrientationMode.landscapeLeft:
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeLeft,
        ]);
        break;
      case FullScreenOrientationMode.landscapeRight:
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeRight,
        ]);
        break;
      case FullScreenOrientationMode.portrait:
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
        ]);
        break;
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
        _transformationController.value = Matrix4.diagonal3Values(_zoomScale, _zoomScale, 1.0);
        _showToast("Zoom: ${_zoomScale.toStringAsFixed(1)}x", Icons.zoom_in_rounded);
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
      _showToast("Unmuted (${(_volume * 100).toInt()}%)", Icons.volume_up_rounded);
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
    final livePos = AppMediaKitVideoPlayer.getLivePosition(widget.controller);
    final pos = (livePos != null && livePos > Duration.zero) ? livePos : val.position;
    final dur = _effectiveDuration;
    final target = pos + Duration(seconds: seconds);
    final clamped = target < Duration.zero
        ? Duration.zero
        : (dur > Duration.zero && target > dur ? dur : target);
    _safeSeekTo(clamped, dur);

    _doubleTapTimer?.cancel();
    if (seconds < 0) {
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
      _showToast("Screen is locked. Press 'L' to unlock.", Icons.lock_outline_rounded);
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.keyK) {
      _togglePlay();
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.keyF || key == LogicalKeyboardKey.f11) {
      _exitFullScreen(context);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.escape) {
      _exitFullScreen(context);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.keyJ) {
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
    } else if (key == LogicalKeyboardKey.keyC || key == LogicalKeyboardKey.keyZ) {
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
        if (mounted && widget.controller.value.isPlaying && !_isLocked) {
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
      builder: (ctx) => BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: AlertDialog(
          backgroundColor: const Color(0xFF1E1E2E).withValues(alpha: 0.95),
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
                style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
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
                  _buildShortcutRow("← / → (or J / L)", "Seek -10s / +10s"),
                  _buildShortcutRow("↑ / ↓", "Volume Up / Down (5%)"),
                  _buildShortcutRow("M", "Mute / Unmute"),
                  _buildShortcutRow("Ctrl + Scroll / (+ / -)", "Zoom In / Out (Pinch)"),
                  _buildShortcutRow("0", "Reset Zoom (1.0x)"),
                  _buildShortcutRow("C / Z", "Cycle Fit Mode (Fit/Stretch/Fill)"),
                  _buildShortcutRow("N / P", "Next / Previous Video"),
                  _buildShortcutRow("Double Click", "Toggle Fullscreen"),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text("Got It", style: TextStyle(color: Colors.tealAccent, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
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
              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600, fontFamily: 'monospace'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              description,
              textAlign: TextAlign.right,
              style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  void _onControllerInitCheck() {
    // Keep sensor mode active so device auto-rotates freely in all directions
    if (widget.controller.value.isInitialized && mounted) {
      widget.controller.removeListener(_onControllerInitCheck);
    }
  }

  void _onVideoControllerOrientationCheck() {
    if (_userOverrodeOrientation || _isDesktop || !widget.controller.value.isInitialized) return;
    final val = widget.controller.value;
    bool? isPort;
    if (val.size.width > 0 && val.size.height > 0) {
      isPort = val.size.height > val.size.width;
    } else if (val.aspectRatio > 0) {
      isPort = val.aspectRatio < 0.98;
    }
    if (isPort != null) {
      final desired = isPort
          ? FullScreenOrientationMode.portrait
          : FullScreenOrientationMode.landscape;
      if (_orientationMode != desired &&
          _orientationMode != FullScreenOrientationMode.sensor &&
          _orientationMode != FullScreenOrientationMode.landscapeLeft &&
          _orientationMode != FullScreenOrientationMode.landscapeRight) {
        _applyOrientation(desired);
        if (mounted) setState(() {});
      }
    }
  }

  void _cycleOrientationMode() {
    if (_isLocked) return;
    _userOverrodeOrientation = true;
    HapticFeedback.selectionClick();
    setState(() {
      if (_orientationMode == FullScreenOrientationMode.landscape) {
        _applyOrientation(FullScreenOrientationMode.portrait);
        _showToast("Orientation: Portrait", Icons.stay_current_portrait_rounded);
      } else if (_orientationMode == FullScreenOrientationMode.portrait) {
        _applyOrientation(FullScreenOrientationMode.sensor);
        _showToast("Orientation: Auto-Rotate (Sensor)", Icons.screen_rotation_rounded);
      } else if (_orientationMode == FullScreenOrientationMode.sensor) {
        _applyOrientation(FullScreenOrientationMode.landscapeLeft);
        _showToast("Orientation: Landscape (Left)", Icons.rotate_left_rounded);
      } else if (_orientationMode == FullScreenOrientationMode.landscapeLeft) {
        _applyOrientation(FullScreenOrientationMode.landscapeRight);
        _showToast("Orientation: Landscape (Right)", Icons.rotate_right_rounded);
      } else {
        _applyOrientation(FullScreenOrientationMode.landscape);
        _showToast("Orientation: Landscape (Auto)", Icons.landscape_rounded);
      }
    });
  }

  void _onDoubleTapDown(TapDownDetails details, double screenWidth) {
    if (_isLocked) return;

    final dx = details.globalPosition.dx;
    final val = widget.controller.value;
    if (!val.isInitialized) return;

    _doubleTapTimer?.cancel();

    if (dx < (screenWidth * 0.42)) {
      final livePos = AppMediaKitVideoPlayer.getLivePosition(widget.controller);
      final pos = (livePos != null && livePos > Duration.zero) ? livePos : val.position;
      final target = pos - const Duration(seconds: 10);
      _safeSeekTo(target < Duration.zero ? Duration.zero : target, _effectiveDuration);

      setState(() {
        _showDoubleTapLeft = true;
        _showDoubleTapRight = false;
      });
    } else if (dx > (screenWidth * 0.58)) {
      final livePos = AppMediaKitVideoPlayer.getLivePosition(widget.controller);
      final pos = (livePos != null && livePos > Duration.zero) ? livePos : val.position;
      final duration = _effectiveDuration;
      final target = pos + const Duration(seconds: 10);
      final clamped = duration > Duration.zero
          ? (target >= duration
              ? (duration > const Duration(seconds: 1)
                  ? duration - const Duration(milliseconds: 300)
                  : duration)
              : target)
          : target;
      _safeSeekTo(clamped, duration);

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
        });
      }
    });
  }

  // ── Long Press 2X Speed Boost ──────────────────────────────────────────────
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

    if (!_isDesktop) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
      ));

      _orientationMode = widget.isPortrait
          ? FullScreenOrientationMode.portrait
          : FullScreenOrientationMode.landscape;
      _applyOrientation(_orientationMode);
    } else {
      _orientationMode = FullScreenOrientationMode.landscape;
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
      final double? b = await _platformChannel.invokeMethod<double>('getBrightness');
      if (b != null && b > 0 && mounted) {
        _brightness = b.clamp(0.01, 1.0);
      }
    } catch (_) {}

    try {
      final double? v = await _platformChannel.invokeMethod<double>('getVolume');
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
        _platformChannel.invokeMethod('resetBrightness').catchError((_) => null);
      }
    } catch (_) {}
    try {
      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
        ]);
        SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: Colors.black,
          systemNavigationBarIconBrightness: Brightness.light,
        ));
      }
    } catch (_) {}
  }

  bool _hasTriggeredAutoNext = false;

  void _checkFullscreenVideoCompletion() {
    if (!mounted || _hasTriggeredAutoNext) return;
    final val = widget.controller.value;
    if (val.isInitialized && val.duration > Duration.zero) {
      final isNearEnd = val.position >= val.duration ||
          (val.duration.inMilliseconds - val.position.inMilliseconds).abs() <= 650;
      if (isNearEnd && !val.isPlaying && !val.isBuffering && PlaybackSettingsService.autoPlayNext) {
        if (widget.hasNext) {
          _hasTriggeredAutoNext = true;
          widget.onNext?.call();
        }
      }
    }
  }

  void _exitFullScreen(BuildContext context) {
    if (_isLocked) {
      _showToast("Screen is locked. Press 'L' to unlock.", Icons.lock_outline_rounded);
      return;
    }
    _restoreNormalScreenSystemUi();
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    }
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
    _controlsHideTimer?.cancel();

    _restoreNormalScreenSystemUi();
    super.dispose();
  }

  void _togglePlay() {
    if (_isLocked) return;
    setState(() {
      if (widget.controller.value.isPlaying) {
        widget.controller.pause();
        _cancelControlsHideTimer();
      } else {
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
        if (mounted && _showControls && !_isLocked && widget.controller.value.isPlaying && !_isScrubbing) {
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

  // ── Horizontal Drag (Seek) ──────────────────────────────────────────────────
  void _onHorizontalDragStart(DragStartDetails details) {
    if (_isLocked) return;
    _dragAccumulator = 0.0;
    _swipeHUDTimer?.cancel();
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    if (_isLocked) return;
    _dragAccumulator += details.primaryDelta ?? 0;

    final val = widget.controller.value;
    if (!val.isInitialized) return;

    final duration = val.duration > Duration.zero ? val.duration : _effectiveDuration;
    if (duration <= Duration.zero) return;

    final secondsDelta = (_dragAccumulator / 70.0 * 10).round();
    if (secondsDelta == 0) return;

    final newPos = val.position + Duration(seconds: secondsDelta);
    final clampedPos = newPos < Duration.zero
        ? Duration.zero
        : (newPos > duration ? duration : newPos);

    _swipeHUDTimer?.cancel();
    setState(() {
      _showSwipeHUD = true;
      _swipeHUDIcon = secondsDelta > 0 ? Icons.fast_forward_rounded : Icons.fast_rewind_rounded;
      _swipeHUDText = "${secondsDelta > 0 ? '+' : ''}${secondsDelta}s";
      _swipeHUDSubtext = "${_formatDuration(clampedPos)} / ${_formatDuration(duration)}";
    });
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    if (_isLocked) return;
    if (_dragAccumulator.abs() < 25) {
      _dragAccumulator = 0.0;
      _swipeHUDTimer?.cancel();
      _swipeHUDTimer = Timer(const Duration(milliseconds: 600), () {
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

    final duration = val.duration > Duration.zero ? val.duration : _effectiveDuration;
    if (duration <= Duration.zero) return;

    final secondsDelta = (_dragAccumulator / 70.0 * 10).round();
    if (secondsDelta != 0) {
      final livePos = AppMediaKitVideoPlayer.getLivePosition(widget.controller);
      final currentPos = (livePos != null && livePos > Duration.zero) ? livePos : val.position;
      final newPos = currentPos + Duration(seconds: secondsDelta);
      final clampedPos = newPos < Duration.zero
          ? Duration.zero
          : (duration > Duration.zero && newPos >= duration
              ? (duration > const Duration(seconds: 1)
                  ? duration - const Duration(milliseconds: 300)
                  : duration)
              : newPos);

      _safeSeekTo(clampedPos, duration);
    }

    _swipeHUDTimer?.cancel();
    _swipeHUDTimer = Timer(const Duration(milliseconds: 1100), () {
      if (mounted) {
        setState(() {
          _showSwipeHUD = false;
        });
      }
    });

    _dragAccumulator = 0.0;
  }

  // ── Vertical Drag (Left = Brightness, Right = Volume) ───────────────────────
  void _onVerticalDragStart(DragStartDetails details, double screenWidth) {
    if (_isLocked) return;
    _verticalHUDTimer?.cancel();
    _isDraggingLeft = details.globalPosition.dx < (screenWidth / 2);
  }

  void _onVerticalDragUpdate(DragUpdateDetails details, double screenHeight) {
    if (_isLocked) return;
    final delta = -details.primaryDelta! / (screenHeight * 0.6);

    _verticalHUDTimer?.cancel();
    setState(() {
      if (_isDraggingLeft) {
        _brightness = (_brightness + delta).clamp(0.01, 1.0);
        _showBrightnessHUD = true;
        _showVolumeHUD = false;
        _platformChannel.invokeMethod('setBrightness', {'brightness': _brightness});
      } else {
        _volume = (_volume + delta).clamp(0.0, 1.0);
        _showVolumeHUD = true;
        _showBrightnessHUD = false;
        _platformChannel.invokeMethod('setVolume', {'volume': _volume});
        widget.controller.setVolume(_volume);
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

  // ── Modal Sheets for Controls (Speed, Quality, Language) ───────────────────
  void _showSpeedSelector(BuildContext context) {
    final speeds = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
    final screenHeight = MediaQuery.of(context).size.height;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Center(
          child: Container(
            constraints: BoxConstraints(
              maxHeight: isLandscape ? screenHeight * 0.75 : screenHeight * 0.55,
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
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Row(
                    children: [
                      const Icon(Icons.speed_rounded, color: Colors.white, size: 20),
                      const SizedBox(width: 8),
                      const Text(
                        "Playback Speed",
                        style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      const Spacer(),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 18),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                const Divider(color: Colors.white12, height: 1),
                Flexible(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: speeds.map((speed) {
                        final isSelected = (_currentPlaybackSpeed - speed).abs() < 0.01;
                        return ChoiceChip(
                          label: Text(
                            speed == 1.0 ? "1.0x (Normal)" : "${speed}x",
                            style: TextStyle(
                              color: isSelected ? Colors.black : Colors.white,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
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
                              PlaybackSettingsService.setPreferredPlaybackSpeed(speed);
                              _showToast("Speed: ${speed}x", Icons.speed_rounded);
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

    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
    final screenHeight = MediaQuery.of(context).size.height;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Center(
          child: Container(
            constraints: BoxConstraints(
              maxHeight: isLandscape ? screenHeight * 0.75 : screenHeight * 0.55,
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
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Row(
                    children: [
                      const Icon(Icons.hd_rounded, color: Colors.white, size: 20),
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
                        icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 18),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                const Divider(color: Colors.white12, height: 1),
                Flexible(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: widget.qualities.entries.map((entry) {
                        final isSelected = _activeQuality == entry.key;
                        return InkWell(
                          onTap: () {
                            Navigator.pop(ctx);
                            setState(() => _activeQuality = entry.key);
                            widget.onQualityChanged?.call(entry.key, entry.value);
                            _showToast("Quality: ${entry.key}", Icons.hd_rounded);
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 2.5),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                            decoration: BoxDecoration(
                              color: isSelected ? Colors.white.withValues(alpha: 0.14) : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              border: isSelected
                                  ? Border.all(color: Colors.white38, width: 1.0)
                                  : Border.all(color: Colors.transparent, width: 1.0),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isSelected
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  color: isSelected ? Colors.white : Colors.white38,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    entry.key,
                                    style: TextStyle(
                                      color: isSelected ? Colors.white : Colors.white70,
                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                ),
                                if (isSelected)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.2),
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

    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
    final screenHeight = MediaQuery.of(context).size.height;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Center(
          child: Container(
            constraints: BoxConstraints(
              maxHeight: isLandscape ? screenHeight * 0.75 : screenHeight * 0.55,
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
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Row(
                    children: [
                      const Icon(Icons.translate_rounded, color: Colors.white, size: 20),
                      const SizedBox(width: 8),
                      const Text(
                        "Audio Language / Track",
                        style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      const Spacer(),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 18),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                const Divider(color: Colors.white12, height: 1),
                Flexible(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: widget.audioTracks.map((track) {
                        final isSelected = _activeAudioTrack == track;
                        return InkWell(
                          onTap: () {
                            Navigator.pop(ctx);
                            setState(() => _activeAudioTrack = track);
                            widget.onAudioTrackChanged?.call(track);
                            _showToast("Audio: $track", Icons.translate_rounded);
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 2.5),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                            decoration: BoxDecoration(
                              color: isSelected ? Colors.white.withValues(alpha: 0.14) : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              border: isSelected
                                  ? Border.all(color: Colors.white38, width: 1.0)
                                  : Border.all(color: Colors.transparent, width: 1.0),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isSelected
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  color: isSelected ? Colors.white : Colors.white38,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    track,
                                    style: TextStyle(
                                      color: isSelected ? Colors.white : Colors.white70,
                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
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
      _showToast("No Subtitles Available", Icons.closed_caption_disabled_rounded);
      return;
    }

    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
    final screenHeight = MediaQuery.of(context).size.height;

    final allSubs = <String, String>{
      'Off': '',
      ...widget.subtitles,
    };

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Center(
          child: Container(
            constraints: BoxConstraints(
              maxHeight: isLandscape ? screenHeight * 0.75 : screenHeight * 0.55,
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
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Row(
                    children: [
                      const Icon(Icons.closed_caption_rounded, color: Colors.white, size: 20),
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
                        icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 18),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                const Divider(color: Colors.white12, height: 1),
                Flexible(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: allSubs.entries.map((entry) {
                        final isSelected = _activeSubtitle.toLowerCase() == entry.key.toLowerCase();
                        return InkWell(
                          onTap: () {
                            Navigator.pop(ctx);
                            setState(() => _activeSubtitle = entry.key);
                            widget.onSubtitleChanged?.call(entry.key, entry.value);
                            _showToast(entry.key == 'Off' ? "Subtitles: Off" : "Subtitles: ${entry.key}", Icons.closed_caption_rounded);
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 2.5),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                            decoration: BoxDecoration(
                              color: isSelected ? Colors.white.withValues(alpha: 0.14) : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              border: isSelected
                                  ? Border.all(color: Colors.white38, width: 1.0)
                                  : Border.all(color: Colors.transparent, width: 1.0),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isSelected
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  color: isSelected ? Colors.redAccent : Colors.white38,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    entry.key,
                                    style: TextStyle(
                                      color: isSelected ? Colors.white : Colors.white70,
                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                ),
                                if (isSelected && entry.key != 'Off')
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.redAccent.withValues(alpha: 0.3),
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
          _showToast("Screen is locked. Press 'L' to unlock.", Icons.lock_outline_rounded);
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
                    onVerticalDragStart: (details) => _onVerticalDragStart(details, screenSize.width),
                    onVerticalDragUpdate: (details) => _onVerticalDragUpdate(details, screenSize.height),
                    onVerticalDragEnd: _onVerticalDragEnd,
                    child: Stack(
                      children: [
                  // ── Video Stream Surface ─────────────────────────────────────────
                  Center(
                    child: Container(
                      color: Colors.black,
                      child: SizedBox.expand(
                        child: InteractiveViewer(
                          transformationController: _transformationController,
                          clipBehavior: Clip.none,
                          minScale: 1.0,
                          maxScale: 5.0,
                          panEnabled: !_isLocked,
                          scaleEnabled: !_isLocked,
                          onInteractionUpdate: (details) {
                            if (!_isLocked) {
                              final currentScale = _transformationController.value.getMaxScaleOnAxis();
                              if ((currentScale - _zoomScale).abs() > 0.08) {
                                _zoomScale = currentScale;
                                if (_zoomScale > 1.08) {
                                  _showToast("Zoom ${_zoomScale.toStringAsFixed(1)}x", Icons.zoom_in_rounded);
                                } else if ((_zoomScale - 1.0).abs() <= 0.05) {
                                  _showToast("Original Size (1.0x)", Icons.zoom_out_rounded);
                                }
                              }
                            }
                          },
                          child: _FullscreenVideoRenderer(
                            controller: widget.controller,
                            fit: _videoFit,
                          ),
                        ),
                      ),
                    ),
                  ),

                // ── 🚀 2X Fast Forward Glowing Badge (On Long Press) ─────────
                if (_isLongPressBoosting)
                  Positioned(
                    top: 40,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(28),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(28),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.25),
                                width: 1.0,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.25),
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
                                  color: Colors.white.withValues(alpha: 0.95),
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
                    ),
                  ),

                // ── YouTube Style Left Double-Tap Ripple Overlay (-10s) ──────────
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
                            children: const [
                              Icon(
                                Icons.fast_rewind_rounded,
                                color: Colors.white,
                                size: 44,
                                shadows: [Shadow(color: Colors.black54, blurRadius: 10)],
                              ),
                              SizedBox(height: 6),
                              Text(
                                "-10 Seconds",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.5,
                                  shadows: [Shadow(color: Colors.black87, blurRadius: 8)],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                // ── YouTube Style Right Double-Tap Ripple Overlay (+10s) ─────────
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
                            children: const [
                              Icon(
                                Icons.fast_forward_rounded,
                                color: Colors.white,
                                size: 44,
                                shadows: [Shadow(color: Colors.black54, blurRadius: 10)],
                              ),
                              SizedBox(height: 6),
                              Text(
                                "+10 Seconds",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.5,
                                  shadows: [Shadow(color: Colors.black87, blurRadius: 8)],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                // ── Horizontal Drag Seeking Overlay HUD ──────────────────────────
                if (_showSwipeHUD && !_isLocked)
                  Center(
                    child: AnimatedOpacity(
                      opacity: _showSwipeHUD ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 180),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: Colors.white24, width: 1.0),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.5),
                              blurRadius: 12,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(_swipeHUDIcon, color: Colors.white, size: 26),
                                const SizedBox(width: 8),
                                Text(
                                  _swipeHUDText,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                            if (_swipeHUDSubtext.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                _swipeHUDSubtext,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),

                // ── Left Side Vertical Drag Brightness Overlay HUD ───────────────
                if (_showBrightnessHUD && !_isLocked)
                  Positioned(
                    left: 36,
                    top: screenSize.height * 0.22,
                    bottom: screenSize.height * 0.22,
                    child: Center(
                      child: AnimatedOpacity(
                        opacity: _showBrightnessHUD ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 180),
                        child: Container(
                          width: 54,
                          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(color: Colors.white24, width: 1.0),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.4),
                                blurRadius: 10,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Icon(
                                _brightness > 0.6
                                    ? Icons.brightness_7_rounded
                                    : (_brightness > 0.3
                                        ? Icons.brightness_6_rounded
                                        : Icons.brightness_4_rounded),
                                color: Colors.white,
                                size: 22,
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  child: Stack(
                                    alignment: Alignment.bottomCenter,
                                    children: [
                                      Container(
                                        width: 6,
                                        decoration: BoxDecoration(
                                          color: Colors.white24,
                                          borderRadius: BorderRadius.circular(3),
                                        ),
                                      ),
                                      FractionallySizedBox(
                                        heightFactor: _brightness,
                                        child: Container(
                                          width: 6,
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius: BorderRadius.circular(3),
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
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                // ── Right Side Vertical Drag Volume Overlay HUD ──────────────────
                if (_showVolumeHUD && !_isLocked)
                  Positioned(
                    right: 36,
                    top: screenSize.height * 0.22,
                    bottom: screenSize.height * 0.22,
                    child: Center(
                      child: AnimatedOpacity(
                        opacity: _showVolumeHUD ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 180),
                        child: Container(
                          width: 54,
                          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(color: Colors.white24, width: 1.0),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.4),
                                blurRadius: 10,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Icon(
                                _volume == 0
                                    ? Icons.volume_off_rounded
                                    : (_volume < 0.5
                                        ? Icons.volume_down_rounded
                                        : Icons.volume_up_rounded),
                                color: Colors.white,
                                size: 22,
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  child: Stack(
                                    alignment: Alignment.bottomCenter,
                                    children: [
                                      Container(
                                        width: 6,
                                        decoration: BoxDecoration(
                                          color: Colors.white24,
                                          borderRadius: BorderRadius.circular(3),
                                        ),
                                      ),
                                      FractionallySizedBox(
                                        heightFactor: _volume,
                                        child: Container(
                                          width: 6,
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius: BorderRadius.circular(3),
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
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                // ── Lock / Unlock State Change Toast HUD ─────────────────────────
                if (_showToastHUD)
                  Center(
                    child: AnimatedOpacity(
                      opacity: _showToastHUD ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 150),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.black87,
                          borderRadius: BorderRadius.circular(25),
                          border: Border.all(color: Colors.white30, width: 1.0),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.6),
                              blurRadius: 14,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(_toastHUDIcon, color: Colors.white, size: 22),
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

                // ── 💬 Subtitle / Closed Caption Overlay ─────────────────────────
                if (widget.activeSubtitleText.isNotEmpty && _activeSubtitle != "Off")
                  Positioned(
                    bottom: _showControls ? 95 : 36,
                    left: 32,
                    right: 32,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white12, width: 0.5),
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
                              Shadow(color: Colors.black, blurRadius: 4, offset: Offset(1, 1)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                // ── Floating Unlock Button (Visible when locked and screen tapped)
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
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(color: Colors.white60, width: 1.0),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.5),
                                blurRadius: 12,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: const [
                              Icon(Icons.lock_open_rounded, color: Colors.white, size: 20),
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

                // ── Full Player Controls Overlay (Active when NOT locked & controls visible)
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
                                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 24),
                                onPressed: () => _exitFullScreen(context),
                                tooltip: "Back",
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  StringUtils.cleanMediaTitle(widget.title),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    shadows: [
                                      Shadow(color: Colors.black87, blurRadius: 4),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              // Quick Screen Lock Button
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.lock_outline_rounded, color: Colors.white, size: 22),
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
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // 1. Audio Track / Language Selector
                                if (widget.audioTracks.isNotEmpty) ...[
                                  InkWell(
                                    onTap: () => _showAudioTrackSelector(context),
                                    borderRadius: BorderRadius.circular(16),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.18),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(color: Colors.white24),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.translate_rounded, color: Colors.white, size: 14),
                                          const SizedBox(width: 5),
                                          Text(
                                            _activeAudioTrack.length > 10
                                                ? "${_activeAudioTrack.substring(0, 9)}.."
                                                : _activeAudioTrack,
                                            style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                ],

                                // 2. HD Quality Selector
                                InkWell(
                                  onTap: () => _showQualitySelector(context),
                                  borderRadius: BorderRadius.circular(16),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: Colors.white24),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.hd_rounded, color: Colors.white, size: 15),
                                        const SizedBox(width: 5),
                                        Text(
                                          _activeQuality.contains("Auto")
                                              ? "Auto"
                                              : (_activeQuality.contains("1080")
                                                  ? "1080p"
                                                  : (_activeQuality.contains("720")
                                                      ? "720p"
                                                      : (_activeQuality.contains("480")
                                                          ? "480p"
                                                          : _activeQuality))),
                                          style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),

                                // 2b. Subtitles / CC Selector Chip
                                if (widget.subtitles.isNotEmpty) ...[
                                  InkWell(
                                    onTap: () => _showSubtitleSelector(context),
                                    borderRadius: BorderRadius.circular(16),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: _activeSubtitle != "Off"
                                            ? Colors.redAccent.withValues(alpha: 0.35)
                                            : Colors.white.withValues(alpha: 0.18),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: _activeSubtitle != "Off" ? Colors.redAccent : Colors.white24,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            _activeSubtitle != "Off"
                                                ? Icons.closed_caption_rounded
                                                : Icons.closed_caption_outlined,
                                            color: Colors.white,
                                            size: 15,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            _activeSubtitle != "Off" ? _activeSubtitle : "CC",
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
                                ],

                                // 3. Playback Speed Selector
                                InkWell(
                                  onTap: () => _showSpeedSelector(context),
                                  borderRadius: BorderRadius.circular(16),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: Colors.white24),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.speed_rounded, color: Colors.white, size: 14),
                                        const SizedBox(width: 5),
                                        Text(
                                          "${_currentPlaybackSpeed}x",
                                          style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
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
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: Colors.white24),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.aspect_ratio_rounded, color: Colors.white, size: 14),
                                        const SizedBox(width: 5),
                                        Text(
                                          _videoFit == BoxFit.contain
                                              ? "FIT"
                                              : _videoFit == BoxFit.fill
                                                  ? "STRETCH"
                                                  : "ZOOM",
                                          style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),

                                // 5. Orientation Mode Switch Button (Auto Sensor / Landscape / Portrait)
                                GestureDetector(
                                  onTap: _cycleOrientationMode,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: Colors.white24),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          _orientationMode == FullScreenOrientationMode.sensor
                                              ? Icons.screen_rotation_rounded
                                              : (_orientationMode == FullScreenOrientationMode.portrait
                                                  ? Icons.stay_current_portrait_rounded
                                                  : (_orientationMode == FullScreenOrientationMode.landscapeLeft
                                                      ? Icons.rotate_left_rounded
                                                      : (_orientationMode == FullScreenOrientationMode.landscapeRight
                                                          ? Icons.rotate_right_rounded
                                                          : Icons.landscape_rounded))),
                                          color: Colors.white,
                                          size: 14,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          _orientationMode == FullScreenOrientationMode.sensor
                                              ? "AUTO ROTATE"
                                              : (_orientationMode == FullScreenOrientationMode.portrait
                                                  ? "PORTRAIT"
                                                  : (_orientationMode == FullScreenOrientationMode.landscapeLeft
                                                      ? "ROTATE LEFT"
                                                      : (_orientationMode == FullScreenOrientationMode.landscapeRight
                                                          ? "ROTATE RIGHT"
                                                          : "LANDSCAPE"))),
                                          style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),

                                const SizedBox(width: 6),

                                // 6. Interactive Zoom Controls (Pinch to Zoom & Clickable Levels)
                                GestureDetector(
                                  onTap: () {
                                    if (_zoomScale > 1.05) {
                                      _resetZoom();
                                    } else {
                                      _zoomByStep(0.5);
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: _zoomScale > 1.05
                                          ? Colors.deepOrangeAccent.withValues(alpha: 0.35)
                                          : Colors.white.withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: _zoomScale > 1.05 ? Colors.deepOrangeAccent : Colors.white24,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          _zoomScale > 1.05 ? Icons.zoom_out_map_rounded : Icons.zoom_in_rounded,
                                          color: Colors.white,
                                          size: 14,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          "${_zoomScale.toStringAsFixed(1)}x",
                                          style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                                        ),
                                        if (_zoomScale > 1.05) ...[
                                          const SizedBox(width: 4),
                                          GestureDetector(
                                            onTap: _resetZoom,
                                            child: const Icon(Icons.close_rounded, color: Colors.white70, size: 13),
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
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.18),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(color: Colors.white24),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.keyboard_rounded, color: Colors.white, size: 14),
                                          SizedBox(width: 5),
                                          Text("KEYS", style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold)),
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
                        final isBuffering = value.isBuffering || !value.isInitialized;
                        final isPlaying = value.isPlaying;

                        return Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (widget.hasPrevious) ...[
                              IconButton(
                                padding: const EdgeInsets.all(8),
                                icon: const Icon(Icons.skip_previous_rounded, color: Colors.white, size: 36),
                                tooltip: "Previous Video",
                                onPressed: widget.onPrevious,
                              ),
                              const SizedBox(width: 16),
                            ],
                            IconButton(
                              padding: const EdgeInsets.all(12),
                              icon: const Icon(Icons.replay_10_rounded, color: Colors.white, size: 40),
                              onPressed: () {
                                if (!value.isInitialized) return;
                                final livePos = AppMediaKitVideoPlayer.getLivePosition(widget.controller);
                                final currentPos = (livePos != null && livePos > Duration.zero) ? livePos : value.position;
                                final target = currentPos - const Duration(seconds: 10);
                                _safeSeekTo(target < Duration.zero ? Duration.zero : target, _effectiveDuration);
                              },
                            ),
                            const SizedBox(width: 32),
                            CircleAvatar(
                              radius: 28,
                              backgroundColor: Colors.white24,
                              child: isBuffering
                                  ? const SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                      ),
                                    )
                                  : IconButton(
                                      icon: Icon(
                                        isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                        color: Colors.white,
                                        size: 32,
                                      ),
                                      onPressed: _togglePlay,
                                    ),
                            ),
                            const SizedBox(width: 32),
                            IconButton(
                              padding: const EdgeInsets.all(12),
                              icon: const Icon(Icons.forward_10_rounded, color: Colors.white, size: 40),
                              onPressed: () {
                                if (!value.isInitialized) return;
                                final livePos = AppMediaKitVideoPlayer.getLivePosition(widget.controller);
                                final currentPos = (livePos != null && livePos > Duration.zero) ? livePos : value.position;
                                final duration = _effectiveDuration;
                                final target = currentPos + const Duration(seconds: 10);
                                final clamped = duration > Duration.zero
                                    ? (target >= duration
                                        ? (duration > const Duration(seconds: 1)
                                            ? duration - const Duration(milliseconds: 300)
                                            : duration)
                                        : target)
                                    : target;
                                _safeSeekTo(clamped, duration);
                              },
                            ),
                            if (widget.hasNext) ...[
                              const SizedBox(width: 16),
                              IconButton(
                                padding: const EdgeInsets.all(8),
                                icon: const Icon(Icons.skip_next_rounded, color: Colors.white, size: 36),
                                tooltip: "Next Video",
                                onPressed: widget.onNext,
                              ),
                            ],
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
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          "Pinch Zoom: ${(_zoomScale * 100).toInt()}% • Hold screen for 2X Speed",
                          style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ),

                  // Floating Time Badge while Scrubbing / Holding Slider
                  if (_isScrubbing)
                    Positioned(
                      bottom: 74,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.black87,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.white38, width: 1.0),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.5),
                                blurRadius: 12,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: Text(
                            "${_formatDuration(_scrubTargetDuration)} / ${_formatDuration(_effectiveDuration)}",
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5,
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
                            final position = _isScrubbing ? _scrubTargetDuration : value.position;
                            final duration = value.duration > Duration.zero ? value.duration : _effectiveDuration;

                            return Text(
                              "${_formatDuration(position)} / ${_formatDuration(duration)}",
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                            );
                          },
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ValueListenableBuilder<VideoPlayerValue>(
                            valueListenable: widget.controller,
                            builder: (context, value, child) {
                              final totalDur = value.duration > Duration.zero ? value.duration : _effectiveDuration;
                              final duration = totalDur.inMilliseconds.toDouble();
                              final position = value.position.inMilliseconds.toDouble();
                              final maxVal = duration > 0 ? duration : 1.0;
                              final currentVal = _isScrubbing
                                  ? _scrubValue.clamp(0.0, maxVal)
                                  : position.clamp(0.0, maxVal);

                              return SliderTheme(
                                data: SliderThemeData(
                                  trackHeight: 3.5,
                                  activeTrackColor: Colors.white,
                                  inactiveTrackColor: Colors.white24,
                                  thumbColor: Colors.white,
                                  overlayColor: Colors.white.withValues(alpha: 0.2),
                                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.0),
                                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 14.0),
                                ),
                                child: Slider(
                                  value: currentVal,
                                  min: 0.0,
                                  max: maxVal,
                                  onChangeStart: (val) {
                                    _cancelControlsHideTimer();
                                    _safeSetState(() {
                                      _isScrubbing = true;
                                      _scrubValue = val;
                                      _scrubTargetDuration = Duration(milliseconds: val.toInt());
                                    });
                                  },
                                  onChanged: (val) {
                                    _safeSetState(() {
                                      _scrubValue = val;
                                      _scrubTargetDuration = Duration(milliseconds: val.toInt());
                                    });
                                  },
                                  onChangeEnd: (val) {
                                    final target = Duration(milliseconds: val.toInt());
                                    _safeSeekTo(target, _effectiveDuration);
                                    _safeSetState(() {
                                      _isScrubbing = false;
                                    });
                                    _startControlsHideTimer();
                                  },
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: const Icon(Icons.fullscreen_exit_rounded, color: Colors.white, size: 24),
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
}

/// 🚀 Isolated high-performance video surface for fullscreen rendering.
/// Only rebuilds when initialization status, aspect ratio, or error changes,
/// eliminating all 60fps frame-tick rebuild overhead during smooth playback.
class _FullscreenVideoRenderer extends StatefulWidget {
  final VideoPlayerController controller;
  final BoxFit fit;

  const _FullscreenVideoRenderer({
    required this.controller,
    required this.fit,
  });

  @override
  State<_FullscreenVideoRenderer> createState() => _FullscreenVideoRendererState();
}

class _FullscreenVideoRendererState extends State<_FullscreenVideoRenderer> {
  bool _isInitialized = false;
  bool _hasError = false;
  double _aspectRatio = 16 / 9;
  Size _size = Size.zero;

  @override
  void initState() {
    super.initState();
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
    _size = val.size;
    _aspectRatio = val.aspectRatio > 0
        ? val.aspectRatio
        : (val.size.width > 0 && val.size.height > 0
            ? val.size.width / val.size.height
            : 16 / 9);
  }

  void _checkStateChanges() {
    final val = widget.controller.value;
    final newInit = val.isInitialized;
    final newError = val.hasError;
    final newSize = val.size;
    final newAspect = val.aspectRatio > 0
        ? val.aspectRatio
        : (val.size.width > 0 && val.size.height > 0
            ? val.size.width / val.size.height
            : 16 / 9);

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

    final double width = _size.width > 0 ? _size.width : 1280.0;
    final double height = _size.height > 0
        ? _size.height
        : (width / (_aspectRatio > 0 ? _aspectRatio : 1.777));

    return Container(
      color: Colors.black,
      child: Center(
        child: SizedBox.expand(
          child: FittedBox(
            fit: widget.fit,
            clipBehavior: Clip.none,
            child: SizedBox(
              width: width,
              height: height,
              child: AspectRatio(
                aspectRatio: _aspectRatio,
                child: RepaintBoundary(
                  child: VideoPlayer(widget.controller),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
