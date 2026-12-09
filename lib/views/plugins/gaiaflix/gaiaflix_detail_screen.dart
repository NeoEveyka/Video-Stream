import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/gaiaflix_model.dart';
import '../../../models/link_model.dart';
import '../../../services/gaiaflix_service.dart';
import '../../../services/gaiaflix_stream_extractor.dart';
import '../../../services/watch_history_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/watch_party_provider.dart';
import '../../../views/player/video_player_screen.dart';
import '../../watch_party/watch_party_room_screen.dart';
import 'gaiaflix_in_app_player.dart';
import '../../../utils/back_to_top_helper.dart';

class GaiaFlixDetailScreen extends StatefulWidget {
  final GaiaFlixItem item;

  const GaiaFlixDetailScreen({super.key, required this.item});

  @override
  State<GaiaFlixDetailScreen> createState() => _GaiaFlixDetailScreenState();
}

class _GaiaFlixDetailScreenState extends State<GaiaFlixDetailScreen> {
  final ScrollController _scrollController = ScrollController();
  GaiaFlixDetail? _detail;
  bool _isLoading = true;
  bool _isResolvingStream = false;

  // TV / Anime Series Episode state
  int _selectedSeasonNumber = 1;
  List<GaiaFlixEpisode> _episodes = [];
  bool _isLoadingEpisodes = false;

  // Selected Playback Server (1 = Vidstuck, 2 = Vidnest, 3 = VidSrc, 4 = MultiEmbed, 5 = SmashyStream)
  int _selectedServer = 1;

  @override
  void initState() {
    super.initState();
    _fetchDetails();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _fetchDetails() async {
    setState(() => _isLoading = true);
    try {
      final detail = await GaiaFlixService.instance.fetchItemDetail(
        widget.item.id,
        widget.item.mediaType,
      );

      if (mounted) {
        setState(() {
          _detail = detail;
          _isLoading = false;
        });

        if (detail != null && detail.isTv && detail.seasons.isNotEmpty) {
          _selectedSeasonNumber = detail.seasons.first.seasonNumber;
          _fetchEpisodes(_selectedSeasonNumber);
        }
      }
    } catch (e) {
      debugPrint("GaiaFlix detail error: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _fetchEpisodes(int seasonNumber) async {
    if (_detail == null) return;
    setState(() => _isLoadingEpisodes = true);
    try {
      final eps = await GaiaFlixService.instance.fetchSeasonEpisodes(
        _detail!.id,
        seasonNumber,
      );
      if (mounted) {
        setState(() {
          _episodes = eps;
          _isLoadingEpisodes = false;
        });
      }
    } catch (e) {
      debugPrint("GaiaFlix episodes error: $e");
      if (mounted) setState(() => _isLoadingEpisodes = false);
    }
  }

  /// High-speed Stream Playback with Direct Stream Extraction & Hybrid In-App Player
  Future<void> _startPlayback({int? season, int? episode, String? epTitle}) async {
    HapticFeedback.mediumImpact();
    setState(() => _isResolvingStream = true);

    final mediaType = _detail?.mediaType ?? widget.item.mediaType;
    final id = _detail?.id ?? widget.item.id;
    final title = _detail?.title ?? widget.item.displayTitle;
    final poster = _detail?.posterUrl ?? widget.item.posterUrl;

    try {
      // 1. Resolve stream via GaiaFlixStreamExtractor
      final result = await GaiaFlixStreamExtractor.instance.resolveStream(
        serverId: _selectedServer,
        mediaType: mediaType,
        tmdbId: id,
        season: season,
        episode: episode,
      );

      if (!mounted) return;
      setState(() => _isResolvingStream = false);

      final episodeSuffix = (season != null && episode != null)
          ? " S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}${epTitle != null ? ' - $epTitle' : ''}"
          : "";

      if (result.isDirectMedia) {
        // Direct media stream resolved (.m3u8 / .mp4) -> Open native VideoPlayerScreen
        final auth = context.read<AuthProvider>().userModel;
        final link = LinkModel(
          id: 'gaia_${id}_${season ?? 0}_${episode ?? 0}_$_selectedServer',
          userId: auth.uid,
          userName: auth.displayName,
          userAvatar: auth.photoUrl,
          title: "$title$episodeSuffix",
          description: _detail?.overview ?? widget.item.overview ?? '',
          originalUrl: result.url,
          extractedMp4Url: result.url,
          thumbnailUrl: poster,
          category: 'GaiaFlix',
          createdAt: DateTime.now(),
        );

        WatchHistoryService.record(link.id, link: link);

        final initialQualities = result.quality != null
            ? {result.quality!: result.url}
            : null;

        Navigator.push(
          context,
          VideoPlayerScreen.route(
            link: link,
            initialQualities: initialQualities,
            isTempPlayback: true,
          ),
        );
      } else {
        // Embed stream -> Open Cinema-grade In-App Player with Ad-filtering & Fullscreen
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => GaiaFlixInAppPlayerScreen(
              item: widget.item,
              season: season,
              episode: episode,
              episodeTitle: epTitle,
              initialServer: _selectedServer,
              episodes: _episodes,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _isResolvingStream = false);
      debugPrint("Playback resolution error: $e");
      // Fallback directly to in-app player
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => GaiaFlixInAppPlayerScreen(
            item: widget.item,
            season: season,
            episode: episode,
            episodeTitle: epTitle,
            initialServer: _selectedServer,
            episodes: _episodes,
          ),
        ),
      );
    }
  }

  Future<void> _createWatchParty({int? season, int? episode}) async {
    HapticFeedback.mediumImpact();
    final mediaType = _detail?.mediaType ?? widget.item.mediaType;
    final id = _detail?.id ?? widget.item.id;
    final title = _detail?.title ?? widget.item.displayTitle;

    final streamUrl = GaiaFlixStreamExtractor.instance.getEmbedUrlForServer(
      serverId: _selectedServer,
      mediaType: mediaType,
      tmdbId: id,
      season: season,
      episode: episode,
    );

    final auth = context.read<AuthProvider>().userModel;
    final partyProv = context.read<WatchPartyProvider>();

    final success = await partyProv.createRoom(
      hostUser: auth,
      rawUrl: streamUrl,
      customTitle: "$title (GaiaFlix Server $_selectedServer)",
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

  void _openInExternalBrowser({int? season, int? episode}) {
    final mediaType = _detail?.mediaType ?? widget.item.mediaType;
    final id = _detail?.id ?? widget.item.id;
    final streamUrl = GaiaFlixStreamExtractor.instance.getEmbedUrlForServer(
      serverId: _selectedServer,
      mediaType: mediaType,
      tmdbId: id,
      season: season,
      episode: episode,
    );
    GaiaFlixService.instance.openExternalUrl(streamUrl);
  }

  void _showServerSelectionModal() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F121A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  "Choose Streaming Server",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "Har ek server fast CDN aur multi-quality options provide karta hai:",
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 12),
                ),
                const SizedBox(height: 14),
                ...GaiaFlixStreamExtractor.servers.map((s) {
                  final isSelected = s.id == _selectedServer;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFF6366F1).withValues(alpha: 0.2)
                          : const Color(0xFF161A23),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected ? const Color(0xFF6366F1) : Colors.white12,
                        width: isSelected ? 1.5 : 1.0,
                      ),
                    ),
                    child: ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                      leading: Icon(
                        isSelected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                        color: isSelected ? const Color(0xFF6366F1) : Colors.white38,
                        size: 22,
                      ),
                      title: Row(
                        children: [
                          Text(
                            s.name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE50914).withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              s.badge,
                              style: const TextStyle(
                                color: Color(0xFFFF5252),
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      subtitle: Text(
                        s.description,
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 11),
                      ),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _selectedServer = s.id);
                        Navigator.pop(ctx);
                      },
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = _detail?.title ?? widget.item.displayTitle;
    final backdrop = _detail?.backdropUrl ?? widget.item.backdropUrl;
    final poster = _detail?.posterUrl ?? widget.item.posterUrl;
    final year = _detail?.year ?? widget.item.year;
    final rating = _detail?.ratingFormatted ?? widget.item.ratingFormatted;
    final overview = _detail?.overview ?? widget.item.overview ?? '';
    final isTv = _detail?.isTv ?? widget.item.isTv;

    return AutoScrollBackScope(
      controller: _scrollController,
      child: Scaffold(
        backgroundColor: const Color(0xFF08090C),
        body: Stack(
          children: [
            CustomScrollView(
              controller: _scrollController,
              slivers: [
                // Collapsible Backdrop AppBar
                SliverAppBar(
                  expandedHeight: 280,
                  pinned: true,
                  backgroundColor: const Color(0xFF0D0F15),
                  leading: IconButton(
                    icon: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 18),
                    ),
                    onPressed: () => BackToTopHelper.pop(context, controller: _scrollController),
                  ),
                actions: [
                  IconButton(
                    icon: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.open_in_browser_rounded, color: Colors.white, size: 18),
                    ),
                    tooltip: "Open in Browser",
                    onPressed: () => _openInExternalBrowser(),
                  ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      CachedNetworkImage(
                        imageUrl: backdrop,
                        fit: BoxFit.cover,
                        memCacheWidth: 900,
                        maxWidthDiskCache: 1200,
                        fadeInDuration: const Duration(milliseconds: 150),
                        errorWidget: (_, _, _) => Container(color: const Color(0xFF161A23)),
                      ),
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.3),
                              const Color(0xFF08090C),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Main Detail Body
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_isLoading) ...[
                        const LinearProgressIndicator(
                          color: Color(0xFF6366F1),
                          backgroundColor: Colors.transparent,
                        ),
                        const SizedBox(height: 10),
                      ],

                      // Title and metadata row
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Poster thumbnail
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: CachedNetworkImage(
                              imageUrl: poster,
                              width: 100,
                              height: 150,
                              fit: BoxFit.cover,
                              memCacheWidth: 320,
                              maxWidthDiskCache: 500,
                              fadeInDuration: const Duration(milliseconds: 140),
                              errorWidget: (_, _, _) => Container(
                                width: 100,
                                height: 150,
                                color: const Color(0xFF161A23),
                                child: const Icon(Icons.movie_rounded, color: Colors.white30),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),

                          // Title & Badges
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    height: 1.2,
                                  ),
                                ),
                                if (_detail?.tagline != null && _detail!.tagline!.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    '"${_detail!.tagline}"',
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.6),
                                      fontSize: 12,
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 8),

                                // Year, Runtime, Rating Badges
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    _buildBadge(
                                      isTv ? "TV SERIES" : "MOVIE",
                                      const Color(0xFFE50914).withValues(alpha: 0.25),
                                      const Color(0xFFFF5252),
                                    ),
                                    if (year.isNotEmpty)
                                      _buildBadge(
                                        year,
                                        Colors.white.withValues(alpha: 0.08),
                                        Colors.white70,
                                      ),
                                    if (_detail?.formattedRuntime.isNotEmpty == true)
                                      _buildBadge(
                                        _detail!.formattedRuntime,
                                        Colors.white.withValues(alpha: 0.08),
                                        Colors.white70,
                                      ),
                                    _buildBadge(
                                      "⭐ $rating",
                                      Colors.amber.withValues(alpha: 0.15),
                                      Colors.amber,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Genre Badges
                      if (_detail != null && _detail!.genres.isNotEmpty) ...[
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: _detail!.genres.map((g) {
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFF181C26),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: const Color(0xFF6366F1).withValues(alpha: 0.3),
                                ),
                              ),
                              child: Text(
                                g,
                                style: const TextStyle(
                                  color: Color(0xFF818CF8),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Playback Server Selector Bar
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF12151D),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Row(
                                  children: [
                                    Icon(Icons.dns_rounded, color: Color(0xFF6366F1), size: 16),
                                    SizedBox(width: 6),
                                    Text(
                                      "Active Server",
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                                GestureDetector(
                                  onTap: _showServerSelectionModal,
                                  child: const Text(
                                    "Change Server",
                                    style: TextStyle(
                                      color: Color(0xFF818CF8),
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              height: 48,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: GaiaFlixStreamExtractor.servers.length,
                                separatorBuilder: (_, _) => const SizedBox(width: 8),
                                itemBuilder: (context, index) {
                                  final s = GaiaFlixStreamExtractor.servers[index];
                                  final isSelected = s.id == _selectedServer;
                                  return GestureDetector(
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      setState(() => _selectedServer = s.id);
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? const Color(0xFF6366F1).withValues(alpha: 0.25)
                                            : const Color(0xFF181C26),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: isSelected ? const Color(0xFF6366F1) : Colors.white12,
                                          width: isSelected ? 1.5 : 1.0,
                                        ),
                                      ),
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            "Server ${s.id}",
                                            style: TextStyle(
                                              color: isSelected ? Colors.white : Colors.white70,
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          Text(
                                            s.badge.split('•').first.trim(),
                                            style: TextStyle(
                                              color: isSelected ? const Color(0xFF818CF8) : Colors.white38,
                                              fontSize: 9,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Main Movie Action Buttons (If Movie)
                      if (!isTv) ...[
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFE50914),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  elevation: 4,
                                ),
                                icon: const Icon(Icons.play_arrow_rounded, size: 24),
                                label: const Text(
                                  "Play Movie",
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                                ),
                                onPressed: () => _startPlayback(),
                              ),
                            ),
                            const SizedBox(width: 10),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF1E222D),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              icon: const Icon(Icons.groups_rounded, color: Color(0xFF8B5CF6), size: 20),
                              label: const Text(
                                "Party",
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                              ),
                              onPressed: () => _createWatchParty(),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                      ],

                      // Overview / Synopsis
                      if (overview.isNotEmpty) ...[
                        const Text(
                          "Storyline",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          overview,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.75),
                            fontSize: 13,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],

                      // TV Series Season & Episode Guide
                      if (isTv && _detail != null && _detail!.seasons.isNotEmpty) ...[
                        _buildSeasonAndEpisodesSection(),
                        const SizedBox(height: 24),
                      ],

                      // Cast & Crew Carousel
                      if (_detail != null && _detail!.cast.isNotEmpty) ...[
                        const Text(
                          "Top Cast",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 130,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _detail!.cast.length,
                            separatorBuilder: (_, _) => const SizedBox(width: 10),
                            itemBuilder: (context, index) {
                              final c = _detail!.cast[index];
                              return SizedBox(
                                width: 75,
                                child: Column(
                                  children: [
                                    CircleAvatar(
                                      radius: 30,
                                      backgroundColor: const Color(0xFF161A23),
                                      backgroundImage: c.profileUrl.isNotEmpty
                                          ? CachedNetworkImageProvider(c.profileUrl)
                                          : null,
                                      child: c.profileUrl.isEmpty
                                          ? const Icon(Icons.person_rounded, color: Colors.white38)
                                          : null,
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      c.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      c.character,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: Colors.white.withValues(alpha: 0.5),
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],

                      // Recommendations Carousel
                      if (_detail != null && _detail!.recommendations.isNotEmpty) ...[
                        const Text(
                          "More Like This",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 180,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _detail!.recommendations.length,
                            separatorBuilder: (_, _) => const SizedBox(width: 10),
                            itemBuilder: (context, index) {
                              final rec = _detail!.recommendations[index];
                              return GestureDetector(
                                onTap: () {
                                  Navigator.pushReplacement(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => GaiaFlixDetailScreen(item: rec),
                                    ),
                                  );
                                },
                                child: SizedBox(
                                  width: 110,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: CachedNetworkImage(
                                          imageUrl: rec.posterUrl,
                                          width: 110,
                                          height: 140,
                                          fit: BoxFit.cover,
                                          memCacheWidth: 300,
                                          maxWidthDiskCache: 500,
                                          fadeInDuration: const Duration(milliseconds: 140),
                                          errorWidget: (_, _, _) => Container(
                                            width: 110,
                                            height: 140,
                                            color: const Color(0xFF161A23),
                                            child: const Icon(Icons.movie_rounded, color: Colors.white30),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        rec.displayTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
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
            ],
          ),

          // Resolving Stream Loading Overlay
          if (_isResolvingStream)
            Container(
              color: Colors.black.withValues(alpha: 0.75),
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(
                      strokeWidth: 3,
                      valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF6366F1)),
                    ),
                    SizedBox(height: 16),
                    Text(
                      "⚡ Extracting high-speed stream from server...",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      "Connecting directly to media player...",
                      style: TextStyle(color: Colors.white54, fontSize: 12),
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

  Widget _buildBadge(String label, Color bg, Color text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: text,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildSeasonAndEpisodesSection() {
    final seasons = _detail!.seasons;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              "Episodes",
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),

            // Season Dropdown Selector
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFF181C26),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white12),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: _selectedSeasonNumber,
                  dropdownColor: const Color(0xFF181C26),
                  icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white70),
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                  items: seasons.map((s) {
                    return DropdownMenuItem<int>(
                      value: s.seasonNumber,
                      child: Text("${s.name} (${s.episodeCount} eps)"),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null && val != _selectedSeasonNumber) {
                      setState(() => _selectedSeasonNumber = val);
                      _fetchEpisodes(val);
                    }
                  },
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (_isLoadingEpisodes)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 30),
            child: Center(
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF6366F1)),
              ),
            ),
          )
        else if (_episodes.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF12151D),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Center(
              child: Text(
                "No episodes listed for this season.",
                style: TextStyle(color: Colors.white54, fontSize: 13),
              ),
            ),
          )
        else
          ..._episodes.map((ep) {
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF12151D),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _startPlayback(
                  season: ep.seasonNumber,
                  episode: ep.episodeNumber,
                  epTitle: ep.name,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Episode Still Image
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            CachedNetworkImage(
                              imageUrl: ep.stillUrl,
                              width: 100,
                              height: 60,
                              fit: BoxFit.cover,
                              memCacheWidth: 280,
                              maxWidthDiskCache: 480,
                              fadeInDuration: const Duration(milliseconds: 140),
                              errorWidget: (_, _, _) => Container(
                                width: 100,
                                height: 60,
                                color: const Color(0xFF181C26),
                                child: const Icon(Icons.tv_rounded, color: Colors.white24),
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

                      // Episode metadata
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Ep ${ep.episodeNumber}: ${ep.name}",
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (ep.overview.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                ep.overview,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.6),
                                  fontSize: 11,
                                  height: 1.25,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}
