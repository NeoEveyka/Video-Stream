import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../../models/auntymaza_model.dart';
import '../../../../services/auntymaza_service.dart';
import '../auntymaza_detail_screen.dart';

/// Systematic, Clean & Professional Video Card for AuntyMaza 18+ Adult Streams
class AuntyMazaVideoCard extends StatefulWidget {
  final AuntyMazaVideoItem video;
  final List<AuntyMazaVideoItem>? playlist;
  final int playlistIndex;
  final VoidCallback? onCategoryTap;
  final bool isCompactGrid;

  const AuntyMazaVideoCard({
    super.key,
    required this.video,
    this.playlist,
    this.playlistIndex = 0,
    this.onCategoryTap,
    this.isCompactGrid = false,
  });

  @override
  State<AuntyMazaVideoCard> createState() => _AuntyMazaVideoCardState();
}

class _AuntyMazaVideoCardState extends State<AuntyMazaVideoCard> {
  bool _isHovered = false;
  bool _isSaved = false;

  static const Color brandPrimary = Color(0xFFFF3565); // Vibrant Crimson / Flame Pink
  static const Color brandGradientEnd = Color(0xFFFF6080);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF141422) : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: _isHovered ? 0.25 : 0.07)
        : Colors.black.withValues(alpha: _isHovered ? 0.20 : 0.06);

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
                  : Colors.black.withValues(alpha: isDark ? 0.40 : 0.06),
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
                  // 1. Thumbnail + Clean Badges Overlay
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

                            // Rating if available
                            if (widget.video.rating.isNotEmpty) ...[
                              Icon(
                                Icons.thumb_up_alt_outlined,
                                size: widget.isCompactGrid ? 11 : 12,
                                color: const Color(0xFF00E676),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                widget.video.rating,
                                style: TextStyle(
                                  fontSize: widget.isCompactGrid ? 10.5 : 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF00E676),
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],

                            // Go Engine Badge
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
                                    "Go Engine",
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
                                final success = await AuntyMazaService.instance.saveToSavedLinks(context, widget.video);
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
                  httpHeaders: const {
                    'User-Agent':
                        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
                    'Referer': 'https://auntymaza.co.im/',
                  },
                  placeholder: (context, url) => Container(
                    color: const Color(0xFF1A1A28),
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
                    color: const Color(0xFF1A1A28),
                    child: const Icon(
                      Icons.play_circle_outline_rounded,
                      size: 38,
                      color: Colors.white24,
                    ),
                  ),
                )
              : Container(
                  color: const Color(0xFF1A1A28),
                  child: const Icon(
                    Icons.play_circle_outline_rounded,
                    size: 38,
                    color: Colors.white24,
                  ),
                ),

          // Bottom Vignette Gradient
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.25),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.82),
                  ],
                  stops: const [0.0, 0.45, 1.0],
                ),
              ),
            ),
          ),

          // Top-Left Badges (18+ & HD)
          Positioned(
            top: 8,
            left: 8,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 18+ Mature Pill
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [brandPrimary, brandGradientEnd],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(6),
                    boxShadow: [
                      BoxShadow(
                        color: brandPrimary.withValues(alpha: 0.4),
                        blurRadius: 6,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: const Text(
                    "18+",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                const SizedBox(width: 5),

                // HD Badge with Glassmorphic styling
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.25),
                          width: 0.6,
                        ),
                      ),
                      child: const Text(
                        "HD",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Top-Right: Go Server ⚡ badge
          Positioned(
            top: 8,
            right: 8,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F3B82).withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: Colors.lightBlueAccent.withValues(alpha: 0.45),
                      width: 0.6,
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text("⚡", style: TextStyle(fontSize: 9.5)),
                      SizedBox(width: 3),
                      Text(
                        "Go Engine",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Bottom-Right: Frosted Glass Duration Pill
          if (widget.video.duration.isNotEmpty)
            Positioned(
              bottom: 8,
              right: 8,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                        width: 0.5,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.access_time_rounded,
                          size: 11,
                          color: Colors.white70,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          widget.video.duration,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          // Subtle, Modern Play Button on Hover
          if (_isHovered)
            Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(30),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                  child: Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: brandPrimary.withValues(alpha: 0.90),
                      boxShadow: [
                        BoxShadow(
                          color: brandPrimary.withValues(alpha: 0.5),
                          blurRadius: 16,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 32,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _playVideo(BuildContext context) {
    AuntyMazaService.instance.playVideo(
      context,
      video: widget.video,
      playlist: widget.playlist,
      playlistIndex: widget.playlistIndex,
    );
  }

  void _openDetailScreen(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AuntyMazaDetailScreen(
          video: widget.video,
          playlist: widget.playlist,
          playlistIndex: widget.playlistIndex,
        ),
      ),
    );
  }

  void _showQuickMenu(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1A1A28) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag Handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : Colors.black12,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Title Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [brandPrimary, brandGradientEnd],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.video.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                          Text(
                            "AuntyMaza 18+ Video • ${widget.video.duration}",
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isDark ? Colors.white54 : Colors.black45,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 16),

              // Play Now
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: brandPrimary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.bolt_rounded, color: brandPrimary),
                ),
                title: const Text("Play Stream with Go Engine ⚡", style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text("Instant high-speed playback"),
                onTap: () {
                  Navigator.pop(ctx);
                  _playVideo(context);
                },
              ),

              // View Full Details
              ListTile(
                leading: const Icon(Icons.info_outline_rounded),
                title: const Text("View Details & Related"),
                onTap: () {
                  Navigator.pop(ctx);
                  _openDetailScreen(context);
                },
              ),

              // Save to Library
              ListTile(
                leading: const Icon(Icons.bookmark_add_outlined),
                title: const Text("Save to Saved Links"),
                onTap: () {
                  Navigator.pop(ctx);
                  AuntyMazaService.instance.saveToSavedLinks(context, widget.video);
                },
              ),

              // Copy Original Link
              ListTile(
                leading: const Icon(Icons.link_rounded),
                title: const Text("Copy Video Page URL"),
                onTap: () {
                  Navigator.pop(ctx);
                  Clipboard.setData(ClipboardData(text: widget.video.url));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text("Link copied to clipboard!"),
                      duration: Duration(seconds: 2),
                    ),
                  );
                },
              ),

              // Open in Browser
              ListTile(
                leading: const Icon(Icons.open_in_browser_rounded),
                title: const Text("Open in External Browser"),
                onTap: () {
                  Navigator.pop(ctx);
                  AuntyMazaService.instance.openExternalUrl(widget.video.url);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
