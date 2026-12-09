import 'package:provider/provider.dart';
import '../../../providers/auth_provider.dart';
import '../../chat/widgets/direct_media_share_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/kamababa_model.dart';
import '../../../services/kamababa_service.dart';
import '../../../utils/constants.dart';
import '../../../utils/responsive_util.dart';
import '../../../utils/back_to_top_helper.dart';
import 'kamababa_category_videos_screen.dart';
import 'widgets/kamababa_video_card.dart';

/// Full Featured Dedicated Detail Screen for a KamaBaba video
class KamaBabaDetailScreen extends StatefulWidget {
  final KamaBabaVideoItem video;
  final List<KamaBabaVideoItem>? playlist;
  final int playlistIndex;

  const KamaBabaDetailScreen({
    super.key,
    required this.video,
    this.playlist,
    this.playlistIndex = 0,
  });

  @override
  State<KamaBabaDetailScreen> createState() => _KamaBabaDetailScreenState();
}

class _KamaBabaDetailScreenState extends State<KamaBabaDetailScreen> {
  final ScrollController _scrollController = ScrollController();
  KamaBabaVideoDetail? _detail;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isDescriptionExpanded = false;

  static const Color brandPrimary = Color(0xFFFF6D00); // KamaBaba Orange
  static const Color brandDark = Color(0xFFC75214);
  static const Color bgDark = Color(0xFF0F0F18);
  static const Color cardDark = Color(0xFF181826);

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    setState(() => _isLoading = true);
    try {
      final detail = await KamaBabaService.instance.fetchVideoDetail(widget.video);
      if (mounted) {
        setState(() {
          _detail = detail;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading KamaBaba video detail: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveBg = isDark ? bgDark : const Color(0xFFF5F5FA);

    return AutoScrollBackScope(
      controller: _scrollController,
      child: Scaffold(
        backgroundColor: effectiveBg,
        appBar: AppBar(
          backgroundColor: isDark ? const Color(0xFF141420) : Colors.white,
          elevation: 0,
          leading: IconButton(
            icon: Icon(Icons.arrow_back_ios_new_rounded, color: isDark ? Colors.white : Colors.black87, size: 20),
            onPressed: () => BackToTopHelper.pop(context, controller: _scrollController),
          ),
        title: Text(
          widget.video.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black87,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.bookmark_add_outlined, color: isDark ? Colors.white70 : Colors.black87),
            tooltip: "Save to Library",
            onPressed: _saveToLibrary,
          ),
          IconButton(
            icon: Icon(Icons.share_rounded, color: isDark ? Colors.white70 : Colors.black87),
            tooltip: "Share",
            onPressed: _shareVideo,
          ),
        ],
      ),
      body: _isLoading
          ? _buildLoadingState()
          : SingleChildScrollView(
              controller: _scrollController,
              padding: EdgeInsets.symmetric(
                horizontal: ResponsiveUtil.horizontalPadding(context),
                vertical: 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Hero Player Banner
                  _buildHeroBanner(context),
                  const SizedBox(height: 18),

                  // 2. Main Action Buttons (Play, Save, Copy Stream)
                  _buildActionButtons(context),
                  const SizedBox(height: 20),

                  // 3. Metadata & Stats Card
                  _buildMetadataCard(context, isDark),
                  const SizedBox(height: 20),

                  // 4. Description (Expandable)
                  if (_detail?.description.isNotEmpty == true) ...[
                    _buildDescriptionSection(isDark),
                    const SizedBox(height: 20),
                  ],

                  // 5. Categories & Tags Chips
                  if ((_detail?.categories.isNotEmpty == true) || (_detail?.tags.isNotEmpty == true)) ...[
                    _buildTagsSection(context, isDark),
                    const SizedBox(height: 24),
                  ],

                  // 6. Related Videos Section
                  if (_detail?.relatedVideos.isNotEmpty == true) ...[
                    _buildRelatedSection(context, isDark),
                    const SizedBox(height: 32),
                  ],
                ],
              ),
            ),
      ),
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: const [
          CircularProgressIndicator(color: brandPrimary),
          SizedBox(height: 16),
          Text(
            "Extracting video streams & details...",
            style: TextStyle(color: Colors.white70, fontSize: 14),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroBanner(BuildContext context) {
    final poster = _detail?.video.posterUrl.isNotEmpty == true
        ? _detail!.video.posterUrl
        : widget.video.posterUrl;

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppConstants.borderRadius + 4),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Thumbnail
            if (poster.isNotEmpty)
              CachedNetworkImage(
                imageUrl: poster,
                fit: BoxFit.cover,
                memCacheWidth: 800,
                maxWidthDiskCache: 1200,
                fadeInDuration: const Duration(milliseconds: 140),
                placeholder: (_, _) => Container(color: cardDark),
                errorWidget: (_, _, _) => Container(
                  color: cardDark,
                  child: const Center(child: Icon(Icons.movie_rounded, color: Colors.white24, size: 48)),
                ),
              )
            else
              Container(color: cardDark),

            // Vignette Gradient
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.3),
                      Colors.black.withValues(alpha: 0.1),
                      Colors.black.withValues(alpha: 0.8),
                    ],
                  ),
                ),
              ),
            ),

            // Big Play Button
            Center(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: _playStream,
                  borderRadius: BorderRadius.circular(50),
                  child: Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: brandPrimary,
                      boxShadow: [
                        BoxShadow(
                          color: brandPrimary.withValues(alpha: 0.5),
                          blurRadius: 24,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 40,
                    ),
                  ),
                ),
              ),
            ),

            // 18+ Adult Badge (Top Left)
            Positioned(
              top: 12,
              left: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFF1744), Color(0xFFFF5252)],
                  ),
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFFF1744).withValues(alpha: 0.5),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: const Text(
                  "18+ ADULT",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),

            // Duration and Quality Badge
            Positioned(
              bottom: 12,
              right: 12,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: brandDark.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      widget.video.quality.isNotEmpty ? widget.video.quality : 'HD',
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (widget.video.duration.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.8),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        widget.video.duration,
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButtons(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final isWide = constraints.maxWidth > 500;

      return Row(
        children: [
          // Primary Play Button
          Expanded(
            flex: isWide ? 2 : 3,
            child: ElevatedButton.icon(
              onPressed: _playStream,
              icon: const Icon(Icons.play_circle_filled_rounded, size: 20),
              label: const Text(
                "PLAY HD STREAM",
                style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.5),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: brandPrimary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppConstants.borderRadius),
                ),
                elevation: 4,
                shadowColor: brandPrimary.withValues(alpha: 0.4),
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Save to Library Button
          Expanded(
            flex: isWide ? 1 : 2,
            child: OutlinedButton.icon(
              onPressed: _isSaving ? null : _saveToLibrary,
              icon: _isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: brandPrimary),
                    )
                  : const Icon(Icons.bookmark_add_rounded, size: 18),
              label: Text(_isSaving ? "Saving..." : "Save"),
              style: OutlinedButton.styleFrom(
                foregroundColor: brandPrimary,
                side: const BorderSide(color: brandPrimary, width: 1.5),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppConstants.borderRadius),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Copy Direct Link Button
          IconButton.filledTonal(
            onPressed: _copyStreamLink,
            icon: const Icon(Icons.link_rounded, size: 20),
            tooltip: "Copy Direct Video Stream URL",
            style: IconButton.styleFrom(
              backgroundColor: cardDark,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.all(14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppConstants.borderRadius),
              ),
            ),
          ),
        ],
      );
    });
  }

  Widget _buildMetadataCard(BuildContext context, bool isDark) {
    final title = _detail?.video.title ?? widget.video.title;
    final views = _detail?.video.views ?? widget.video.views;
    final rating = _detail?.video.rating ?? widget.video.rating;
    final duration = _detail?.video.duration ?? widget.video.duration;
    final author = _detail?.author ?? 'KamaBaba';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? cardDark : Colors.white,
        borderRadius: BorderRadius.circular(AppConstants.borderRadius),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title
          Text(
            title,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 14),

          // Stats Chips Row
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (views.isNotEmpty)
                _buildStatChip(Icons.visibility_rounded, views, isDark),
              if (rating.isNotEmpty)
                _buildStatChip(Icons.thumb_up_rounded, "$rating Likes", isDark, color: brandPrimary),
              if (duration.isNotEmpty)
                _buildStatChip(Icons.timer_rounded, duration, isDark),
              _buildStatChip(Icons.verified_user_rounded, author, isDark, color: Colors.cyanAccent),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatChip(IconData icon, String text, bool isDark, {Color? color}) {
    final effectiveColor = color ?? (isDark ? Colors.white70 : Colors.black54);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: effectiveColor),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: effectiveColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDescriptionSection(bool isDark) {
    final text = _detail!.description;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? cardDark : Colors.white,
        borderRadius: BorderRadius.circular(AppConstants.borderRadius),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.description_outlined, size: 18, color: brandPrimary),
              const SizedBox(width: 8),
              Text(
                "About Video",
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            text,
            maxLines: _isDescriptionExpanded ? null : 3,
            overflow: _isDescriptionExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              color: isDark ? Colors.white70 : Colors.black87,
              height: 1.4,
            ),
          ),
          if (text.length > 120) ...[
            const SizedBox(height: 6),
            InkWell(
              onTap: () => setState(() => _isDescriptionExpanded = !_isDescriptionExpanded),
              child: Text(
                _isDescriptionExpanded ? "Show Less" : "Read More",
                style: const TextStyle(
                  color: brandPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTagsSection(BuildContext context, bool isDark) {
    final categories = _detail?.categories ?? widget.video.categories;
    final tags = _detail?.tags ?? widget.video.tags;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? cardDark : Colors.white,
        borderRadius: BorderRadius.circular(AppConstants.borderRadius),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.category_outlined, size: 18, color: brandPrimary),
              const SizedBox(width: 8),
              Text(
                "Categories & Tags",
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final cat in categories)
                _buildTagChip(
                  context,
                  cat,
                  isCategory: true,
                  isDark: isDark,
                ),
              for (final tag in tags)
                _buildTagChip(
                  context,
                  tag,
                  isCategory: false,
                  isDark: isDark,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTagChip(
    BuildContext context,
    String label, {
    required bool isCategory,
    required bool isDark,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => KamaBabaCategoryVideosScreen(
                title: label,
                categorySlug: isCategory ? label.toLowerCase().replaceAll(' ', '-') : null,
                tagSlug: !isCategory ? label.toLowerCase().replaceAll(' ', '-') : null,
              ),
            ),
          );
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: isCategory
                ? brandPrimary.withValues(alpha: 0.15)
                : (isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05)),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isCategory ? brandPrimary.withValues(alpha: 0.4) : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isCategory ? Icons.folder_rounded : Icons.tag_rounded,
                size: 13,
                color: isCategory ? brandPrimary : (isDark ? Colors.white60 : Colors.black54),
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isCategory ? FontWeight.bold : FontWeight.w500,
                  color: isCategory ? brandPrimary : (isDark ? Colors.white70 : Colors.black87),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRelatedSection(BuildContext context, bool isDark) {
    final related = _detail!.relatedVideos;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.auto_awesome_motion_rounded, size: 20, color: brandPrimary),
            const SizedBox(width: 8),
            Text(
              "Related MMS & Videos",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const Spacer(),
            Text(
              "${related.length} videos",
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white54 : Colors.black54,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Responsive Grid for Related Videos
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth > 900 ? 3 : (constraints.maxWidth > 550 ? 2 : 1);
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                childAspectRatio: cols == 1 ? 1.25 : 1.12,
              ),
              itemCount: related.length,
              itemBuilder: (ctx, idx) {
                final rVid = related[idx];
                return KamaBabaVideoCard(
                  video: rVid,
                  playlist: related,
                  playlistIndex: idx,
                );
              },
            );
          },
        ),
      ],
    );
  }

  void _playStream() {
    HapticFeedback.mediumImpact();
    KamaBabaService.instance.playVideo(
      context,
      video: widget.video,
      detail: _detail,
      playlist: widget.playlist ?? _detail?.relatedVideos,
      playlistIndex: widget.playlistIndex,
    );
  }

  Future<void> _saveToLibrary() async {
    setState(() => _isSaving = true);
    await KamaBabaService.instance.saveVideoToDatabase(
      context,
      widget.video,
      detail: _detail,
    );
    if (mounted) setState(() => _isSaving = false);
  }

  void _copyStreamLink() {
    final streamUrl = _detail?.streamUrl ?? widget.video.directStreamUrl;
    if (streamUrl.isNotEmpty) {
      Clipboard.setData(ClipboardData(text: streamUrl));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Direct MP4 stream URL copied to clipboard!"),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      Clipboard.setData(ClipboardData(text: widget.video.url));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Web page URL copied to clipboard!"),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _shareVideo() {
    final authUser = context.read<AuthProvider>().userModel;
    final link = widget.video.toLinkModel(authUser.uid, streamUrl: _detail?.streamUrl);
    DirectMediaShareSheet.showForLink(
      context,
      link,
      extraData: {
        'pluginId': KamaBabaService.pluginId,
        'linkId': 'kb_${widget.video.id}',
        'originalUrl': widget.video.url,
        if (_detail?.streamUrl != null && _detail!.streamUrl.isNotEmpty)
          'extractedMp4Url': _detail!.streamUrl,
      },
    );
  }
}
