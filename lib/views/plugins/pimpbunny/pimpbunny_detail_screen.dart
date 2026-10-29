import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/pimpbunny_model.dart';
import '../../../services/pimpbunny_service.dart';
import '../../../services/deep_link_service.dart';
import 'widgets/pimpbunny_video_card.dart';

/// Full Featured Dedicated Detail Screen for a PimpBunny video
class PimpbunnyDetailScreen extends StatefulWidget {
  final PimpbunnyVideoItem video;
  final List<PimpbunnyVideoItem>? playlist;
  final int playlistIndex;

  const PimpbunnyDetailScreen({
    super.key,
    required this.video,
    this.playlist,
    this.playlistIndex = 0,
  });

  @override
  State<PimpbunnyDetailScreen> createState() => _PimpbunnyDetailScreenState();
}

class _PimpbunnyDetailScreenState extends State<PimpbunnyDetailScreen> {
  PimpbunnyVideoDetail? _detail;
  bool _isLoading = true;
  bool _isSaving = false;

  static const Color brandPrimary = Color(0xFFFF1B79); // Vibrant PimpBunny Pink
  static const Color brandAccent = Color(0xFFFF4081);
  static const Color bgDark = Color(0xFF10121A);
  static const Color cardDark = Color(0xFF1A1D27);

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() => _isLoading = true);
    try {
      final detail = await PimpbunnyService.instance.fetchVideoDetail(widget.video);
      if (mounted) {
        setState(() {
          _detail = detail;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading PimpBunny video detail: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _shareVideo() {
    DeepLinkService.shareMediaWithThumbnail(
      title: widget.video.title,
      url: widget.video.url,
      thumbnailUrl: widget.video.posterUrl,
      category: '18+ Adult',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveBg = isDark ? bgDark : const Color(0xFFF7F8FA);

    return Scaffold(
      backgroundColor: effectiveBg,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF141620) : Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: isDark ? Colors.white : Colors.black87,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.video.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_rounded, size: 20),
            tooltip: "Share",
            onPressed: _shareVideo,
          ),
          IconButton(
            icon: const Icon(Icons.open_in_browser_rounded, size: 20),
            tooltip: "Open in Browser",
            onPressed: () => PimpbunnyService.instance.openExternalUrl(widget.video.url),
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
                  httpHeaders: const {
                    'User-Agent':
                        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
                    'Referer': 'https://pimpbunny.com/',
                  },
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
                        colors: [brandPrimary, brandAccent],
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

              // Duration Badge
              if ((_detail?.video.duration ?? widget.video.duration).isNotEmpty)
                Positioned(
                  bottom: 12,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      _detail?.video.duration ?? widget.video.duration,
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
    final uploader = _detail?.uploader ?? widget.video.uploader;
    final views = _detail?.views ?? widget.video.views;
    final quality = _detail?.video.quality ?? widget.video.quality;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black87,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            if (uploader.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: brandPrimary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: brandPrimary.withValues(alpha: 0.3)),
                ),
                child: Text(
                  uploader,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: brandPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 10),
            ],
            if (views.isNotEmpty) ...[
              Icon(Icons.visibility_outlined, size: 14, color: isDark ? Colors.white60 : Colors.black54),
              const SizedBox(width: 4),
              Text(
                "$views views",
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
              const SizedBox(width: 12),
            ],
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: isDark ? Colors.white12 : Colors.black12,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                quality,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildActionButtons(BuildContext context) {
    return Row(
      children: [
        // Watch Now Button
        Expanded(
          flex: 3,
          child: ElevatedButton.icon(
            onPressed: () => _playVideo(context),
            icon: const Icon(Icons.play_arrow_rounded, size: 22),
            label: const Text(
              "Watch Now",
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: brandPrimary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 4,
              shadowColor: brandPrimary.withValues(alpha: 0.4),
            ),
          ),
        ),
        const SizedBox(width: 12),

        // Save to Library Button
        Expanded(
          flex: 2,
          child: OutlinedButton.icon(
            onPressed: _isSaving ? null : () => _saveToLibrary(context),
            icon: _isSaving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.bookmark_add_outlined, size: 20),
            label: Text(_isSaving ? "Saving..." : "Save"),
            style: OutlinedButton.styleFrom(
              foregroundColor: brandPrimary,
              side: const BorderSide(color: brandPrimary, width: 1.5),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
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
          Row(
            children: [
              const Icon(Icons.high_quality_rounded, color: brandPrimary, size: 20),
              const SizedBox(width: 8),
              Text(
                "Available Direct Qualities",
                style: TextStyle(
                  fontSize: 14,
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
            children: qualities.keys.map((q) {
              final isHigh = q.contains('1080') || q.contains('4K') || q.contains('720');
              return InkWell(
                onTap: () {
                  HapticFeedback.lightImpact();
                  PimpbunnyService.instance.playVideo(
                    context,
                    video: _detail!.video,
                    chosenQuality: q,
                    playlist: widget.playlist,
                  );
                },
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: isHigh
                        ? brandPrimary.withValues(alpha: 0.15)
                        : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.05)),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isHigh
                          ? brandPrimary.withValues(alpha: 0.5)
                          : (isDark ? Colors.white24 : Colors.black26),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.play_circle_filled_rounded,
                        size: 16,
                        color: isHigh ? brandPrimary : (isDark ? Colors.white70 : Colors.black54),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        q,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: isHigh ? brandPrimary : (isDark ? Colors.white : Colors.black87),
                        ),
                      ),
                    ],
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
          Text(
            "Description",
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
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
    final allChips = {..._detail!.categories, ..._detail!.tags}.toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Categories & Tags",
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: allChips.map((tag) {
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isDark ? cardDark : Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isDark ? Colors.white12 : Colors.black12,
                ),
              ),
              child: Text(
                tag,
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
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
        Row(
          children: [
            const Icon(Icons.recommend_rounded, color: brandPrimary, size: 20),
            const SizedBox(width: 8),
            Text(
              "Related Videos (${related.length})",
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 0.76,
          ),
          itemCount: related.length,
          itemBuilder: (ctx, idx) {
            return PimpbunnyVideoCard(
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
    PimpbunnyService.instance.playVideo(
      context,
      video: _detail?.video ?? widget.video,
      playlist: widget.playlist ?? _detail?.relatedVideos,
    );
  }

  Future<void> _saveToLibrary(BuildContext context) async {
    setState(() => _isSaving = true);
    await PimpbunnyService.instance.saveToSavedLinks(
      context,
      _detail?.video ?? widget.video,
    );
    if (mounted) setState(() => _isSaving = false);
  }
}
