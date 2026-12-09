import 'package:flutter/material.dart';
import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../../models/tikporn_model.dart';

/// TikTok-style vertical reel card for TikPorn
/// Full-screen portrait video with overlay controls: like, caption, username, share
class TikPornReelCard extends StatefulWidget {
  final TikPornVideoItem video;
  final VoidCallback? onTap;
  final String username;
  final String caption;
  final int likes;
  final int views;

  const TikPornReelCard({
    super.key,
    required this.video,
    this.onTap,
    required this.username,
    required this.caption,
    required this.likes,
    required this.views,
  });

  @override
  State<TikPornReelCard> createState() => _TikPornReelCardState();
}

class _TikPornReelCardState extends State<TikPornReelCard> {
  bool _isLiked = false;
  bool _isPlaying = true;
  bool _showControls = true;
  Timer? _controlsTimer;

  @override
  void initState() {
    super.initState();
    _startControlsTimer();
  }

  @override
  void dispose() {
    _controlsTimer?.cancel();
    super.dispose();
  }

  void _startControlsTimer() {
    _controlsTimer?.cancel();
    _controlsTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _showControls = false);
    });
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    if (_showControls) _startControlsTimer();
  }

  void _toggleLike() {
    setState(() => _isLiked = !_isLiked);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _toggleControls,
      onDoubleTap: _toggleLike,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Video placeholder (thumbnail) — replaced by actual video player when tapped
          CachedNetworkImage(
            imageUrl: widget.video.posterUrl.isNotEmpty
                ? widget.video.posterUrl
                : widget.video.url,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            memCacheWidth: 720,
            fadeInDuration: const Duration(milliseconds: 120),
            placeholder: (context, url) => Container(
              color: Colors.black,
              child: const Center(
                child: CircularProgressIndicator(
                  color: Colors.redAccent,
                  strokeWidth: 2,
                ),
              ),
            ),
            errorWidget: (context, url, error) => Container(
              color: Colors.black,
              child: const Center(
                child: Icon(Icons.videocam_off_rounded, color: Colors.white38, size: 44),
              ),
            ),
          ),

          // Dark gradient overlay for readability
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.35),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.85),
                  ],
                  stops: const [0.0, 0.5, 1.0],
                ),
              ),
            ),
          ),

          // Top: Close / back indicator (subtle)
          if (_showControls)
            Positioned(
              top: 44,
              left: 12,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(
                  Icons.close_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),

          // Left side: Like & interactive icons (TikTok style)
          if (_showControls)
            Positioned(
              right: 16,
              bottom: 120,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildSideIcon(
                    icon: _isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                    color: _isLiked ? Colors.redAccent : Colors.white,
                    label: '${widget.likes}',
                    onTap: _toggleLike,
                  ),
                  const SizedBox(height: 16),
                  _buildSideIcon(
                    icon: Icons.comment_rounded,
                    color: Colors.white,
                    label: '',
                    onTap: () {},
                  ),
                  const SizedBox(height: 16),
                  _buildSideIcon(
                    icon: Icons.share_rounded,
                    color: Colors.white,
                    label: '',
                    onTap: () {},
                  ),
                  const SizedBox(height: 16),
                  _buildSideIcon(
                    icon: Icons.music_note_rounded,
                    color: Colors.white,
                    label: 'TikPorn Sound',
                    onTap: () {},
                  ),
                ],
              ),
            ),

          // Bottom: Caption, username, video progress
          if (_showControls)
            Positioned(
              left: 12,
              right: 12,
              bottom: 52,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.redAccent.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          '18+',
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  RichText(
                    text: TextSpan(
                      style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                      children: [
                        TextSpan(
                          text: '@${widget.username}  ',
                          style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w500),
                        ),
                        TextSpan(
                          text: widget.caption.isNotEmpty ? widget.caption : widget.video.title,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ],
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(Icons.remove_red_eye_rounded, size: 14, color: Colors.white70),
                      const SizedBox(width: 4),
                      Text(
                        '${widget.views} views',
                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                      const Spacer(),
                      Text(
                        widget.video.duration,
                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  ),
                ],
              ),
            ),

          // Center play overlay (when not playing)
          if (!_isPlaying && _showControls)
            Center(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.5),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.play_circle_fill_rounded,
                  color: Colors.white,
                  size: 44,
                ),
              ),
            ),

          // Like animation burst
          if (_isLiked)
            Positioned(
              right: 16,
              bottom: 220,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.favorite_rounded, color: Colors.white, size: 20),
              ),
            ),

          // Tap to play video button (center)
          if (_showControls)
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    setState(() => _isPlaying = true);
                    widget.onTap?.call();
                  },
                  child: const Center(
                    child: Icon(Icons.play_circle_outline_rounded, color: Colors.white, size: 56),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSideIcon({
    required IconData icon,
    required Color color,
    required String label,
    required VoidCallback onTap,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.5),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 24),
          ),
        ),
        if (label.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
          ),
        ],
      ],
    );
  }
}
