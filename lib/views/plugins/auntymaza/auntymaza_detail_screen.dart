import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/auntymaza_model.dart';
import '../../../services/auntymaza_service.dart';
import '../../../services/deep_link_service.dart';
import '../../../utils/responsive_util.dart';
import 'auntymaza_category_videos_screen.dart';
import 'widgets/auntymaza_video_card.dart';

/// Full Featured Dedicated Detail Screen for an AuntyMaza video
class AuntyMazaDetailScreen extends StatefulWidget {
  final AuntyMazaVideoItem video;
  final List<AuntyMazaVideoItem>? playlist;
  final int playlistIndex;

  const AuntyMazaDetailScreen({
    super.key,
    required this.video,
    this.playlist,
    this.playlistIndex = 0,
  });

  @override
  State<AuntyMazaDetailScreen> createState() => _AuntyMazaDetailScreenState();
}

class _AuntyMazaDetailScreenState extends State<AuntyMazaDetailScreen> {
  AuntyMazaVideoDetail? _detail;
  bool _isLoading = true;
  bool _isSaving = false;

  static const Color brandPrimary = Color(0xFFFF3565);
  static const Color bgDark = Color(0xFF0F0F18);
  static const Color cardDark = Color(0xFF181826);

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() => _isLoading = true);
    try {
      final detail =
          await AuntyMazaService.instance.fetchVideoDetail(widget.video);
      if (mounted) {
        setState(() {
          _detail = detail;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading AuntyMaza video detail: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveBg = isDark ? bgDark : const Color(0xFFF5F5FA);

    return Scaffold(
      backgroundColor: effectiveBg,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF141420) : Colors.white,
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
            color: isDark ? Colors.white : Colors.black87,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(
              Icons.bookmark_add_outlined,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
            tooltip: "Save to Library",
            onPressed: _saveToLibrary,
          ),
          IconButton(
            icon: Icon(
              Icons.share_rounded,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
            tooltip: "Share",
            onPressed: _shareVideo,
          ),
          IconButton(
            icon: Icon(
              Icons.open_in_browser_rounded,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
            tooltip: "Open in Browser",
            onPressed: () =>
                AuntyMazaService.instance.openExternalUrl(widget.video.url),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: brandPrimary),
            )
          : SingleChildScrollView(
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

                  // 4. Categories & Tags Chips
                  if ((_detail?.categories.isNotEmpty == true) ||
                      (_detail?.tags.isNotEmpty == true)) ...[
                    _buildTagsSection(context, isDark),
                    const SizedBox(height: 24),
                  ],

                  // 5. Related Videos Section
                  if (_detail?.relatedVideos.isNotEmpty == true) ...[
                    _buildRelatedSection(context, isDark),
                    const SizedBox(height: 32),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildHeroBanner(BuildContext context) {
    final poster = _detail?.video.posterUrl.isNotEmpty == true
        ? _detail!.video.posterUrl
        : widget.video.posterUrl;

    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Poster
            poster.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: poster,
                    httpHeaders: AuntyMazaService.requestHeaders,
                    fit: BoxFit.cover,
                    placeholder: (_, _) => Container(
                      color: const Color(0xFF181826),
                      child: const Center(
                        child: CircularProgressIndicator(
                          color: brandPrimary,
                          strokeWidth: 2,
                        ),
                      ),
                    ),
                    errorWidget: (_, _, _) => Container(
                      color: const Color(0xFF222234),
                      child: const Icon(
                        Icons.broken_image_rounded,
                        color: Colors.white24,
                        size: 48,
                      ),
                    ),
                  )
                : Container(
                    color: const Color(0xFF1E1E2C),
                    child: const Icon(
                      Icons.movie_filter_rounded,
                      color: Colors.white24,
                      size: 48,
                    ),
                  ),

            // Gradient vignette
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.3),
                    Colors.black.withValues(alpha: 0.1),
                    Colors.black.withValues(alpha: 0.85),
                  ],
                ),
              ),
            ),

            // Big Glowing Play Button
            Center(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => _playVideo(context),
                  borderRadius: BorderRadius.circular(50),
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: brandPrimary,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: brandPrimary.withValues(alpha: 0.5),
                          blurRadius: 28,
                          spreadRadius: 4,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 44,
                    ),
                  ),
                ),
              ),
            ),

            // 18+ Warning Badge Top Left
            Positioned(
              top: 12,
              left: 12,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.red.shade900.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  "18+ ADULT",
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 11,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),

            // HD & Duration Bottom
            Positioned(
              bottom: 12,
              right: 12,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: brandPrimary,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      "HD",
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  if (widget.video.duration.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        widget.video.duration,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                        ),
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
    return Row(
      children: [
        // Primary Play Stream Button
        Expanded(
          flex: 2,
          child: ElevatedButton.icon(
            onPressed: () => _playVideo(context),
            icon: const Icon(Icons.play_circle_fill_rounded, size: 20),
            label: const Text(
              "Play Stream",
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: brandPrimary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              elevation: 4,
              shadowColor: brandPrimary.withValues(alpha: 0.4),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),

        // Save Button
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _isSaving ? null : _saveToLibrary,
            icon: _isSaving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: brandPrimary,
                    ),
                  )
                : const Icon(Icons.bookmark_add_outlined, size: 18),
            label: const Text(
              "Save",
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
            ),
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

  Widget _buildMetadataCard(BuildContext context, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? cardDark : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title
          Text(
            widget.video.title,
            style: TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 12),

          // Stats Chips Row
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (widget.video.views.isNotEmpty)
                _buildStatPill(
                  icon: Icons.visibility_rounded,
                  label: "${widget.video.views} Views",
                  isDark: isDark,
                ),
              if (widget.video.duration.isNotEmpty)
                _buildStatPill(
                  icon: Icons.timer_outlined,
                  label: widget.video.duration,
                  isDark: isDark,
                ),
              if (widget.video.rating.isNotEmpty)
                _buildStatPill(
                  icon: Icons.thumb_up_alt_rounded,
                  label: widget.video.rating,
                  isDark: isDark,
                  color: const Color(0xFF4CAF50),
                ),
              _buildStatPill(
                icon: Icons.bolt_rounded,
                label: "Go Engine ⚡",
                isDark: isDark,
                color: brandPrimary,
              ),
            ],
          ),

          // Description if present
          if (_detail?.description.isNotEmpty == true) ...[
            const SizedBox(height: 14),
            Text(
              _detail!.description,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white70 : Colors.black54,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatPill({
    required IconData icon,
    required String label,
    required bool isDark,
    Color? color,
  }) {
    final effectiveColor =
        color ?? (isDark ? Colors.white70 : Colors.black54);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF222234) : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: effectiveColor),
          const SizedBox(width: 5),
          Text(
            label,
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

  Widget _buildTagsSection(BuildContext context, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Categories & Tags",
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ...?_detail?.categories.map((c) => _buildChip(c, isCategory: true)),
            ...?_detail?.tags.map((t) => _buildChip(t, isCategory: false)),
          ],
        ),
      ],
    );
  }

  Widget _buildChip(String text, {required bool isCategory}) {
    return ActionChip(
      label: Text(text),
      labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
      backgroundColor: isCategory
          ? brandPrimary.withValues(alpha: 0.15)
          : const Color(0xFF252538),
      side: BorderSide(
        color: isCategory
            ? brandPrimary.withValues(alpha: 0.4)
            : Colors.transparent,
      ),
      onPressed: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => AuntyMazaCategoryVideosScreen(
              categoryTitle: text,
              categorySlug: isCategory
                  ? text.toLowerCase().replaceAll(' ', '-')
                  : null,
              tagSlug: !isCategory
                  ? text.toLowerCase().replaceAll(' ', '-')
                  : null,
            ),
          ),
        );
      },
    );
  }

  Widget _buildRelatedSection(BuildContext context, bool isDark) {
    final related = _detail?.relatedVideos ?? [];
    if (related.isEmpty) return const SizedBox.shrink();

    final crossAxisCount = ResponsiveUtil.getFeedGridColumns(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 3.5,
              height: 18,
              decoration: BoxDecoration(
                color: brandPrimary,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              "Related Hot Videos",
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: related.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.88,
          ),
          itemBuilder: (context, index) {
            final item = related[index];
            return AuntyMazaVideoCard(
              video: item,
              playlist: related,
              playlistIndex: index,
            );
          },
        ),
      ],
    );
  }

  void _playVideo(BuildContext context) {
    AuntyMazaService.instance.playVideo(
      context,
      video: _detail?.video ?? widget.video,
      detail: _detail,
      playlist: widget.playlist ?? _detail?.relatedVideos,
      playlistIndex: widget.playlistIndex,
    );
  }

  Future<void> _saveToLibrary() async {
    setState(() => _isSaving = true);
    await AuntyMazaService.instance.saveToSavedLinks(
      context,
      _detail?.video ?? widget.video,
      streamUrl: _detail?.streamUrl,
    );
    if (mounted) setState(() => _isSaving = false);
  }

  void _shareVideo() {
    DeepLinkService.shareMediaWithThumbnail(
      title: widget.video.title,
      url: widget.video.url,
      thumbnailUrl: widget.video.posterUrl,
      category: 'AuntyMaza',
    );
  }
}
