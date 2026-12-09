import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../models/vegamovies_model.dart';
import '../../../models/link_model.dart';
import '../../../providers/theme_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/watch_party_provider.dart';
import '../../../services/vegamovies_service.dart';
import '../../../services/watch_history_service.dart';
import '../../../utils/constants.dart';
import '../../../utils/back_to_top_helper.dart';
import '../../player/video_player_screen.dart';
import '../../watch_party/watch_party_room_screen.dart';

class VegaMovieDetailScreen extends StatefulWidget {
  final VegaMovieItem movie;

  const VegaMovieDetailScreen({super.key, required this.movie});

  @override
  State<VegaMovieDetailScreen> createState() => _VegaMovieDetailScreenState();
}

class _VegaMovieDetailScreenState extends State<VegaMovieDetailScreen> {
  final ScrollController _scrollController = ScrollController();
  VegaMovieDetail? _detail;
  bool _isLoading = true;
  bool _isSaving = false;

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
    final res = await VegaMoviesService.instance.fetchMovieDetail(widget.movie);
    if (mounted) {
      setState(() {
        _detail = res;
        _isLoading = false;
      });
    }
  }

  void _showImageZoom(String imageUrl) {
    HapticFeedback.lightImpact();
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: InteractiveViewer(
                maxScale: 4.0,
                child: CachedNetworkImage(
                  imageUrl: imageUrl,
                  fit: BoxFit.contain,
                  memCacheWidth: 1080,
                  fadeInDuration: const Duration(milliseconds: 140),
                  placeholder: (_, _) => const Center(child: CircularProgressIndicator()),
                  errorWidget: (_, _, _) => const Center(
                    child: Icon(Icons.broken_image_rounded, color: Colors.white, size: 48),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: GestureDetector(
                onTap: () => Navigator.pop(ctx),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.7),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String? _resolvingQuality;

  Future<void> _resolveAndPlayQuality(VegaMovieQualityLink q) async {
    if (_resolvingQuality != null) return;
    setState(() => _resolvingQuality = q.quality);
    HapticFeedback.mediumImpact();

    try {
      final fallbackUrls = _detail?.qualityLinks
              .where((item) => item.downloadUrl != q.downloadUrl)
              .map((item) => item.downloadUrl)
              .toList() ??
          const <String>[];
      final directStreamUrl = await VegaMoviesService.instance.resolvePlayableStreamUrl(
        q.downloadUrl,
        title: "${widget.movie.title} (${q.quality})",
        serverUrls: fallbackUrls,
      );

      if (!mounted) return;
      setState(() => _resolvingQuality = null);

      if (directStreamUrl != null && directStreamUrl.isNotEmpty) {
        final Map<String, String> qualitiesMap = {
          q.quality: directStreamUrl,
        };

        final auth = context.read<AuthProvider>().userModel;
        final link = LinkModel(
          id: 'vm_${widget.movie.id}_${q.quality.hashCode.abs()}',
          userId: auth.uid,
          userName: auth.displayName,
          userAvatar: auth.photoUrl,
          title: "${widget.movie.title} (${q.quality})",
          description: _detail?.synopsis ?? widget.movie.category,
          originalUrl: q.downloadUrl,
          extractedMp4Url: directStreamUrl,
          thumbnailUrl: widget.movie.posterUrl,
          category: 'VegaMovies',
          createdAt: DateTime.now(),
        );

        WatchHistoryService.record(link.id, link: link);

        Navigator.push(
          context,
          VideoPlayerScreen.route(
            link: link,
            isTempPlayback: true,
            initialQualities: qualitiesMap,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Could not extract playable stream for ${q.quality}. Try another quality."),
            backgroundColor: Colors.amber.shade800,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _resolvingQuality = null);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error resolving stream: $e"),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _resolveAndPlayEpisode(VegaEpisode ep) async {
    if (_resolvingQuality != null) return;
    setState(() => _resolvingQuality = ep.title);
    HapticFeedback.mediumImpact();

    try {
      final directStreamUrl = await VegaMoviesService.instance.resolvePlayableStreamUrl(
        ep.playableUrl,
        title: "${widget.movie.title} - ${ep.title}",
      );

      if (!mounted) return;
      setState(() => _resolvingQuality = null);

      if (directStreamUrl != null && directStreamUrl.isNotEmpty) {
        final auth = context.read<AuthProvider>().userModel;
        final link = LinkModel(
          id: 'vm_${widget.movie.id}_ep_${ep.episodeNumber}',
          userId: auth.uid,
          userName: auth.displayName,
          userAvatar: auth.photoUrl,
          title: "${widget.movie.title} - ${ep.title}",
          description: _detail?.synopsis ?? widget.movie.category,
          originalUrl: ep.playableUrl,
          extractedMp4Url: directStreamUrl,
          thumbnailUrl: widget.movie.posterUrl,
          category: 'VegaMovies',
          createdAt: DateTime.now(),
        );

        WatchHistoryService.record(link.id, link: link);

        Navigator.push(
          context,
          VideoPlayerScreen.route(
            link: link,
            isTempPlayback: true,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Could not extract stream for ${ep.title}. Try another server."),
            backgroundColor: Colors.amber.shade800,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _resolvingQuality = null);
    }
  }

  Future<void> _createWatchParty(String downloadUrl, String qualityTitle) async {
    HapticFeedback.mediumImpact();
    setState(() => _resolvingQuality = "party_$qualityTitle");
    final directStreamUrl = await VegaMoviesService.instance.resolvePlayableStreamUrl(
      downloadUrl,
      title: "${widget.movie.title} ($qualityTitle)",
    );
    if (!mounted) return;
    setState(() => _resolvingQuality = null);

    final streamToUse = (directStreamUrl != null && directStreamUrl.isNotEmpty)
        ? directStreamUrl
        : downloadUrl;

    final auth = context.read<AuthProvider>().userModel;
    final partyProv = context.read<WatchPartyProvider>();

    final success = await partyProv.createRoom(
      hostUser: auth,
      rawUrl: streamToUse,
      customTitle: "${widget.movie.title} ($qualityTitle)",
    );

    if (success && mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const WatchPartyRoomScreen(),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final movie = widget.movie;
    final detail = _detail;

    return AutoScrollBackScope(
      controller: _scrollController,
      child: Scaffold(
        backgroundColor: theme.backgroundColor,
        body: CustomScrollView(
          controller: _scrollController,
          slivers: [
            // ── Sliver App Bar with Backdrop Poster ───────────────────────────
            SliverAppBar(
              expandedHeight: 340,
              pinned: true,
              backgroundColor: theme.cardBgColor,
              elevation: 0,
              leading: IconButton(
                icon: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.5),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 20),
                ),
                onPressed: () => BackToTopHelper.pop(context, controller: _scrollController),
              ),
            actions: [
              IconButton(
                icon: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.5),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.open_in_browser_rounded, color: Colors.white, size: 20),
                ),
                tooltip: "Open Source Page",
                onPressed: () => VegaMoviesService.instance.openExternalUrl(movie.url),
              ),
              const SizedBox(width: 8),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  // Low-res Cached Backdrop Poster (zero GPU BackdropFilter lag)
                  if (movie.posterUrl.isNotEmpty)
                    CachedNetworkImage(
                      imageUrl: VegaMoviesService.getDisplayPosterUrl(movie.posterUrl),
                      fit: BoxFit.cover,
                      memCacheWidth: 120,
                      fadeInDuration: const Duration(milliseconds: 140),
                      errorWidget: (_, _, _) => Container(color: AppColors.surface),
                    ),
                  Container(
                    color: Colors.black.withValues(alpha: 0.62),
                  ),
                  // Dark Vignette Gradient
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.4),
                            theme.backgroundColor,
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Centered Poster Card & Quick Badges
                  Positioned(
                    bottom: 16,
                    left: 20,
                    right: 20,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        // Sharp Poster Card
                        Container(
                          width: 110,
                          height: 160,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.6),
                                blurRadius: 14,
                                offset: const Offset(0, 6),
                              ),
                            ],
                            border: Border.all(
                              color: AppColors.primaryLight.withValues(alpha: 0.4),
                              width: 1.5,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: CachedNetworkImage(
                              imageUrl: VegaMoviesService.getDisplayPosterUrl(movie.posterUrl),
                              fit: BoxFit.cover,
                              memCacheWidth: 320,
                              maxWidthDiskCache: 500,
                              fadeInDuration: const Duration(milliseconds: 140),
                              placeholder: (_, _) => Container(color: AppColors.surfaceLight),
                              errorWidget: (_, _, _) => Container(
                                color: AppColors.surfaceLight,
                                child: const Icon(Icons.movie_rounded, color: Colors.white54, size: 36),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        // Quick Metadata
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                movie.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                  shadows: [
                                    Shadow(color: Colors.black54, blurRadius: 6),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  if (detail != null && detail.imdbRating.isNotEmpty)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF5C518),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.star_rounded, color: Colors.black, size: 13),
                                          const SizedBox(width: 3),
                                          Text(
                                            detail.imdbRating,
                                            style: const TextStyle(
                                              color: Colors.black,
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  if (detail != null && detail.releaseYear.isNotEmpty)
                                    _buildBadge(detail.releaseYear, AppColors.surfaceLight),
                                  _buildBadge("VegaMovies", AppColors.primary.withValues(alpha: 0.3)),
                                ],
                              ),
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

          // ── Body Content ──────────────────────────────────────────────────
          SliverToBoxAdapter(
            child: _isLoading
                ? Padding(
                    padding: const EdgeInsets.all(40),
                    child: Center(
                      child: Column(
                        children: [
                          CircularProgressIndicator(color: AppColors.primaryLight),
                          const SizedBox(height: 16),
                          Text(
                            "Analyzing movie details & download servers...",
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ── Metadata Pills (Language, Runtime, Genres) ────────
                        if (detail != null) ...[
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: theme.cardBgColor,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.glassBorder),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (detail.language.isNotEmpty)
                                  _buildInfoRow(Icons.translate_rounded, "Audio", detail.language),
                                if (detail.runtime.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  _buildInfoRow(Icons.schedule_rounded, "Runtime", detail.runtime),
                                ],
                                if (detail.genres.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: detail.genres.map((g) {
                                      return Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: AppColors.surfaceLight,
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: AppColors.glassBorder),
                                        ),
                                        child: Text(
                                          g,
                                          style: TextStyle(
                                            color: AppColors.textSecondary,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],

                        // ── Select Quality & Play (PRIMARY POSITION) ─────────
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFFE50914), Color(0xFFB81D24)],
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 20),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "Select Quality to Play",
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    "Direct 10Gbps Fast Server • HDHub4u System",
                                    style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        if (detail != null && detail.qualityLinks.isNotEmpty) ...[
                          // Hero Instant Play Action
                          Container(
                            width: double.infinity,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF0846E8), Color(0xFF0EBAC3)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF0846E8).withValues(alpha: 0.4),
                                  blurRadius: 14,
                                  offset: const Offset(0, 5),
                                ),
                              ],
                            ),
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: _resolvingQuality != null
                                    ? null
                                    : () => _resolveAndPlayQuality(detail.qualityLinks.first),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      if (_resolvingQuality == detail.qualityLinks.first.quality)
                                        const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.2),
                                        )
                                      else
                                        const Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 26),
                                      const SizedBox(width: 12),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            _resolvingQuality == detail.qualityLinks.first.quality
                                                ? "Connecting 10Gbps Server..."
                                                : "⚡ Instant Play (${detail.qualityLinks.first.quality})",
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 15,
                                              fontWeight: FontWeight.bold,
                                              letterSpacing: 0.3,
                                            ),
                                          ),
                                          Text(
                                            detail.qualityLinks.first.size.isNotEmpty
                                                ? "Fast 10Gbps Server • ${detail.qualityLinks.first.size}"
                                                : "Fast 10Gbps Server • Auto-Extract",
                                            style: TextStyle(
                                              color: Colors.white.withValues(alpha: 0.85),
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),

                          // List of All Individual Qualities (480p, 720p, 1080p)
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: detail.qualityLinks.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 10),
                            itemBuilder: (ctx, i) {
                              final q = detail.qualityLinks[i];
                              return _buildQualityCard(q, theme);
                            },
                          ),
                          const SizedBox(height: 24),
                        ] else ...[
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: theme.cardBgColor,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.glassBorder),
                            ),
                            child: Column(
                              children: [
                                Icon(Icons.link_off_rounded, size: 36, color: AppColors.textMuted),
                                const SizedBox(height: 10),
                                Text(
                                  "No Direct Quality Stream Links Found",
                                  style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  "Tap below to open the official release download page directly in browser.",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                                ),
                                const SizedBox(height: 14),
                                ElevatedButton.icon(
                                  onPressed: () => VegaMoviesService.instance.openExternalUrl(movie.url),
                                  icon: const Icon(Icons.open_in_browser_rounded, size: 16),
                                  label: const Text("Open VegaMovies Page"),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    foregroundColor: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                        ],

                        // ── Seasons & Episodes (for Web Series / TV Shows) ──
                        if (detail != null && detail.seasons.isNotEmpty) ...[
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  gradient: AppColors.primaryGradient,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(Icons.video_library_rounded, color: Colors.white, size: 18),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                "Seasons & Episodes",
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          ...detail.seasons.map((s) => _buildSeasonCard(s, theme)),
                          const SizedBox(height: 24),
                        ],

                        // ── Synopsis / Plot Section ─────────────────────────
                        if (detail != null && detail.synopsis.isNotEmpty) ...[
                          Text(
                            "Storyline & Synopsis",
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: theme.cardBgColor,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.glassBorder),
                            ),
                            child: Text(
                              detail.synopsis,
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 13.5,
                                height: 1.6,
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],

                        // ── Screenshots Preview Gallery ─────────────────────
                        if (detail != null && detail.screenshots.isNotEmpty) ...[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                "Screenshots Preview",
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                "Tap to Zoom",
                                style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            height: 110,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: detail.screenshots.length,
                              separatorBuilder: (_, _) => const SizedBox(width: 10),
                              itemBuilder: (ctx, i) {
                                final imgUrl = detail.screenshots[i];
                                return GestureDetector(
                                  onTap: () => _showImageZoom(imgUrl),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Stack(
                                      children: [
                                        CachedNetworkImage(
                                          imageUrl: imgUrl,
                                          height: 110,
                                          width: 180,
                                          fit: BoxFit.cover,
                                          memCacheWidth: 420,
                                          maxWidthDiskCache: 700,
                                          fadeInDuration: const Duration(milliseconds: 140),
                                          placeholder: (_, _) => Container(
                                            width: 180,
                                            height: 110,
                                            color: AppColors.surfaceLight,
                                          ),
                                          errorWidget: (_, _, _) => Container(
                                            width: 180,
                                            height: 110,
                                            color: AppColors.surfaceLight,
                                            child: const Icon(Icons.image_not_supported_rounded, color: Colors.white54),
                                          ),
                                        ),
                                        Positioned(
                                          bottom: 6,
                                          right: 6,
                                          child: Container(
                                            padding: const EdgeInsets.all(4),
                                            decoration: BoxDecoration(
                                              color: Colors.black.withValues(alpha: 0.7),
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(Icons.zoom_in_rounded, color: Colors.white, size: 14),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 24),
                        ],

                        const SizedBox(height: 24),

                        // ── Save to Database & Library Button ───────────────
                        Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            gradient: AppColors.primaryGradient,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primary.withValues(alpha: 0.35),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ElevatedButton.icon(
                            onPressed: _isSaving
                                ? null
                                : () async {
                                    setState(() => _isSaving = true);
                                    await VegaMoviesService.instance.saveMovieToDatabase(
                                      context,
                                      movie,
                                      synopsis: detail?.synopsis,
                                    );
                                    if (mounted) setState(() => _isSaving = false);
                                  },
                            icon: _isSaving
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                  )
                                : const Icon(Icons.bookmark_add_rounded, size: 18),
                            label: Text(
                              _isSaving ? "Saving..." : "Save Movie to My Library",
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              foregroundColor: Colors.white,
                              shadowColor: Colors.transparent,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                          ),
                        ),
                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    ),
  );
  }

  Widget _buildQualityCard(VegaMovieQualityLink q, ThemeProvider theme) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.cardBgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                    decoration: BoxDecoration(
                      gradient: AppColors.primaryGradient,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      q.quality,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (q.size.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceLight,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppColors.glassBorder),
                      ),
                      child: Text(
                        q.size,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              IconButton(
                icon: const Icon(Icons.copy_rounded, size: 18),
                color: AppColors.textMuted,
                tooltip: "Copy Link",
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: q.downloadUrl));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text("Link copied: ${q.quality}"),
                      duration: const Duration(seconds: 2),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              // In-App Player Stream Button
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _resolvingQuality == q.quality
                      ? null
                      : () => _resolveAndPlayQuality(q),
                  icon: _resolvingQuality == q.quality
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Icon(Icons.play_arrow_rounded, size: 18),
                  label: Text(
                    _resolvingQuality == q.quality ? "Extracting 10Gbps..." : "⚡ Play in ${q.quality}",
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Watch Party Button
              OutlinedButton.icon(
                onPressed: () => _createWatchParty(q.downloadUrl, q.quality),
                icon: const Icon(Icons.group_rounded, size: 16),
                label: const Text("Party"),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primaryLight,
                  side: BorderSide(color: AppColors.primaryLight.withValues(alpha: 0.5)),
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(width: 8),
              // Download External Button
              IconButton(
                icon: const Icon(Icons.download_rounded),
                color: AppColors.success,
                tooltip: "Open Direct Cloud Host Download",
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.success.withValues(alpha: 0.12),
                ),
                onPressed: () => VegaMoviesService.instance.openExternalUrl(q.downloadUrl),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: AppColors.primaryLight),
        const SizedBox(width: 8),
        Text(
          "$label: ",
          style: TextStyle(color: AppColors.textMuted, fontSize: 12.5, fontWeight: FontWeight.bold),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(color: AppColors.textPrimary, fontSize: 12.5),
          ),
        ),
      ],
    );
  }

  Widget _buildBadge(String text, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildSeasonCard(VegaSeason season, ThemeProvider theme) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: theme.cardBgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: true,
          iconColor: AppColors.primaryLight,
          collapsedIconColor: AppColors.textMuted,
          title: Row(
            children: [
              Text(
                season.title,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  "${season.episodes.length} Episodes",
                  style: TextStyle(
                    color: AppColors.primaryLight,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(
                children: season.episodes.map((ep) {
                  return Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceLight,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.glassBorder),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.2),
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Text(
                              ep.episodeNumber,
                              style: TextStyle(
                                color: AppColors.primaryLight,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            ep.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: const Icon(Icons.download_rounded, size: 18),
                          color: AppColors.success,
                          tooltip: "Download Episode",
                          onPressed: () => VegaMoviesService.instance.openExternalUrl(ep.playableUrl),
                        ),
                        ElevatedButton.icon(
                          onPressed: _resolvingQuality == ep.title
                              ? null
                              : () => _resolveAndPlayEpisode(ep),
                          icon: _resolvingQuality == ep.title
                              ? const SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 1.5),
                                )
                              : const Icon(Icons.play_arrow_rounded, size: 14),
                          label: Text(
                            _resolvingQuality == ep.title ? "Extracting..." : "Play",
                            style: const TextStyle(fontSize: 12),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
