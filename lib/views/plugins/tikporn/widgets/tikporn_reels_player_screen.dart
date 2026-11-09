import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';
import '../../../../models/tikporn_model.dart';
import '../../../../services/tikporn_service.dart';
import '../../../../utils/constants.dart';
import '../tikporn_profile_screen.dart';

/// Full-Screen TikTok / Instagram Reels Vertical Video Player with Preloading & Working Profile Navigation
class TikPornReelsPlayerScreen extends StatefulWidget {
  final List<TikPornVideoItem> playlist;
  final int initialIndex;
  final bool isStandalone;
  final bool isActive;
  final VoidCallback? onBackToHome;

  const TikPornReelsPlayerScreen({
    super.key,
    required this.playlist,
    this.initialIndex = 0,
    this.isStandalone = true,
    this.isActive = true,
    this.onBackToHome,
  });

  @override
  State<TikPornReelsPlayerScreen> createState() => _TikPornReelsPlayerScreenState();
}

class _TikPornReelsPlayerScreenState extends State<TikPornReelsPlayerScreen> {
  late PageController _pageController;
  late int _currentIndex;
  final Map<int, VideoPlayerController> _controllers = {};
  final Set<int> _likedIndices = {};
  final Map<int, int> _likeCounts = {};
  bool _isMuted = false;
  bool _showDoubleTapLeft = false;
  bool _showDoubleTapRight = false;
  int _accumulatedSkipSeconds = 0;
  Timer? _doubleTapSkipTimer;

  static const Map<String, String> _cdnHeaders = {
    'Referer': 'https://tik.porn/',
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36',
  };

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.playlist.isEmpty ? 0 : widget.playlist.length - 1);
    _pageController = PageController(initialPage: _currentIndex);

    // Initialize initial like counts
    for (int i = 0; i < widget.playlist.length; i++) {
      _likeCounts[i] = widget.playlist[i].likes;
    }

    _initControllersAround(_currentIndex);
  }

  @override
  void didUpdateWidget(TikPornReelsPlayerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive) {
      if (widget.isActive) {
        final c = _controllers[_currentIndex];
        if (c != null && c.value.isInitialized && !c.value.isPlaying) {
          c.play();
        } else if (c == null) {
          _initControllersAround(_currentIndex);
        }
      } else {
        _controllers[_currentIndex]?.pause();
      }
    }
    if (oldWidget.playlist != widget.playlist) {
      if (_currentIndex >= widget.playlist.length) {
        _currentIndex = (widget.playlist.length - 1).clamp(0, widget.playlist.length);
      }
      _initControllersAround(_currentIndex);
    }
  }

  @override
  void dispose() {
    _doubleTapSkipTimer?.cancel();
    _pageController.dispose();
    for (final c in _controllers.values) {
      c.dispose();
    }
    _controllers.clear();
    super.dispose();
  }

  // ── PRELOAD CONTROLLERS ENGINE ─────────────────────────────────────────────

  Future<void> _initControllersAround(int index) async {
    // 1. Current video (must play)
    await _initSingleController(index, autoPlay: true);

    // 2. Preload Next video
    if (index + 1 < widget.playlist.length) {
      _initSingleController(index + 1, autoPlay: false);
    }

    // 3. Preload Previous video
    if (index - 1 >= 0) {
      _initSingleController(index - 1, autoPlay: false);
    }

    // 4. Dispose far away controllers to keep memory light
    final keysToRemove = <int>[];
    for (final k in _controllers.keys) {
      if ((k < index - 1) || (k > index + 2)) {
        keysToRemove.add(k);
      }
    }
    for (final k in keysToRemove) {
      _controllers[k]?.dispose();
      _controllers.remove(k);
    }
  }

  Future<void> _initSingleController(int index, {required bool autoPlay}) async {
    if (index < 0 || index >= widget.playlist.length) return;
    if (_controllers.containsKey(index)) {
      if (autoPlay && index == _currentIndex && widget.isActive) {
        final c = _controllers[index]!;
        if (c.value.isInitialized && !c.value.isPlaying) {
          c.setVolume(_isMuted ? 0.0 : 1.0);
          c.play();
        }
      }
      return;
    }

    final video = widget.playlist[index];
    String? streamUrl = video.extractedMp4Url;

    if (streamUrl == null || streamUrl.isEmpty) {
      streamUrl = await TikPornService.instance.resolveStreamFast(video);
    }

    if (streamUrl == null || streamUrl.isEmpty) return;

    try {
      // 1. Direct attempt with Referer and UA CDN headers
      VideoPlayerController controller = VideoPlayerController.networkUrl(
        Uri.parse(streamUrl),
        httpHeaders: _cdnHeaders,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );

      _controllers[index] = controller;

      try {
        await controller.initialize().timeout(const Duration(seconds: 7));
      } catch (directErr) {
        // 2. Proxy fallback if Indian ISP or network blocks direct CDN
        debugPrint("Direct reel stream failed ($directErr), switching to backend proxy...");
        await controller.dispose();
        final proxyUrl =
            '${AppConstants.goBackendUrl}/api/proxy?url=${Uri.encodeComponent(streamUrl)}&referer=${Uri.encodeComponent('https://tik.porn/')}';
        controller = VideoPlayerController.networkUrl(
          Uri.parse(proxyUrl),
          videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
        );
        _controllers[index] = controller;
        await controller.initialize().timeout(const Duration(seconds: 10));
      }

      controller.setLooping(true);
      controller.setVolume(_isMuted ? 0.0 : 1.0);

      if (mounted) {
        if (autoPlay && index == _currentIndex && widget.isActive) {
          controller.play();
        }
        setState(() {});
      }
    } catch (e) {
      debugPrint("TikPorn Reels player init error at index $index: $e");
    }
  }

  void _onPageChanged(int index) {
    // Pause previous
    if (_controllers.containsKey(_currentIndex)) {
      _controllers[_currentIndex]?.pause();
    }

    setState(() {
      _currentIndex = index;
    });

    _initControllersAround(index);
  }

  void _togglePlayPause() {
    final c = _controllers[_currentIndex];
    if (c == null || !c.value.isInitialized) return;
    setState(() {
      if (c.value.isPlaying) {
        c.pause();
      } else {
        c.play();
      }
    });
  }

  void _toggleMute() {
    setState(() {
      _isMuted = !_isMuted;
      for (final c in _controllers.values) {
        c.setVolume(_isMuted ? 0.0 : 1.0);
      }
    });
  }

  void _shuffleAndPlay() {
    if (widget.playlist.isEmpty) return;
    HapticFeedback.mediumImpact();

    int nextIndex = _currentIndex;
    if (widget.playlist.length > 1) {
      final random = math.Random();
      do {
        nextIndex = random.nextInt(widget.playlist.length);
      } while (nextIndex == _currentIndex && widget.playlist.length > 1);
    }

    _pageController.animateToPage(
      nextIndex,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFFFF1744),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(milliseconds: 1400),
        margin: const EdgeInsets.only(bottom: 90, left: 36, right: 36),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.shuffle_rounded, color: Colors.white, size: 17),
            const SizedBox(width: 8),
            Text(
              '🔀 Shuffled to Reel #${nextIndex + 1}',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }

  void _toggleLike(int index) {
    HapticFeedback.lightImpact();
    setState(() {
      if (_likedIndices.contains(index)) {
        _likedIndices.remove(index);
        _likeCounts[index] = (_likeCounts[index] ?? 1) - 1;
      } else {
        _likedIndices.add(index);
        _likeCounts[index] = (_likeCounts[index] ?? 0) + 1;
      }
    });
  }

  void _onDoubleTapSkip(TapDownDetails details) {
    final controller = _controllers[_currentIndex];
    if (controller == null || !controller.value.isInitialized) return;

    final screenWidth = MediaQuery.of(context).size.width;
    final isForward = details.localPosition.dx >= (screenWidth / 2);
    final deltaSeconds = isForward ? 10 : -10;

    HapticFeedback.lightImpact();

    final currentPos = controller.value.position;
    final totalDuration = controller.value.duration;

    if (_doubleTapSkipTimer?.isActive ?? false) {
      if ((isForward && _accumulatedSkipSeconds > 0) || (!isForward && _accumulatedSkipSeconds < 0)) {
        _accumulatedSkipSeconds += deltaSeconds;
      } else {
        _accumulatedSkipSeconds = deltaSeconds;
      }
    } else {
      _accumulatedSkipSeconds = deltaSeconds;
    }

    Duration targetPos = currentPos + Duration(seconds: deltaSeconds);
    if (targetPos < Duration.zero) targetPos = Duration.zero;
    if (totalDuration > Duration.zero && targetPos > totalDuration) {
      targetPos = totalDuration;
    }

    controller.seekTo(targetPos);

    _doubleTapSkipTimer?.cancel();
    setState(() {
      _showDoubleTapRight = isForward;
      _showDoubleTapLeft = !isForward;
    });

    _doubleTapSkipTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) {
        setState(() {
          _showDoubleTapLeft = false;
          _showDoubleTapRight = false;
          _accumulatedSkipSeconds = 0;
        });
      }
    });
  }

  void _openCreatorProfile(TikPornVideoItem video) {
    HapticFeedback.selectionClick();
    // Pause video when leaving to profile
    _controllers[_currentIndex]?.pause();
    final slug = video.creatorSlug.isNotEmpty
        ? video.creatorSlug
        : video.username.toLowerCase().replaceAll(' ', '-').replaceAll('@', '');
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TikPornProfileScreen(
          username: video.username,
          avatarUrl: video.creatorAvatarUrl.isNotEmpty ? video.creatorAvatarUrl : video.posterUrl,
          modelName: video.username,
          modelSlug: slug,
        ),
      ),
    ).then((_) {
      if (mounted) {
        _controllers[_currentIndex]?.play();
      }
    });
  }

  void _shareReel(TikPornVideoItem video) {
    HapticFeedback.selectionClick();
    // ignore: deprecated_member_use
    Share.share(
      'Watch ${video.title} on TikPorn Reels:\n${video.url}',
      subject: video.title,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.playlist.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.transparent),
        body: const Center(
          child: Text('No Reels available', style: TextStyle(color: Colors.white70)),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Vertical PageView of Reels
          PageView.builder(
            controller: _pageController,
            scrollDirection: Axis.vertical,
            physics: const BouncingScrollPhysics(),
            itemCount: widget.playlist.length,
            onPageChanged: _onPageChanged,
            itemBuilder: (ctx, idx) {
              final video = widget.playlist[idx];
              final controller = _controllers[idx];
              final isCurrent = idx == _currentIndex;

              return _buildReelItem(video, controller, isCurrent, idx);
            },
          ),

          // 2. Top Bar (Back button, Title, Shuffle & Sound toggle)
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 12,
            right: 12,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.5),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white24, width: 0.8),
                  ),
                  child: IconButton(
                    icon: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 22),
                    tooltip: 'Back to Home',
                    onPressed: () {
                      if (widget.onBackToHome != null) {
                        widget.onBackToHome!();
                      } else {
                        Navigator.of(context).maybePop();
                      }
                    },
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.local_fire_department_rounded, color: Color(0xFFFF1744), size: 16),
                      SizedBox(width: 5),
                      Text(
                        'TikPorn Reels',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Shuffle / Randomizer Button
                    Container(
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.5),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white24, width: 0.8),
                      ),
                      child: IconButton(
                        icon: const Icon(Icons.shuffle_rounded, color: Colors.white, size: 20),
                        tooltip: 'Shuffle Random Reel',
                        onPressed: _shuffleAndPlay,
                      ),
                    ),
                    // Mute / Unmute Button
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.5),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white24, width: 0.8),
                      ),
                      child: IconButton(
                        icon: Icon(
                          _isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                        tooltip: _isMuted ? 'Unmute' : 'Mute',
                        onPressed: _toggleMute,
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

  Widget _buildReelItem(
    TikPornVideoItem video,
    VideoPlayerController? controller,
    bool isCurrent,
    int index,
  ) {
    final isInitialized = controller != null && controller.value.isInitialized;
    final isPlaying = isInitialized && controller.value.isPlaying;
    final isLiked = _likedIndices.contains(index);
    final likeCount = _likeCounts[index] ?? video.likes;

    return GestureDetector(
      onTap: _togglePlayPause,
      onDoubleTapDown: _onDoubleTapSkip,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // A. Video Layer / Thumbnail placeholder
          if (isInitialized)
            SizedBox.expand(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: controller.value.size.width,
                  height: controller.value.size.height,
                  child: VideoPlayer(controller),
                ),
              ),
            )
          else
            CachedNetworkImage(
              imageUrl: video.posterUrl,
              httpHeaders: _cdnHeaders,
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              placeholder: (context, url) => Container(
                color: Colors.black,
                child: const Center(
                  child: CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFFF1744)),
                    strokeWidth: 2.5,
                  ),
                ),
              ),
              errorWidget: (context, url, error) => Container(
                color: const Color(0xFF121212),
                child: const Center(
                  child: Icon(Icons.movie_rounded, color: Colors.white24, size: 48),
                ),
              ),
            ),

          // B. Dark Gradient overlay for top & bottom readability
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.4),
                      Colors.transparent,
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.85),
                    ],
                    stops: const [0.0, 0.2, 0.6, 1.0],
                  ),
                ),
              ),
            ),
          ),

          // C. Paused Icon indicator
          if (isInitialized && !isPlaying)
            Center(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.5),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 48,
                ),
              ),
            ),

          // D. Double-tap Skip Left Overlay (-10s / Rewind)
          if (_showDoubleTapLeft)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: MediaQuery.of(context).size.width * 0.45,
              child: IgnorePointer(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: const Duration(milliseconds: 200),
                  builder: (context, val, child) {
                    return Opacity(
                      opacity: val,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: [
                              Colors.black.withValues(alpha: 0.6),
                              Colors.transparent,
                            ],
                          ),
                          borderRadius: const BorderRadius.horizontal(
                            right: Radius.circular(120),
                          ),
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.18),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.fast_rewind_rounded,
                                  color: Colors.white,
                                  size: 34,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '-${_accumulatedSkipSeconds.abs()}s',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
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
                    );
                  },
                ),
              ),
            ),

          // D. Double-tap Skip Right Overlay (+10s / Fast-Forward)
          if (_showDoubleTapRight)
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: MediaQuery.of(context).size.width * 0.45,
              child: IgnorePointer(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: const Duration(milliseconds: 200),
                  builder: (context, val, child) {
                    return Opacity(
                      opacity: val,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerRight,
                            end: Alignment.centerLeft,
                            colors: [
                              Colors.black.withValues(alpha: 0.6),
                              Colors.transparent,
                            ],
                          ),
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(120),
                          ),
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.18),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.fast_forward_rounded,
                                  color: Colors.white,
                                  size: 34,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '+${_accumulatedSkipSeconds.abs()}s',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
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
                    );
                  },
                ),
              ),
            ),

          // E. Right Action Rail (Avatar, Like, Share, Mute)
          Positioned(
            right: 12,
            bottom: 80,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Creator Avatar with '+' Follow Badge
                GestureDetector(
                  onTap: () => _openCreatorProfile(video),
                  child: Stack(
                    alignment: Alignment.bottomCenter,
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            colors: [Color(0xFFFF1744), Color(0xFFFF4081)],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFFF1744).withValues(alpha: 0.4),
                              blurRadius: 8,
                            ),
                          ],
                        ),
                        child: CircleAvatar(
                          radius: 22,
                          backgroundColor: Colors.black,
                          backgroundImage: (video.creatorAvatarUrl.isNotEmpty ? video.creatorAvatarUrl : video.posterUrl).isNotEmpty
                              ? CachedNetworkImageProvider(
                                  video.creatorAvatarUrl.isNotEmpty ? video.creatorAvatarUrl : video.posterUrl,
                                  headers: _cdnHeaders,
                                )
                              : null,
                          child: (video.creatorAvatarUrl.isEmpty && video.posterUrl.isEmpty)
                              ? const Icon(Icons.person, color: Colors.white70)
                              : null,
                        ),
                      ),
                      Positioned(
                        bottom: -6,
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            color: Color(0xFFFF1744),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.add, color: Colors.white, size: 12),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),

                // Like Button
                GestureDetector(
                  onTap: () => _toggleLike(index),
                  child: Column(
                    children: [
                      Icon(
                        isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        color: isLiked ? const Color(0xFFFF1744) : Colors.white,
                        size: 34,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _formatNumber(likeCount),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Share Button
                GestureDetector(
                  onTap: () => _shareReel(video),
                  child: Column(
                    children: [
                      const Icon(Icons.share_rounded, color: Colors.white, size: 30),
                      const SizedBox(height: 4),
                      const Text(
                        'Share',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Views counter pill
                Column(
                  children: [
                    const Icon(Icons.remove_red_eye_rounded, color: Colors.white70, size: 24),
                    const SizedBox(height: 3),
                    Text(
                      _formatNumber(video.views),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // F. Bottom Info Rail (WORKING Profile Navigation + Caption + Audio Ticker)
          Positioned(
            left: 14,
            right: 76,
            bottom: 24,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // WORKING CREATOR PROFILE BUTTON
                GestureDetector(
                  onTap: () => _openCreatorProfile(video),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          radius: 13,
                          backgroundColor: Colors.white12,
                          backgroundImage: (video.creatorAvatarUrl.isNotEmpty ? video.creatorAvatarUrl : video.posterUrl).isNotEmpty
                              ? CachedNetworkImageProvider(
                                  video.creatorAvatarUrl.isNotEmpty ? video.creatorAvatarUrl : video.posterUrl,
                                  headers: _cdnHeaders,
                                )
                              : null,
                          child: (video.creatorAvatarUrl.isEmpty && video.posterUrl.isEmpty)
                              ? const Icon(Icons.person, color: Colors.white, size: 14)
                              : null,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          '@${video.username}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.verified_rounded,
                          color: Color(0xFF00B0FF),
                          size: 14,
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF1744).withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Text(
                            'Profile',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                // Caption / Title
                Text(
                  video.caption.isNotEmpty ? video.caption : video.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13.5,
                    height: 1.3,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),

                // Music Audio ticker
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.music_note_rounded, color: Colors.white70, size: 14),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        'Original Sound - ${video.username}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // G. Slim Seekbar at the very bottom
          if (isInitialized)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: VideoProgressIndicator(
                controller,
                allowScrubbing: true,
                colors: const VideoProgressColors(
                  playedColor: Color(0xFFFF1744),
                  bufferedColor: Colors.white24,
                  backgroundColor: Colors.white10,
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _formatNumber(int count) {
    if (count >= 1000000) {
      return '${(count / 1000000).toStringAsFixed(1)}M';
    }
    if (count >= 1000) {
      return '${(count / 1000).toStringAsFixed(1)}K';
    }
    return count > 0 ? count.toString() : 'Like';
  }
}

