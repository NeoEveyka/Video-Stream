import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../../../models/watch_party_room_model.dart';
import '../../../providers/watch_party_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../utils/constants.dart';
import '../../../services/playback_settings_service.dart';
import 'floating_reactions_widget.dart';
import 'danmaku_comments_widget.dart';

class SyncVideoPlayerWidget extends StatefulWidget {
  final WatchPartyProvider provider;
  final WatchPartyRoomModel room;
  final VoidCallback? onToggleFullscreen;
  final VoidCallback? onToggleChat;
  final bool isChatOpen;
  final ValueChanged<bool>? onControlsVisibilityChanged;
  final bool isFullscreen;

  const SyncVideoPlayerWidget({
    super.key,
    required this.provider,
    required this.room,
    this.onToggleFullscreen,
    this.onToggleChat,
    this.isChatOpen = false,
    this.onControlsVisibilityChanged,
    this.isFullscreen = false,
  });

  @override
  State<SyncVideoPlayerWidget> createState() => _SyncVideoPlayerWidgetState();
}

class _SyncVideoPlayerWidgetState extends State<SyncVideoPlayerWidget> {
  bool _showControls = true;
  Timer? _controlsTimer;

  // Screen Fit & Zoom System
  BoxFit _videoFit = BoxFit.contain;
  final TransformationController _transformationController = TransformationController();
  double _zoomScale = 1.0;
  String _toastHUDText = '';
  IconData _toastHUDIcon = Icons.fit_screen_rounded;
  bool _showToastHUD = false;
  Timer? _toastHUDTimer;

  @override
  void initState() {
    super.initState();
    try {
      WakelockPlus.enable();
    } catch (_) {}
    try {
      PlaybackSettingsService.enforceMediaAudioMode();
    } catch (_) {}
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !widget.provider.isVideoInitialized && !widget.provider.isVideoError) {
        widget.provider.initVideoPlayer();
      }
    });
    _startHideControlsTimer();
  }

  void _cycleFitMode() {
    HapticFeedback.selectionClick();
    _transformationController.value = Matrix4.identity();
    setState(() {
      _zoomScale = 1.0;
      if (_videoFit == BoxFit.contain) {
        _videoFit = BoxFit.cover;
      } else if (_videoFit == BoxFit.cover) {
        _videoFit = BoxFit.fill;
      } else {
        _videoFit = BoxFit.contain;
      }
    });

    final label = _videoFit == BoxFit.contain
        ? "Original (Fit)"
        : _videoFit == BoxFit.cover
            ? "Zoom (Fill Screen)"
            : "Stretch (Full Width)";
    final icon = _videoFit == BoxFit.contain
        ? Icons.fit_screen_rounded
        : _videoFit == BoxFit.cover
            ? Icons.zoom_out_map_rounded
            : Icons.aspect_ratio_rounded;
    _showToast(label, icon);
  }

  void _showToast(String text, IconData icon) {
    _toastHUDTimer?.cancel();
    setState(() {
      _toastHUDText = text;
      _toastHUDIcon = icon;
      _showToastHUD = true;
    });
    _toastHUDTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _showToastHUD = false);
    });
  }

  Timer? _progressTimer;

  void _startProgressTimer() {
    _progressTimer?.cancel();
    if (_showControls) {
      _progressTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
        if (mounted && _showControls) {
          setState(() {});
        } else {
          _progressTimer?.cancel();
        }
      });
    }
  }

  void _startHideControlsTimer() {
    _startProgressTimer();
    _controlsTimer?.cancel();
    _controlsTimer = Timer(const Duration(seconds: 4), () {
      final isPlaying = widget.provider.videoController?.value.isPlaying == true ||
          widget.provider.ytController?.value.isPlaying == true ||
          widget.room.isPlaying;
      if (mounted && isPlaying) {
        setState(() => _showControls = false);
        _progressTimer?.cancel();
        widget.onControlsVisibilityChanged?.call(false);
      }
    });
  }

  void _toggleControls() {
    setState(() {
      _showControls = !_showControls;
    });
    widget.onControlsVisibilityChanged?.call(_showControls);
    if (_showControls) {
      _startHideControlsTimer();
    } else {
      _progressTimer?.cancel();
    }
  }

  @override
  void dispose() {
    _progressTimer?.cancel();
    _controlsTimer?.cancel();
    _toastHUDTimer?.cancel();
    _transformationController.dispose();
    try {
      WakelockPlus.disable();
    } catch (_) {}
    super.dispose();
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));
    if (duration.inHours > 0) {
      return "${twoDigits(duration.inHours)}:$minutes:$seconds";
    }
    return "$minutes:$seconds";
  }

  @override
  Widget build(BuildContext context) {
    final provider = widget.provider;
    final isInitialized = provider.isVideoInitialized;
    final hasError = provider.isVideoError;
    final videoController = provider.videoController;
    final ytController = provider.ytController;

    final lower = (roomPlayableUrl).toLowerCase();
    final isYouTube = widget.room.videoType == 'youtube' || lower.contains('youtube.com') || lower.contains('youtu.be');

    return Container(
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(widget.isFullscreen ? 0 : 20),
        border: widget.isFullscreen ? null : Border.all(color: AppColors.glassBorder),
        boxShadow: widget.isFullscreen
            ? null
            : [
                BoxShadow(
                  color: ThemeProvider.isCurrentLight
                      ? Colors.black.withValues(alpha: 0.1)
                      : AppColors.primary.withValues(alpha: 0.2),
                  blurRadius: 20,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // 1. Video Canvas / Loading with Interactive Pinch-to-Zoom & BoxFit Screen Fit
          if (isInitialized && !hasError)
            if (isYouTube && ytController != null)
              YoutubePlayer(controller: ytController)
            else if (videoController != null && videoController.value.isInitialized)
              Center(
                child: InteractiveViewer(
                  transformationController: _transformationController,
                  minScale: 1.0,
                  maxScale: 4.0,
                  panEnabled: _zoomScale > 1.05 || _videoFit == BoxFit.cover,
                  scaleEnabled: true,
                  onInteractionEnd: (details) {
                    final currentScale = _transformationController.value.getMaxScaleOnAxis();
                    setState(() {
                      _zoomScale = currentScale;
                    });
                    if (currentScale > 1.05) {
                      _showToast("Zoom: ${currentScale.toStringAsFixed(1)}x", Icons.zoom_in_rounded);
                    }
                  },
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final double aspectRatio = videoController.value.aspectRatio > 0
                          ? videoController.value.aspectRatio
                          : 16 / 9;
                      final double width = constraints.maxWidth > 0 ? constraints.maxWidth : 1280.0;
                      final double height = constraints.maxHeight > 0 ? constraints.maxHeight : (width / aspectRatio);

                      return SizedBox.expand(
                        child: FittedBox(
                          fit: _videoFit,
                          clipBehavior: Clip.hardEdge,
                          child: SizedBox(
                            width: width,
                            height: height,
                            child: AspectRatio(
                              aspectRatio: aspectRatio,
                              child: VideoPlayer(videoController),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              )
            else
              _buildLoadingState()
          else if (!hasError)
            _buildLoadingState(),

          // 2. Danmaku Live Flying Bullet Comments Layer
          Positioned.fill(
            child: DanmakuCommentsWidget(
              messages: provider.messages,
              isEnabled: provider.isDanmakuEnabled,
            ),
          ),

          // 3. Floating Emoji Reactions Layer
          Positioned.fill(
            child: IgnorePointer(
              child: FloatingReactionsWidget(
                reactions: provider.floatingReactions,
              ),
            ),
          ),

          // 4. Tap detector to toggle overlay controls (ONLY when playing & initialized)
          if (isInitialized && !hasError)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _toggleControls,
              ),
            ),

          // 5. Control Overlay Layer with smooth AnimatedOpacity & Tap-to-Hide
          if (videoController != null && isInitialized && !hasError)
            Positioned.fill(
              child: AnimatedOpacity(
                opacity: _showControls ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 220),
                child: IgnorePointer(
                  ignoring: !_showControls,
                  child: _buildOverlayControls(videoController),
                ),
              ),
            ),

          // 6. Action HUD Banner (Who Paused/Played/Seeked/Changed)
          if (provider.actionHudText != null)
            Positioned(
              top: 14,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: provider.actionHudText != null ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF8B5CF6), Color(0xFF6366F1)],
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x668B5CF6),
                          blurRadius: 14,
                          offset: Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(provider.actionHudIcon, color: Colors.white, size: 14),
                        const SizedBox(width: 6),
                        Text(
                          provider.actionHudText!,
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
              ),
            ),

          // 7. Active Speaker Glowing Pill
          if (provider.activeSpeakerName != null)
            Positioned(
              bottom: _showControls ? 78 : 16,
              left: 14,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.greenAccent.withValues(alpha: 0.6)),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x4000E676),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.greenAccent,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        "${provider.activeSpeakerName} is speaking...",
                        style: const TextStyle(
                          color: Colors.greenAccent,
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // 5. Toast HUD Notification (e.g. Zoom / Fit mode changes)
          if (_showToastHUD)
            Center(
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: _showToastHUD ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 150),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white24),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black54,
                          blurRadius: 12,
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(_toastHUDIcon, color: Colors.white, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          _toastHUDText,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          // 6. Error State (Rendered on TOP so Retry button receives 100% direct touches)
          if (hasError)
            Positioned.fill(
              child: _buildErrorState(provider.videoErrorMessage),
            ),
        ],
      ),
    );
  }

  String get roomPlayableUrl =>
      widget.room.playableUrl.isNotEmpty ? widget.room.playableUrl : widget.room.originalUrl;

  Widget _buildLoadingState() {
    return Center(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isMini = constraints.maxHeight < 110;
          return Padding(
            padding: const EdgeInsets.all(4.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: isMini ? 18 : 28,
                  height: isMini ? 18 : 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primaryLight,
                  ),
                ),
                if (!isMini) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Syncing stream...',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildErrorState(String errorMessage) {
    return Center(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isMini = constraints.maxHeight < 110;
          if (isMini) {
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.mediumImpact();
                widget.provider.initVideoPlayer(forceReload: true);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black87,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.refresh_rounded, color: Colors.redAccent, size: 14),
                    SizedBox(width: 4),
                    Text(
                      "Retry",
                      style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            );
          }

          return SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.danger.withValues(alpha: 0.15),
                    ),
                    child: const Icon(Icons.error_outline_rounded, color: AppColors.danger, size: 24),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    errorMessage.isNotEmpty ? errorMessage : "Failed to load stream",
                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 10),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      widget.provider.initVideoPlayer(forceReload: true);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        gradient: AppColors.primaryGradient,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.4),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.refresh_rounded, color: Colors.white, size: 15),
                          SizedBox(width: 5),
                          Text(
                            "Retry Stream",
                            style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildOverlayControls(VideoPlayerController controller) {
    final isPlaying = controller.value.isPlaying;
    final position = controller.value.position;
    final duration = controller.value.duration;
    final canControl = widget.provider.canControlPlayback;
    final isHost = widget.provider.isHost;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMini = constraints.maxHeight < 160;

        if (isMini) {
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggleControls,
            child: Container(
              color: Colors.black.withValues(alpha: 0.45),
              child: Stack(
                children: [
                  // Center mini Play/Pause (Permission Controlled)
                  Center(
                    child: InkWell(
                      onTap: () {
                        _startHideControlsTimer();
                        if (canControl) {
                          widget.provider.togglePlayPause(controller);
                        } else {
                          _showToast("Host controls playback", Icons.lock_rounded);
                        }
                      },
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: canControl ? AppColors.primaryGradient : null,
                          color: canControl ? null : Colors.black87,
                          border: canControl ? null : Border.all(color: Colors.amberAccent.withValues(alpha: 0.6)),
                          boxShadow: [
                            BoxShadow(
                              color: (canControl ? AppColors.primaryLight : Colors.amberAccent).withValues(alpha: 0.4),
                              blurRadius: 8,
                            ),
                          ],
                        ),
                        child: Icon(
                          canControl
                              ? (isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded)
                              : Icons.lock_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ),

                  // Bottom Slim Progress line
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: LinearProgressIndicator(
                      value: duration.inMilliseconds > 0
                          ? (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0)
                          : 0.0,
                      backgroundColor: Colors.white12,
                      valueColor: AlwaysStoppedAnimation<Color>(AppColors.primaryLight),
                      minHeight: 2.5,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _toggleControls,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.7),
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.82),
                ],
                stops: const [0.0, 0.4, 1.0],
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // ── Top Bar with Live Badge (Left) and Screen Fit + Danmaku (Right) ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                  child: Row(
                    children: [
                      // Left: Compact Live Party & Role Badge
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isHost
                                ? Colors.amberAccent.withValues(alpha: 0.4)
                                : canControl
                                    ? Colors.cyanAccent.withValues(alpha: 0.4)
                                    : Colors.white12,
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isHost
                                    ? Colors.amberAccent
                                    : canControl
                                        ? Colors.cyanAccent
                                        : (isPlaying ? AppColors.success : Colors.redAccent),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isHost
                                  ? "👑 Host"
                                  : canControl
                                      ? "🎮 Controller"
                                      : "🔴 Live Synced",
                              style: TextStyle(
                                color: isHost
                                    ? Colors.amberAccent
                                    : canControl
                                        ? Colors.cyanAccent
                                        : Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (!canControl) ...[
                              const SizedBox(width: 4),
                              const Icon(Icons.lock_rounded, color: Colors.white38, size: 10),
                            ],
                          ],
                        ),
                      ),

                      const Spacer(),

                      // Right: Screen Fit / Zoom Button (Compact)
                      InkWell(
                        onTap: () {
                          _startHideControlsTimer();
                          _cycleFitMode();
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: _videoFit != BoxFit.contain ? Colors.greenAccent.withValues(alpha: 0.5) : Colors.white12,
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _videoFit == BoxFit.contain
                                    ? Icons.fit_screen_rounded
                                    : _videoFit == BoxFit.cover
                                        ? Icons.zoom_out_map_rounded
                                        : Icons.aspect_ratio_rounded,
                                color: _videoFit != BoxFit.contain ? Colors.greenAccent : Colors.white70,
                                size: 12,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                _videoFit == BoxFit.contain
                                    ? "Fit"
                                    : _videoFit == BoxFit.cover
                                        ? "Zoom"
                                        : "Stretch",
                                style: TextStyle(
                                  color: _videoFit != BoxFit.contain ? Colors.greenAccent : Colors.white70,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Right: Danmaku Toggle Button (Compact)
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () {
                          _startHideControlsTimer();
                          widget.provider.toggleDanmaku();
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: widget.provider.isDanmakuEnabled ? Colors.cyan.withValues(alpha: 0.2) : Colors.black.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: widget.provider.isDanmakuEnabled ? Colors.cyanAccent.withValues(alpha: 0.6) : Colors.white12,
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                widget.provider.isDanmakuEnabled ? Icons.subtitles_rounded : Icons.subtitles_off_rounded,
                                color: widget.provider.isDanmakuEnabled ? Colors.cyanAccent : Colors.white60,
                                size: 12,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                "Danmaku",
                                style: TextStyle(
                                  color: widget.provider.isDanmakuEnabled ? Colors.cyanAccent : Colors.white60,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Right: Chat Toggle Button (if in Fullscreen)
                      if (widget.onToggleChat != null) ...[
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () {
                            _startHideControlsTimer();
                            widget.onToggleChat?.call();
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: widget.isChatOpen ? AppColors.primary.withValues(alpha: 0.5) : Colors.black.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: widget.isChatOpen ? AppColors.primaryLight : Colors.white12,
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  widget.isChatOpen ? Icons.chat_bubble_rounded : Icons.chat_bubble_outline_rounded,
                                  color: Colors.white,
                                  size: 12,
                                ),
                                const SizedBox(width: 3),
                                const Text(
                                  "Chat",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w600,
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

                // ── Center Controls (Clean, Compact, Non-blocking) ──
                if (canControl)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Replay 10s
                      IconButton(
                        icon: const Icon(Icons.replay_10_rounded, color: Colors.white, size: 26),
                        tooltip: "Replay 10s",
                        padding: const EdgeInsets.all(6),
                        constraints: const BoxConstraints(),
                        onPressed: () {
                          _startHideControlsTimer();
                          widget.provider.skipSeconds(-10, controller: controller);
                        },
                      ),
                      const SizedBox(width: 16),

                      // Main Play/Pause Button
                      InkWell(
                        onTap: () {
                          _startHideControlsTimer();
                          widget.provider.togglePlayPause(controller);
                        },
                        borderRadius: BorderRadius.circular(28),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: AppColors.primaryGradient,
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primaryLight.withValues(alpha: 0.4),
                                blurRadius: 12,
                              ),
                            ],
                          ),
                          child: Icon(
                            isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),

                      // Forward 10s
                      IconButton(
                        icon: const Icon(Icons.forward_10_rounded, color: Colors.white, size: 26),
                        tooltip: "Skip 10s",
                        padding: const EdgeInsets.all(6),
                        constraints: const BoxConstraints(),
                        onPressed: () {
                          _startHideControlsTimer();
                          widget.provider.skipSeconds(10, controller: controller);
                        },
                      ),

                      // Next in Queue (if queue exists)
                      if (widget.provider.videoQueue.isNotEmpty) ...[
                        const SizedBox(width: 10),
                        IconButton(
                          icon: const Icon(Icons.skip_next_rounded, color: Colors.amberAccent, size: 24),
                          tooltip: "Play Next in Queue",
                          padding: const EdgeInsets.all(6),
                          constraints: const BoxConstraints(),
                          onPressed: () {
                            _startHideControlsTimer();
                            widget.provider.playNextInQueue();
                          },
                        ),
                      ],
                    ],
                  )
                else
                  // Non-controllers: Clean view (no giant blocking box)
                  const SizedBox.shrink(),

                // ── Bottom Progress Bar & Responsive Unified Controls Bar ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 1. Timeline Seekbar Slider
                      SizedBox(
                        height: 18,
                        child: SliderTheme(
                          data: SliderThemeData(
                            trackHeight: 2.5,
                            thumbShape: RoundSliderThumbShape(enabledThumbRadius: canControl ? 4.5 : 0),
                            overlayShape: RoundSliderOverlayShape(overlayRadius: canControl ? 10 : 0),
                            activeTrackColor: canControl ? AppColors.primaryLight : Colors.amberAccent,
                            inactiveTrackColor: Colors.white24,
                            thumbColor: AppColors.primaryLight,
                            disabledActiveTrackColor: Colors.amberAccent.withValues(alpha: 0.8),
                            disabledInactiveTrackColor: Colors.white12,
                            trackShape: const RectangularSliderTrackShape(),
                          ),
                          child: Slider(
                            value: position.inMilliseconds.toDouble().clamp(
                                  0.0,
                                  duration.inMilliseconds.toDouble() > 0 ? duration.inMilliseconds.toDouble() : 1.0,
                                ),
                            max: duration.inMilliseconds.toDouble() > 0 ? duration.inMilliseconds.toDouble() : 1.0,
                            onChanged: canControl
                                ? (val) {
                                    _startHideControlsTimer();
                                    widget.provider.seekTo(Duration(milliseconds: val.toInt()), controller);
                                  }
                                : null,
                          ),
                        ),
                      ),

                      // 2. Structured Bottom Controls Row
                      Row(
                        children: [
                          // Left: Mini Play/Pause (or Lock Sync Indicator) & Time
                          if (canControl) ...[
                            InkWell(
                              onTap: () {
                                _startHideControlsTimer();
                                widget.provider.togglePlayPause(controller);
                              },
                              borderRadius: BorderRadius.circular(14),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                child: Icon(
                                  isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                  color: Colors.white,
                                  size: 16,
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                          ] else ...[
                            Icon(
                              isPlaying ? Icons.play_arrow_rounded : Icons.pause_rounded,
                              color: Colors.amberAccent,
                              size: 14,
                            ),
                            const SizedBox(width: 2),
                          ],

                          // Timestamps
                          Text(
                            "${_formatDuration(position)} / ${_formatDuration(duration)}",
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.2,
                            ),
                          ),

                          const Spacer(),

                          // Right: Push-To-Talk Mic Button (Hold to Speak)
                          Builder(
                            builder: (context) {
                              final isTalking = widget.provider.isPushToTalkTalking;
                              return GestureDetector(
                                onTapDown: (_) {
                                  HapticFeedback.heavyImpact();
                                  widget.provider.setPushToTalkActive(true);
                                },
                                onTapUp: (_) {
                                  HapticFeedback.lightImpact();
                                  widget.provider.setPushToTalkActive(false);
                                },
                                onTapCancel: () => widget.provider.setPushToTalkActive(false),
                                onLongPressStart: (_) {
                                  HapticFeedback.heavyImpact();
                                  widget.provider.setPushToTalkActive(true);
                                },
                                onLongPressEnd: (_) {
                                  HapticFeedback.lightImpact();
                                  widget.provider.setPushToTalkActive(false);
                                },
                                onLongPressCancel: () => widget.provider.setPushToTalkActive(false),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                                  decoration: BoxDecoration(
                                    color: isTalking
                                        ? AppColors.success.withValues(alpha: 0.35)
                                        : Colors.black.withValues(alpha: 0.6),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: isTalking ? AppColors.success : Colors.white24,
                                      width: isTalking ? 1.2 : 0.8,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        isTalking ? Icons.mic_rounded : Icons.mic_off_rounded,
                                        color: isTalking ? AppColors.success : Colors.white60,
                                        size: 12,
                                      ),
                                      const SizedBox(width: 3.5),
                                      Text(
                                        isTalking ? "Speaking..." : "Hold Mic",
                                        style: TextStyle(
                                          color: isTalking ? AppColors.success : Colors.white70,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),

                          // Fullscreen Toggle
                          if (widget.onToggleFullscreen != null) ...[
                            const SizedBox(width: 6),
                            InkWell(
                              onTap: () {
                                _startHideControlsTimer();
                                widget.onToggleFullscreen?.call();
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  widget.isFullscreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
  },
);
}
}
