import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../models/pimpbunny_model.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../services/pimpbunny_service.dart';
import '../../../../widgets/fast_network_image.dart';
import '../../../chat/widgets/direct_media_share_sheet.dart';
import '../pimpbunny_detail_screen.dart';
import '../pimpbunny_explorer_screen.dart';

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
  bool _isSaved = false;

  static const Color brandPrimary = Color(0xFFFF1B79); // Vibrant PimpBunny Pink
  static const Color brandAccent = Color(0xFFFF4081);

  void _openUploader(BuildContext context, [String? name]) {
    final creator = (name ?? widget.video.uploader).trim();
    if (creator.isEmpty) return;
    HapticFeedback.lightImpact();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PimpbunnyExplorerScreen(
          initialSearchQuery: creator,
          titleOverride: creator,
        ),
      ),
    );
  }

  void _shareVideo() {
    HapticFeedback.lightImpact();
    final authUser = context.read<AuthProvider>().userModel;
    final cachedDetail =
        PimpbunnyService.instance.getCachedDetail(widget.video.url);
    final streamUrl = cachedDetail?.streamUrl ?? widget.video.directStreamUrl;
    final link = widget.video.toLinkModel(
      authUser.uid,
      streamUrl: streamUrl,
    );
    DirectMediaShareSheet.showForLink(
      context,
      link,
      extraData: {
        'pluginId': PimpbunnyService.pluginId,
        'linkId': 'pimpbunny_${widget.video.id}',
        'originalUrl': widget.video.url,
        if (streamUrl.isNotEmpty)
          'extractedMp4Url': streamUrl,
        if (cachedDetail?.qualities.isNotEmpty ?? false)
          'qualities': cachedDetail!.qualities,
      },
    );

    // Warm up detail in background if not already cached
    if (cachedDetail == null) {
      PimpbunnyService.instance
          .fetchVideoDetail(widget.video)
          .catchError((_) => null);
    }
  }

  Widget _buildActionButton(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String tooltip,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: EdgeInsets.all(widget.isCompactGrid ? 4.5 : 5.5),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.05)
                : Colors.black.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            size: widget.isCompactGrid ? 13 : 16,
            color: color,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF16181F) : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.07);

    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: borderColor,
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.06),
              blurRadius: 10,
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
                        horizontal: widget.isCompactGrid ? 8 : 12,
                        vertical: widget.isCompactGrid ? 6 : 9,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 1. Title (Fixed height for uniform structured grid alignment)
                          SizedBox(
                            height: widget.isCompactGrid ? 32 : 36,
                            child: Text(
                              widget.video.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: widget.isCompactGrid ? 11.5 : 13.5,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF1A1A1A),
                                height: 1.2,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                          SizedBox(height: widget.isCompactGrid ? 5 : 7),

                          // 2. Dedicated Creator / Model Pills (Single line, separated for multiple creators)
                          Builder(
                            builder: (context) {
                              final creators = widget.video.uploaderList;
                              if (creators.isEmpty) {
                                return SizedBox(height: widget.isCompactGrid ? 24 : 28);
                              }
                              final displayCreators = creators.length > 2 ? creators.take(2).toList() : creators;
                              return SizedBox(
                                height: widget.isCompactGrid ? 24 : 28,
                                child: ClipRect(
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      for (int i = 0; i < displayCreators.length; i++) ...[
                                        if (i > 0) const SizedBox(width: 5),
                                        Flexible(
                                          child: Material(
                                            color: Colors.transparent,
                                            child: InkWell(
                                              onTap: () => _openUploader(context, displayCreators[i]),
                                              borderRadius: BorderRadius.circular(8),
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: 7,
                                                  vertical: 3,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: brandPrimary.withValues(alpha: 0.12),
                                                  borderRadius: BorderRadius.circular(8),
                                                  border: Border.all(
                                                    color: brandPrimary.withValues(alpha: 0.35),
                                                    width: 0.7,
                                                  ),
                                                ),
                                                child: Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    const Icon(
                                                      Icons.person_rounded,
                                                      size: 11.5,
                                                      color: brandPrimary,
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Flexible(
                                                      child: Text(
                                                        displayCreators[i],
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                        style: TextStyle(
                                                          fontSize: widget.isCompactGrid ? 11 : 12,
                                                          fontWeight: FontWeight.w700,
                                                          color: brandPrimary,
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 3),
                                                    const Icon(
                                                      Icons.arrow_forward_ios_rounded,
                                                      size: 8,
                                                      color: brandPrimary,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                      if (creators.length > 2) ...[
                                        const SizedBox(width: 4),
                                        Material(
                                          color: Colors.transparent,
                                          child: InkWell(
                                            onTap: () => _openUploader(context, creators[2]),
                                            borderRadius: BorderRadius.circular(8),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: brandPrimary.withValues(alpha: 0.12),
                                                borderRadius: BorderRadius.circular(8),
                                                border: Border.all(
                                                  color: brandPrimary.withValues(alpha: 0.35),
                                                  width: 0.7,
                                                ),
                                              ),
                                              child: Text(
                                                "+${creators.length - 2}",
                                                style: TextStyle(
                                                  fontSize: widget.isCompactGrid ? 10 : 11,
                                                  fontWeight: FontWeight.w800,
                                                  color: brandPrimary,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                          SizedBox(height: widget.isCompactGrid ? 5 : 7),

                          // 3. Action Bar: Stream Badge & Views (Left) + Save, Share, More (Right)
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.05)
                                      : Colors.black.withValues(alpha: 0.04),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: brandPrimary.withValues(alpha: 0.3),
                                    width: 0.6,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.bolt_rounded,
                                      size: 11,
                                      color: brandPrimary,
                                    ),
                                    const SizedBox(width: 2),
                                    Text(
                                      widget.video.quality.isNotEmpty
                                          ? widget.video.quality
                                          : "HD",
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: brandPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              if (widget.video.views.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.visibility_outlined,
                                      size: widget.isCompactGrid ? 11.5 : 13,
                                      color: isDark
                                          ? Colors.white54
                                          : Colors.black45,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      widget.video.views,
                                      style: TextStyle(
                                        fontSize: widget.isCompactGrid ? 10.5 : 11.5,
                                        fontWeight: FontWeight.w500,
                                        color: isDark
                                            ? Colors.white60
                                            : Colors.black54,
                                      ),
                                    ),
                                  ],
                                ),
                              ],

                              const Spacer(),

                              // Save Button
                              _buildActionButton(
                                context,
                                icon: _isSaved
                                    ? Icons.bookmark_added_rounded
                                    : Icons.bookmark_add_outlined,
                                color: _isSaved
                                    ? brandPrimary
                                    : (isDark ? Colors.white70 : Colors.black54),
                                tooltip: _isSaved ? "Saved" : "Save",
                                onTap: () async {
                                  HapticFeedback.lightImpact();
                                  final success = await PimpbunnyService
                                      .instance
                                      .saveToSavedLinks(context, widget.video);
                                  if (mounted) {
                                    setState(
                                      () => _isSaved = success,
                                    );
                                  }
                                },
                                isDark: isDark,
                              ),
                              const SizedBox(width: 4),

                              // Share Button
                              _buildActionButton(
                                context,
                                icon: Icons.share_rounded,
                                color: isDark ? Colors.white70 : Colors.black54,
                                tooltip: "Share",
                                onTap: _shareVideo,
                                isDark: isDark,
                              ),
                              const SizedBox(width: 4),

                              // More Options Button
                              _buildActionButton(
                                context,
                                icon: Icons.more_vert_rounded,
                                color: isDark ? Colors.white70 : Colors.black54,
                                tooltip: "More options",
                                onTap: () => _showContextMenu(context),
                                isDark: isDark,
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
            FastNetworkImage(
              imageUrl: PimpbunnyService.sanitizePimpbunnyImageUrl(widget.video.posterUrl),
              fit: BoxFit.cover,
              memCacheWidth: 1080,
              placeholderColor: const Color(0xFF1E1E24),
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
                    playlistIndex: widget.playlistIndex,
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

              // 4. Share Video
              ListTile(
                leading: const Icon(
                  Icons.share_rounded,
                  color: brandAccent,
                ),
                title: const Text("Share Video"),
                subtitle: const Text("Share stream link with friends"),
                onTap: () {
                  Navigator.pop(ctx);
                  _shareVideo();
                },
              ),

              // 5. Creator Profile / More by Uploader
              for (final creator in widget.video.uploaderList)
                ListTile(
                  leading: const Icon(
                    Icons.person_pin_rounded,
                    color: brandPrimary,
                  ),
                  title: Text("More by $creator"),
                  subtitle: const Text("Explore all videos from this creator"),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openUploader(context, creator);
                  },
                ),

              // 6. Open in External Browser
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
