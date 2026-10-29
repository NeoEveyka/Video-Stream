import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../../models/kamababa_model.dart';
import '../../../../services/kamababa_service.dart';
import '../../../../services/deep_link_service.dart';
import '../../../../utils/constants.dart';
import '../kamababa_detail_screen.dart';

/// Premium Responsive Video Card for KamaBaba videos
class KamaBabaVideoCard extends StatefulWidget {
  final KamaBabaVideoItem video;
  final List<KamaBabaVideoItem>? playlist;
  final int playlistIndex;
  final VoidCallback? onCategoryTap;

  const KamaBabaVideoCard({
    super.key,
    required this.video,
    this.playlist,
    this.playlistIndex = 0,
    this.onCategoryTap,
  });

  @override
  State<KamaBabaVideoCard> createState() => _KamaBabaVideoCardState();
}

class _KamaBabaVideoCardState extends State<KamaBabaVideoCard> {
  bool _isHovered = false;

  static const Color brandPrimary = Color(0xFFFF6D00); // KamaBaba flame orange
  static const Color brandDark = Color(0xFFC75214);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return RepaintBoundary(
      child: MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        transform: Matrix4.translationValues(0, _isHovered ? -4 : 0, 0),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF161622) : Colors.white,
          borderRadius: BorderRadius.circular(AppConstants.borderRadius),
          border: Border.all(
            color: _isHovered
                ? brandPrimary.withValues(alpha: 0.6)
                : (isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06)),
            width: _isHovered ? 1.5 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: _isHovered
                  ? brandPrimary.withValues(alpha: 0.25)
                  : Colors.black.withValues(alpha: isDark ? 0.35 : 0.06),
              blurRadius: _isHovered ? 16 : 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppConstants.borderRadius),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _playVideo(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 1. Thumbnail + Badges Overlay
                  _buildThumbnail(context),

                  // 2. Video Info
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Title
                        Text(
                          widget.video.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white : Colors.black87,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 6),

                        // Stats & Action Row
                        Row(
                          children: [
                            if (widget.video.views.isNotEmpty) ...[
                              Icon(
                                Icons.visibility_rounded,
                                size: 13,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                widget.video.views,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: isDark ? Colors.white60 : Colors.black54,
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            if (widget.video.rating.isNotEmpty) ...[
                              Icon(
                                Icons.thumb_up_rounded,
                                size: 12,
                                color: brandPrimary,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                widget.video.rating,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: brandPrimary,
                                ),
                              ),
                            ],
                            const Spacer(),

                            // Quick Action Menu
                            InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => _showQuickActions(context),
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  Icons.more_vert_rounded,
                                  size: 16,
                                  color: isDark ? Colors.white54 : Colors.black45,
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
            ),
          ),
        ),
      ),
    ),
    );
  }

  Widget _buildThumbnail(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Image / Cover
          if (widget.video.posterUrl.isNotEmpty)
            CachedNetworkImage(
              imageUrl: widget.video.posterUrl,
              fit: BoxFit.cover,
              memCacheWidth: 400,
              maxWidthDiskCache: 720,
              maxHeightDiskCache: 720,
              filterQuality: FilterQuality.low,
              placeholder: (context, url) => Container(
                color: const Color(0xFF1E1E2C),
                child: const Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: brandPrimary,
                    ),
                  ),
                ),
              ),
              errorWidget: (context, url, error) => Container(
                color: const Color(0xFF1E1E2C),
                child: const Center(
                  child: Icon(Icons.video_library_rounded, color: Colors.white24, size: 36),
                ),
              ),
            )
          else
            Container(
              color: const Color(0xFF1E1E2C),
              child: const Center(
                child: Icon(Icons.video_library_rounded, color: Colors.white24, size: 36),
              ),
            ),

          // Gradient overlay for readability
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.2),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.7),
                  ],
                  stops: const [0.0, 0.5, 1.0],
                ),
              ),
            ),
          ),

          // HD Badge (Top Left)
          if (widget.video.quality.isNotEmpty)
            Positioned(
              top: 6,
              left: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: brandDark.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.4),
                      blurRadius: 4,
                    ),
                  ],
                ),
                child: Text(
                  widget.video.quality,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),

          // Play Hover Overlay Button (Center)
          Center(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 180),
              opacity: _isHovered ? 1.0 : 0.85,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: brandPrimary.withValues(alpha: 0.9),
                  boxShadow: [
                    BoxShadow(
                      color: brandPrimary.withValues(alpha: 0.4),
                      blurRadius: 12,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
            ),
          ),

          // Duration Badge (Bottom Right)
          if (widget.video.duration.isNotEmpty)
            Positioned(
              bottom: 6,
              right: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  widget.video.duration,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _playVideo(BuildContext context) {
    HapticFeedback.selectionClick();
    KamaBabaService.instance.playVideo(
      context,
      video: widget.video,
      playlist: widget.playlist,
      playlistIndex: widget.playlistIndex,
    );
  }

  void _openDetail(BuildContext context) {
    HapticFeedback.selectionClick();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => KamaBabaDetailScreen(
          video: widget.video,
          playlist: widget.playlist,
          playlistIndex: widget.playlistIndex,
        ),
      ),
    );
  }

  void _showQuickActions(BuildContext context) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1A28),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.video.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(color: Colors.white12),

              // Play Video Stream
              ListTile(
                leading: const Icon(Icons.play_circle_fill_rounded, color: brandPrimary),
                title: const Text("Play HD Stream", style: TextStyle(color: Colors.white)),
                subtitle: const Text("Stream instantly in in-app player", style: TextStyle(color: Colors.white54, fontSize: 11)),
                onTap: () {
                  Navigator.pop(ctx);
                  KamaBabaService.instance.playVideo(
                    context,
                    video: widget.video,
                    playlist: widget.playlist,
                    playlistIndex: widget.playlistIndex,
                  );
                },
              ),

              // Open Details
              ListTile(
                leading: const Icon(Icons.info_outline_rounded, color: Colors.amberAccent),
                title: const Text("View Full Details", style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(ctx);
                  _openDetail(context);
                },
              ),

              // Save to My Library
              ListTile(
                leading: const Icon(Icons.bookmark_add_rounded, color: Colors.cyanAccent),
                title: const Text("Save to Library", style: TextStyle(color: Colors.white)),
                onTap: () async {
                  Navigator.pop(ctx);
                  await KamaBabaService.instance.saveVideoToDatabase(context, widget.video);
                },
              ),

              // Share Link
              ListTile(
                leading: const Icon(Icons.share_rounded, color: Colors.lightGreenAccent),
                title: const Text("Share Video", style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(ctx);
                  DeepLinkService.shareMediaWithThumbnail(
                    title: widget.video.title,
                    url: widget.video.url,
                    thumbnailUrl: widget.video.posterUrl,
                    category: 'KamaBaba',
                  );
                },
              ),

              // Open Web Page in Browser
              ListTile(
                leading: const Icon(Icons.open_in_browser_rounded, color: Colors.white70),
                title: const Text("Open in Browser", style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(ctx);
                  KamaBabaService.instance.openExternalUrl(widget.video.url);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
