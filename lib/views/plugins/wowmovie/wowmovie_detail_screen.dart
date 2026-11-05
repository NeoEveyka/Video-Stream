import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';

import '../../../models/link_model.dart';
import '../../../models/wowmovie_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../services/watch_history_service.dart';
import '../../../services/wowmovie_service.dart';
import '../../../utils/back_to_top_helper.dart';
import '../../player/video_player_screen.dart';
import '../../chat/widgets/direct_media_share_sheet.dart';

/// Systematic High-Performance Detail Screen for WowMovie Items
class WowMovieDetailScreen extends StatefulWidget {
  final WowMovieItem item;

  const WowMovieDetailScreen({super.key, required this.item});

  @override
  State<WowMovieDetailScreen> createState() => _WowMovieDetailScreenState();
}

class _WowMovieDetailScreenState extends State<WowMovieDetailScreen> {
  final ScrollController _scrollController = ScrollController();
  late WowMovieItem _item;
  String _selectedServerKey = WowMovieService.defaultServer.key;
  int _selectedSeason = 1;
  List<WowMovieEpisode> _episodes = [];
  bool _isLoadingEpisodes = false;
  bool _isOverviewExpanded = false;

  @override
  void initState() {
    super.initState();
    _item = widget.item;
    _loadFullDetails();
    if (_item.isTv) {
      _loadSeasonEpisodes(1);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadFullDetails() async {
    final details = await WowMovieService.instance.fetchDetails(
      _item.id,
      isTv: _item.isTv,
    );
    if (mounted && details != null) {
      setState(() {
        _item = details;
      });
    } else if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadSeasonEpisodes(int season) async {
    setState(() {
      _isLoadingEpisodes = true;
      _selectedSeason = season;
    });

    final eps = await WowMovieService.instance.fetchSeasonEpisodes(
      _item.id,
      season,
    );

    if (mounted) {
      setState(() {
        _episodes = eps;
        _isLoadingEpisodes = false;
      });
    }
  }

  void _playStream({int? season, int? episode, String? episodeTitle}) {
    HapticFeedback.mediumImpact();

    final s = season ?? (_item.isTv ? _selectedSeason : 1);
    final ep = episode ?? 1;

    final auth = context.read<AuthProvider>();
    final uid = auth.isAuthenticated ? auth.userModel.uid : 'guest';
    final uName = auth.isAuthenticated
        ? auth.userModel.displayName
        : 'Guest User';
    final uAvatar = auth.isAuthenticated ? auth.userModel.photoUrl : '';

    final epSuffix = _item.isTv
        ? " S${s.toString().padLeft(2, '0')}E${ep.toString().padLeft(2, '0')}${episodeTitle != null ? ' - $episodeTitle' : ''}"
        : "";

    String epThumbnail = _item.backdropUrl.isNotEmpty
        ? _item.backdropUrl
        : _item.posterUrl;
    String epOverview = _item.overview ?? '';
    String epDuration = _item.formattedDuration;

    if (_item.isTv && _episodes.isNotEmpty) {
      final matchEp = _episodes.where((e) => e.episodeNumber == ep).firstOrNull;
      if (matchEp != null) {
        if (matchEp.stillUrl.isNotEmpty) epThumbnail = matchEp.stillUrl;
        if (matchEp.overview.isNotEmpty) epOverview = matchEp.overview;
      }
    }

    final server = WowMovieService.availableServers.firstWhere(
      (srv) => srv.key == _selectedServerKey,
      orElse: () => WowMovieService.defaultServer,
    );

    final embedUrl = server.getEmbedUrl(
      _item.id,
      season: s,
      episode: ep,
      isTv: _item.isTv,
    );

    final link = LinkModel(
      id: _item.isTv
          ? 'wowmovie_${_item.id}_${s}_${ep}_$_selectedServerKey'
          : 'wowmovie_${_item.id}_movie_$_selectedServerKey',
      userId: uid,
      userName: uName,
      userAvatar: uAvatar,
      title: "${_item.title}$epSuffix",
      description: epOverview,
      duration: epDuration,
      originalUrl: embedUrl,
      extractedMp4Url:
          null, // Resolved live directly via BackendExtractorService
      thumbnailUrl: epThumbnail,
      category: _item.isTv ? 'Indian Web Series' : 'Indian Movies',
      createdAt: DateTime.now(),
    );

    WatchHistoryService.record(link.id, link: link);

    List<LinkModel>? playlist;
    int playlistIdx = 0;
    if (_item.isTv && _episodes.isNotEmpty) {
      playlist = _episodes.map((epItem) {
        final itemEmbedUrl = server.getEmbedUrl(
          _item.id,
          season: s,
          episode: epItem.episodeNumber,
          isTv: true,
        );
        return LinkModel(
          id: 'wowmovie_${_item.id}_${s}_${epItem.episodeNumber}_$_selectedServerKey',
          userId: uid,
          userName: uName,
          userAvatar: uAvatar,
          title:
              "${_item.title} S${s.toString().padLeft(2, '0')}E${epItem.episodeNumber.toString().padLeft(2, '0')} - ${epItem.name}",
          description: epItem.overview.isNotEmpty
              ? epItem.overview
              : (_item.overview ?? ''),
          duration: epDuration,
          originalUrl: itemEmbedUrl,
          extractedMp4Url: null,
          thumbnailUrl: epItem.stillUrl.isNotEmpty
              ? epItem.stillUrl
              : _item.posterUrl,
          category: 'Indian Web Series',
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
        isTempPlayback: true,
      ),
    );
  }

  void _showServerPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Choose Streaming Server',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Switch servers if stream is slow, buffering, or offline.',
                  style: TextStyle(color: Colors.white54, fontSize: 13),
                ),
                const SizedBox(height: 16),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: WowMovieService.availableServers.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, idx) {
                      final srv = WowMovieService.availableServers[idx];
                      final isSelected = srv.key == _selectedServerKey;
                      return InkWell(
                        onTap: () {
                          setState(() {
                            _selectedServerKey = srv.key;
                          });
                          Navigator.pop(ctx);
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? const Color(0xFFE50914).withValues(alpha: 0.15)
                                : const Color(0xFF1E293B),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSelected
                                  ? const Color(0xFFE50914)
                                  : Colors.white10,
                              width: isSelected ? 1.5 : 1.0,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isSelected
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_off,
                                color: isSelected
                                    ? const Color(0xFFE50914)
                                    : Colors.white38,
                                size: 20,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            srv.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: isSelected
                                                  ? Colors.white
                                                  : Colors.white.withValues(alpha: 0.9),
                                              fontWeight: FontWeight.w600,
                                              fontSize: 15,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(
                                              0xFFE50914,
                                            ).withValues(alpha: 0.2),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          child: Text(
                                            srv.badge,
                                            style: const TextStyle(
                                              color: Color(0xFFFF5252),
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      srv.description,
                                      style: const TextStyle(
                                        color: Colors.white54,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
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
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentServer = WowMovieService.availableServers.firstWhere(
      (s) => s.key == _selectedServerKey,
      orElse: () => WowMovieService.defaultServer,
    );

    return AutoScrollBackScope(
      controller: _scrollController,
      child: Scaffold(
        backgroundColor: const Color(0xFF0B0F19),
        body: CustomScrollView(
          controller: _scrollController,
          slivers: [
            // ─── Backdrop Header ─────────────────────────────────────────────
            SliverAppBar(
              expandedHeight: 340,
              pinned: true,
              backgroundColor: const Color(0xFF0B0F19),
              elevation: 0,
              leading: IconButton(
                icon: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.5),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                onPressed: () => BackToTopHelper.pop(context, controller: _scrollController),
              ),
            actions: [
              IconButton(
                icon: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.5),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.share_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                onPressed: () {
                  final authUser = context.read<AuthProvider>().userModel;
                  final server = WowMovieService.defaultServer;
                  final embedUrl = server.getEmbedUrl(_item.id, isTv: _item.isTv);
                  final link = LinkModel(
                    id: 'wowmovie_${_item.id}',
                    userId: authUser.uid,
                    userName: authUser.displayName,
                    title: _item.title,
                    description: _item.overview ?? '',
                    originalUrl: embedUrl,
                    thumbnailUrl: _item.posterUrl.isNotEmpty ? _item.posterUrl : _item.backdropUrl,
                    category: _item.isTv ? 'Indian Web Series' : 'Indian Movies',
                    createdAt: DateTime.now(),
                  );
                  DirectMediaShareSheet.showForLink(
                    context,
                    link,
                    extraData: {
                      'pluginId': WowMovieService.pluginId,
                      'linkId': 'wowmovie_${_item.id}',
                      'originalUrl': embedUrl,
                      'wowMovieItem': _item.toJson(),
                    },
                  );
                },
              ),
              const SizedBox(width: 8),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  if (_item.backdropUrl.isNotEmpty)
                    CachedNetworkImage(
                      imageUrl: _item.backdropUrlOriginal.isNotEmpty
                          ? _item.backdropUrlOriginal
                          : _item.backdropUrl,
                      fit: BoxFit.cover,
                      placeholder: (_, _) =>
                          Container(color: const Color(0xFF1E293B)),
                      errorWidget: (_, _, _) =>
                          Container(color: const Color(0xFF1E293B)),
                    )
                  else if (_item.posterUrl.isNotEmpty)
                    CachedNetworkImage(
                      imageUrl: _item.posterUrl,
                      fit: BoxFit.cover,
                    ),
                  // Gradient Vignette
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black45,
                          Colors.transparent,
                          Color(0x990B0F19),
                          Color(0xFF0B0F19),
                        ],
                        stops: [0.0, 0.4, 0.8, 1.0],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ─── Main Details Body ───────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title & Year Row
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Poster Thumbnail
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: CachedNetworkImage(
                          imageUrl: _item.posterUrl,
                          width: 88,
                          height: 130,
                          fit: BoxFit.cover,
                          placeholder: (_, _) => Container(
                            width: 88,
                            height: 130,
                            color: const Color(0xFF1E293B),
                          ),
                          errorWidget: (_, _, _) => Container(
                            width: 88,
                            height: 130,
                            color: const Color(0xFF1E293B),
                            child: const Icon(
                              Icons.movie_rounded,
                              color: Colors.white24,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      // Title, Badges & Meta
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _item.title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.2,
                              ),
                            ),
                            if (_item.originalTitle != null &&
                                _item.originalTitle != _item.title) ...[
                              const SizedBox(height: 3),
                              Text(
                                _item.originalTitle!,
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 13,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ],
                            const SizedBox(height: 8),
                            // Meta Row: Rating, Year, Duration
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                // Rating Pill
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(
                                      0xFFEAB308,
                                    ).withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: const Color(
                                        0xFFEAB308,
                                      ).withValues(alpha: 0.4),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.star_rounded,
                                        color: Color(0xFFEAB308),
                                        size: 14,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        _item.displayRating,
                                        style: const TextStyle(
                                          color: Color(0xFFEAB308),
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                // Year
                                if (_item.year.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF1E293B),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      _item.year,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                // Type
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(
                                      0xFFE50914,
                                    ).withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: const Color(
                                        0xFFE50914,
                                      ).withValues(alpha: 0.4),
                                    ),
                                  ),
                                  child: Text(
                                    _item.isTv ? 'SERIES' : 'MOVIE',
                                    style: const TextStyle(
                                      color: Color(0xFFFF5252),
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                // Duration or Seasons
                                if (_item.formattedDuration.isNotEmpty)
                                  Text(
                                    _item.formattedDuration,
                                    style: const TextStyle(
                                      color: Colors.white54,
                                      fontSize: 12,
                                    ),
                                  )
                                else if (_item.isTv &&
                                    _item.numberOfSeasons != null)
                                  Text(
                                    '${_item.numberOfSeasons} Seasons',
                                    style: const TextStyle(
                                      color: Colors.white54,
                                      fontSize: 12,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // Genres Chips
                  if (_item.genres.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: _item.genres.map((g) {
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E293B),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: Colors.white10),
                            ),
                            child: Text(
                              g,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),

                  // ─── Primary Play Action Button ─────────────────────────
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: () => _playStream(),
                      icon: const Icon(
                        Icons.play_arrow_rounded,
                        size: 28,
                        color: Colors.white,
                      ),
                      label: Text(
                        _item.isTv ? 'Play Episode 1' : 'Play Movie Now',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          letterSpacing: 0.3,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFE50914),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 4,
                        shadowColor: const Color(0xFFE50914).withValues(alpha: 0.5),
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // ─── Active Server & Switcher Row ─────────────────────────
                  InkWell(
                    onTap: _showServerPicker,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF131D31),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.dns_rounded,
                            color: Color(0xFF38BDF8),
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'Stream Server: ${currentServer.name}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 1.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(
                                          0xFF38BDF8,
                                        ).withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        currentServer.badge,
                                        style: const TextStyle(
                                          color: Color(0xFF38BDF8),
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  currentServer.description,
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.swap_horiz_rounded,
                            color: Colors.white54,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ─── Synopsis Section ─────────────────────────────────────
                  if (_item.overview != null && _item.overview!.isNotEmpty) ...[
                    const Text(
                      'Storyline',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: () {
                        setState(() {
                          _isOverviewExpanded = !_isOverviewExpanded;
                        });
                      },
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _item.overview!,
                            maxLines: _isOverviewExpanded ? null : 3,
                            overflow: _isOverviewExpanded
                                ? TextOverflow.visible
                                : TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 14,
                              height: 1.5,
                            ),
                          ),
                          if (!_isOverviewExpanded &&
                              _item.overview!.length > 120) ...[
                            const SizedBox(height: 4),
                            const Text(
                              'Read More',
                              style: TextStyle(
                                color: Color(0xFFE50914),
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // ─── TV Series Season & Episodes Picker ───────────────────
                  if (_item.isTv) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Episodes',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        // Season Dropdown
                        if ((_item.numberOfSeasons ?? 1) > 1)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E293B),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.white12),
                            ),
                            child: DropdownButton<int>(
                              value: _selectedSeason,
                              dropdownColor: const Color(0xFF1E293B),
                              underline: const SizedBox.shrink(),
                              icon: const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                color: Colors.white70,
                              ),
                              items: List.generate(_item.numberOfSeasons ?? 1, (
                                i,
                              ) {
                                final sNum = i + 1;
                                return DropdownMenuItem<int>(
                                  value: sNum,
                                  child: Text(
                                    'Season $sNum',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                    ),
                                  ),
                                );
                              }),
                              onChanged: (val) {
                                if (val != null && val != _selectedSeason) {
                                  _loadSeasonEpisodes(val);
                                }
                              },
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    if (_isLoadingEpisodes)
                      const Center(
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 32),
                          child: CircularProgressIndicator(
                            color: Color(0xFFE50914),
                          ),
                        ),
                      )
                    else if (_episodes.isEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        alignment: Alignment.center,
                        child: const Text(
                          'No episodes discovered for this season.',
                          style: TextStyle(color: Colors.white38, fontSize: 13),
                        ),
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _episodes.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, idx) {
                          final ep = _episodes[idx];
                          return InkWell(
                            onTap: () => _playStream(
                              season: _selectedSeason,
                              episode: ep.episodeNumber,
                              episodeTitle: ep.name,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF131D31),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.white10),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  // Episode Thumbnail Preview
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        if (ep.stillUrl.isNotEmpty)
                                          CachedNetworkImage(
                                            imageUrl: ep.stillUrl,
                                            width: 100,
                                            height: 64,
                                            fit: BoxFit.cover,
                                            placeholder: (_, _) => Container(
                                              width: 100,
                                              height: 64,
                                              color: const Color(0xFF1E293B),
                                            ),
                                            errorWidget: (_, _, _) =>
                                                Container(
                                                  width: 100,
                                                  height: 64,
                                                  color: const Color(
                                                    0xFF1E293B,
                                                  ),
                                                ),
                                          )
                                        else
                                          Container(
                                            width: 100,
                                            height: 64,
                                            color: const Color(0xFF1E293B),
                                            child: const Icon(
                                              Icons.tv_rounded,
                                              color: Colors.white24,
                                            ),
                                          ),
                                        Container(
                                          width: 32,
                                          height: 32,
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(alpha: 0.6),
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(
                                            Icons.play_arrow_rounded,
                                            color: Colors.white,
                                            size: 20,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  // Episode Details
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'E${ep.episodeNumber} • ${ep.name}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        if (ep.airDate != null &&
                                            ep.airDate!.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            ep.airDate!,
                                            style: const TextStyle(
                                              color: Colors.white38,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ],
                                        if (ep.overview.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            ep.overview,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white54,
                                              fontSize: 11,
                                              height: 1.3,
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
                        },
                      ),
                    const SizedBox(height: 30),
                  ],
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
