import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import '../../../models/framextv_model.dart';
import '../../../models/link_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/link_provider.dart';
import '../../../services/framextv_service.dart';
import '../../../services/framextv_stream_extractor.dart';
import '../../../services/watch_history_service.dart';
import '../../../utils/constants.dart';
import '../../player/video_player_screen.dart';
import 'framextv_in_app_player.dart';

/// Rich Detail & Episode Screen for FrameXTV Movies and TV Series
/// Structured with:
/// - Hero Backdrop & Media Metadata
/// - Native CNEVOZ Player Launch
/// - Characters & Voice Cast
/// - TV Seasons & Episodes Browser
/// - "You May Also Like" Recommendations
class FrameXTVDetailScreen extends StatefulWidget {
  final FrameXTVItem item;

  const FrameXTVDetailScreen({super.key, required this.item});

  @override
  State<FrameXTVDetailScreen> createState() => _FrameXTVDetailScreenState();
}

class _FrameXTVDetailScreenState extends State<FrameXTVDetailScreen> {
  late FrameXTVItem _item;
  bool _isLoadingDetails = true;
  bool _isLoadingEpisodes = false;
  bool _isResolvingStream = false;
  bool _isOverviewExpanded = false;

  int _selectedSeason = 1;
  int _selectedServer = FrameXTVStreamExtractor.defaultServer.id;
  List<FrameXTVEpisode> _episodes = [];
  int _visibleEpisodesCount = 15;
  static const int _episodesBatchSize = 15;
  List<FrameXTVCastMember> _cast = [];
  List<FrameXTVItem> _recommendations = [];
  bool _isSavedToVault = false;

  @override
  void initState() {
    super.initState();
    _item = widget.item;
    _cast = widget.item.cast;
    _recommendations = widget.item.recommendations;
    _fetchDetails();
  }

  Future<void> _fetchDetails() async {
    final details = await FrameXTVService.instance.fetchItemDetails(
      id: _item.id,
      mediaType: _item.mediaType,
    );

    if (mounted) {
      setState(() {
        if (details != null) {
          _item = details;
          if (details.cast.isNotEmpty) _cast = details.cast;
          if (details.recommendations.isNotEmpty) _recommendations = details.recommendations;
        }
        _isLoadingDetails = false;
      });

      // Fallback for cast if empty
      if (_cast.isEmpty) {
        FrameXTVService.instance.fetchCast(id: _item.id, mediaType: _item.mediaType).then((c) {
          if (mounted && c.isNotEmpty) {
            setState(() => _cast = c);
          }
        });
      }

      // Fallback for recommendations if empty
      if (_recommendations.isEmpty) {
        FrameXTVService.instance.fetchRecommendations(id: _item.id, mediaType: _item.mediaType).then((r) {
          if (mounted && r.isNotEmpty) {
            setState(() => _recommendations = r);
          }
        });
      }

      if (_item.isTv) {
        if (_item.seasons.isNotEmpty) {
          final firstValid = _item.seasons.firstWhere(
            (s) => s.seasonNumber > 0,
            orElse: () => _item.seasons.first,
          );
          _selectedSeason = firstValid.seasonNumber;
        }
        _fetchEpisodes(_selectedSeason);
      }
    }
  }

  Future<void> _fetchEpisodes(int season) async {
    setState(() {
      _isLoadingEpisodes = true;
      _visibleEpisodesCount = _episodesBatchSize;
    });
    final eps = await FrameXTVService.instance.fetchSeasonEpisodes(
      tvId: _item.id,
      seasonNumber: season,
    );

    if (mounted) {
      setState(() {
        _episodes = eps;
        _isLoadingEpisodes = false;
        _visibleEpisodesCount = _episodesBatchSize;
      });
    }
  }

  /// Attempts to play inside Native CNEVOZ VideoPlayerScreen first.
  /// If the server protects the raw stream, seamlessly falls back to the in-app player.
  Future<void> _playNativeStream({int? season, int? episode, String? episodeTitle}) async {
    if (_isResolvingStream) return;

    HapticFeedback.mediumImpact();
    setState(() => _isResolvingStream = true);

    final s = season ?? (_item.isTv ? _selectedSeason : 1);
    final ep = episode ?? (_item.isTv ? 1 : 1);

    try {
      final result = await FrameXTVStreamExtractor.instance.resolveStream(
        serverId: _selectedServer,
        mediaType: _item.mediaType,
        tmdbId: _item.id,
        season: s,
        episode: ep,
      );

      if (!mounted) return;
      setState(() => _isResolvingStream = false);

      final epSuffix = _item.isTv
          ? " S${s.toString().padLeft(2, '0')}E${ep.toString().padLeft(2, '0')}${episodeTitle != null ? ' - $episodeTitle' : ''}"
          : "";

      if (result.isDirectMedia) {
        final auth = context.read<AuthProvider>();
        final uid = auth.isAuthenticated ? auth.userModel.uid : 'guest';
        final uName = auth.isAuthenticated ? auth.userModel.displayName : 'Guest User';
        final uAvatar = auth.isAuthenticated ? auth.userModel.photoUrl : '';

        final link = LinkModel(
          id: 'framextv_${_item.id}_${s}_${ep}_$_selectedServer',
          userId: uid,
          userName: uName,
          userAvatar: uAvatar,
          title: "${_item.title}$epSuffix",
          description: _item.overview,
          originalUrl: result.url,
          extractedMp4Url: result.url,
          thumbnailUrl: _item.posterUrl,
          category: _item.isMovie ? 'Movies' : 'Series',
          createdAt: DateTime.now(),
        );

        WatchHistoryService.record(link.id, link: link);

        final initialQualities = result.qualities ??
            (result.quality != null ? {result.quality!: result.url} : null);

        List<LinkModel>? playlist;
        int playlistIdx = 0;
        if (_item.isTv && _episodes.isNotEmpty) {
          playlist = _episodes.map((episodeItem) {
            final isCurrent = episodeItem.episodeNumber == ep;
            return LinkModel(
              id: 'framextv_${_item.id}_${s}_${episodeItem.episodeNumber}',
              userId: uid,
              userName: uName,
              userAvatar: uAvatar,
              title: "${_item.title} S${s.toString().padLeft(2, '0')}E${episodeItem.episodeNumber.toString().padLeft(2, '0')}${episodeItem.name.isNotEmpty ? ' - ${episodeItem.name}' : ''}",
              description: episodeItem.overview.isNotEmpty ? episodeItem.overview : _item.overview,
              originalUrl: isCurrent
                  ? result.url
                  : FrameXTVStreamExtractor.instance.getEmbedUrlForServer(
                      serverId: _selectedServer,
                      mediaType: _item.mediaType,
                      tmdbId: _item.id,
                      season: s,
                      episode: episodeItem.episodeNumber,
                    ),
              extractedMp4Url: isCurrent ? result.url : null,
              thumbnailUrl: episodeItem.stillUrl.isNotEmpty ? episodeItem.stillUrl : _item.posterUrl,
              category: 'Series',
              createdAt: DateTime.now(),
            );
          }).toList();
          playlistIdx = _episodes.indexWhere((e) => e.episodeNumber == ep);
          if (playlistIdx < 0) playlistIdx = 0;
        }

        Navigator.push(
          context,
          VideoPlayerScreen.route(
            link: link,
            playlist: playlist,
            playlistIndex: playlistIdx,
            initialQualities: initialQualities,
            initialSubtitles: result.subtitles,
            frameXtvItem: _item,
            frameXtvEpisodes: _episodes,
            initialSeason: s,
            isTempPlayback: true,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Stream protected by provider. Playing in Cinema Web Player..."),
            backgroundColor: Color(0xFF6366F1),
            duration: Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );

        _openInAppWebPlayer(season: s, episode: ep, episodeTitle: episodeTitle);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isResolvingStream = false);
      _openInAppWebPlayer(season: s, episode: ep, episodeTitle: episodeTitle);
    }
  }

  void _openInAppWebPlayer({int? season, int? episode, String? episodeTitle}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FrameXTVInAppPlayerScreen(
          item: _item,
          season: season ?? (_item.isTv ? _selectedSeason : null),
          episode: episode ?? (_item.isTv ? 1 : null),
          episodeTitle: episodeTitle,
          episodes: _episodes.isNotEmpty ? _episodes : null,
          initialServer: _selectedServer,
        ),
      ),
    );
  }

  void _showServerPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  "Choose Streaming Server",
                  style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: FrameXTVStreamExtractor.servers.length,
                    separatorBuilder: (context, index) => const SizedBox(height: 6),
                    itemBuilder: (context, idx) {
                      final s = FrameXTVStreamExtractor.servers[idx];
                      final isSelected = s.id == _selectedServer;
                      final isAvailable = s.isAvailable;

                      return ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(
                            color: isSelected ? const Color(0xFF6366F1) : Colors.transparent,
                            width: isSelected ? 1.4 : 1.0,
                          ),
                        ),
                        tileColor: isSelected
                            ? const Color(0xFF6366F1).withValues(alpha: 0.15)
                            : AppColors.surfaceLight,
                        title: Text(
                          s.name,
                          style: TextStyle(
                            color: isAvailable ? AppColors.textPrimary : Colors.white38,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        subtitle: Text(
                          s.badge,
                          style: TextStyle(
                            color: isAvailable ? const Color(0xFF818CF8) : Colors.white24,
                            fontSize: 10,
                          ),
                        ),
                        trailing: isSelected
                            ? const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text("Connected", style: TextStyle(color: Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.bold)),
                                  SizedBox(width: 4),
                                  Icon(Icons.wifi_rounded, color: Color(0xFF10B981), size: 16),
                                ],
                              )
                            : isAvailable
                                ? const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text("Available", style: TextStyle(color: Color(0xFF10B981), fontSize: 11)),
                                    ],
                                  )
                                : const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text("Offline", style: TextStyle(color: Colors.redAccent, fontSize: 11)),
                                    ],
                                  ),
                        onTap: () {
                          if (!isAvailable) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text("${s.name} is currently offline. Please choose an available server."),
                                duration: const Duration(seconds: 2),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                            return;
                          }
                          Navigator.pop(ctx);
                          setState(() => _selectedServer = s.id);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _saveToVault() {
    HapticFeedback.selectionClick();
    final auth = context.read<AuthProvider>();
    final uid = auth.isAuthenticated ? auth.userModel.uid : 'guest';
    final link = _item.toLinkModel(userId: uid);

    context.read<LinkProvider>().addLink(link);
    setState(() => _isSavedToVault = true);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text("Saved '${_item.title}' to CNEVOZ Library!")),
          ],
        ),
        backgroundColor: AppColors.success,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _copyEmbedLink() {
    final embedUrl = _item.isMovie
        ? 'https://framextv.cc/embed/movie/${_item.id}'
        : 'https://framextv.cc/embed/tv/${_item.id}/$_selectedSeason/1';

    Clipboard.setData(ClipboardData(text: embedUrl));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Stream Link copied to clipboard!"),
        backgroundColor: Color(0xFF6366F1),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          // 1. Sliver AppBar with Hero Backdrop
          SliverAppBar(
            expandedHeight: 280,
            pinned: true,
            backgroundColor: AppColors.surface,
            leading: IconButton(
              icon: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white24),
                ),
                child: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 16),
              ),
              onPressed: () => Navigator.pop(context),
            ),
            actions: [
              IconButton(
                icon: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white24),
                  ),
                  child: const Icon(Icons.share_rounded, color: Colors.white, size: 18),
                ),
                tooltip: "Share Link",
                onPressed: _copyEmbedLink,
              ),
              const SizedBox(width: 8),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  CachedNetworkImage(
                    imageUrl: _item.backdropUrl,
                    fit: BoxFit.cover,
                    memCacheWidth: 800,
                    filterQuality: FilterQuality.low,
                    placeholder: (context, url) => Container(color: AppColors.surfaceLight),
                    errorWidget: (context, url, error) => Container(color: AppColors.surfaceLight),
                  ),
                  // Dark Gradients
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black45,
                          Colors.transparent,
                          AppColors.background.withValues(alpha: 0.8),
                          AppColors.background,
                        ],
                        stops: const [0.0, 0.3, 0.8, 1.0],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 2. Main Content
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Poster & Title Info Row
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Poster Image Card
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.white12),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: CachedNetworkImage(
                            imageUrl: _item.posterUrl,
                            width: 110,
                            height: 162,
                            fit: BoxFit.cover,
                            memCacheWidth: 260,
                            memCacheHeight: 390,
                            filterQuality: FilterQuality.low,
                            placeholder: (context, url) => Container(color: AppColors.surfaceLight),
                            errorWidget: (context, url, error) => Container(color: AppColors.surfaceLight),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),

                      // Title & Metadata
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _item.title,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 21,
                                fontWeight: FontWeight.bold,
                                height: 1.2,
                              ),
                            ),
                            if (_item.tagline != null && _item.tagline!.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                _item.tagline!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 11.5,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ],
                            const SizedBox(height: 8),

                            // Year & Media Badge & Rating & Runtime
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (_item.year.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceLight,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: AppColors.glassBorder),
                                    ),
                                    child: Text(
                                      _item.year,
                                      style: TextStyle(color: AppColors.textSecondary, fontSize: 11, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF6366F1).withValues(alpha: 0.20),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: const Color(0xFF6366F1)),
                                  ),
                                  child: Text(
                                    _item.isTv ? "TV SERIES" : "MOVIE",
                                    style: const TextStyle(color: Color(0xFF818CF8), fontSize: 10, fontWeight: FontWeight.bold),
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.star_rounded, color: Colors.amber, size: 16),
                                    const SizedBox(width: 3),
                                    Text(
                                      _item.ratingFormatted,
                                      style: TextStyle(color: AppColors.textPrimary, fontSize: 12, fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                                if (_item.formattedRuntime.isNotEmpty)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.schedule_rounded, color: Colors.white54, size: 13),
                                      const SizedBox(width: 3),
                                      Text(
                                        _item.formattedRuntime,
                                        style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),

                            // Engine & Server Selection
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.3)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.bolt_rounded, color: Colors.amber, size: 14),
                                      const SizedBox(width: 4),
                                      Text(
                                        "FrameXTV Free Engine",
                                        style: TextStyle(
                                          color: AppColors.primaryLight,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                InkWell(
                                  onTap: _showServerPicker,
                                  borderRadius: BorderRadius.circular(8),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF6366F1).withValues(alpha: 0.20),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.5)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.dns_rounded, color: Color(0xFF818CF8), size: 12),
                                        const SizedBox(width: 4),
                                        Text(
                                          FrameXTVStreamExtractor.servers
                                              .firstWhere(
                                                (s) => s.id == _selectedServer,
                                                orElse: () => FrameXTVStreamExtractor.defaultServer,
                                              )
                                              .name,
                                          style: const TextStyle(
                                            color: Color(0xFF818CF8),
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const Icon(Icons.arrow_drop_down_rounded, color: Color(0xFF818CF8), size: 14),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (_isLoadingDetails)
                              Padding(
                                padding: const EdgeInsets.only(top: 8.0),
                                child: SizedBox(
                                  height: 2,
                                  width: 80,
                                  child: LinearProgressIndicator(
                                    backgroundColor: Colors.transparent,
                                    valueColor: AlwaysStoppedAnimation<Color>(AppColors.primaryLight),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Genre Badges
                  if (_item.genres.isNotEmpty) ...[
                    Wrap(
                      spacing: 7,
                      runSpacing: 6,
                      children: _item.genres.map((g) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFF161A24),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.35)),
                          ),
                          child: Text(
                            g,
                            style: const TextStyle(
                              color: Color(0xFF818CF8),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // ── PRIMARY PLAY BUTTON (NATIVE PLAYER ONLY) ───────────────
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: _isResolvingStream ? null : () => _playNativeStream(),
                      icon: _isResolvingStream
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : const Icon(Icons.play_circle_filled_rounded, size: 24),
                      label: Text(
                        _isResolvingStream
                            ? "Connecting..."
                            : "Play",
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, letterSpacing: 0.3),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 4,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Actions: Save to Vault & Share Link
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _isSavedToVault ? null : _saveToVault,
                          icon: Icon(
                            _isSavedToVault ? Icons.bookmark_added_rounded : Icons.bookmark_add_outlined,
                            size: 18,
                            color: _isSavedToVault ? AppColors.success : AppColors.textPrimary,
                          ),
                          label: Text(
                            _isSavedToVault ? "Saved in Vault" : "Save to Vault",
                            style: TextStyle(
                              color: _isSavedToVault ? AppColors.success : AppColors.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: AppColors.glassBorder),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _copyEmbedLink,
                          icon: Icon(Icons.share_rounded, size: 18, color: AppColors.textPrimary),
                          label: Text(
                            "Share Link",
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: AppColors.glassBorder),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),

                  // ── STORYLINE SECTION ─────────────────────────────────────
                  Text(
                    "Storyline",
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _item.overview.isNotEmpty ? _item.overview : "No overview available for this title.",
                    maxLines: _isOverviewExpanded ? null : 4,
                    overflow: _isOverviewExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.48),
                  ),
                  if (_item.overview.length > 200)
                    InkWell(
                      onTap: () => setState(() => _isOverviewExpanded = !_isOverviewExpanded),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4.0),
                        child: Text(
                          _isOverviewExpanded ? "Show Less" : "Read More",
                          style: const TextStyle(
                            color: Color(0xFF818CF8),
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),

                  // ── CHARACTERS & VOICE CAST ───────────────────────────────
                  if (_cast.isNotEmpty || _isLoadingDetails) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Text(
                              "Characters & Voice Cast",
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (_cast.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceLight,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  "${_cast.length}",
                                  style: TextStyle(color: AppColors.textMuted, fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    if (_cast.isNotEmpty)
                      SizedBox(
                        height: 135,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          itemCount: _cast.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 12),
                          itemBuilder: (context, index) {
                            final member = _cast[index];
                            return SizedBox(
                              width: 80,
                              child: Column(
                                children: [
                                  Container(
                                    width: 64,
                                    height: 64,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(color: Colors.white12, width: 1.5),
                                    ),
                                    child: ClipOval(
                                      child: member.profileUrl.isNotEmpty
                                          ? CachedNetworkImage(
                                              imageUrl: member.profileUrl,
                                              fit: BoxFit.cover,
                                              memCacheWidth: 160,
                                              memCacheHeight: 160,
                                              placeholder: (context, url) => Container(color: AppColors.surfaceLight),
                                              errorWidget: (context, url, error) => Container(
                                                color: AppColors.surfaceLight,
                                                child: const Icon(Icons.person_rounded, color: Colors.white38),
                                              ),
                                            )
                                          : Container(
                                              color: AppColors.surfaceLight,
                                              child: const Icon(Icons.person_rounded, color: Colors.white38),
                                            ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    member.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    member.character.isNotEmpty ? member.character : "Cast",
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 9.5,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      )
                    else if (_isLoadingDetails)
                      SizedBox(
                        height: 135,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: 5,
                          separatorBuilder: (context, index) => const SizedBox(width: 12),
                          itemBuilder: (context, index) => SizedBox(
                            width: 80,
                            child: Column(
                              children: [
                                Container(
                                  width: 64,
                                  height: 64,
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Color(0xFF161A24),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Container(width: 60, height: 10, decoration: BoxDecoration(color: const Color(0xFF161A24), borderRadius: BorderRadius.circular(4))),
                              ],
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 24),
                  ],

                  // ── TV SHOWS: SEASONS & EPISODES BROWSER ───────────────────
                  if (_item.isTv) ...[
                    _buildSeasonAndEpisodesSection(),
                    const SizedBox(height: 24),
                  ],

                  // ── YOU MAY ALSO LIKE (RECOMMENDATIONS & SIMILAR) ──────────
                  if (_recommendations.isNotEmpty || _isLoadingDetails) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Text(
                              "You May Also Like",
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (_recommendations.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceLight,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  "${_recommendations.length}",
                                  style: TextStyle(color: AppColors.textMuted, fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    if (_recommendations.isNotEmpty)
                      SizedBox(
                        height: 220,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          itemCount: _recommendations.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 12),
                          itemBuilder: (context, idx) {
                            final rec = _recommendations[idx];
                            return InkWell(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => FrameXTVDetailScreen(item: rec),
                                  ),
                                );
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: SizedBox(
                                width: 115,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: Stack(
                                        children: [
                                          CachedNetworkImage(
                                            imageUrl: rec.posterUrl,
                                            width: 115,
                                            height: 162,
                                            fit: BoxFit.cover,
                                            memCacheWidth: 240,
                                            memCacheHeight: 340,
                                            placeholder: (context, url) => Container(
                                              width: 115,
                                              height: 162,
                                              color: AppColors.surfaceLight,
                                            ),
                                            errorWidget: (context, url, error) => Container(
                                              width: 115,
                                              height: 162,
                                              color: AppColors.surfaceLight,
                                              child: const Icon(Icons.movie_rounded, color: Colors.white24),
                                            ),
                                          ),
                                          // Rating overlay
                                          if (rec.voteAverage > 0)
                                            Positioned(
                                              top: 6,
                                              left: 6,
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: Colors.black87,
                                                  borderRadius: BorderRadius.circular(6),
                                                ),
                                                child: Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    const Icon(Icons.star_rounded, color: Colors.amber, size: 12),
                                                    const SizedBox(width: 2),
                                                    Text(
                                                      rec.ratingFormatted,
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 10,
                                                        fontWeight: FontWeight.bold,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          // Media type badge
                                          Positioned(
                                            top: 6,
                                            right: 6,
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF6366F1).withValues(alpha: 0.9),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                rec.isTv ? "TV" : "MOVIE",
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 8.5,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      rec.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: AppColors.textPrimary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    if (rec.year.isNotEmpty)
                                      Text(
                                        rec.year,
                                        style: TextStyle(
                                          color: AppColors.textMuted,
                                          fontSize: 10.5,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      )
                    else if (_isLoadingDetails)
                      SizedBox(
                        height: 220,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: 4,
                          separatorBuilder: (context, index) => const SizedBox(width: 12),
                          itemBuilder: (context, index) => Container(
                            width: 115,
                            decoration: BoxDecoration(
                              color: const Color(0xFF161A24),
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                  ],

                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Builds TV Show Seasons Tabs and Episode List
  Widget _buildSeasonAndEpisodesSection() {
    final seasons = _item.seasons.where((s) => s.seasonNumber > 0).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Text(
                  "Seasons & Episodes",
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (_episodes.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      "${_episodes.length} eps",
                      style: TextStyle(color: AppColors.textMuted, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Season Chips Selector
        if (seasons.isNotEmpty) ...[
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: seasons.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, idx) {
                final s = seasons[idx];
                final isSelected = s.seasonNumber == _selectedSeason;

                return InkWell(
                  onTap: () {
                    if (_selectedSeason != s.seasonNumber) {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedSeason = s.seasonNumber);
                      _fetchEpisodes(s.seasonNumber);
                    }
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: isSelected ? const Color(0xFF6366F1) : AppColors.surfaceLight,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected ? const Color(0xFF818CF8) : AppColors.glassBorder,
                        width: isSelected ? 1.4 : 1.0,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          s.name.isNotEmpty ? s.name : "Season ${s.seasonNumber}",
                          style: TextStyle(
                            color: isSelected ? Colors.white : AppColors.textSecondary,
                            fontSize: 12,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                          ),
                        ),
                        if (s.episodeCount > 0) ...[
                          const SizedBox(width: 4),
                          Text(
                            "(${s.episodeCount})",
                            style: TextStyle(
                              color: isSelected ? Colors.white70 : AppColors.textMuted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
        ] else if (_item.numberOfSeasons != null && _item.numberOfSeasons! > 1) ...[
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: _item.numberOfSeasons!,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, idx) {
                final seasonNum = idx + 1;
                final isSelected = seasonNum == _selectedSeason;

                return InkWell(
                  onTap: () {
                    if (_selectedSeason != seasonNum) {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedSeason = seasonNum);
                      _fetchEpisodes(seasonNum);
                    }
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: isSelected ? const Color(0xFF6366F1) : AppColors.surfaceLight,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected ? const Color(0xFF818CF8) : AppColors.glassBorder,
                        width: isSelected ? 1.4 : 1.0,
                      ),
                    ),
                    child: Text(
                      "Season $seasonNum",
                      style: TextStyle(
                        color: isSelected ? Colors.white : AppColors.textSecondary,
                        fontSize: 12,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Episodes List
        if (_isLoadingEpisodes)
          const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 30.0),
              child: CircularProgressIndicator(color: Color(0xFF6366F1), strokeWidth: 2.5),
            ),
          )
        else if (_episodes.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: Center(
              child: Text(
                "No episodes found for Season $_selectedSeason.",
                style: TextStyle(color: AppColors.textMuted, fontSize: 13),
              ),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _episodes.length > _visibleEpisodesCount
                ? _visibleEpisodesCount
                : _episodes.length,
            separatorBuilder: (context, index) => const SizedBox(height: 10),
            itemBuilder: (context, idx) {
              final ep = _episodes[idx];
              return InkWell(
                onTap: () => _playNativeStream(
                  season: _selectedSeason,
                  episode: ep.episodeNumber,
                  episodeTitle: ep.name,
                ),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: Row(
                    children: [
                      // Episode Thumbnail with Play icon overlay
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            CachedNetworkImage(
                              imageUrl: ep.stillUrl,
                              width: 100,
                              height: 62,
                              fit: BoxFit.cover,
                              memCacheWidth: 220,
                              memCacheHeight: 140,
                              filterQuality: FilterQuality.low,
                              placeholder: (context, url) => Container(
                                width: 100,
                                height: 62,
                                color: AppColors.surfaceLight,
                              ),
                              errorWidget: (context, url, error) => Container(
                                width: 100,
                                height: 62,
                                color: AppColors.surfaceLight,
                                child: const Icon(Icons.movie_rounded, color: Colors.white30),
                              ),
                            ),
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 18),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),

                      // Episode Details
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    "E${ep.episodeNumber}",
                                    style: const TextStyle(
                                      color: Color(0xFF818CF8),
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    ep.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (ep.airDate != null && ep.airDate!.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                ep.airDate!,
                                style: TextStyle(color: AppColors.textMuted, fontSize: 10.5),
                              ),
                            ],
                            const SizedBox(height: 3),
                            Text(
                              ep.overview.isNotEmpty ? ep.overview : "Episode ${ep.episodeNumber}",
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),

                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.play_arrow_rounded, color: AppColors.primary, size: 20),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),

          // Episodes Pagination Control (Load More & Show All)
          if (_episodes.length > _episodesBatchSize) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.surfaceLight.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "Showing ${(_episodes.length > _visibleEpisodesCount ? _visibleEpisodesCount : _episodes.length)} of ${_episodes.length} episodes",
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        "${(((_episodes.length > _visibleEpisodesCount ? _visibleEpisodesCount : _episodes.length) / _episodes.length) * 100).toInt()}%",
                        style: const TextStyle(
                          color: Color(0xFF818CF8),
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: (_episodes.length > _visibleEpisodesCount ? _visibleEpisodesCount : _episodes.length) / _episodes.length,
                      minHeight: 4,
                      backgroundColor: Colors.white10,
                      valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF6366F1)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (_visibleEpisodesCount < _episodes.length) ...[
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              setState(() {
                                _visibleEpisodesCount = (_visibleEpisodesCount + _episodesBatchSize)
                                    .clamp(0, _episodes.length);
                              });
                            },
                            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                            label: Text(
                              "Load More (+${(_episodes.length - _visibleEpisodesCount).clamp(0, _episodesBatchSize)} Episodes)",
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF6366F1),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _visibleEpisodesCount = _episodes.length;
                            });
                          },
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFF818CF8)),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: const Text(
                            "Show All",
                            style: TextStyle(
                              color: Color(0xFF818CF8),
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ] else ...[
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              setState(() {
                                _visibleEpisodesCount = _episodesBatchSize;
                              });
                            },
                            icon: const Icon(Icons.keyboard_arrow_up_rounded, size: 20, color: Colors.white70),
                            label: const Text(
                              "Show Less",
                              style: TextStyle(
                                color: Colors.white70,
                                fontWeight: FontWeight.w600,
                                fontSize: 12.5,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: AppColors.glassBorder),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
      ],
    );
  }
}
