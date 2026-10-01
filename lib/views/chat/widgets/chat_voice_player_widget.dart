import 'dart:io';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../../../models/direct_chat_message_model.dart';
import '../../../utils/constants.dart';

/// WhatsApp / Telegram style Voice Message Audio Player Widget with real playback,
/// seekable waveform / progress bar, duration timer, and speed multiplier.
class ChatVoicePlayerWidget extends StatefulWidget {
  final DirectChatMessageModel message;
  final bool isMe;

  const ChatVoicePlayerWidget({
    super.key,
    required this.message,
    required this.isMe,
  });

  @override
  State<ChatVoicePlayerWidget> createState() => _ChatVoicePlayerWidgetState();
}

class _ChatVoicePlayerWidgetState extends State<ChatVoicePlayerWidget> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  bool _isPlaying = false;
  bool _isLoading = false;
  double _playbackSpeed = 1.0;
  Duration _currentPosition = Duration.zero;
  Duration _totalDuration = Duration.zero;

  @override
  void initState() {
    super.initState();
    final secs = widget.message.mediaDurationSeconds ?? 
        (widget.message.extraData?['durationSeconds'] as num?)?.toInt() ?? 0;
    if (secs > 0) {
      _totalDuration = Duration(seconds: secs);
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_playerListener);
    _controller?.dispose();
    super.dispose();
  }

  void _playerListener() {
    if (!mounted || _controller == null) return;
    final value = _controller!.value;

    if (value.position != _currentPosition || value.isPlaying != _isPlaying) {
      setState(() {
        _currentPosition = value.position;
        _isPlaying = value.isPlaying;
        if (value.duration > Duration.zero) {
          _totalDuration = value.duration;
        }

        // Reset to beginning when playback finishes
        if (value.position >= value.duration && value.duration > Duration.zero) {
          _isPlaying = false;
          _controller?.seekTo(Duration.zero);
          _controller?.pause();
        }
      });
    }
  }

  Future<void> _initPlayer() async {
    if (_isInitialized && _controller != null) return;

    setState(() => _isLoading = true);

    try {
      final localPath = widget.message.localFilePath;
      final mediaUrl = widget.message.mediaUrl;

      if (localPath != null && File(localPath).existsSync()) {
        _controller = VideoPlayerController.file(File(localPath));
      } else if (mediaUrl != null && mediaUrl.isNotEmpty) {
        _controller = VideoPlayerController.networkUrl(Uri.parse(mediaUrl));
      } else {
        setState(() => _isLoading = false);
        return;
      }

      await _controller!.initialize();
      await _controller!.setPlaybackSpeed(_playbackSpeed);
      _controller!.addListener(_playerListener);

      if (mounted) {
        setState(() {
          _isInitialized = true;
          _isLoading = false;
          if (_controller!.value.duration > Duration.zero) {
            _totalDuration = _controller!.value.duration;
          }
        });
      }
    } catch (e) {
      debugPrint("VoicePlayer init error: $e");
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _togglePlay() async {
    if (!_isInitialized) {
      await _initPlayer();
    }

    if (_controller == null || !_controller!.value.isInitialized) return;

    if (_controller!.value.isPlaying) {
      await _controller!.pause();
    } else {
      // If at end, seek to start
      if (_controller!.value.position >= _controller!.value.duration) {
        await _controller!.seekTo(Duration.zero);
      }
      await _controller!.play();
    }
  }

  void _toggleSpeed() async {
    double nextSpeed = 1.0;
    if (_playbackSpeed == 1.0) {
      nextSpeed = 1.5;
    } else if (_playbackSpeed == 1.5) {
      nextSpeed = 2.0;
    } else {
      nextSpeed = 1.0;
    }

    setState(() => _playbackSpeed = nextSpeed);
    if (_controller != null && _isInitialized) {
      await _controller!.setPlaybackSpeed(nextSpeed);
    }
  }

  void _seekTo(double percent) {
    if (_controller == null || !_isInitialized || _totalDuration.inMilliseconds == 0) return;
    final targetMs = (_totalDuration.inMilliseconds * percent).round();
    _controller!.seekTo(Duration(milliseconds: targetMs));
  }

  String _formatDuration(Duration d) {
    final mins = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return "$mins:$secs";
  }

  @override
  Widget build(BuildContext context) {
    final isMe = widget.isMe;
    final progress = _totalDuration.inMilliseconds > 0
        ? (_currentPosition.inMilliseconds / _totalDuration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    final displayDurationStr = _isPlaying || _currentPosition > Duration.zero
        ? _formatDuration(_currentPosition)
        : _formatDuration(_totalDuration);

    final accentColor = isMe ? Colors.white : AppColors.primaryLight;
    final inactiveBarColor = isMe ? Colors.white30 : Colors.white24;
    final activeBarColor = isMe ? Colors.white : const Color(0xFF38BDF8);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      constraints: const BoxConstraints(minWidth: 200, maxWidth: 280),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Play / Pause / Loading Button
          GestureDetector(
            onTap: _togglePlay,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isMe
                    ? Colors.white.withValues(alpha: 0.22)
                    : AppColors.primary.withValues(alpha: 0.25),
              ),
              child: Center(
                child: _isLoading
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(accentColor),
                        ),
                      )
                    : Icon(
                        _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        color: accentColor,
                        size: 26,
                      ),
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Waveform / Progress Slider + Duration & Speed
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Waveform Bars (Interactive Seek)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragUpdate: (details) {
                    final box = context.findRenderObject() as RenderBox?;
                    if (box != null) {
                      final localPos = details.localPosition.dx;
                      final width = box.size.width - 60;
                      if (width > 0) {
                        _seekTo((localPos / width).clamp(0.0, 1.0));
                      }
                    }
                  },
                  onTapDown: (details) {
                    final box = context.findRenderObject() as RenderBox?;
                    if (box != null) {
                      final localPos = details.localPosition.dx;
                      final width = box.size.width - 60;
                      if (width > 0) {
                        _seekTo((localPos / width).clamp(0.0, 1.0));
                      }
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: List.generate(24, (i) {
                        final barPercent = i / 24.0;
                        final isPlayed = barPercent <= progress;
                        final barHeight = 6.0 + ((i * 7 + (i % 3) * 5) % 18);

                        return Container(
                          width: 3.0,
                          height: barHeight,
                          decoration: BoxDecoration(
                            color: isPlayed ? activeBarColor : inactiveBarColor,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        );
                      }),
                    ),
                  ),
                ),
                const SizedBox(height: 2),

                // Bottom Metadata: Duration & Playback Speed Capsule
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      displayDurationStr,
                      style: TextStyle(
                        color: isMe ? Colors.white70 : Colors.white.withValues(alpha: 0.72),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    GestureDetector(
                      onTap: _toggleSpeed,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.28),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.white12, width: 0.8),
                        ),
                        child: Text(
                          "${_playbackSpeed.toStringAsFixed(_playbackSpeed == 1.0 ? 0 : 1)}x",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
