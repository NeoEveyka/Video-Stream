import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../../models/pimpbunny_model.dart';
import '../../../../services/pimpbunny_service.dart';
import '../pimpbunny_detail_screen.dart';

/// Clean & Professional Video Card for PimpBunny Streams Plugin
class PimpbunnyVideoCard extends StatefulWidget {
  final PimpbunnyVideoItem video;
  final List<PimpbunnyVideoItem>? playlist;
  final int playlistIndex;
  final VoidCallback? onCategoryTap;
  final bool isCompactGrid;

  const PimpbunnyVideoCard({
    super.key,
    required this.video,
    this.playlist,
    this.playlistIndex = 0,
    this.onCategoryTap,
    this.isCompactGrid = false,
  });

  @override
  State<PimpbunnyVideoCard> createState() => _PimpbunnyVideoCardState();
}

class _PimpbunnyVideoCardState extends State<PimpbunnyVideoCard> {
  bool _isHovered = false;
  bool _isSaved = false;

  static const Color brandPrimary = Color(0xFFFF1B79); // Vibrant PimpBunny Pink
  static const Color brandAccent = Color(0xFFFF4081);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF16181F) : Colors.white;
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
              color: _isHovered
                  ? brandPrimary.withValues(alpha: 0.6)
                  : borderColor,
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
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF1A1A1A),
                              height: 1.3,
                              letterSpacing: -0.2,
                            ),
                          ),
                          SizedBox(height: widget.isCompactGrid ? 6 : 8),

                          // Uploader / Model Row
                          if (widget.video.uploader.isNotEmpty) ...[
                            Text(
                              widget.video.uploader,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: brandPrimary,
                              ),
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
                                  color: isDark
                                      ? Colors.white54
                                      : Colors.black45,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    widget.video.views,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: widget.isCompactGrid ? 11 : 12,
                                      fontWeight: FontWeight.w500,
                                      color: isDark
                                          ? Colors.white60
                                          : Colors.black54,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],

                              // Direct Stream Badge (compact cells are too narrow)
                              if (!widget.isCompactGrid)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: brandPrimary.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: brandPrimary.withValues(
                                        alpha: 0.3,
                                      ),
                                      width: 0.6,
                                    ),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.bolt_rounded,
                                        size: 11,
                                        color: brandPrimary,
                                      ),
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
                                  HapticFeedback.lightImpact();
                                  final success = await PimpbunnyService
                                      .instance
                                      .saveToSavedLinks(context, widget.video);
                                  if (mounted) {
                                    setState(
                                      () => _isSaved = success || _isSaved,
                                    );
                                  }
                                },
                                borderRadius: BorderRadius.circular(8),
                                child: Padding(
                                  padding: EdgeInsets.all(
                                    widget.isCompactGrid ? 2 : 4,
                                  ),
                                  child: Icon(
                                    _isSaved
                                        ? Icons.bookmark_added_rounded
                                        : Icons.bookmark_add_outlined,
                                    size: widget.isCompactGrid ? 16 : 20,
                                    color: _isSaved
                                        ? brandPrimary
                                        : (isDark
                                              ? Colors.white60
                                              : Colors.black45),
                                  ),
                                ),
                              ),

                              // Context Menu Button
                              InkWell(
                                onTap: () => _showContextMenu(context),
                                borderRadius: BorderRadius.circular(8),
                                child: Padding(
                                  padding: EdgeInsets.all(
                                    widget.isCompactGrid ? 2 : 4,
                                  ),
                                  child: Icon(
                                    Icons.more_vert_rounded,
                                    size: widget.isCompactGrid ? 16 : 20,
                                    color: isDark
                                        ? Colors.white60
                                        : Colors.black45,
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

  /// 16:9 Thumbnail Image with Quality & Duration Badges
  Widget _buildThumbnail(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Background Color Placeholder
          Container(color: const Color(0xFF1E1E24)),

          // Image
          if (widget.video.posterUrl.isNotEmpty)
            CachedNetworkImage(
              imageUrl: widget.video.posterUrl,
              fit: BoxFit.cover,
              httpHeaders: const {
                'User-Agent':
                    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
                'Referer': 'https://pimpbunny.com/',
              },
              placeholder: (context, url) => Container(
                color: const Color(0xFF1E1E24),
                child: const Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(brandPrimary),
                    ),
                  ),
                ),
              ),
              errorWidget: (context, url, error) => Container(
                color: const Color(0xFF1E1E24),
                child: const Center(
                  child: Icon(
                    Icons.broken_image_rounded,
                    color: Colors.white38,
                    size: 32,
                  ),
                ),
              ),
            )
          else
            const Center(
              child: Icon(
                Icons.play_circle_fill_rounded,
                color: brandPrimary,
                size: 40,
              ),
            ),

          // Hover / Subtle Gradient Overlay
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.2),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.75),
                  ],
                  stops: const [0.0, 0.5, 1.0],
                ),
              ),
            ),
          ),

          // Quality Badge (Top Left)
          Positioned(
            top: 8,
            left: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [brandPrimary, brandAccent],
                ),
                borderRadius: BorderRadius.circular(6),
                boxShadow: [
                  BoxShadow(
                    color: brandPrimary.withValues(alpha: 0.4),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Text(
                widget.video.quality,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),

          // Duration Badge (Bottom Right)
          if (widget.video.duration.isNotEmpty)
            Positioned(
              bottom: 8,
              right: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.15),
                    width: 0.5,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.timer_outlined,
                      size: 10,
                      color: Colors.white70,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      widget.video.duration,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Play Center Button on Hover
          if (_isHovered)
            Center(
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [brandPrimary, brandAccent],
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: brandPrimary.withValues(alpha: 0.5),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Center(
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 30,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Launch player or detail
  void _playVideo(BuildContext context) {
    HapticFeedback.lightImpact();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PimpbunnyDetailScreen(
          video: widget.video,
          playlist: widget.playlist,
          playlistIndex: widget.playlistIndex,
        ),
      ),
    );
  }

  /// Context Bottom Sheet Menu
  void _showContextMenu(BuildContext context) {
    HapticFeedback.mediumImpact();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1E2029) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header Drag Handle
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black12,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 12),

              // Title Header
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 6,
                ),
                child: Text(
                  widget.video.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const Divider(height: 16),

              // 1. Play Directly
              ListTile(
                leading: const Icon(
                  Icons.play_circle_fill_rounded,
                  color: brandPrimary,
                ),
                title: const Text("Play Immediately"),
                subtitle: const Text(
                  "Start video stream in hardware-accelerated player",
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  PimpbunnyService.instance.playVideo(
                    context,
                    video: widget.video,
                    playlist: widget.playlist,
                  );
                },
              ),

              // 2. Open Details Page
              ListTile(
                leading: const Icon(
                  Icons.info_outline_rounded,
                  color: Color(0xFF3B82F6),
                ),
                title: const Text("View Details & Qualities"),
                subtitle: const Text(
                  "Select 1080p / 720p resolution and related clips",
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _playVideo(context);
                },
              ),

              // 3. Save to Library
              ListTile(
                leading: const Icon(
                  Icons.bookmark_add_rounded,
                  color: Color(0xFF10B981),
                ),
                title: const Text("Save to Library"),
                subtitle: const Text("Bookmark to your Saved Links collection"),
                onTap: () async {
                  Navigator.pop(ctx);
                  final ok = await PimpbunnyService.instance.saveToSavedLinks(
                    context,
                    widget.video,
                  );
                  if (mounted) setState(() => _isSaved = ok || _isSaved);
                },
              ),

              // 4. Open in External Browser
              ListTile(
                leading: const Icon(
                  Icons.open_in_new_rounded,
                  color: Colors.grey,
                ),
                title: const Text("Open on PimpBunny"),
                subtitle: const Text("Open video page in mobile browser"),
                onTap: () {
                  Navigator.pop(ctx);
                  PimpbunnyService.instance.openExternalUrl(widget.video.url);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
