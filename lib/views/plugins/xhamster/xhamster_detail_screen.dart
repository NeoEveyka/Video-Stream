import 'package:provider/provider.dart';
import '../../../providers/auth_provider.dart';
import '../../chat/widgets/direct_media_share_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/xhamster_model.dart';
import '../../../services/xhamster_service.dart';
import '../../../utils/constants.dart';
import '../../../utils/back_to_top_helper.dart';
import 'xhamster_category_videos_screen.dart';
import 'widgets/xhamster_video_card.dart';

/// Full Featured Dedicated Detail Screen for an xHamster video
class XHamsterDetailScreen extends StatefulWidget {
  final XHamsterVideoItem video;
  final List<XHamsterVideoItem>? playlist;
  final int playlistIndex;

  const XHamsterDetailScreen({
    super.key,
    required this.video,
    this.playlist,
    this.playlistIndex = 0,
  });

  @override
  State<XHamsterDetailScreen> createState() => _XHamsterDetailScreenState();
}

class _XHamsterDetailScreenState extends State<XHamsterDetailScreen> {
  final ScrollController _scrollController = ScrollController();
  XHamsterVideoDetail? _detail;
  bool _isLoading = true;
  bool _isSaving = false;

  static const Color brandPrimary = Color(0xFFFF2D55); // Iconic xHamster Crimson Red
  static const Color brandDark = Color(0xFFC2185B);
  static const Color bgDark = Color(0xFF121212);
  static const Color cardDark = Color(0xFF1E1E1E);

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
      final detail = await XHamsterService.instance.fetchVideoDetail(widget.video);
      if (mounted) {
        setState(() {
          _detail = detail;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading xHamster video detail: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _shareVideo() {
    final authUser = context.read<AuthProvider>().userModel;
    final link = widget.video.toLinkModel(authUser.uid);
    DirectMediaShareSheet.showForLink(
      context,
      link,
      extraData: {
        'pluginId': XHamsterService.pluginId,
        'linkId': 'xhamster_${widget.video.id}',
        'originalUrl': widget.video.url,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveBg = isDark ? bgDark : const Color(0xFFF6F6F6);

    return AutoScrollBackScope(
      controller: _scrollController,
      child: Scaffold(
        backgroundColor: effectiveBg,
        appBar: AppBar(
          backgroundColor: isDark ? const Color(0xFF181818) : Colors.white,
          elevation: 0,
          centerTitle: false,
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: isDark ? Colors.white : Colors.black87,
              size: 20,
            ),
            onPressed: () => BackToTopHelper.pop(context, controller: _scrollController),
          ),
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: brandPrimary,
                borderRadius: BorderRadius.circular(5),
              ),
              child: const Text(
                "x",
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                  height: 1.1,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                widget.video.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_rounded, size: 20),
            tooltip: "Share",
            color: isDark ? Colors.white : Colors.black87,
            onPressed: _shareVideo,
          ),
          const VerticalDivider(width: 1, thickness: 1),
          IconButton(
            icon: const Icon(Icons.open_in_browser_rounded, size: 20),
            tooltip: "Open in Browser",
            color: isDark ? Colors.white : Colors.black87,
            onPressed: () => XHamsterService.instance.openExternalUrl(widget.video.url),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                color: brandPrimary,
                strokeWidth: 2.5,
              ),
            )
          : SingleChildScrollView(
              controller: _scrollController,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. Hero Player Banner
                      _buildHeroBanner(context),
                      const SizedBox(height: 16),

                      // 2. Video Title, Uploader & Badges
                      _buildMetadataSection(isDark),
                      const SizedBox(height: 16),

                      // 3. Primary Action Buttons
                      _buildActionButtons(context),
                      const SizedBox(height: 20),

                      // 4. Stream Qualities (if resolved)
                      if (_detail != null && _detail!.qualities.isNotEmpty) ...[
                        _buildQualitiesSection(isDark),
                        const SizedBox(height: 20),
                      ],

                      // 5. Description (if any)
                      if (_detail != null && _detail!.description.isNotEmpty) ...[
                        _buildDescriptionSection(isDark),
                        const SizedBox(height: 20),
                      ],

                      // 6. Categories & Tags Chips
                      if (_detail != null &&
                          (_detail!.categories.isNotEmpty || _detail!.tags.isNotEmpty)) ...[
                        _buildTagsSection(context, isDark),
                        const SizedBox(height: 24),
                      ],

                      // 7. Related Videos
                      if (_detail != null && _detail!.relatedVideos.isNotEmpty) ...[
                        _buildRelatedVideosSection(context, isDark),
                        const SizedBox(height: 32),
                      ],
                    ],
                  ),
                ),
              ),
            ),
      ),
    );
  }

  Widget _buildHeroBanner(BuildContext context) {
    final poster = _detail?.video.posterUrl ?? widget.video.posterUrl;

    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: Colors.black,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.5),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (poster.isNotEmpty)
                CachedNetworkImage(
                  imageUrl: poster,
                  fit: BoxFit.cover,
                  httpHeaders: AppConstants.imageHeaders,
                  errorWidget: (context, url, error) => const Center(
                    child: Icon(Icons.play_circle_outline_rounded, size: 50, color: Colors.white24),
                  ),
                ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.2),
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.8),
                      ],
                    ),
                  ),
                ),
              ),
              Center(
                child: InkWell(
                  onTap: () => _playVideo(context),
                  borderRadius: BorderRadius.circular(50),
                  child: Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [brandPrimary, brandDark],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: brandPrimary.withValues(alpha: 0.5),
                          blurRadius: 20,
                          spreadRadius: 3,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      size: 40,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              if (widget.video.duration.isNotEmpty)
                Positioned(
                  bottom: 12,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      widget.video.duration,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMetadataSection(bool isDark) {
    final title = _detail?.video.title ?? widget.video.title;
    final views = _detail?.views.isNotEmpty == true ? _detail!.views : widget.video.views;
    final uploader = _detail?.uploader.isNotEmpty == true ? _detail!.uploader : widget.video.uploader;
    final rating = _detail?.rating.isNotEmpty == true ? _detail!.rating : widget.video.rating;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: isDark ? Colors.white : Colors.black87,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            if (uploader.isNotEmpty) ...[
              const Icon(Icons.person_pin_rounded, size: 16, color: brandPrimary),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  uploader,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: brandPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
            ],
            if (views.isNotEmpty) ...[
              Icon(Icons.visibility_outlined, size: 15, color: isDark ? Colors.white54 : Colors.black45),
              const SizedBox(width: 4),
              Text(
                views,
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
              const SizedBox(width: 12),
            ],
            if (rating.isNotEmpty) ...[
              const Icon(Icons.thumb_up_alt_rounded, size: 14, color: Colors.greenAccent),
              const SizedBox(width: 4),
              Text(
                rating,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Colors.greenAccent,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildActionButtons(BuildContext context) {
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: ElevatedButton.icon(
            onPressed: () => _playVideo(context),
            icon: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 22),
            label: const Text(
              "Play Now",
              style: TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w900,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: brandPrimary,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              elevation: 4,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 2,
          child: OutlinedButton.icon(
            onPressed: _isSaving
                ? null
                : () async {
                    setState(() => _isSaving = true);
                    await XHamsterService.instance.saveToSavedLinks(
                      context,
                      _detail?.video ?? widget.video,
                      streamUrl: _detail?.streamUrl,
                    );
                    if (mounted) setState(() => _isSaving = false);
                  },
            icon: _isSaving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: brandPrimary),
                  )
                : const Icon(Icons.bookmark_add_rounded, color: brandPrimary, size: 20),
            label: const Text(
              "Bookmark",
              style: TextStyle(
                color: brandPrimary,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: brandPrimary, width: 1.2),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQualitiesSection(bool isDark) {
    final qualities = _detail!.qualities;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? cardDark : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? Colors.white10 : Colors.black12,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.high_quality_rounded, size: 18, color: brandPrimary),
              SizedBox(width: 6),
              Text(
                "Available Streaming Qualities",
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: brandPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: qualities.keys.map((q) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: brandPrimary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: brandPrimary.withValues(alpha: 0.4)),
                ),
                child: Text(
                  q,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: brandPrimary,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildDescriptionSection(bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? cardDark : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Description",
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(
            _detail!.description,
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTagsSection(BuildContext context, bool isDark) {
    final all = [..._detail!.categories, ..._detail!.tags];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "Categories & Tags",
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: all.map((tag) {
            return ActionChip(
              label: Text(tag),
              labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              backgroundColor: isDark ? const Color(0xFF242424) : const Color(0xFFECECEC),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => XHamsterCategoryVideosScreen(
                      categoryName: tag,
                      categorySlug: tag.toLowerCase().replaceAll(' ', '-'),
                    ),
                  ),
                );
              },
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildRelatedVideosSection(BuildContext context, bool isDark) {
    final related = _detail!.relatedVideos;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "Related Videos",
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            childAspectRatio: 0.85,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
          ),
          itemCount: related.length,
          itemBuilder: (ctx, idx) {
            return XHamsterVideoCard(
              video: related[idx],
              playlist: related,
              playlistIndex: idx,
              isCompactGrid: true,
            );
          },
        ),
      ],
    );
  }

  void _playVideo(BuildContext context) {
    HapticFeedback.lightImpact();
    XHamsterService.instance.playVideo(
      context,
      video: _detail?.video ?? widget.video,
      detail: _detail,
      playlist: widget.playlist,
      playlistIndex: widget.playlistIndex,
    );
  }
}
