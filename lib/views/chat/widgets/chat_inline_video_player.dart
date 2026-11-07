import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';
import '../../../models/direct_chat_message_model.dart';
import '../../../models/link_model.dart';
import '../../../widgets/video_thumbnail_widget.dart';
import '../../../services/global_playback_manager.dart';
import '../../../services/chat_local_storage_service.dart';
import '../../../services/direct_chat_service.dart';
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
  String? _errorMessage;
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
        _errorMessage = null;
      });

      try {
        String? validFilePath;
        final localPath = widget.message.localFilePath;

        // 1. Play directly from downloaded local file if it exists on device storage
        if (localPath != null && localPath.isNotEmpty && File(localPath).existsSync()) {
          validFilePath = localPath;
        } else {
          // 2. Local file missing or deleted: Try to download from Cloud URL & save to phone storage
          final cloudUrl = widget.message.mediaUrl;
          if (cloudUrl != null && cloudUrl.isNotEmpty) {
            try {
              final downloadedPath = await ChatLocalStorageService.downloadAndCacheMedia(
                mediaUrl: cloudUrl,
                type: DirectMessageType.video,
                connectionId: widget.message.chatId,
                isEncrypted: widget.message.extraData?['isEncrypted'] == true,
              );
              if (downloadedPath != null && File(downloadedPath).existsSync()) {
                validFilePath = downloadedPath;
                // Update localFilePath in chat service & local cache
                DirectChatService.instance.updateMessageLocalPath(
                  connectionId: widget.message.chatId,
                  messageId: widget.message.id,
                  localPath: downloadedPath,
                );
              }
            } catch (dlErr) {
              debugPrint("Download video error: $dlErr");
            }
          }
        }

        if (validFilePath != null && File(validFilePath).existsSync()) {
          _controller = VideoPlayerController.file(File(validFilePath));
        } else {
          // 3. Neither local file nor cloud URL available (or cloud URL expired past 30 days)
          setState(() {
            _isLoading = false;
            _hasError = true;
            _errorMessage = "Video is not available";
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
            _errorMessage = "Video is not available";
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

  Future<void> _saveToGallery() async {
    HapticFeedback.lightImpact();
    Uint8List? videoBytes;
    final localPath = widget.message.localFilePath;

    if (localPath != null && localPath.isNotEmpty && File(localPath).existsSync()) {
      videoBytes = await File(localPath).readAsBytes();
    } else if (widget.message.mediaUrl != null && widget.message.mediaUrl!.isNotEmpty) {
      try {
        final resp = await http
            .get(Uri.parse(widget.message.mediaUrl!))
            .timeout(const Duration(seconds: 45));
        if (resp.statusCode == 200) {
          videoBytes = resp.bodyBytes;
          // Also save to app storage
          final savedAppPath = await ChatLocalStorageService.saveMediaLocally(
            bytes: videoBytes,
            extension: '.mp4',
            type: DirectMessageType.video,
          );
          DirectChatService.instance.updateMessageLocalPath(
            connectionId: widget.message.chatId,
            messageId: widget.message.id,
            localPath: savedAppPath,
          );
        }
      } catch (e) {
        debugPrint("Error downloading video for gallery: $e");
      }
    }

    if (videoBytes != null && videoBytes.isNotEmpty) {
      final fileName = "vid_${DateTime.now().millisecondsSinceEpoch}.mp4";
      await ChatLocalStorageService.saveFileToPublicGallery(
        bytes: videoBytes,
        fileName: fileName,
        type: DirectMessageType.video,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Saved to Gallery"),
            backgroundColor: Color(0xFF10B981),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Video is not available"),
            backgroundColor: Color(0xFFEF4444),
            duration: Duration(seconds: 2),
          ),
        );
      }
    }
  }

  Future<void> _openFullScreen() async {
    _controller?.pause();
    String? validPath;
    final localPath = widget.message.localFilePath;

    if (localPath != null && localPath.isNotEmpty && File(localPath).existsSync()) {
      validPath = localPath;
    } else if (widget.message.mediaUrl != null && widget.message.mediaUrl!.isNotEmpty) {
      final dlPath = await ChatLocalStorageService.downloadAndCacheMedia(
        mediaUrl: widget.message.mediaUrl!,
        type: DirectMessageType.video,
        connectionId: widget.message.chatId,
      );
      if (dlPath != null && File(dlPath).existsSync()) {
        validPath = dlPath;
        DirectChatService.instance.updateMessageLocalPath(
          connectionId: widget.message.chatId,
          messageId: widget.message.id,
          localPath: dlPath,
        );
      } else {
        validPath = widget.message.mediaUrl;
      }
    }

    if (validPath == null || validPath.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Video is not available"),
            backgroundColor: Color(0xFFEF4444),
            duration: Duration(seconds: 2),
          ),
        );
      }
      return;
    }

    final tempLink = LinkModel(
      id: 'chat_vid_${widget.message.id}',
      userId: '',
      title: 'Video Message',
      originalUrl: validPath,
      extractedMp4Url: validPath,
      createdAt: DateTime.now(),
    );
    if (!mounted) return;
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
            Text("Video is not available",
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

            // 6. TOP BAR: Mute Button, Save to Gallery & Fullscreen Button (Visible when controls shown)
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
                      onTap: _saveToGallery,
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black.withValues(alpha: 0.55),
                        ),
                        child: const Icon(
                          Icons.save_alt_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    GestureDetector(
                      onTap: _openFullScreen,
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
                  color: Colors.black87,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.videocam_off_rounded,
                            color: Colors.white54, size: 28),
                        const SizedBox(height: 6),
                        Text(
                          _errorMessage ?? "Video is not available",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _hasError = false;
                              _errorMessage = null;
                            });
                            _initAndTogglePlay();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 5),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0284C7),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.refresh_rounded,
                                    color: Colors.white, size: 14),
                                SizedBox(width: 4),
                                Text(
                                  "Retry",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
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
