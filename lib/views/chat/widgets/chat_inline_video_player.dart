import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../../../models/direct_chat_message_model.dart';
import '../../../models/link_model.dart';
import '../../../widgets/video_thumbnail_widget.dart';
import '../../../services/global_playback_manager.dart';
import '../../player/video_player_screen.dart';
import 'package:provider/provider.dart';
import '../../../providers/direct_chat_provider.dart';

/// WhatsApp / Telegram Style Inline Video Player for Chat Bubbles
/// Plays video smoothly right inside the chat bubble without leaving the screen!
class ChatInlineVideoPlayer extends StatefulWidget {
  final DirectChatMessageModel message;
  final bool isMe;

  const ChatInlineVideoPlayer({
    super.key,
    required this.message,
    required this.isMe,
  });

  @override
  State<ChatInlineVideoPlayer> createState() => _ChatInlineVideoPlayerState();
}

class _ChatInlineVideoPlayerState extends State<ChatInlineVideoPlayer> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  bool _isLoading = false;
  bool _isPlaying = false;
  bool _isMuted = false;
  bool _showControls = true;
  bool _hasError = false;
  String? _playbackSessionId;

  void _requestInlineAuthority() {
    _playbackSessionId = 'chat_inline_${widget.message.id}_${identityHashCode(this)}';
    GlobalPlaybackManager.instance.requestPlaybackAuthority(
      sessionId: _playbackSessionId!,
      onStopRequested: () {
        if (mounted && _controller != null && _controller!.value.isPlaying) {
          _controller!.pause();
          setState(() {
            _isPlaying = false;
            _showControls = true;
          });
        }
      },
    );
  }

  @override
  void dispose() {
    if (_playbackSessionId != null) {
      GlobalPlaybackManager.instance.releasePlaybackAuthority(_playbackSessionId!);
    }
    _controller?.removeListener(_videoListener);
    try {
      _controller?.pause();
      _controller?.dispose();
    } catch (_) {}
    super.dispose();
  }

  void _videoListener() {
    if (!mounted || _controller == null) return;
    final val = _controller!.value;
    final isNowPlaying = val.isPlaying;
    if (isNowPlaying != _isPlaying) {
      setState(() => _isPlaying = isNowPlaying);
    }
    if (val.position >= val.duration && val.duration > Duration.zero) {
      setState(() {
        _isPlaying = false;
        _showControls = true;
      });
    }
  }

  Future<void> _initAndTogglePlay() async {
    if (widget.message.status == MessageDeliveryStatus.sending ||
        widget.message.status == MessageDeliveryStatus.failed) {
      return;
    }

    if (_controller == null) {
      setState(() {
        _isLoading = true;
        _hasError = false;
      });

      try {
        final hasLocal = widget.message.localFilePath != null &&
            File(widget.message.localFilePath!).existsSync();

        if (hasLocal) {
          _controller = VideoPlayerController.file(
            File(widget.message.localFilePath!),
          );
        } else if (widget.message.mediaUrl != null &&
            widget.message.mediaUrl!.isNotEmpty) {
          _controller = VideoPlayerController.networkUrl(
            Uri.parse(widget.message.mediaUrl!),
          );
        } else {
          setState(() {
            _isLoading = false;
            _hasError = true;
          });
          return;
        }

        await _controller!.initialize();
        _controller!.addListener(_videoListener);
        _requestInlineAuthority();
        await _controller!.play();

        if (mounted) {
          setState(() {
            _isInitialized = true;
            _isLoading = false;
            _isPlaying = true;
            _showControls = true;
          });
        }
      } catch (e) {
        debugPrint("ChatInlineVideoPlayer init error: $e");
        if (mounted) {
          setState(() {
            _isLoading = false;
            _hasError = true;
          });
        }
      }
    } else {
      if (_controller!.value.isPlaying) {
        await _controller!.pause();
        setState(() {
          _isPlaying = false;
          _showControls = true;
        });
      } else {
        if (_controller!.value.position >= _controller!.value.duration) {
          await _controller!.seekTo(Duration.zero);
        }
        _requestInlineAuthority();
        await _controller!.play();
        setState(() {
          _isPlaying = true;
          _showControls = true;
        });
      }
    }
  }

  void _toggleMute() {
    if (_controller == null) return;
    setState(() {
      _isMuted = !_isMuted;
      _controller!.setVolume(_isMuted ? 0.0 : 1.0);
    });
  }

  void _openFullScreen(String playablePath) {
    _controller?.pause();
    final tempLink = LinkModel(
      id: 'chat_vid_${widget.message.id}',
      userId: '',
      title: 'Video Message',
      originalUrl: playablePath,
      extractedMp4Url: playablePath,
      createdAt: DateTime.now(),
    );
    Navigator.of(context).push(VideoPlayerScreen.route(link: tempLink, isTempPlayback: true));
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final hasLocal = message.localFilePath != null &&
        File(message.localFilePath!).existsSync();
    final hasCloud = message.mediaUrl != null && message.mediaUrl!.isNotEmpty;
    final isSending = message.status == MessageDeliveryStatus.sending;
    final isFailed = message.status == MessageDeliveryStatus.failed;
    final playablePath =
        hasLocal ? message.localFilePath! : (message.mediaUrl ?? '');

    if (!hasLocal && !hasCloud && !isSending && !isFailed) {
      return Container(
        height: 120,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.black45,
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.videocam_off_rounded,
                color: Colors.white54, size: 26),
            SizedBox(height: 4),
            Text("Video unavailable",
                style: TextStyle(color: Colors.white70, fontSize: 11)),
          ],
        ),
      );
    }

    final durationSecs = message.mediaDurationSeconds ?? 0;
    final durationStr = durationSecs > 0
        ? "${(durationSecs ~/ 60)}:${(durationSecs % 60).toString().padLeft(2, '0')}"
        : "";

    return Container(
      constraints: const BoxConstraints(
        minHeight: 160,
        maxHeight: 260,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(14),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // 1. VIDEO SURFACE OR POSTER BACKGROUND
            if (_isInitialized && _controller != null)
              Center(
                child: AspectRatio(
                  aspectRatio: _controller!.value.aspectRatio > 0
                      ? _controller!.value.aspectRatio
                      : 16 / 9,
                  child: VideoPlayer(_controller!),
                ),
              )
            else
              _buildPoster(message),

            // 2. TAP AREA (Play / Pause / Show Controls)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (!_isInitialized) {
                    _initAndTogglePlay();
                  } else {
                    setState(() => _showControls = !_showControls);
                  }
                },
              ),
            ),

            // 3. SENDING STATE OVERLAY
            if (isSending)
              Positioned.fill(
                child: Container(
                  color: Colors.black.withValues(alpha: 0.45),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black.withValues(alpha: 0.7),
                        border: Border.all(color: Colors.white24, width: 1.2),
                      ),
                      child: const SizedBox(
                        width: 26,
                        height: 26,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            // 3b. FAILED STATE OVERLAY
            if (isFailed)
              Positioned.fill(
                child: Container(
                  color: Colors.black.withValues(alpha: 0.55),
                  child: Center(
                    child: GestureDetector(
                      onTap: () {
                        context.read<DirectChatProvider>().retryMediaUpload(
                              connectionId: message.chatId,
                              messageId: message.id,
                            );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.redAccent.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.35),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.refresh_rounded,
                                color: Colors.white, size: 16),
                            SizedBox(width: 4),
                            Text(
                              'Retry Upload',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            // 4. LOADING STATE SPINNER
            if (_isLoading)
              Positioned.fill(
                child: Container(
                  color: Colors.black.withValues(alpha: 0.4),
                  child: const Center(
                    child: SizedBox(
                      width: 32,
                      height: 32,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    ),
                  ),
                ),
              ),

            // 5. PLAY / PAUSE CENTER CONTROLS
            if (!isSending && !_isLoading && (!_isPlaying || _showControls))
              GestureDetector(
                onTap: _initAndTogglePlay,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.black.withValues(alpha: 0.65),
                    border: Border.all(color: Colors.white30, width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.4),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Icon(
                    _isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 32,
                  ),
                ),
              ),

            // 6. TOP BAR: Mute Button & Fullscreen Button (Visible when controls shown)
            if (_isInitialized && _showControls)
              Positioned(
                top: 6,
                right: 6,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GestureDetector(
                      onTap: _toggleMute,
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black.withValues(alpha: 0.55),
                        ),
                        child: Icon(
                          _isMuted
                              ? Icons.volume_off_rounded
                              : Icons.volume_up_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    GestureDetector(
                      onTap: () => _openFullScreen(playablePath),
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black.withValues(alpha: 0.55),
                        ),
                        child: const Icon(
                          Icons.fullscreen_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // 7. BOTTOM BAR: Video Progress Indicator & Duration
            if (_isInitialized && _controller != null)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    VideoProgressIndicator(
                      _controller!,
                      allowScrubbing: true,
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      colors: const VideoProgressColors(
                        playedColor: Color(0xFF38BDF8),
                        bufferedColor: Colors.white24,
                        backgroundColor: Colors.transparent,
                      ),
                    ),
                  ],
                ),
              ),

            // 8. DURATION BADGE (When Idle / Not playing)
            if (!_isPlaying && durationStr.isNotEmpty && !isSending)
              Positioned(
                bottom: 8,
                left: 8,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.videocam_rounded,
                          color: Colors.white70, size: 12),
                      const SizedBox(width: 3.5),
                      Text(
                        durationStr,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // 9. ERROR FALLBACK
            if (_hasError)
              Positioned.fill(
                child: Container(
                  color: Colors.black54,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline_rounded,
                            color: Colors.amber, size: 24),
                        const SizedBox(height: 4),
                        const Text(
                          "Failed to play video",
                          style: TextStyle(color: Colors.white70, fontSize: 11),
                        ),
                        const SizedBox(height: 6),
                        GestureDetector(
                          onTap: () => _openFullScreen(playablePath),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0284C7),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text(
                              "Open in Player",
                              style:
                                  TextStyle(color: Colors.white, fontSize: 11),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPoster(DirectChatMessageModel message) {
    final hasLocal = message.localFilePath != null &&
        File(message.localFilePath!).existsSync();
    final thumbBase64 = message.extraData?['thumb'] as String?;
    final hasCloud = message.mediaUrl != null && message.mediaUrl!.isNotEmpty;

    if (hasLocal) {
      return VideoThumbnailWidget(
        videoUrl: message.localFilePath!,
        fit: BoxFit.cover,
        height: 190,
        placeholder: _buildFallbackPoster(),
      );
    }

    if (thumbBase64 != null && thumbBase64.isNotEmpty) {
      try {
        final bytes = base64Decode(thumbBase64);
        return Image.memory(
          bytes,
          fit: BoxFit.cover,
          height: 190,
          width: double.infinity,
          gaplessPlayback: true,
          errorBuilder: (ctx, err, stack) {
            if (hasCloud) {
              return VideoThumbnailWidget(
                videoUrl: message.mediaUrl!,
                fit: BoxFit.cover,
                height: 190,
                placeholder: _buildFallbackPoster(),
              );
            }
            return _buildFallbackPoster();
          },
        );
      } catch (_) {}
    }

    if (hasCloud) {
      return VideoThumbnailWidget(
        videoUrl: message.mediaUrl!,
        fit: BoxFit.cover,
        height: 190,
        placeholder: _buildFallbackPoster(),
      );
    }

    return _buildFallbackPoster();
  }

  Widget _buildFallbackPoster() {
    return Container(
      height: 190,
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.movie_rounded,
          color: Colors.white.withValues(alpha: 0.18),
          size: 50,
        ),
      ),
    );
  }
}
