import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../../models/pornhub_model.dart';
import '../../../../services/pornhub_service.dart';
import '../../../../utils/constants.dart';
import '../pornhub_detail_screen.dart';

/// Clean & Professional Video Card for Pornhub Streams Plugin
class PornhubVideoCard extends StatefulWidget {
  final PornhubVideoItem video;
  final List<PornhubVideoItem>? playlist;
  final int playlistIndex;
  final VoidCallback? onCategoryTap;
  final bool isCompactGrid;

  const PornhubVideoCard({
    super.key,
    required this.video,
    this.playlist,
    this.playlistIndex = 0,
    this.onCategoryTap,
    this.isCompactGrid = false,
  });

  @override
  State<PornhubVideoCard> createState() => _PornhubVideoCardState();
}

class _PornhubVideoCardState extends State<PornhubVideoCard> {
  bool _isHovered = false;
  bool _isSaved = false;

  static const Color brandPrimary = Color(0xFFFFA31A); // Iconic Pornhub Gold / Amber

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF191919) : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: _isHovered ? 0.25 : 0.08)
        : Colors.black.withValues(alpha: _isHovered ? 0.20 : 0.07);

    return RepaintBoundary(
      child: MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, _isHovered ? -3 : 0, 0),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _isHovered ? brandPrimary.withValues(alpha: 0.6) : borderColor,
            width: _isHovered ? 1.5 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: _isHovered
                  ? brandPrimary.withValues(alpha: 0.22)
                  : Colors.black.withValues(alpha: isDark ? 0.45 : 0.06),
              blurRadius: _isHovered ? 18 : 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _playVideo(context),
              splashColor: brandPrimary.withValues(alpha: 0.15),
              highlightColor: brandPrimary.withValues(alpha: 0.08),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 1. Thumbnail + Badges Overlay
                  _buildThumbnail(context),

                  // 2. Video Info & Actions
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: widget.isCompactGrid ? 10 : 14,
                      vertical: widget.isCompactGrid ? 8 : 12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Title
                        Text(
                          widget.video.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: widget.isCompactGrid ? 13 : 14.5,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white : const Color(0xFF1A1A1A),
                            height: 1.3,
                            letterSpacing: -0.2,
                          ),
                        ),
                        SizedBox(height: widget.isCompactGrid ? 6 : 8),

                        // Uploader & Rating Row
                        if (widget.video.uploader.isNotEmpty || widget.video.rating.isNotEmpty) ...[
                          Row(
                            children: [
                              if (widget.video.uploader.isNotEmpty) ...[
                                Expanded(
                                  child: Text(
                                    widget.video.uploader,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: widget.isCompactGrid ? 11 : 12,
                                      fontWeight: FontWeight.w500,
                                      color: brandPrimary,
                                    ),
                                  ),
                                ),
                              ],
                              if (widget.video.rating.isNotEmpty) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: Colors.green.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.thumb_up_alt_rounded, size: 10, color: Colors.greenAccent),
                                      const SizedBox(width: 3),
                                      Text(
                                        widget.video.rating,
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.greenAccent,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                        ],

                        // Stats & Action Row
                        Row(
                          children: [
                            // Views
                            if (widget.video.views.isNotEmpty) ...[
                              Icon(
                                Icons.visibility_outlined,
                                size: widget.isCompactGrid ? 12 : 14,
                                color: isDark ? Colors.white54 : Colors.black45,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                widget.video.views,
                                style: TextStyle(
                                  fontSize: widget.isCompactGrid ? 11 : 12,
                                  fontWeight: FontWeight.w500,
                                  color: isDark ? Colors.white60 : Colors.black54,
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],

                            // Direct Stream Badge
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: brandPrimary.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: brandPrimary.withValues(alpha: 0.3),
                                  width: 0.6,
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.bolt_rounded, size: 11, color: brandPrimary),
                                  SizedBox(width: 2),
                                  Text(
                                    "Direct",
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: brandPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            const Spacer(),

                            // Quick Bookmark/Save Icon Button
                            InkWell(
                              onTap: () async {
                                final success = await PornhubService.instance.saveToSavedLinks(context, widget.video);
                                if (success && mounted) {
                                  setState(() => _isSaved = true);
                                }
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  _isSaved ? Icons.bookmark_added_rounded : Icons.bookmark_add_outlined,
                                  size: widget.isCompactGrid ? 16 : 18,
                                  color: _isSaved
                                      ? brandPrimary
                                      : (isDark ? Colors.white54 : Colors.black45),
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),

                            // Quick context menu
                            InkWell(
                              onTap: () => _showQuickMenu(context),
                              borderRadius: BorderRadius.circular(8),
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  Icons.more_vert_rounded,
                                  size: widget.isCompactGrid ? 16 : 18,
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
          // Background Image with Caching
          widget.video.posterUrl.isNotEmpty
              ? CachedNetworkImage(
                  imageUrl: widget.video.posterUrl,
                  fit: BoxFit.cover,
                  memCacheWidth: 400,
                  maxWidthDiskCache: 720,
                  maxHeightDiskCache: 720,
                  filterQuality: FilterQuality.low,
                  httpHeaders: AppConstants.imageHeaders,
                  placeholder: (context, url) => Container(
                    color: const Color(0xFF1E1E1E),
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: brandPrimary.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                  ),
                  errorWidget: (context, url, error) => Container(
                    color: const Color(0xFF1E1E1E),
                    child: const Icon(
                      Icons.play_circle_outline_rounded,
                      size: 38,
                      color: Colors.white24,
                    ),
                  ),
                )
              : Container(
                  color: const Color(0xFF1E1E1E),
                  child: const Icon(
                    Icons.play_circle_outline_rounded,
                    size: 38,
                    color: Colors.white24,
                  ),
                ),

          // Dark Gradient Vignette for Readability
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.15),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.75),
                  ],
                  stops: const [0.0, 0.5, 1.0],
                ),
              ),
            ),
          ),

          // Duration Badge (Bottom-Right)
          if (widget.video.duration.isNotEmpty)
            Positioned(
              right: 8,
              bottom: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.15),
                    width: 0.5,
                  ),
                ),
                child: Text(
                  widget.video.duration,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ),

          // HD Badge (Bottom-Left)
          Positioned(
            left: 8,
            bottom: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: brandPrimary,
                borderRadius: BorderRadius.circular(5),
              ),
              child: const Text(
                "HD",
                style: TextStyle(
                  color: Colors.black,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),

          // Center Play Button on Hover / Mobile
          Center(
            child: AnimatedScale(
              scale: _isHovered ? 1.08 : 0.95,
              duration: const Duration(milliseconds: 150),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black.withValues(alpha: _isHovered ? 0.80 : 0.45),
                  border: Border.all(
                    color: brandPrimary.withValues(alpha: _isHovered ? 0.9 : 0.4),
                    width: 1.5,
                  ),
                  boxShadow: _isHovered
                      ? [
                          BoxShadow(
                            color: brandPrimary.withValues(alpha: 0.35),
                            blurRadius: 16,
                            spreadRadius: 2,
                          ),
                        ]
                      : null,
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 26,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _playVideo(BuildContext context) {
    HapticFeedback.lightImpact();
    PornhubService.instance.playVideo(
      context,
      video: widget.video,
      playlist: widget.playlist,
      playlistIndex: widget.playlistIndex,
    );
  }

  void _showQuickMenu(BuildContext context) {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF181818),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Text(
                widget.video.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 14),

              // 1. Play Now
              ListTile(
                dense: true,
                leading: const Icon(Icons.play_arrow_rounded, color: brandPrimary),
                title: const Text("Play in High-Speed Player", style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(ctx);
                  _playVideo(context);
                },
              ),

              // 2. View Details Screen
              ListTile(
                dense: true,
                leading: const Icon(Icons.info_outline_rounded, color: Colors.white70),
                title: const Text("View Details & Related", style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => PornhubDetailScreen(video: widget.video),
                    ),
                  );
                },
              ),

              // 3. Save to Library (Cloudflare D1)
              ListTile(
                dense: true,
                leading: const Icon(Icons.bookmark_add_outlined, color: Colors.white70),
                title: const Text("Save to Library (Cloudflare Sync)", style: TextStyle(color: Colors.white)),
                onTap: () async {
                  Navigator.pop(ctx);
                  final ok = await PornhubService.instance.saveToSavedLinks(context, widget.video);
                  if (ok && mounted) {
                    setState(() => _isSaved = true);
                  }
                },
              ),

              // 4. Open External Browser
              ListTile(
                dense: true,
                leading: const Icon(Icons.open_in_browser_rounded, color: Colors.white70),
                title: const Text("Open on Pornhub", style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(ctx);
                  PornhubService.instance.openExternalUrl(widget.video.url);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
