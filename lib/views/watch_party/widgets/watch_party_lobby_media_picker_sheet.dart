import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../models/album_model.dart';
import '../../../models/hd_media_model.dart';
import '../../../models/link_model.dart';
import '../../../models/plugin_model.dart';
import '../../../providers/album_provider.dart';
import '../../../providers/hd_movies_provider.dart';
import '../../../providers/link_provider.dart';
import '../../../providers/plugin_provider.dart';
import '../../../services/cloudflare_db_service.dart';
import '../../../services/hd_movies_service.dart';
import '../../../services/plugin_service.dart';

/// Result returned when a user picks media from the Library Hub
class WatchPartySelectedMedia {
  final String url;
  final String title;
  final String? thumbnailUrl;
  final String? duration;
  final String? category;
  final String? description;

  const WatchPartySelectedMedia({
    required this.url,
    required this.title,
    this.thumbnailUrl,
    this.duration,
    this.category,
    this.description,
  });
}

/// Opens the structured, systematic Media Library Bottom Sheet for Watch Party Lobby
Future<WatchPartySelectedMedia?> showWatchPartyLobbyMediaPicker(BuildContext context) {
  return showModalBottomSheet<WatchPartySelectedMedia>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    barrierColor: Colors.black.withValues(alpha: 0.8),
    builder: (ctx) => const WatchPartyLobbyMediaPickerSheet(),
  );
}

class WatchPartyLobbyMediaPickerSheet extends StatefulWidget {
  const WatchPartyLobbyMediaPickerSheet({super.key});

  @override
  State<WatchPartyLobbyMediaPickerSheet> createState() => _WatchPartyLobbyMediaPickerSheetState();
}

class _WatchPartyLobbyMediaPickerSheetState extends State<WatchPartyLobbyMediaPickerSheet>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  final CloudflareDbService _dbService = CloudflareDbService.instance;

  String _searchQuery = '';

  // Album drill-down state
  AlbumModel? _selectedAlbum;
  List<LinkModel>? _albumLinks;
  bool _isLoadingAlbumLinks = false;

  // Plugin drill-down state
  PluginModel? _selectedPlugin;
  List<PluginMediaItem>? _pluginItems;
  bool _isLoadingPluginItems = false;

  // HD Movies resolving state
  String? _resolvingMovieId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim().toLowerCase();
      });
    });

    // Preload HD movies catalog if not loaded yet
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final hdMoviesProv = context.read<HdMoviesProvider>();
      if (hdMoviesProv.catalog.isEmpty && !hdMoviesProv.isLoading) {
        hdMoviesProv.loadCatalog();
      }
      final pluginProv = context.read<PluginProvider>();
      if (pluginProv.installedPlugins.isEmpty) {
        pluginProv.init();
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _returnSelection(
    String url,
    String title, {
    String? thumbnailUrl,
    String? category,
    String? duration,
    String? description,
  }) {
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(
      WatchPartySelectedMedia(
        url: url.trim(),
        title: title.trim(),
        thumbnailUrl: thumbnailUrl,
        category: category,
        duration: duration,
        description: description,
      ),
    );
  }

  // ── ALBUM DRILL-DOWN ──────────────────────────────────────────────────────────
  Future<void> _openAlbum(AlbumModel album) async {
    setState(() {
      _selectedAlbum = album;
      _isLoadingAlbumLinks = true;
      _albumLinks = null;
    });

    try {
      final cached = context.read<AlbumProvider>().getCachedLinks(album.id);
      if (cached != null && cached.isNotEmpty) {
        setState(() {
          _albumLinks = cached;
          _isLoadingAlbumLinks = false;
        });
        return;
      }

      final links = await _dbService.getLinksForAlbum(album);
      if (mounted) {
        context.read<AlbumProvider>().cacheAlbumLinks(album.id, links);
        setState(() {
          _albumLinks = links;
          _isLoadingAlbumLinks = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _albumLinks = [];
          _isLoadingAlbumLinks = false;
        });
      }
    }
  }

  // ── PLUGIN DRILL-DOWN ────────────────────────────────────────────────────────
  Future<void> _openPlugin(PluginModel plugin) async {
    setState(() {
      _selectedPlugin = plugin;
      _isLoadingPluginItems = true;
      _pluginItems = null;
    });

    try {
      final items = await PluginService.instance.fetchCatalog(plugin, page: 1);
      if (mounted) {
        setState(() {
          _pluginItems = items;
          _isLoadingPluginItems = false;
        });
      }
    } catch (e) {
      debugPrint("Plugin fetch error: $e");
      if (mounted) {
        setState(() {
          _pluginItems = [];
          _isLoadingPluginItems = false;
        });
      }
    }
  }

  // ── HD MOVIES SELECT & RESOLVE ───────────────────────────────────────────────
  Future<void> _handleSelectHdMovie(HdMediaItem item) async {
    setState(() => _resolvingMovieId = item.id);

    try {
      // 1. Fetch full details if qualities or episodes not loaded
      final detailed = await context.read<HdMoviesProvider>().getOrFetchMediaDetails(item);

      // If series, show episode selection bottom sheet
      if (detailed.isSeries && detailed.episodes.isNotEmpty) {
        setState(() => _resolvingMovieId = null);
        if (!mounted) return;
        _showEpisodePickerSheet(detailed);
        return;
      }

      // If quality options are available, show quick quality selector or pick best
      if (detailed.qualities.isNotEmpty) {
        setState(() => _resolvingMovieId = null);
        if (!mounted) return;
        _showQualityPickerSheet(detailed);
        return;
      }

      // If direct watch URL exists
      final candidateUrl = detailed.postUrl;
      setState(() => _resolvingMovieId = null);
      _returnSelection(
        candidateUrl,
        detailed.cleanTitle,
        thumbnailUrl: detailed.posterUrl,
      );
    } catch (e) {
      debugPrint("Error selecting HD movie: $e");
      setState(() => _resolvingMovieId = null);
      _returnSelection(
        item.postUrl,
        item.cleanTitle,
        thumbnailUrl: item.posterUrl,
      );
    }
  }

  void _showQualityPickerSheet(HdMediaItem mediaItem) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF8B5CF6).withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.hd_rounded, color: Color(0xFFA78BFA), size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          mediaItem.cleanTitle,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Select Stream Quality for Party',
                          style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 20),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Divider(color: Colors.white12, height: 1),
              const SizedBox(height: 10),
              ...mediaItem.qualities.map((q) {
                return InkWell(
                  onTap: () async {
                    Navigator.pop(ctx);
                    setState(() => _resolvingMovieId = mediaItem.id);
                    final resolved = await HdMoviesService.instance.resolvePlayableStreamUrl(
                      q.url,
                      title: "${mediaItem.cleanTitle} (${q.quality})",
                      serverUrls: q.serverUrls,
                    );
                    setState(() => _resolvingMovieId = null);
                    _returnSelection(
                      resolved ?? q.url,
                      "${mediaItem.cleanTitle} [${q.quality}]",
                      thumbnailUrl: mediaItem.posterUrl,
                    );
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 5),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF8B5CF6).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            q.quality,
                            style: const TextStyle(
                              color: Color(0xFFA78BFA),
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                q.size.isNotEmpty ? "File Size: ${q.size}" : "High Speed Stream",
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (q.audio.isNotEmpty)
                                Text(
                                  q.audio,
                                  style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                                ),
                            ],
                          ),
                        ),
                        const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white38, size: 14),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 10),
            ],
          ),
        );
      },
    );
  }

  void _showEpisodePickerSheet(HdMediaItem mediaItem) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F172A),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.65,
          maxChildSize: 0.85,
          minChildSize: 0.4,
          expand: false,
          builder: (_, scrollCtrl) {
            return Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              mediaItem.cleanTitle,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const Text(
                              'Choose Episode to Stream',
                              style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 20),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                const Divider(color: Colors.white12, height: 1),
                Expanded(
                  child: ListView.separated(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    itemCount: mediaItem.episodes.length,
                    separatorBuilder: (context, index) => const SizedBox(height: 8),
                    itemBuilder: (context, idx) {
                      final ep = mediaItem.episodes[idx];
                      return InkWell(
                        onTap: () {
                          Navigator.pop(ctx);
                          final streamUrl = ep.directWatchUrl ?? ep.mediatorUrl ?? ep.hublinksUrl ?? '';
                          _returnSelection(
                            streamUrl,
                            "${mediaItem.cleanTitle} - ${ep.title}",
                            thumbnailUrl: mediaItem.posterUrl,
                          );
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E293B),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF8B5CF6).withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Center(
                                  child: Text(
                                    "${ep.episodeNumber}",
                                    style: const TextStyle(
                                      color: Color(0xFFA78BFA),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  ep.title,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const Icon(Icons.play_arrow_rounded, color: Color(0xFFA78BFA), size: 20),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      maxChildSize: 0.94,
      minChildSize: 0.5,
      expand: false,
      builder: (_, scrollCtrl) {
        return Container(
          decoration: const BoxDecoration(
            color: Color(0xFF0B101E),
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(
              top: BorderSide(color: Color(0xFF8B5CF6), width: 1.5),
            ),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              // Drag Handle
              Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 12),

              // Sheet Header
              _buildHeader(),
              const SizedBox(height: 12),

              // Search Bar
              _buildSearchBar(),
              const SizedBox(height: 10),

              // Categorized Tab Bar
              _buildTabBar(),
              const SizedBox(height: 8),

              // Tab View Content
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildWatchHistoryTab(scrollCtrl),
                    _buildHdMoviesTab(scrollCtrl),
                    _buildRecentAddedTab(scrollCtrl),
                    _buildAlbumsTab(scrollCtrl),
                    _buildPluginsTab(scrollCtrl),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF8B5CF6), Color(0xFFEC4899)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF8B5CF6).withValues(alpha: 0.35),
                  blurRadius: 10,
                ),
              ],
            ),
            child: const Icon(Icons.video_library_rounded, color: Colors.white, size: 18),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Media Stream Library Hub',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.2,
                  ),
                ),
                Text(
                  'Select History, HD Movie, Album or Plugin',
                  style: TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.close_rounded, color: Colors.white70, size: 16),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Container(
        height: 42,
        decoration: BoxDecoration(
          color: const Color(0xFF141B2D),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            const Icon(Icons.search_rounded, color: Color(0xFFA78BFA), size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _searchController,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Search in active library section...',
                  hintStyle: TextStyle(
                    color: Colors.white.withValues(alpha: 0.35),
                    fontSize: 12,
                  ),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
            if (_searchController.text.isNotEmpty)
              GestureDetector(
                onTap: () => _searchController.clear(),
                child: const Icon(Icons.clear_rounded, color: Colors.white38, size: 16),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabBar() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF141B2D),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: TabBar(
        controller: _tabController,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        indicator: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: const LinearGradient(
            colors: [Color(0xFF8B5CF6), Color(0xFF6366F1)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF8B5CF6).withValues(alpha: 0.3),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        labelColor: Colors.white,
        unselectedLabelColor: const Color(0xFF94A3B8),
        labelStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
        unselectedLabelStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500),
        padding: const EdgeInsets.all(3),
        tabs: const [
          Tab(
            icon: Icon(Icons.history_rounded, size: 15),
            text: 'History',
          ),
          Tab(
            icon: Icon(Icons.movie_filter_rounded, size: 15),
            text: 'HD Movies',
          ),
          Tab(
            icon: Icon(Icons.bookmark_added_rounded, size: 15),
            text: 'Recent Saved',
          ),
          Tab(
            icon: Icon(Icons.folder_special_rounded, size: 15),
            text: 'Albums',
          ),
          Tab(
            icon: Icon(Icons.power_rounded, size: 15),
            text: 'Plugins',
          ),
        ],
      ),
    );
  }

  // ── 1. WATCH HISTORY TAB ───────────────────────────────────────────────────
  Widget _buildWatchHistoryTab(ScrollController scrollCtrl) {
    final linkProv = context.watch<LinkProvider>();
    final history = linkProv.watchHistoryLinks;

    final filtered = history.where((item) {
      if (_searchQuery.isEmpty) return true;
      return item.title.toLowerCase().contains(_searchQuery) ||
          item.originalUrl.toLowerCase().contains(_searchQuery);
    }).toList();

    if (filtered.isEmpty) {
      return _buildEmptyState(
        icon: Icons.history_toggle_off_rounded,
        title: 'No Watch History Found',
        subtitle: 'Videos you watch will appear here for instant 1-tap party streaming.',
      );
    }

    return ListView.separated(
      controller: scrollCtrl,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      itemCount: filtered.length,
      separatorBuilder: (context, index) => const SizedBox(height: 8),
      itemBuilder: (context, idx) {
        final link = filtered[idx];
        return _buildMediaCard(
          title: link.title.isNotEmpty ? link.title : 'Stream #${idx + 1}',
          subtitle: link.originalUrl,
          badge: 'History',
          badgeColor: const Color(0xFF38BDF8),
          icon: Icons.history_rounded,
          thumbnailUrl: link.thumbnailUrl,
          onTap: () {
            final url = link.extractedMp4Url?.isNotEmpty == true
                ? link.extractedMp4Url!
                : link.originalUrl;
            _returnSelection(url, link.title, thumbnailUrl: link.thumbnailUrl);
          },
        );
      },
    );
  }

  // ── 2. HD MOVIES TAB ───────────────────────────────────────────────────────
  Widget _buildHdMoviesTab(ScrollController scrollCtrl) {
    final hdProv = context.watch<HdMoviesProvider>();

    if (hdProv.isLoading && hdProv.catalog.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF8B5CF6), strokeWidth: 2.5),
      );
    }

    final catalog = hdProv.catalog;
    final filtered = catalog.where((item) {
      if (_searchQuery.isEmpty) return true;
      return item.title.toLowerCase().contains(_searchQuery) ||
          item.category.toLowerCase().contains(_searchQuery);
    }).toList();

    if (filtered.isEmpty) {
      return _buildEmptyState(
        icon: Icons.movie_outlined,
        title: 'No Movies Available',
        subtitle: 'HD Movies catalog is currently syncing. Tap refresh or check connection.',
      );
    }

    return Column(
      children: [
        // Category Filter Chips Row
        Container(
          height: 34,
          margin: const EdgeInsets.only(top: 8, bottom: 6),
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: HdMoviesProvider.categories.length,
            separatorBuilder: (context, index) => const SizedBox(width: 6),
            itemBuilder: (context, idx) {
              final cat = HdMoviesProvider.categories[idx];
              final isSelected = cat == hdProv.selectedCategory;
              return InkWell(
                onTap: () => hdProv.setCategory(cat),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFF8B5CF6)
                        : const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected
                          ? const Color(0xFFA78BFA)
                          : Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Center(
                    child: Text(
                      cat,
                      style: TextStyle(
                        color: isSelected ? Colors.white : const Color(0xFF94A3B8),
                        fontSize: 11,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),

        // Movies Grid / List
        Expanded(
          child: ListView.separated(
            controller: scrollCtrl,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            itemCount: filtered.length,
            separatorBuilder: (context, index) => const SizedBox(height: 8),
            itemBuilder: (context, idx) {
              final item = filtered[idx];
              final isResolving = _resolvingMovieId == item.id;

              return _buildMediaCard(
                title: item.cleanTitle,
                subtitle: "${item.category} • ${item.year} • ⭐ ${item.rating}",
                badge: item.isSeries ? 'Series' : 'HD Movie',
                badgeColor: const Color(0xFFEC4899),
                icon: Icons.movie_rounded,
                thumbnailUrl: item.posterUrl,
                isLoading: isResolving,
                onTap: isResolving ? null : () => _handleSelectHdMovie(item),
              );
            },
          ),
        ),
      ],
    );
  }

  // ── 3. RECENT ADDED / SAVED LINKS TAB ──────────────────────────────────────
  Widget _buildRecentAddedTab(ScrollController scrollCtrl) {
    final linkProv = context.watch<LinkProvider>();
    final saved = linkProv.savedLinks;

    final filtered = saved.where((item) {
      if (_searchQuery.isEmpty) return true;
      return item.title.toLowerCase().contains(_searchQuery) ||
          item.originalUrl.toLowerCase().contains(_searchQuery);
    }).toList();

    if (filtered.isEmpty) {
      return _buildEmptyState(
        icon: Icons.bookmark_border_rounded,
        title: 'No Saved Streams',
        subtitle: 'Save videos from extractor or add links to access them here instantly.',
      );
    }

    return ListView.separated(
      controller: scrollCtrl,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      itemCount: filtered.length,
      separatorBuilder: (context, index) => const SizedBox(height: 8),
      itemBuilder: (context, idx) {
        final link = filtered[idx];
        return _buildMediaCard(
          title: link.title.isNotEmpty ? link.title : 'Saved Video #${idx + 1}',
          subtitle: link.originalUrl,
          badge: 'Saved',
          badgeColor: const Color(0xFF10B981),
          icon: Icons.bookmark_rounded,
          thumbnailUrl: link.thumbnailUrl,
          onTap: () {
            final url = link.extractedMp4Url?.isNotEmpty == true
                ? link.extractedMp4Url!
                : link.originalUrl;
            _returnSelection(url, link.title, thumbnailUrl: link.thumbnailUrl);
          },
        );
      },
    );
  }

  // ── 4. ALBUMS TAB ──────────────────────────────────────────────────────────
  Widget _buildAlbumsTab(ScrollController scrollCtrl) {
    final albumProv = context.watch<AlbumProvider>();

    // If viewing links inside an album
    if (_selectedAlbum != null) {
      return Column(
        children: [
          // Breadcrumb back header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                InkWell(
                  onTap: () {
                    setState(() {
                      _selectedAlbum = null;
                      _albumLinks = null;
                    });
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.arrow_back_rounded, color: Colors.white, size: 14),
                        SizedBox(width: 4),
                        Text(
                          'Back to Albums',
                          style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _selectedAlbum!.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const Divider(color: Colors.white12, height: 1),

          Expanded(
            child: _isLoadingAlbumLinks
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF8B5CF6), strokeWidth: 2.5),
                  )
                : (_albumLinks == null || _albumLinks!.isEmpty)
                    ? _buildEmptyState(
                        icon: Icons.folder_open_rounded,
                        title: 'Album is Empty',
                        subtitle: 'No stream items found inside this album folder.',
                      )
                    : ListView.separated(
                        controller: scrollCtrl,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        itemCount: _albumLinks!.length,
                        separatorBuilder: (context, index) => const SizedBox(height: 8),
                        itemBuilder: (context, idx) {
                          final link = _albumLinks![idx];
                          return _buildMediaCard(
                            title: link.title.isNotEmpty ? link.title : 'Track #${idx + 1}',
                            subtitle: link.originalUrl,
                            badge: 'Album Track',
                            badgeColor: const Color(0xFFF59E0B),
                            icon: Icons.play_arrow_rounded,
                            thumbnailUrl: link.thumbnailUrl,
                            onTap: () {
                              final url = link.extractedMp4Url?.isNotEmpty == true
                                  ? link.extractedMp4Url!
                                  : link.originalUrl;
                              _returnSelection(url, link.title, thumbnailUrl: link.thumbnailUrl);
                            },
                          );
                        },
                      ),
          ),
        ],
      );
    }

    // List all albums
    final albums = albumProv.accessibleAlbums;
    final filtered = albums.where((a) {
      if (_searchQuery.isEmpty) return true;
      return a.title.toLowerCase().contains(_searchQuery) ||
          a.description.toLowerCase().contains(_searchQuery);
    }).toList();

    if (filtered.isEmpty) {
      return _buildEmptyState(
        icon: Icons.folder_off_rounded,
        title: 'No Albums Found',
        subtitle: 'Create playlist albums to organize your group watch party collections.',
      );
    }

    return ListView.separated(
      controller: scrollCtrl,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      itemCount: filtered.length,
      separatorBuilder: (context, index) => const SizedBox(height: 8),
      itemBuilder: (context, idx) {
        final album = filtered[idx];
        return _buildAlbumFolderCard(album);
      },
    );
  }

  Widget _buildAlbumFolderCard(AlbumModel album) {
    return InkWell(
      onTap: () => _openAlbum(album),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF141B2D),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                gradient: const LinearGradient(
                  colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: const Icon(Icons.folder_rounded, color: Colors.white, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    album.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${album.linkIds.length} stream videos inside',
                    style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.3)),
              ),
              child: const Row(
                children: [
                  Text(
                    'Open',
                    style: TextStyle(
                      color: Color(0xFFFBBF24),
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(width: 3),
                  Icon(Icons.arrow_forward_ios_rounded, color: Color(0xFFFBBF24), size: 10),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── 5. PLUGINS TAB ────────────────────────────────────────────────────────
  Widget _buildPluginsTab(ScrollController scrollCtrl) {
    final pluginProv = context.watch<PluginProvider>();

    // If viewing items inside an installed plugin
    if (_selectedPlugin != null) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                InkWell(
                  onTap: () {
                    setState(() {
                      _selectedPlugin = null;
                      _pluginItems = null;
                    });
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.arrow_back_rounded, color: Colors.white, size: 14),
                        SizedBox(width: 4),
                        Text(
                          'Back to Plugins',
                          style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _selectedPlugin!.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const Divider(color: Colors.white12, height: 1),

          Expanded(
            child: _isLoadingPluginItems
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF8B5CF6), strokeWidth: 2.5),
                  )
                : (_pluginItems == null || _pluginItems!.isEmpty)
                    ? _buildEmptyState(
                        icon: Icons.power_off_rounded,
                        title: 'No Streams from Plugin',
                        subtitle: 'No items currently available from this plugin source.',
                      )
                    : ListView.separated(
                        controller: scrollCtrl,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        itemCount: _pluginItems!.length,
                        separatorBuilder: (context, index) => const SizedBox(height: 8),
                        itemBuilder: (context, idx) {
                          final item = _pluginItems![idx];
                          return _buildMediaCard(
                            title: item.title,
                            subtitle: item.category.isNotEmpty
                                ? "${item.category} • ${item.originalUrl}"
                                : item.originalUrl,
                            badge: _selectedPlugin!.name,
                            badgeColor: const Color(0xFF8B5CF6),
                            icon: Icons.power_rounded,
                            thumbnailUrl: item.thumbnailUrl,
                            onTap: () {
                              final url = item.hasStream ? item.streamUrl! : item.originalUrl;
                              _returnSelection(url, item.title, thumbnailUrl: item.thumbnailUrl);
                            },
                          );
                        },
                      ),
          ),
        ],
      );
    }

    final plugins = pluginProv.installedPlugins.where((p) => p.isEnabled).toList();
    final filtered = plugins.where((p) {
      if (_searchQuery.isEmpty) return true;
      return p.name.toLowerCase().contains(_searchQuery) ||
          p.description.toLowerCase().contains(_searchQuery);
    }).toList();

    if (filtered.isEmpty) {
      return _buildEmptyState(
        icon: Icons.power_off_rounded,
        title: 'No Installed Plugins',
        subtitle: 'Install or enable plugins from the Plugin Catalog to stream content in Watch Party.',
      );
    }

    return ListView.separated(
      controller: scrollCtrl,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      itemCount: filtered.length,
      separatorBuilder: (context, index) => const SizedBox(height: 8),
      itemBuilder: (context, idx) {
        final plugin = filtered[idx];
        return InkWell(
          onTap: () => _openPlugin(plugin),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF141B2D),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: const LinearGradient(
                      colors: [Color(0xFF8B5CF6), Color(0xFF3B82F6)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: plugin.iconUrl.isNotEmpty
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.network(
                            plugin.iconUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) => const Icon(Icons.power_rounded, color: Colors.white, size: 22),
                          ),
                        )
                      : const Icon(Icons.power_rounded, color: Colors.white, size: 22),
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
                              plugin.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Active',
                              style: TextStyle(color: Color(0xFF34D399), fontSize: 9.5, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        plugin.description.isNotEmpty ? plugin.description : plugin.author,
                        style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF8B5CF6).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF8B5CF6).withValues(alpha: 0.3)),
                  ),
                  child: const Row(
                    children: [
                      Text(
                        'Browse',
                        style: TextStyle(
                          color: Color(0xFFA78BFA),
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(width: 3),
                      Icon(Icons.arrow_forward_ios_rounded, color: Color(0xFFA78BFA), size: 10),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ── REUSABLE MEDIA CARD ───────────────────────────────────────────────────
  Widget _buildMediaCard({
    required String title,
    required String subtitle,
    required String badge,
    required Color badgeColor,
    required IconData icon,
    String? thumbnailUrl,
    bool isLoading = false,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF141B2D),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Row(
          children: [
            // Thumbnail or Icon Box
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: const Color(0xFF1E293B),
              ),
              child: thumbnailUrl != null && thumbnailUrl.isNotEmpty
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        thumbnailUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => Icon(icon, color: badgeColor, size: 22),
                      ),
                    )
                  : Icon(icon, color: badgeColor, size: 22),
            ),
            const SizedBox(width: 12),

            // Text Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: badgeColor.withValues(alpha: 0.3)),
                        ),
                        child: Text(
                          badge,
                          style: TextStyle(
                            color: badgeColor,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),

            // Select Action Chip
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF8B5CF6).withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF8B5CF6).withValues(alpha: 0.4)),
              ),
              child: isLoading
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFFA78BFA),
                      ),
                    )
                  : const Text(
                      'Use',
                      style: TextStyle(
                        color: Color(0xFFA78BFA),
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 36, color: Colors.white30),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
