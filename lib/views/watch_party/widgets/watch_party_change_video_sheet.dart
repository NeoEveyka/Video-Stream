import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../models/album_model.dart';
import '../../../models/link_model.dart';
import '../../../models/plugin_model.dart';
import '../../../providers/album_provider.dart';
import '../../../providers/link_provider.dart';
import '../../../providers/plugin_provider.dart';
import '../../../providers/watch_party_provider.dart';
import '../../../services/cloudflare_db_service.dart';
import '../../../services/plugin_service.dart';
import '../../../utils/constants.dart';

void showWatchPartyChangeVideoSheet(BuildContext context, WatchPartyProvider partyProvider) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => WatchPartyChangeVideoSheet(partyProvider: partyProvider),
  );
}

class WatchPartyChangeVideoSheet extends StatefulWidget {
  final WatchPartyProvider partyProvider;

  const WatchPartyChangeVideoSheet({super.key, required this.partyProvider});

  @override
  State<WatchPartyChangeVideoSheet> createState() => _WatchPartyChangeVideoSheetState();
}

class _WatchPartyChangeVideoSheetState extends State<WatchPartyChangeVideoSheet>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final CloudflareDbService _dbService = CloudflareDbService.instance;

  String _searchQuery = '';
  bool _isCustomLoading = false;

  // Album drill-down state
  AlbumModel? _selectedAlbum;
  List<LinkModel>? _albumLinks;
  bool _isLoadingAlbumLinks = false;

  // Plugin drill-down state
  PluginModel? _selectedPlugin;
  List<PluginMediaItem>? _pluginItems;
  bool _isLoadingPluginItems = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim().toLowerCase();
      });
    });
  }

  void _addToQueue(LinkModel link) {
    HapticFeedback.lightImpact();
    final targetUrl = (link.extractedMp4Url != null && link.extractedMp4Url!.isNotEmpty)
        ? link.extractedMp4Url!
        : link.originalUrl;
    widget.partyProvider.addToQueue(
      targetUrl,
      link.title.isNotEmpty ? link.title : 'Movie Stream',
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.playlist_add_check_rounded, color: Colors.cyanAccent, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Added "${link.title}" to Party Queue 📑',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF1E293B),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    _urlController.dispose();
    _titleController.dispose();
    super.dispose();
  }

  void _selectAndPlayVideo(LinkModel link) {
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop();

    final targetUrl = (link.extractedMp4Url != null && link.extractedMp4Url!.isNotEmpty)
        ? link.extractedMp4Url!
        : link.originalUrl;

    widget.partyProvider.changeVideo(
      targetUrl,
      customTitle: link.title.isNotEmpty ? link.title : 'Movie Stream',
    );

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.play_circle_fill_rounded, color: Colors.greenAccent, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Playing "${link.title}" for all members 🎬',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF1E293B),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _onAlbumSelected(AlbumModel album, AlbumProvider albumProvider) async {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedAlbum = album;
      _isLoadingAlbumLinks = true;
      _albumLinks = albumProvider.getCachedLinks(album.id);
    });

    try {
      final links = await _dbService.getLinksForAlbum(album);
      if (mounted && _selectedAlbum?.id == album.id) {
        albumProvider.cacheAlbumLinks(album.id, links);
        setState(() {
          _albumLinks = links;
          _isLoadingAlbumLinks = false;
        });
      }
    } catch (e) {
      if (mounted && _selectedAlbum?.id == album.id) {
        setState(() {
          _isLoadingAlbumLinks = false;
        });
      }
    }
  }

  // ── PLUGIN DRILL-DOWN & ACTIONS ──────────────────────────────────────────────
  Future<void> _openPlugin(PluginModel plugin) async {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedPlugin = plugin;
      _isLoadingPluginItems = true;
      _pluginItems = null;
    });

    try {
      final items = await PluginService.instance.fetchCatalog(plugin, page: 1);
      if (mounted && _selectedPlugin?.id == plugin.id) {
        setState(() {
          _pluginItems = items;
          _isLoadingPluginItems = false;
        });
      }
    } catch (e) {
      debugPrint("Plugin fetch error in change video sheet: $e");
      if (mounted && _selectedPlugin?.id == plugin.id) {
        setState(() {
          _pluginItems = [];
          _isLoadingPluginItems = false;
        });
      }
    }
  }

  void _selectAndPlayPluginItem(PluginMediaItem item) {
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop();

    final targetUrl = item.hasStream ? item.streamUrl! : item.originalUrl;

    widget.partyProvider.changeVideo(
      targetUrl,
      customTitle: item.title.isNotEmpty ? item.title : 'Movie Stream',
    );

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.play_circle_fill_rounded, color: Colors.greenAccent, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Playing "${item.title}" for all members 🎬',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF1E293B),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _addPluginItemToQueue(PluginMediaItem item) {
    HapticFeedback.lightImpact();
    final targetUrl = item.hasStream ? item.streamUrl! : item.originalUrl;
    widget.partyProvider.addToQueue(
      targetUrl,
      item.title.isNotEmpty ? item.title : 'Movie Stream',
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.playlist_add_check_rounded, color: Colors.cyanAccent, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Added "${item.title}" to Party Queue 📑',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF1E293B),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _playCustomUrl() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please enter or paste a valid video URL"),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isCustomLoading = true);
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop();

    final title = _titleController.text.trim();
    await widget.partyProvider.changeVideo(
      url,
      customTitle: title.isNotEmpty ? title : 'Custom Stream',
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Playing "${title.isNotEmpty ? title : url}" in room 🎬'),
          backgroundColor: const Color(0xFF1E293B),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data != null && data.text != null && data.text!.isNotEmpty) {
      _urlController.text = data.text!;
      HapticFeedback.selectionClick();
    }
  }

  List<LinkModel> _filterLinks(List<LinkModel> links) {
    if (_searchQuery.isEmpty) return links;
    return links.where((link) {
      final matchesTitle = link.title.toLowerCase().contains(_searchQuery);
      final matchesCategory = link.category.toLowerCase().contains(_searchQuery);
      return matchesTitle || matchesCategory;
    }).toList();
  }

  List<AlbumModel> _filterAlbums(List<AlbumModel> albums) {
    if (_searchQuery.isEmpty) return albums;
    return albums.where((album) {
      final matchesTitle = album.title.toLowerCase().contains(_searchQuery);
      final matchesDesc = album.description.toLowerCase().contains(_searchQuery);
      return matchesTitle || matchesDesc;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final linkProvider = context.watch<LinkProvider>();
    final albumProvider = context.watch<AlbumProvider>();
    final pluginProvider = context.watch<PluginProvider>();
    final sheetHeight = MediaQuery.of(context).size.height * 0.85;

    return Container(
      height: sheetHeight,
      decoration: const BoxDecoration(
        color: Color(0xFF0B101E),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black54,
            blurRadius: 20,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Top Drag Handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 14, 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.video_collection_rounded, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Change Room Video 🎬',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Pick from Public, Saved, Album, Plugins, or Paste URL',
                        style: TextStyle(
                          color: Colors.white60,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 22),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),

          // Live Search Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Container(
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFF141D2F),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: TextField(
                controller: _searchController,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Search movies, streams, albums...',
                  hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                  prefixIcon: const Icon(Icons.search_rounded, color: Colors.white54, size: 18),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, color: Colors.white54, size: 16),
                          onPressed: () => _searchController.clear(),
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 9),
                ),
              ),
            ),
          ),

          const SizedBox(height: 6),

          // Systematic Tabs: Public, Saved, Album, Custom, Queue
          Container(
            height: 38,
            margin: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: const Color(0xFF141D2F),
              borderRadius: BorderRadius.circular(12),
            ),
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              indicatorSize: TabBarIndicatorSize.tab,
              indicator: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(10),
              ),
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white60,
              labelStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
              unselectedLabelStyle: const TextStyle(fontSize: 11),
              dividerColor: Colors.transparent,
              tabs: [
                const Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.public_rounded, size: 13),
                      SizedBox(width: 4),
                      Text("Public"),
                    ],
                  ),
                ),
                const Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.bookmark_rounded, size: 13),
                      SizedBox(width: 4),
                      Text("Saved"),
                    ],
                  ),
                ),
                const Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.folder_special_rounded, size: 13),
                      SizedBox(width: 4),
                      Text("Album"),
                    ],
                  ),
                ),
                const Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.power_rounded, size: 13),
                      SizedBox(width: 4),
                      Text("Plugins"),
                    ],
                  ),
                ),
                const Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.link_rounded, size: 13),
                      SizedBox(width: 4),
                      Text("Custom"),
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.queue_music_rounded, size: 13),
                      const SizedBox(width: 4),
                      const Text("Queue"),
                      if (widget.partyProvider.videoQueue.isNotEmpty) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: Colors.redAccent,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            "${widget.partyProvider.videoQueue.length}",
                            style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),

          // Tab Content Views
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // 1. Public Links List
                _buildLinksList(
                  links: _filterLinks(linkProvider.publicLinks),
                  emptyMessage: "No public video streams found",
                  emptyIcon: Icons.public_off_rounded,
                ),

                // 2. Saved ONLY Links List (Strictly what user saved)
                _buildLinksList(
                  links: _filterLinks(linkProvider.savedLinks),
                  emptyMessage: "You have not saved any videos yet",
                  emptyIcon: Icons.bookmark_border_rounded,
                ),

                // 3. Album View (Browse Albums & Pick Album Videos)
                _buildAlbumTab(albumProvider),

                // 4. Installed Plugins Tab
                _buildPluginsTab(pluginProvider),

                // 5. Custom Paste Link Tab
                _buildCustomLinkTab(),

                // 6. Up Next Queue Tab
                _buildQueueTab(widget.partyProvider),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlbumTab(AlbumProvider albumProvider) {
    if (_selectedAlbum != null) {
      // Viewing videos inside the selected album
      final videos = _filterLinks(_albumLinks ?? []);

      return Column(
        children: [
          // Sub-header to go back
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            decoration: BoxDecoration(
              color: const Color(0xFF141D2F),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(
              children: [
                InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _selectedAlbum = null;
                      _albumLinks = null;
                    });
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.arrow_back_rounded, color: Colors.white, size: 14),
                        SizedBox(width: 4),
                        Text("Albums", style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _selectedAlbum!.title.isNotEmpty ? _selectedAlbum!.title : "Album Videos",
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),

          // Video list or loader
          Expanded(
            child: _isLoadingAlbumLinks
                ? const Center(
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                : _buildLinksList(
                    links: videos,
                    emptyMessage: "No video items found in this album",
                    emptyIcon: Icons.video_library_outlined,
                  ),
          ),
        ],
      );
    }

    // List of All Accessible/User Albums
    final albums = _filterAlbums(albumProvider.accessibleAlbums);

    if (albums.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.folder_off_rounded, color: Colors.white24, size: 48),
              SizedBox(height: 12),
              Text(
                "No albums created or found",
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
      itemCount: albums.length,
      itemBuilder: (context, index) {
        final album = albums[index];
        return _buildAlbumCard(album, albumProvider);
      },
    );
  }

  Widget _buildAlbumCard(AlbumModel album, AlbumProvider albumProvider) {
    final hasCover = album.coverUrl.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF141D2F),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _onAlbumSelected(album, albumProvider),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              // Album Cover Thumbnail
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 70,
                  height: 56,
                  child: hasCover
                      ? Image.network(
                          album.coverUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => _buildAlbumPlaceholder(),
                        )
                      : _buildAlbumPlaceholder(),
                ),
              ),
              const SizedBox(width: 12),

              // Album Title & Video Count
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      album.title.isNotEmpty ? album.title : 'Untitled Album',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            "🎬 ${album.videoCount} Videos",
                            style: TextStyle(
                              color: AppColors.primaryLight,
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (album.userName.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              "By ${album.userName}",
                              style: const TextStyle(color: Colors.white38, fontSize: 9.5),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 8),

              // Open Folder Icon
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white70, size: 14),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAlbumPlaceholder() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF1E293B),
            AppColors.primary.withValues(alpha: 0.35),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: const Icon(Icons.folder_special_rounded, color: Colors.white24, size: 26),
    );
  }

  Widget _buildLinksList({
    required List<LinkModel> links,
    required String emptyMessage,
    required IconData emptyIcon,
  }) {
    if (links.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(emptyIcon, color: Colors.white24, size: 48),
              const SizedBox(height: 12),
              Text(
                emptyMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white60, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
      itemCount: links.length,
      itemBuilder: (context, index) {
        final link = links[index];
        return _buildVideoCard(link);
      },
    );
  }

  Widget _buildVideoCard(LinkModel link) {
    final hasThumb = link.thumbnailUrl.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF141D2F),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _selectAndPlayVideo(link),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Thumbnail Image / Placeholder
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 90,
                  height: 56,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (hasThumb)
                        Image.network(
                          link.thumbnailUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => _buildThumbPlaceholder(),
                        )
                      else
                        _buildThumbPlaceholder(),

                      // Center Mini Play Icon
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                      ),

                      // Duration Badge (if available)
                      if (link.duration != null && link.duration!.isNotEmpty)
                        Positioned(
                          bottom: 3,
                          right: 3,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.75),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              link.duration!,
                              style: const TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 12),

              // Title & Category
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      link.title.isNotEmpty ? link.title : 'Untitled Video',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            link.category.isNotEmpty ? link.category : 'Stream',
                            style: TextStyle(
                              color: AppColors.primaryLight,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (link.userName.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              "By ${link.userName}",
                              style: const TextStyle(color: Colors.white38, fontSize: 9.5),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 8),

              // Add to Queue Icon Button
              IconButton(
                icon: const Icon(Icons.playlist_add_rounded, color: Colors.cyanAccent, size: 20),
                tooltip: "Add to Queue",
                onPressed: () => _addToQueue(link),
              ),

              // Direct "Play in Party" Button
              InkWell(
                onTap: () => _selectAndPlayVideo(link),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.35),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.bolt_rounded, color: Colors.white, size: 14),
                      SizedBox(width: 2),
                      Text(
                        "Play",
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildThumbPlaceholder() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF1E293B),
            AppColors.primary.withValues(alpha: 0.3),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: const Icon(Icons.movie_rounded, color: Colors.white24, size: 24),
    );
  }

  Widget _buildPluginsTab(PluginProvider pluginProvider) {
    if (_selectedPlugin != null) {
      // Viewing items inside the selected plugin
      final items = _pluginItems ?? [];

      return Column(
        children: [
          // Sub-header to go back
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            decoration: BoxDecoration(
              color: const Color(0xFF141D2F),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(
              children: [
                InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _selectedPlugin = null;
                      _pluginItems = null;
                    });
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.arrow_back_rounded, color: Colors.white, size: 14),
                        SizedBox(width: 4),
                        Text("Plugins", style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _selectedPlugin!.name,
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),

          // Stream items or loader
          Expanded(
            child: _isLoadingPluginItems
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF8B5CF6), strokeWidth: 2),
                  )
                : items.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.power_off_rounded, color: Colors.white24, size: 48),
                              SizedBox(height: 12),
                              Text(
                                "No streams available from this plugin",
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.white60, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final item = items[index];
                          return _buildPluginItemCard(item);
                        },
                      ),
          ),
        ],
      );
    }

    final installed = pluginProvider.installedPlugins.where((p) => p.isEnabled).toList();
    final plugins = installed.where((p) {
      if (_searchQuery.isEmpty) return true;
      return p.name.toLowerCase().contains(_searchQuery) ||
          p.description.toLowerCase().contains(_searchQuery);
    }).toList();

    if (plugins.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.power_off_rounded, color: Colors.white24, size: 48),
              SizedBox(height: 12),
              Text(
                "No installed plugins found",
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60, fontSize: 13, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 4),
              Text(
                "Install or activate plugins from the Plugin Catalog to stream them in Party.",
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white38, fontSize: 11),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
      itemCount: plugins.length,
      itemBuilder: (context, index) {
        final plugin = plugins[index];
        return _buildPluginCard(plugin);
      },
    );
  }

  Widget _buildPluginCard(PluginModel plugin) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF141D2F),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openPlugin(plugin),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              // Plugin icon
              Container(
                width: 50,
                height: 50,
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
                          errorBuilder: (ctx, err, stack) => const Icon(Icons.power_rounded, color: Colors.white, size: 22),
                        ),
                      )
                    : const Icon(Icons.power_rounded, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),

              // Plugin Title & Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            plugin.name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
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
                      style: const TextStyle(color: Colors.white54, fontSize: 11),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 8),

              // Browse Button
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF8B5CF6).withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF8B5CF6).withValues(alpha: 0.3)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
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
      ),
    );
  }

  Widget _buildPluginItemCard(PluginMediaItem item) {
    final hasThumb = item.thumbnailUrl.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF141D2F),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _selectAndPlayPluginItem(item),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Thumbnail
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 90,
                  height: 56,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (hasThumb)
                        Image.network(
                          item.thumbnailUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => _buildThumbPlaceholder(),
                        )
                      else
                        _buildThumbPlaceholder(),

                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 12),

              // Title & Category
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.title.isNotEmpty ? item.title : 'Untitled Stream',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF8B5CF6).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            _selectedPlugin?.name ?? 'Plugin',
                            style: const TextStyle(
                              color: Color(0xFFA78BFA),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (item.category.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              item.category,
                              style: const TextStyle(color: Colors.white38, fontSize: 9.5),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 8),

              // Add to Queue Icon Button
              IconButton(
                icon: const Icon(Icons.playlist_add_rounded, color: Colors.cyanAccent, size: 20),
                tooltip: "Add to Queue",
                onPressed: () => _addPluginItemToQueue(item),
              ),

              // Direct "Play in Party" Button
              InkWell(
                onTap: () => _selectAndPlayPluginItem(item),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF8B5CF6), Color(0xFF3B82F6)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF8B5CF6).withValues(alpha: 0.35),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.play_arrow_rounded, color: Colors.white, size: 14),
                      SizedBox(width: 2),
                      Text(
                        'Play',
                        style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCustomLinkTab() {
    return SingleChildScrollView(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Paste Any Stream / Video Link",
            style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            "Supports YouTube, HLS (.m3u8), MP4 direct streams & web URLs",
            style: TextStyle(color: Colors.white54, fontSize: 11),
          ),
          const SizedBox(height: 14),

          // URL Input
          TextField(
            controller: _urlController,
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: InputDecoration(
              labelText: 'Video URL / Stream Link',
              labelStyle: const TextStyle(color: Colors.white60, fontSize: 12),
              hintText: 'https://...',
              hintStyle: const TextStyle(color: Colors.white24, fontSize: 12),
              prefixIcon: Icon(Icons.link_rounded, color: AppColors.primaryLight, size: 20),
              suffixIcon: IconButton(
                icon: const Icon(Icons.content_paste_rounded, color: Colors.white70, size: 18),
                tooltip: 'Paste from Clipboard',
                onPressed: _pasteFromClipboard,
              ),
              filled: true,
              fillColor: const Color(0xFF141D2F),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Colors.white12),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Colors.white12),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: AppColors.primaryLight),
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Custom Title Input
          TextField(
            controller: _titleController,
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: InputDecoration(
              labelText: 'Video Title (Optional)',
              labelStyle: const TextStyle(color: Colors.white60, fontSize: 12),
              hintText: 'e.g. Spider-Man Movie or Episode 1',
              hintStyle: const TextStyle(color: Colors.white24, fontSize: 12),
              prefixIcon: Icon(Icons.title_rounded, color: AppColors.primaryLight, size: 20),
              filled: true,
              fillColor: const Color(0xFF141D2F),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Colors.white12),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Colors.white12),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: AppColors.primaryLight),
              ),
            ),
          ),

          const SizedBox(height: 20),

          // Action Buttons: Play Now & Add to Queue
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    onPressed: _isCustomLoading ? null : _playCustomUrl,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      elevation: 4,
                    ),
                    child: _isCustomLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.bolt_rounded, color: Colors.white, size: 18),
                              SizedBox(width: 6),
                              Text(
                                'Play Now',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: () {
                    final url = _urlController.text.trim();
                    if (url.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text("Please enter a valid URL first")),
                      );
                      return;
                    }
                    final title = _titleController.text.trim();
                    widget.partyProvider.addToQueue(url, title.isNotEmpty ? title : 'Custom Stream');
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("Added stream to Party Queue 📑"),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  icon: const Icon(Icons.playlist_add_rounded, color: Colors.cyanAccent, size: 20),
                  label: const Text("+ Queue", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.white24),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQueueTab(WatchPartyProvider partyProvider) {
    final queue = partyProvider.videoQueue;

    if (queue.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.queue_play_next_rounded, color: Colors.white24, size: 48),
              SizedBox(height: 12),
              Text(
                "Queue is empty",
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 6),
              Text(
                "Use the '+ Queue' button on any video to line up streams to watch next!",
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Up Next (${queue.length})",
                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
              ),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: () {
                      partyProvider.playNextInQueue();
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.skip_next_rounded, color: Colors.greenAccent, size: 18),
                    label: const Text("Play Next", style: TextStyle(color: Colors.greenAccent, fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                  TextButton.icon(
                    onPressed: () => partyProvider.clearQueue(),
                    icon: const Icon(Icons.delete_sweep_rounded, color: Colors.redAccent, size: 18),
                    label: const Text("Clear", style: TextStyle(color: Colors.redAccent, fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            itemCount: queue.length,
            itemBuilder: (context, index) {
              final item = queue[index];
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF141D2F),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white10),
                ),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppColors.primary.withValues(alpha: 0.2),
                    child: Text(
                      "${index + 1}",
                      style: TextStyle(color: AppColors.primaryLight, fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                  title: Text(
                    item['title'] ?? 'Queued Video',
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    item['url'] ?? '',
                    style: const TextStyle(color: Colors.white38, fontSize: 10),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.play_circle_fill_rounded, color: Colors.greenAccent, size: 22),
                        tooltip: "Play this now",
                        onPressed: () {
                          partyProvider.changeVideo(item['url'] ?? '', customTitle: item['title'] ?? '');
                          partyProvider.removeFromQueue(index);
                          Navigator.of(context).pop();
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 18),
                        tooltip: "Remove from queue",
                        onPressed: () => partyProvider.removeFromQueue(index),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
