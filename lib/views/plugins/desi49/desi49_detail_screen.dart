import 'package:provider/provider.dart';
import '../../../providers/auth_provider.dart';
import '../../chat/widgets/direct_media_share_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/desi49_model.dart';
import '../../../services/desi49_service.dart';
import '../../../utils/responsive_util.dart';
import '../../../utils/back_to_top_helper.dart';
import 'desi49_category_videos_screen.dart';
import 'widgets/desi49_video_card.dart';

/// Full Featured Dedicated Detail Screen for a Desi49 video
class Desi49DetailScreen extends StatefulWidget {
  final Desi49VideoItem video;
  final List<Desi49VideoItem>? playlist;
  final int playlistIndex;

  const Desi49DetailScreen({
    super.key,
    required this.video,
    this.playlist,
    this.playlistIndex = 0,
  });

  @override
  State<Desi49DetailScreen> createState() => _Desi49DetailScreenState();
}

class _Desi49DetailScreenState extends State<Desi49DetailScreen> {
  final ScrollController _scrollController = ScrollController();
  Desi49VideoDetail? _detail;
  bool _isLoading = true;
  bool _isSaving = false;

  static const Color brandPrimary = Color(0xFFE91E63);
  static const Color brandDark = Color(0xFFC2185B);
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
      final detail = await Desi49Service.instance.fetchVideoDetail(widget.video);
      if (mounted) {
        setState(() {
          _detail = detail;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading Desi49 video detail: $e");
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
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: isDark ? Colors.white : Colors.black87,
              size: 20,
            ),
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
            onPressed: () => Desi49Service.instance.openExternalUrl(widget.video.url),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: brandPrimary),
            )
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

                  // 4. Categories & Tags Chips
                  if ((_detail?.categories.isNotEmpty == true) || (_detail?.tags.isNotEmpty == true)) ...[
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
            if (poster.isNotEmpty)
              CachedNetworkImage(
                imageUrl: poster,
                fit: BoxFit.cover,
                memCacheWidth: 800,
                maxWidthDiskCache: 1200,
                fadeInDuration: const Duration(milliseconds: 140),
                httpHeaders: const {
                  'User-Agent':
                      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
                  'Referer': 'https://www.desi49.nl/',
                },
                placeholder: (context, url) => Container(
                  color: const Color(0xFF1E1E2C),
                  child: const Center(
                    child: CircularProgressIndicator(color: brandPrimary),
                  ),
                ),
                errorWidget: (context, url, error) => Container(
                  color: const Color(0xFF1E1E2C),
                  child: const Icon(Icons.movie_rounded, size: 48, color: Colors.white24),
                ),
              )
            else
              Container(color: const Color(0xFF1E1E2C)),

            // Gradient Overlay
            Container(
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

            // Top-Left Badges: 18+ and HD
            Positioned(
              top: 12,
              left: 12,
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: brandPrimary,
                      borderRadius: BorderRadius.circular(6),
                      boxShadow: [
                        BoxShadow(
                          color: brandPrimary.withValues(alpha: 0.5),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: const Text(
                      "18+ ADULT",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.white24, width: 0.5),
                    ),
                    child: const Text(
                      "HD 1080p",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Top-Right: Go Server ⚡ badge
            Positioned(
              top: 12,
              right: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF0D47A1).withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: Colors.lightBlueAccent, width: 0.8),
                ),
                child: const Row(
                  children: [
                    Text("⚡", style: TextStyle(fontSize: 12)),
                    SizedBox(width: 4),
                    Text(
                      "Go Engine",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Center: Big Play Button
            Center(
              child: InkWell(
                onTap: () => _playVideo(context),
                borderRadius: BorderRadius.circular(36),
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFF4081), brandPrimary, brandDark],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: brandPrimary.withValues(alpha: 0.6),
                        blurRadius: 20,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 46,
                  ),
                ),
              ),
            ),

            // Bottom Duration pill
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
                  child: Row(
                    children: [
                      const Icon(Icons.timer_outlined, size: 12, color: Colors.white70),
                      const SizedBox(width: 4),
                      Text(
                        widget.video.duration,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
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
        // Primary Play Button
        Expanded(
          flex: 3,
          child: Container(
            height: 48,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFF4081), brandPrimary],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: brandPrimary.withValues(alpha: 0.4),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ElevatedButton.icon(
              onPressed: () => _playVideo(context),
              icon: const Icon(Icons.play_arrow_rounded, size: 24),
              label: const Text(
                "Play with Go Server ⚡",
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),

        // Save Button
        Container(
          height: 48,
          width: 48,
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E2C),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white12),
          ),
          child: IconButton(
            icon: Icon(
              _isSaving ? Icons.hourglass_top_rounded : Icons.bookmark_add_outlined,
              color: Colors.white,
              size: 22,
            ),
            tooltip: "Save to Library",
            onPressed: _saveToLibrary,
          ),
        ),
        const SizedBox(width: 8),

        // Share Button
        Container(
          height: 48,
          width: 48,
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E2C),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white12),
          ),
          child: IconButton(
            icon: const Icon(Icons.share_rounded, color: Colors.white, size: 22),
            tooltip: "Share",
            onPressed: _shareVideo,
          ),
        ),
      ],
    );
  }

  Widget _buildMetadataCard(BuildContext context, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? cardDark : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title
          Text(
            _detail?.video.title ?? widget.video.title,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 12),

          // Stats Chips
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (widget.video.views.isNotEmpty)
                _buildBadgeChip(
                  icon: Icons.visibility_rounded,
                  label: widget.video.views,
                  color: Colors.cyan,
                  isDark: isDark,
                ),
              if (widget.video.duration.isNotEmpty)
                _buildBadgeChip(
                  icon: Icons.access_time_rounded,
                  label: widget.video.duration,
                  color: Colors.orange,
                  isDark: isDark,
                ),
              _buildBadgeChip(
                icon: Icons.shield_rounded,
                label: "Desi49 Stream",
                color: brandPrimary,
                isDark: isDark,
              ),
              _buildBadgeChip(
                icon: Icons.bolt_rounded,
                label: "Go Proxy Engine",
                color: Colors.blueAccent,
                isDark: isDark,
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 14),

          // URL Row with Copy Button
          Row(
            children: [
              const Icon(Icons.link_rounded, size: 16, color: Colors.white38),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.video.url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: widget.video.url));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text("Link copied to clipboard!"),
                      duration: Duration(seconds: 2),
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.copy_rounded, size: 14, color: brandPrimary),
                      const SizedBox(width: 4),
                      Text(
                        "Copy",
                        style: TextStyle(
                          color: brandPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBadgeChip({
    required IconData icon,
    required String label,
    required Color color,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTagsSection(BuildContext context, bool isDark) {
    final tags = _detail?.tags ?? [];
    if (tags.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.local_offer_rounded, size: 16, color: brandPrimary),
            const SizedBox(width: 6),
            Text(
              "Tags & Topics",
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: tags.map((tag) {
            return InkWell(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => Desi49CategoryVideosScreen(
                      categoryTitle: tag,
                      tagSlug: tag.toLowerCase().replaceAll(' ', '-'),
                    ),
                  ),
                );
              },
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E1E2C) : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark ? Colors.white12 : Colors.black12,
                  ),
                ),
                child: Text(
                  "#$tag",
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildRelatedSection(BuildContext context, bool isDark) {
    final related = _detail?.relatedVideos ?? [];
    if (related.isEmpty) return const SizedBox.shrink();

    final screenWidth = MediaQuery.of(context).size.width;
    int crossAxisCount = 2;
    if (screenWidth > 1100) {
      crossAxisCount = 4;
    } else if (screenWidth > 680) {
      crossAxisCount = 3;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.video_collection_rounded, size: 18, color: brandPrimary),
            const SizedBox(width: 8),
            Text(
              "Related Videos",
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const Spacer(),
            Text(
              "${related.length} videos",
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white54 : Colors.black45,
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
            return Desi49VideoCard(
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
    Desi49Service.instance.playVideo(
      context,
      video: _detail?.video ?? widget.video,
      detail: _detail,
      playlist: widget.playlist ?? _detail?.relatedVideos,
      playlistIndex: widget.playlistIndex,
    );
  }

  Future<void> _saveToLibrary() async {
    setState(() => _isSaving = true);
    await Desi49Service.instance.saveToSavedLinks(
      context,
      _detail?.video ?? widget.video,
      streamUrl: _detail?.streamUrl,
    );
    if (mounted) setState(() => _isSaving = false);
  }

  void _shareVideo() {
    final authUser = context.read<AuthProvider>().userModel;
    final link = widget.video.toLinkModel(authUser.uid, streamUrl: _detail?.streamUrl);
    DirectMediaShareSheet.showForLink(
      context,
      link,
      extraData: {
        'pluginId': Desi49Service.pluginId,
        'linkId': 'desi49_${widget.video.id}',
        'originalUrl': widget.video.url,
        if (_detail?.streamUrl != null && _detail!.streamUrl.isNotEmpty)
          'extractedMp4Url': _detail!.streamUrl,
      },
    );
  }
}
