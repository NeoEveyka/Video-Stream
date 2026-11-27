import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../providers/in_app_mini_player_provider.dart';
import '../services/pip_service.dart';
import '../utils/constants.dart';
import 'fast_network_image.dart';

class InAppMiniPlayerBar extends StatefulWidget {
  const InAppMiniPlayerBar({super.key});

  @override
  State<InAppMiniPlayerBar> createState() => _InAppMiniPlayerBarState();
}

class _InAppMiniPlayerBarState extends State<InAppMiniPlayerBar> {
  Offset? _position;

  // System PiP Window dimensions (16:9 Aspect Ratio)
  double _customWidth = 190.0;
  double _baseWidthForPinch = 190.0;

  double get _width => _customWidth.clamp(140.0, 320.0);
  double get _height => (_width * (9.0 / 16.0)).clamp(78.0, 180.0);

  bool _showControls = true;
  bool _isDragging = false;
  Timer? _hideControlsTimer;

  void _triggerControlsOverlay() {
    _hideControlsTimer?.cancel();
    setState(() {
      _showControls = !_showControls;
    });
    if (_showControls) {
      _startHideTimer();
    }
  }

  void _startHideTimer() {
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _showControls) {
        setState(() {
          _showControls = false;
        });
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _startHideTimer();
  }

  @override
  void dispose() {
    _hideControlsTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final miniPlayer = context.watch<InAppMiniPlayerProvider>();
    final isVisible = miniPlayer.isVisible && miniPlayer.currentLink != null;
    final link = miniPlayer.currentLink;
    final isPlaying = miniPlayer.isPlaying;

    if (!isVisible || link == null) {
      return const SizedBox.shrink();
    }

    final screenSize = MediaQuery.of(context).size;
    final padding = MediaQuery.of(context).padding;

    // Default position at bottom-right corner above bottom navigation
    final defaultX = screenSize.width - _width - 14;
    final defaultY = screenSize.height - _height - padding.bottom - 74;

    final currentX = (_position?.dx ?? defaultX).clamp(8.0, screenSize.width - _width - 8.0);
    final currentY = (_position?.dy ?? defaultY).clamp(padding.top + 8, screenSize.height - _height - padding.bottom - 8);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        AnimatedPositioned(
          duration: _isDragging
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          left: currentX,
          top: currentY,
          child: GestureDetector(
            onScaleStart: (details) {
              _baseWidthForPinch = _customWidth;
              setState(() => _isDragging = true);
            },
            onScaleUpdate: (details) {
              setState(() {
                if (details.pointerCount >= 2) {
                  _customWidth = (_baseWidthForPinch * details.scale).clamp(140.0, 320.0);
                } else {
                  final newX = currentX + details.focalPointDelta.dx;
                  final newY = currentY + details.focalPointDelta.dy;
                  _position = Offset(newX, newY);
                }
              });
            },
            onScaleEnd: (details) {
              setState(() {
                _isDragging = false;
                if (_position != null) {
                  // Swipe down past bottom threshold to dismiss
                  final dismissY =
                      screenSize.height - _height - padding.bottom - 18;
                  if (_position!.dy >= dismissY) {
                    _position = null;
                    miniPlayer.dismissMiniPlayer();
                    return;
                  }
                  // Snap horizontally to nearest screen edge
                  final centerX = _position!.dx + (_width / 2);
                  final snappedX = centerX < (screenSize.width / 2)
                      ? 12.0
                      : (screenSize.width - _width - 12.0);
                  final clampedY = _position!.dy.clamp(
                    padding.top + 8.0,
                    screenSize.height - _height - padding.bottom - 74.0,
                  );
                  _position = Offset(snappedX, clampedY);
                }
              });
            },
            onDoubleTap: () {
              miniPlayer.restoreToFullScreen(context);
            },
            onTap: _triggerControlsOverlay,
            child: Material(
              color: Colors.transparent,
              elevation: 12,
              borderRadius: BorderRadius.circular(18),
              child: Container(
                width: _width,
                height: _height,
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: AppColors.primaryLight.withValues(alpha: 0.35),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.7),
                      blurRadius: 20,
                      spreadRadius: 2,
                      offset: const Offset(0, 6),
                    ),
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.25),
                      blurRadius: 10,
                      spreadRadius: -1,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    // 1. Edge-to-Edge Pure Video Viewport (System PiP style)
                    Positioned.fill(
                      child: _buildMiniVideoWidget(miniPlayer),
                    ),

                    // 2. Animated Overlay Controls (Fades in/out on tap - System PiP feel)
                    AnimatedOpacity(
                      opacity: _showControls ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 200),
                      child: IgnorePointer(
                        ignoring: !_showControls,
                        child: Stack(
                          children: [
                            // Subtle Backdrop Gradient for readable controls
                            Positioned.fill(
                              child: Container(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.black.withValues(alpha: 0.55),
                                      Colors.black.withValues(alpha: 0.2),
                                      Colors.black.withValues(alpha: 0.7),
                                    ],
                                  ),
                                ),
                              ),
                            ),

                            // Top-Left: Fullscreen Expand + System PiP Buttons
                            Positioned(
                              top: 6,
                              left: 6,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  GestureDetector(
                                    onTap: () => miniPlayer.restoreToFullScreen(context),
                                    child: Container(
                                      padding: const EdgeInsets.all(5),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.6),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white.withValues(alpha: 0.25),
                                          width: 1,
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.open_in_full_rounded,
                                        color: Colors.white,
                                        size: 14,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  GestureDetector(
                                    onTap: () async {
                                      await PipService.setPipEnabled(
                                        enabled: true,
                                        isPlaying: isPlaying,
                                      );
                                      await PipService.enterPip();
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.all(5),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.6),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white.withValues(alpha: 0.25),
                                          width: 1,
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.picture_in_picture_alt_rounded,
                                        color: Colors.white,
                                        size: 14,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // Top-Right: Close 'X' Button
                            Positioned(
                              top: 6,
                              right: 6,
                              child: GestureDetector(
                                onTap: () => miniPlayer.dismissMiniPlayer(),
                                child: Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.6),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.25),
                                      width: 1,
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.close_rounded,
                                    color: Colors.white,
                                    size: 14,
                                  ),
                                ),
                              ),
                            ),

                            // Center: -10s / Play-Pause / +10s Controls
                            Center(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (_width >= 185) ...[
                                    GestureDetector(
                                      onTap: () {
                                        miniPlayer.seekRelative(
                                          const Duration(seconds: -10),
                                        );
                                        _startHideTimer();
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.all(6),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(alpha: 0.55),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.replay_10_rounded,
                                          color: Colors.white,
                                          size: 17,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                  ],
                                  GestureDetector(
                                    onTap: () {
                                      miniPlayer.togglePlayPause();
                                      _startHideTimer();
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.65),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white.withValues(alpha: 0.3),
                                          width: 1.5,
                                        ),
                                      ),
                                      child: miniPlayer.isBuffering
                                          ? const SizedBox(
                                              width: 22,
                                              height: 22,
                                              child: CircularProgressIndicator(
                                                color: Colors.white,
                                                strokeWidth: 2.2,
                                              ),
                                            )
                                          : Icon(
                                              isPlaying
                                                  ? Icons.pause_rounded
                                                  : Icons.play_arrow_rounded,
                                              color: Colors.white,
                                              size: _width < 200 ? 20 : 24,
                                            ),
                                    ),
                                  ),
                                  if (_width >= 185) ...[
                                    const SizedBox(width: 10),
                                    GestureDetector(
                                      onTap: () {
                                        miniPlayer.seekRelative(
                                          const Duration(seconds: 10),
                                        );
                                        _startHideTimer();
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.all(6),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(alpha: 0.55),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.forward_10_rounded,
                                          color: Colors.white,
                                          size: 17,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),

                            // Bottom: Clean 1-Line Video Title
                            Positioned(
                              left: 10,
                              right: 10,
                              bottom: 8,
                              child: GestureDetector(
                                onTap: () => miniPlayer.restoreToFullScreen(context),
                                child: Text(
                                  link.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.95),
                                    fontSize: _width < 200 ? 10.0 : 11.5,
                                    fontWeight: FontWeight.w600,
                                    shadows: const [
                                      Shadow(
                                        color: Colors.black,
                                        blurRadius: 4,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // 3. Always-visible sleek bottom progress bar
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: SizedBox(
                        height: 2.5,
                        child: LinearProgressIndicator(
                          value: miniPlayer.progress,
                          backgroundColor: Colors.white.withValues(alpha: 0.2),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            AppColors.accent,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMiniVideoWidget(InAppMiniPlayerProvider miniPlayer) {
    if (miniPlayer.isYouTube && miniPlayer.youtubeController != null) {
      return Center(
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: YoutubePlayer(
            controller: miniPlayer.youtubeController!,
            showVideoProgressIndicator: false,
          ),
        ),
      );
    } else if (miniPlayer.videoPlayerController != null &&
        miniPlayer.videoPlayerController!.value.isInitialized) {
      return Center(
        child: AspectRatio(
          aspectRatio: miniPlayer.videoPlayerController!.value.aspectRatio > 0
              ? miniPlayer.videoPlayerController!.value.aspectRatio
              : 16 / 9,
          child: VideoPlayer(miniPlayer.videoPlayerController!),
        ),
      );
    } else {
      return Stack(
        fit: StackFit.expand,
        children: [
          if (miniPlayer.currentLink?.thumbnailUrl.isNotEmpty == true)
            FastNetworkImage(
              imageUrl: miniPlayer.currentLink!.thumbnailUrl,
              fit: BoxFit.cover,
            )
          else
            Container(
              color: AppColors.surface,
              child: Center(
                child: Icon(Icons.video_library_rounded, color: AppColors.textMuted, size: 24),
              ),
            ),
          if (miniPlayer.isExtractingInBackground)
            Positioned.fill(
              child: Container(
                color: Colors.black45,
                child: Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor: AlwaysStoppedAnimation<Color>(AppColors.primaryLight),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    }
  }
}