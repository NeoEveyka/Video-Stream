import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../models/hotpic_model.dart';
import '../../../models/link_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../services/hotpic_service.dart';
import '../../../services/domain_resolver_service.dart';
import '../../../utils/constants.dart';
import '../../../utils/back_to_top_helper.dart';
import '../../../services/deep_link_service.dart';
import '../../../widgets/fast_network_image.dart';
import '../../../widgets/in_app_notification.dart';
import '../../player/video_player_screen.dart';
import 'hotpic_explorer_screen.dart';
import 'widgets/hotpic_media_viewer.dart';

/// Systematic, responsive album detail screen showing all images & videos
class HotPicAlbumDetailScreen extends StatefulWidget {
  final String albumUrlOrId;
  final String? initialTitle;
  final String? initialCoverUrl;
  final String? initialVideoUrl;

  const HotPicAlbumDetailScreen({
    super.key,
    required this.albumUrlOrId,
    this.initialTitle,
    this.initialCoverUrl,
    this.initialVideoUrl,
  });

  @override
  State<HotPicAlbumDetailScreen> createState() =>
      _HotPicAlbumDetailScreenState();
}

class _HotPicAlbumDetailScreenState extends State<HotPicAlbumDetailScreen> {
  final ScrollController _scrollController = ScrollController();
  HotPicAlbumDetail? _detail;
  bool _isLoading = true;
  String? _errorMessage;
  String _mediaFilter = 'all'; // 'all', 'videos', 'photos'
  bool _isImporting = false;

  @override
  void initState() {
    super.initState();
    _loadAlbum();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadAlbum() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res =
          await HotPicService.instance.fetchAlbumDetail(widget.albumUrlOrId);
      if (mounted) {
        if (res != null) {
          setState(() {
            _detail = res;
            _isLoading = false;
          });
        } else {
          setState(() {
            _errorMessage = "Unable to load album content. The server may be busy or unreachable. Tap Retry to try alternative mirrors.";
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  void _playVideo(HotPicMediaItem video) {
    final album = _detail?.album;
    final user = context.read<AuthProvider>().userModel;
    final albumTitle = album?.title.isNotEmpty == true ? album!.title.trim() : 'HotPic Album';
    final albumCover = album?.coverUrl.trim() ?? '';
    final allVideos = _detail?.videos ?? [video];

    final playlist = allVideos.asMap().entries.map((entry) {
      final index = entry.key;
      final v = entry.value;

      String itemThumb = v.thumbnailUrl.trim();
      if (itemThumb.isEmpty || itemThumb.toLowerCase().endsWith('.mp4')) {
        if (v.contentUrl.contains('/videos/')) {
          final m = RegExp(r'/videos/([^/]+)/([^/]+)\.mp4', caseSensitive: false).firstMatch(v.contentUrl);
          if (m != null) {
            itemThumb = 'https://videos.kiwi99.space/videos/${m.group(1)}/thumb/${m.group(2)}.webp';
          }
        }
        if (itemThumb.isEmpty || itemThumb.toLowerCase().endsWith('.mp4')) {
          itemThumb = albumCover;
        }
      }

      String itemTitle = v.title.trim();
      if (itemTitle.isEmpty ||
          itemTitle.toLowerCase().endsWith('.mp4') ||
          RegExp(r'^\d+[-_]video[-_]', caseSensitive: false).hasMatch(itemTitle)) {
        itemTitle = allVideos.length > 1
            ? '$albumTitle • Part ${index + 1}'
            : albumTitle;
      }

      return LinkModel(
        id: 'hotpic_${album?.id ?? "vid"}_${v.id}',
        userId: user.uid,
        userName: album?.uploader.isNotEmpty == true ? album!.uploader : 'HotPic',
        title: itemTitle,
        originalUrl: v.contentUrl,
        extractedMp4Url: v.contentUrl,
        thumbnailUrl: itemThumb,
        category: 'HotPic / $albumTitle',
        createdAt: DateTime.now(),
        isImage: false,
      );
    }).toList();

    final currentIndex = allVideos.indexWhere((v) => v.id == video.id);
    final link = currentIndex >= 0 && currentIndex < playlist.length
        ? playlist[currentIndex]
        : (playlist.isNotEmpty ? playlist.first : LinkModel(
            id: 'hotpic_${album?.id ?? "vid"}_${video.id}',
            userId: user.uid,
            userName: album?.uploader.isNotEmpty == true ? album!.uploader : 'HotPic',
            title: albumTitle,
            originalUrl: video.contentUrl,
            extractedMp4Url: video.contentUrl,
            thumbnailUrl: albumCover,
            category: 'HotPic / $albumTitle',
            createdAt: DateTime.now(),
            isImage: false,
          ));

    Navigator.push(
      context,
      VideoPlayerScreen.route(
        link: link,
        playlist: playlist.isNotEmpty ? playlist : null,
        playlistIndex: currentIndex >= 0 ? currentIndex : 0,
        isTempPlayback: true,
      ),
    );
  }

  void _playAllVideos() {
    final videos = _detail?.videos ?? [];
    if (videos.isEmpty) {
      InAppNotification.show(
        context,
        title: "No Videos",
        message: "This album contains only photos.",
        type: NotificationType.info,
      );
      return;
    }
    _playVideo(videos.first);
  }

  Future<void> _importToApp() async {
    if (_detail == null || _isImporting) return;
    setState(() => _isImporting = true);
    await HotPicService.instance.importAlbumIntoApp(context, _detail!);
    if (mounted) {
      setState(() => _isImporting = false);
    }
  }

  void _shareAlbum() {
    String url = (_detail?.album.url ?? widget.albumUrlOrId).trim();
    if (!url.startsWith('http')) {
      final cleanId = url.replaceAll('/album/', '').replaceAll('/', '');
      url = '${HotPicService.instance.activeBaseUrl}/album/$cleanId';
    }
    final title = _detail?.album.title.isNotEmpty == true
        ? _detail!.album.title
        : (widget.initialTitle ?? 'HotPic Album');
    final coverUrl = _detail?.album.coverUrl.isNotEmpty == true
        ? _detail!.album.coverUrl
        : widget.initialCoverUrl;

    final albumId = _detail?.album.id ??
        widget.albumUrlOrId.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');

    DeepLinkService.shareMediaWithThumbnail(
      title: title,
      url: url,
      thumbnailUrl: coverUrl,
      category: 'HotPic Album',
      shareType: 'hotpic_album',
      linkId: 'hotpic_album_$albumId',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final title = _detail?.album.title ?? widget.initialTitle ?? 'HotPic Album';
    final coverUrl = _detail?.album.coverUrl ?? widget.initialCoverUrl ?? '';
    final heroVideo = (_detail?.videos.isNotEmpty == true)
        ? _detail!.videos.first.contentUrl
        : widget.initialVideoUrl;

    return AutoScrollBackScope(
      controller: _scrollController,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: CustomScrollView(
          controller: _scrollController,
          physics: const BouncingScrollPhysics(),
          cacheExtent: 1000.0,
          slivers: [
            // ── 1. Hero Header Banner ─────────────────────────────────────────
            SliverAppBar(
              expandedHeight: 220,
              pinned: true,
              elevation: 0,
              backgroundColor: isDark ? AppColors.surface : AppColors.background,
              leading: Padding(
                padding: const EdgeInsets.all(8.0),
                child: CircleAvatar(
                  backgroundColor: Colors.black.withValues(alpha: 0.45),
                  child: IconButton(
                    icon: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 20),
                    padding: EdgeInsets.zero,
                    onPressed: () => BackToTopHelper.pop(context, controller: _scrollController),
                  ),
                ),
              ),
            actions: [
              CircleAvatar(
                backgroundColor: Colors.black.withValues(alpha: 0.45),
                radius: 18,
                child: IconButton(
                  icon: const Icon(Icons.share_rounded, color: Colors.white, size: 18),
                  padding: EdgeInsets.zero,
                  tooltip: "Share Album",
                  onPressed: _shareAlbum,
                ),
              ),
              const SizedBox(width: 8),
              CircleAvatar(
                backgroundColor: Colors.black.withValues(alpha: 0.45),
                radius: 18,
                child: IconButton(
                  icon: const Icon(Icons.refresh_rounded, color: Colors.white, size: 18),
                  padding: EdgeInsets.zero,
                  tooltip: "Reload",
                  onPressed: _loadAlbum,
                ),
              ),
              const SizedBox(width: 12),
            ],
            flexibleSpace: FlexibleSpaceBar(
              titlePadding: EdgeInsets.zero,
              background: Stack(
                fit: StackFit.expand,
                children: [
                  // Background Image with dark gradient
                  if (coverUrl.isNotEmpty || (heroVideo != null && heroVideo.isNotEmpty))
                    FastNetworkImage(
                      imageUrl: coverUrl,
                      videoUrl: heroVideo,
                      fit: BoxFit.cover,
                      memCacheWidth: 720,
                    )
                  else
                    Container(color: const Color(0xFF14141F)),

                  // Gradient Dark Overlay — guarantees high contrast in both Light & Dark modes
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.black.withValues(alpha: 0.45),
                          Colors.black.withValues(alpha: 0.2),
                          Colors.black.withValues(alpha: 0.85),
                        ],
                        stops: const [0.0, 0.4, 1.0],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),

                  // Header Content
                  Positioned(
                    bottom: 12,
                    left: 16,
                    right: 16,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            height: 1.25,
                            shadows: [
                              Shadow(color: Colors.black87, blurRadius: 6),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        if (_detail != null)
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                if (_detail!.isLocked) ...[
                                  _buildBadge(
                                    icon: Icons.lock_rounded,
                                    text: "Exclusive Drop",
                                    color: const Color(0xFFFF5252),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                if (_detail!.album.uploader.isNotEmpty) ...[
                                  _buildBadge(
                                    icon: Icons.person_rounded,
                                    text: _detail!.album.uploader,
                                    color: Colors.blueAccent,
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                if (!_detail!.isLocked) ...[
                                  _buildBadge(
                                    icon: Icons.photo_library_rounded,
                                    text: "${_detail!.imageCount} Photos",
                                    color: Colors.purpleAccent,
                                  ),
                                  if (_detail!.videoCount > 0) ...[
                                    const SizedBox(width: 6),
                                    _buildBadge(
                                      icon: Icons.play_circle_fill_rounded,
                                      text: "${_detail!.videoCount} Videos",
                                      color: const Color(0xFFFF1744),
                                    ),
                                  ],
                                ],
                                if (_detail!.album.views != '0') ...[
                                  const SizedBox(width: 6),
                                  _buildBadge(
                                    icon: Icons.visibility_rounded,
                                    text: "${_detail!.album.views} views",
                                    color: Colors.tealAccent,
                                  ),
                                ],
                                if (_detail!.album.likes != '0') ...[
                                  const SizedBox(width: 6),
                                  _buildBadge(
                                    icon: Icons.favorite_rounded,
                                    text: _detail!.album.likes,
                                    color: Colors.pinkAccent,
                                  ),
                                ],
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── 2. Compact Control Panel (Actions, Tabs & Single-row Tags) ────
          if (_detail == null || !_detail!.isLocked)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Action Buttons (Play All & Save)
                    Row(
                      children: [
                        if ((_detail?.videoCount ?? 0) > 0) ...[
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _playAllVideos,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFFF1744),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 11),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                elevation: 2,
                              ),
                              icon: const Icon(Icons.play_arrow_rounded, size: 20),
                              label: const Text(
                                "Play All Videos",
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _isImporting ? null : _importToApp,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: isDark ? Colors.white : AppColors.textPrimary,
                              side: BorderSide(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.2)
                                    : AppColors.glassBorder.withValues(alpha: 0.9),
                                width: 1.2,
                              ),
                              backgroundColor: isDark
                                  ? AppColors.surface
                                  : AppColors.surfaceLight,
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              elevation: isDark ? 0 : 1,
                              shadowColor: Colors.black.withValues(alpha: 0.08),
                            ),
                            icon: _isImporting
                                ? SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: isDark ? Colors.white : AppColors.textPrimary,
                                    ),
                                  )
                                : Icon(
                                    Icons.lock_outline_rounded,
                                    size: 18,
                                    color: isDark ? Colors.amberAccent : const Color(0xFFD97706),
                                  ),
                            label: Text(
                              _isImporting ? "Saving Private..." : "Save to Private Albums",
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: isDark ? Colors.white : AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Media Filter Tabs (All, Videos, Photos)
                    if (_detail != null && _detail!.totalCount > 0)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        child: Row(
                          children: [
                            _buildFilterTab("all", "All Media (${_detail!.totalCount})", isDark),
                            const SizedBox(width: 8),
                            if (_detail!.videoCount > 0) ...[
                              _buildFilterTab("videos", "Videos (${_detail!.videoCount})", isDark),
                              const SizedBox(width: 8),
                            ],
                            _buildFilterTab("photos", "Photos (${_detail!.imageCount})", isDark),
                          ],
                        ),
                      ),

                    // Horizontal Scrollable Single-Row Tags
                    if (_detail != null && _detail!.tags.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 28,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          itemCount: _detail!.tags.length,
                          separatorBuilder: (context, index) => const SizedBox(width: 6),
                          itemBuilder: (context, idx) {
                            final tag = _detail!.tags[idx];
                            return GestureDetector(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => HotPicExplorerScreen(
                                      initialSearchQuery: tag,
                                    ),
                                  ),
                                );
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? AppColors.surfaceLight.withValues(alpha: 0.5)
                                      : AppColors.surfaceLight,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: isDark
                                        ? AppColors.glassBorder.withValues(alpha: 0.4)
                                        : AppColors.glassBorder.withValues(alpha: 0.8),
                                    width: 0.8,
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    "#$tag",
                                    style: TextStyle(
                                      color: isDark ? AppColors.textSecondary : AppColors.textPrimary,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

          // ── 3. Content Grid ───────────────────────────────────────────────
          if (_isLoading)
            SliverFillRemaining(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(color: Color(0xFFFF1744)),
                    const SizedBox(height: 14),
                    Text(
                      "Extracting high-res album content...",
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                    ),
                  ],
                ),
              ),
            )
          else if (_errorMessage != null)
            SliverFillRemaining(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline_rounded,
                          size: 48, color: Colors.redAccent),
                      const SizedBox(height: 12),
                      Text(
                        _errorMessage!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: _loadAlbum,
                        child: const Text("Retry"),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else if (_detail != null && _detail!.isLocked)
            _buildLockedAlbumView(isDark)
          else if (_detail != null && _detail!.totalCount == 0)
            _buildEmptyAlbumView(isDark)
          else ...[
            _buildMediaGrid(isDark),
            const SliverToBoxAdapter(child: SizedBox(height: 40)),
          ],
        ],
      ),
    ),
  );
  }

  Widget _buildLockedAlbumView(bool isDark) {
    final releaseTs = _detail?.album.releaseTimestamp;
    String? countdownText;
    if (releaseTs != null && releaseTs > 0) {
      final releaseTime = DateTime.fromMillisecondsSinceEpoch(releaseTs * 1000);
      final remaining = releaseTime.difference(DateTime.now());
      if (remaining.isNegative) {
        countdownText = "Unlocking shortly...";
      } else {
        final days = remaining.inDays;
        final hours = remaining.inHours % 24;
        final mins = remaining.inMinutes % 60;
        countdownText = days > 0
            ? "Unlocks in $days days, $hours hrs"
            : "Unlocks in $hours hrs, $mins mins";
      }
    }

    return SliverFillRemaining(
      hasScrollBody: false,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFFF1744).withValues(alpha: 0.15),
                  border: Border.all(
                    color: const Color(0xFFFF1744).withValues(alpha: 0.4),
                    width: 1.5,
                  ),
                ),
                child: const Icon(
                  Icons.lock_outline_rounded,
                  size: 34,
                  color: Color(0xFFFF1744),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF1744).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFFF1744).withValues(alpha: 0.4),
                  ),
                ),
                child: const Text(
                  "EXCLUSIVE DROP",
                  style: TextStyle(
                    color: Color(0xFFFF5252),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _detail?.album.title ?? "Locked Exclusive Album",
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: isDark ? Colors.white : AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                countdownText != null
                    ? "This album is currently gated on HotPic.\n$countdownText (or instant access for members)."
                    : "This album requires member access on HotPic or is scheduled to unlock in an upcoming drop.",
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 22),
              ElevatedButton.icon(
                onPressed: () async {
                  final url = _detail?.album.url ?? widget.albumUrlOrId;
                  final uri = Uri.tryParse(url.startsWith('http')
                      ? url
                      : '${HotPicService.instance.activeBaseUrl}/album/${url.replaceAll('/', '')}');
                  if (uri != null) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF1744),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.open_in_browser_rounded, size: 18),
                label: const Text("View on HotPic Website", style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyAlbumView(bool isDark) {
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.photo_library_outlined,
                size: 54,
                color: isDark ? Colors.white38 : Colors.black26,
              ),
              const SizedBox(height: 16),
              Text(
                "No Media Found",
                style: TextStyle(
                  color: isDark ? Colors.white : AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                "The creator may have removed this content, or it is currently being processed by HotPic servers.",
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _loadAlbum,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text("Retry Loading"),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBadge({
    required IconData icon,
    required String text,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.6), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterTab(String key, String label, bool isDark) {
    final isSelected = _mediaFilter == key;
    return GestureDetector(
      onTap: () => setState(() => _mediaFilter = key),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFFFF1744)
              : (isDark ? AppColors.surface : AppColors.surfaceLight),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? const Color(0xFFFF5252)
                : (isDark ? AppColors.glassBorder : AppColors.glassBorder.withValues(alpha: 0.8)),
            width: isSelected ? 1.2 : 1.0,
          ),
          boxShadow: [
            if (!isDark && isSelected)
              BoxShadow(
                color: const Color(0xFFFF1744).withValues(alpha: 0.25),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            if (!isDark && !isSelected)
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
          ],
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : AppColors.textPrimary,
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildMediaGrid(bool isDark) {
    final detail = _detail!;
    List<HotPicMediaItem> displayItems;

    if (_mediaFilter == 'videos') {
      displayItems = detail.videos;
    } else if (_mediaFilter == 'photos') {
      displayItems = detail.images;
    } else {
      displayItems = detail.items;
    }

    if (displayItems.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Center(
            child: Text(
              "No media items match this filter",
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
        ),
      );
    }

    final screenWidth = MediaQuery.of(context).size.width;
    int crossAxisCount = 2;
    if (screenWidth >= 1200) {
      crossAxisCount = 5;
    } else if (screenWidth >= 800) {
      crossAxisCount = 4;
    } else if (screenWidth >= 550) {
      crossAxisCount = 3;
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          childAspectRatio: 0.72,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final item = displayItems[index];
            return RepaintBoundary(
              child: _buildMediaCard(item, displayItems, index, isDark),
            );
          },
          childCount: displayItems.length,
          addAutomaticKeepAlives: false,
          addRepaintBoundaries: true,
        ),
      ),
    );
  }

  Widget _buildMediaCard(
    HotPicMediaItem item,
    List<HotPicMediaItem> currentList,
    int index,
    bool isDark,
  ) {
    return GestureDetector(
      onTap: () {
        if (item.isVideo) {
          _playVideo(item);
        } else {
          final allImages = _detail?.images ?? [];
          final imgIdx = allImages.indexWhere((i) => i.id == item.id);
          HotPicMediaViewer.show(
            context,
            items: allImages.isNotEmpty ? allImages : [item],
            initialIndex: imgIdx >= 0 ? imgIdx : 0,
            albumTitle: _detail?.album.title ?? 'HotPic Album',
          );
        }
      },
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF161622) : AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark
                ? AppColors.glassBorder.withValues(alpha: 0.5)
                : AppColors.glassBorder.withValues(alpha: 0.8),
          ),
          boxShadow: [
            BoxShadow(
              color: isDark
                  ? Colors.black.withValues(alpha: 0.35)
                  : Colors.black.withValues(alpha: 0.08),
              blurRadius: isDark ? 6 : 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Media Image / Thumbnail
            FastNetworkImage(
              imageUrl: item.thumbnailUrl.isNotEmpty
                  ? item.thumbnailUrl
                  : (item.isVideo ? '' : item.contentUrl),
              fallbackUrl: (!item.isVideo && item.contentUrl.isNotEmpty)
                  ? item.contentUrl
                  : (item.isVideo ? DomainResolverService.buildHotPicThumbnailUrl(item.contentUrl) : null),
              videoUrl: item.isVideo ? item.contentUrl : null,
              fit: BoxFit.cover,
              memCacheWidth: 360,
            ),

            // Bottom Gradient Overlay
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.8),
                  ],
                  stops: const [0.45, 1.0],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),

            // Video Play Button Indicator
            if (item.isVideo)
              Center(
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFF1744), Color(0xFFFF5252)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFFF1744).withValues(alpha: 0.55),
                        blurRadius: 10,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 26,
                    ),
                  ),
                ),
              ),

            // Top Type Badge
            Positioned(
              top: 6,
              right: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                decoration: BoxDecoration(
                  color: item.isVideo
                      ? const Color(0xFFFF1744).withValues(alpha: 0.9)
                      : Colors.black.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      item.isVideo
                          ? Icons.play_arrow_rounded
                          : Icons.photo_camera_rounded,
                      size: 10,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 2.5),
                    Text(
                      item.isVideo ? "VIDEO" : "PHOTO",
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Bottom Label / Item Number
            Positioned(
              bottom: 6,
              left: 6,
              right: 6,
              child: Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  shadows: [
                    Shadow(color: Colors.black, blurRadius: 4),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
