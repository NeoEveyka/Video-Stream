import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../models/plugin_model.dart';
import '../../providers/plugin_provider.dart';
import '../../providers/theme_provider.dart';
import '../../services/plugin_service.dart';
import '../../utils/constants.dart';
import '../../utils/back_to_top_helper.dart';
import 'hotpic/hotpic_explorer_screen.dart';
import 'hotpic/hotpic_album_detail_screen.dart';
import 'vegamovies/vegamovies_detail_screen.dart';
import '../../models/vegamovies_model.dart';
import 'gaiaflix/gaiaflix_detail_screen.dart';
import '../../models/gaiaflix_model.dart';
import 'framextv/framextv_detail_screen.dart';
import '../../models/framextv_model.dart';
import 'kamababa/kamababa_explorer_screen.dart';
import '../../models/kamababa_model.dart';
import '../../services/kamababa_service.dart';
import '../../models/desi49_model.dart';
import '../../services/desi49_service.dart';
import '../../models/mydesi_model.dart';
import '../../services/mydesi_service.dart';
import '../../models/pornhub_model.dart';
import '../../services/pornhub_service.dart';
import '../../models/xhamster_model.dart';
import '../../services/xhamster_service.dart';
import '../../models/pimpbunny_model.dart';
import '../../services/pimpbunny_service.dart';
import 'tikporn/tikporn_explorer_screen.dart';
import '../study/study_home_screen.dart';
import '../study/batch_detail_screen.dart';
import '../../models/study_models.dart';

class PluginCatalogScreen extends StatefulWidget {
  final PluginModel plugin;

  const PluginCatalogScreen({super.key, required this.plugin});

  @override
  State<PluginCatalogScreen> createState() => _PluginCatalogScreenState();
}

class _PluginCatalogScreenState extends State<PluginCatalogScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<PluginMediaItem> _items = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  int _currentPage = 1;
  String _selectedCategory = 'All';
  String _lastSearchQuery = '';

  @override
  void initState() {
    super.initState();
    if (widget.plugin.isTikPorn) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const TikPornExplorerScreen()),
          );
        }
      });
      return;
    }
    _fetchCatalog();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 300 &&
        !_isLoading &&
        !_isLoadingMore) {
      _loadMore();
    }
  }

  Future<void> _fetchCatalog({bool refresh = false}) async {
    if (refresh) {
      _currentPage = 1;
    }
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      List<PluginMediaItem> results;
      if (_lastSearchQuery.isNotEmpty) {
        results = await PluginService.instance.searchContent(
          widget.plugin,
          _lastSearchQuery,
          page: _currentPage,
        );
      } else {
        results = await PluginService.instance.fetchCatalog(
          widget.plugin,
          page: _currentPage,
          category: _selectedCategory,
        );
      }

      if (!mounted) return;
      setState(() {
        _items = results;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint("Error fetching catalog: $e");
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMore() async {
    if (!mounted) return;
    setState(() => _isLoadingMore = true);
    _currentPage++;

    try {
      List<PluginMediaItem> results;
      if (_lastSearchQuery.isNotEmpty) {
        results = await PluginService.instance.searchContent(
          widget.plugin,
          _lastSearchQuery,
          page: _currentPage,
        );
      } else {
        results = await PluginService.instance.fetchCatalog(
          widget.plugin,
          page: _currentPage,
          category: _selectedCategory,
        );
      }

      if (!mounted) return;
      setState(() {
        _items.addAll(results);
        _isLoadingMore = false;
      });
    } catch (e) {
      debugPrint("Error loading more items: $e");
      if (!mounted) return;
      setState(() => _isLoadingMore = false);
    }
  }

  void _handleSearch(String query) {
    _lastSearchQuery = query.trim();
    _currentPage = 1;
    _fetchCatalog();
  }

  void _showItemActionSheet(PluginMediaItem item) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.glassBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  if (item.thumbnailUrl.isNotEmpty)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: CachedNetworkImage(
                        imageUrl: item.thumbnailUrl,
                        width: 50,
                        height: 70,
                        fit: BoxFit.cover,
                        memCacheWidth: 160,
                        fadeInDuration: const Duration(milliseconds: 120),
                        placeholder: (_, _) => Container(
                          width: 50,
                          height: 70,
                          color: AppColors.surfaceLight,
                        ),
                        errorWidget: (_, _, _) => Container(
                          width: 50,
                          height: 70,
                          color: AppColors.surfaceLight,
                          child: const Icon(Icons.movie_rounded, color: Colors.white),
                        ),
                      ),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          "${widget.plugin.name} • ${item.category}",
                          style: TextStyle(color: AppColors.primaryLight, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Divider(color: AppColors.glassBorder),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 20),
                ),
                title: Text(
                  "Play Video Now",
                  style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  "Streams directly & tracks in Watch History",
                  style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  PluginService.instance.playMediaItem(context, item, plugin: widget.plugin);
                },
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.bookmark_add_rounded, color: AppColors.success, size: 20),
                ),
                title: Text(
                  "Save to My Library & Database",
                  style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  "Saves permanently in Cloudflare D1 database",
                  style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  PluginService.instance.saveMediaItemToDatabase(context, item, plugin: widget.plugin);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final prov = context.watch<PluginProvider>();

    // Watch live enabled status
    final currentPlugin = prov.installedPlugins.firstWhere(
      (p) => p.id == widget.plugin.id,
      orElse: () => widget.plugin,
    );

    // Read categories from plugin config if available
    final rawCats = widget.plugin.config['categories'] as List? ?? ['All'];
    final categories = rawCats.map((e) => e.toString()).toList();

    return AutoScrollBackScope(
      controller: _scrollController,
      child: Scaffold(
        backgroundColor: theme.backgroundColor,
        appBar: AppBar(
          backgroundColor: theme.cardBgColor,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded, size: 22),
            color: AppColors.textPrimary,
            tooltip: "Back",
            onPressed: () => BackToTopHelper.pop(context, controller: _scrollController),
          ),
          title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.plugin.name,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16.5,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              currentPlugin.isEnabled ? "🟢 Active Community Extension" : "⚪ Disabled Extension",
              style: TextStyle(
                color: currentPlugin.isEnabled ? AppColors.success : AppColors.textMuted,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        actions: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                currentPlugin.isEnabled ? "ON" : "OFF",
                style: TextStyle(
                  color: currentPlugin.isEnabled ? AppColors.success : AppColors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Switch(
                value: currentPlugin.isEnabled,
                activeThumbColor: AppColors.primaryLight,
                activeTrackColor: AppColors.primary.withValues(alpha: 0.5),
                inactiveThumbColor: Colors.grey.shade400,
                inactiveTrackColor: Colors.grey.shade800,
                onChanged: (val) {
                  HapticFeedback.mediumImpact();
                  prov.togglePlugin(currentPlugin.id, val);
                  if (val) {
                    _fetchCatalog(refresh: true);
                  }
                },
              ),
            ],
          ),
          if (widget.plugin.isHotPic)
            IconButton(
              icon: const Icon(Icons.local_fire_department_rounded, color: Color(0xFFFF1744)),
              tooltip: "Open HotPic Explorer",
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const HotPicExplorerScreen()),
                );
              },
            ),
          if (widget.plugin.isKamaBaba)
            IconButton(
              icon: const Icon(Icons.local_fire_department_rounded, color: Color(0xFFFF6D00)),
              tooltip: "Open KamaBaba Explorer",
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const KamaBabaExplorerScreen()),
                );
              },
            ),
          if (widget.plugin.isPWStudy)
            IconButton(
              icon: const Icon(Icons.school_rounded, color: Color(0xFF818CF8)),
              tooltip: "Open PW Study",
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const StudyHomeScreen()),
                );
              },
            ),
          IconButton(
            icon: const Icon(Icons.play_circle_outline_rounded),
            color: AppColors.primaryLight,
            tooltip: "Stream URL from ${widget.plugin.name}",
            onPressed: currentPlugin.isEnabled ? () => _showDirectUrlStreamDialog(context) : null,
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            color: AppColors.textSecondary,
            onPressed: currentPlugin.isEnabled ? () => _fetchCatalog(refresh: true) : null,
          ),
        ],
      ),
      body: !currentPlugin.isEnabled
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.power_settings_new_rounded,
                        size: 56,
                        color: Color(0xFFEF4444),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      "Extension is Turned OFF",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      "Turn ON this plugin to enable live streaming catalog, fast searching, and video playback.",
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                    ),
                    const SizedBox(height: 22),
                    ElevatedButton.icon(
                      onPressed: () {
                        HapticFeedback.mediumImpact();
                        prov.togglePlugin(currentPlugin.id, true);
                        _fetchCatalog(refresh: true);
                      },
                      icon: const Icon(Icons.bolt_rounded, size: 20),
                      label: const Text("Turn ON Extension Now"),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                        textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
          // ── Search Bar ──────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
            child: Container(
              height: 42,
              decoration: BoxDecoration(
                color: theme.cardBgColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                style: TextStyle(color: AppColors.textPrimary, fontSize: 13.5),
                onSubmitted: _handleSearch,
                decoration: InputDecoration(
                  hintText: "Search on ${widget.plugin.name}...",
                  hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 13),
                  prefixIcon: Icon(Icons.search_rounded, size: 20, color: AppColors.textMuted),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          color: AppColors.textMuted,
                          onPressed: () {
                            _searchController.clear();
                            _handleSearch('');
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ),

          // ── Categories Row ──────────────────────────────────────────────────
          if (categories.length > 1)
            Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: categories.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (context, i) {
                  final cat = categories[i];
                  final isSel = _selectedCategory == cat;
                  return ChoiceChip(
                    label: Text(cat),
                    selected: isSel,
                    onSelected: (_) {
                      setState(() {
                        _selectedCategory = cat;
                        _currentPage = 1;
                      });
                      _fetchCatalog();
                    },
                    selectedColor: AppColors.primary,
                    backgroundColor: theme.cardBgColor,
                    labelStyle: TextStyle(
                      color: isSel ? Colors.white : AppColors.textSecondary,
                      fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                      fontSize: 11.5,
                    ),
                    side: BorderSide(
                      color: isSel ? AppColors.primary : AppColors.glassBorder,
                    ),
                  );
                },
              ),
            ),

          // ── Media Catalog Grid ──────────────────────────────────────────────
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _items.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: CachedNetworkImage(
                                  imageUrl: widget.plugin.iconUrl,
                                  width: 44,
                                  height: 44,
                                  memCacheWidth: 128,
                                  fadeInDuration: const Duration(milliseconds: 120),
                                  errorWidget: (_, _, _) => Icon(
                                    Icons.language_rounded,
                                    size: 44,
                                    color: AppColors.textMuted.withValues(alpha: 0.4),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                "No media found on ${widget.plugin.name}",
                                style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                "Try searching or enter any page / video link to stream directly.",
                                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton.icon(
                                onPressed: () => _showDirectUrlStreamDialog(context),
                                icon: const Icon(Icons.play_circle_fill_rounded, size: 18),
                                label: const Text("Stream Page URL"),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () => _fetchCatalog(refresh: true),
                        child: GridView.builder(
                          controller: _scrollController,
                          cacheExtent: 700,
                          padding: const EdgeInsets.all(14),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: MediaQuery.sizeOf(context).width >= 1650
                                ? 6
                                : (MediaQuery.sizeOf(context).width >= 1250
                                    ? 5
                                    : (MediaQuery.sizeOf(context).width >= 850
                                        ? 4
                                        : (MediaQuery.sizeOf(context).width >= 600 ? 3 : 2))),
                            childAspectRatio: 0.67,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                          ),
                          itemCount: _items.length + (_isLoadingMore ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index == _items.length) {
                              return const Center(child: CircularProgressIndicator());
                            }
                            final item = _items[index];
                            return _buildMediaCard(context, item, theme);
                          },
                        ),
                      ),
          ),
        ],
      ),
    ),
  );
  }

  void _showDirectUrlStreamDialog(BuildContext context) {
    final urlCtrl = TextEditingController(text: widget.plugin.sourceUrl);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: AppColors.glassBorder),
        ),
        title: Row(
          children: [
            Icon(Icons.play_circle_fill_rounded, color: AppColors.primaryLight, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                "Stream from ${widget.plugin.name}",
                style: TextStyle(color: AppColors.textPrimary, fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Enter any direct video or page URL from this website to extract & play:",
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: urlCtrl,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                hintText: "https://...",
                hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                filled: true,
                fillColor: AppColors.surfaceLight,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: AppColors.glassBorder),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text("Cancel", style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton(
            onPressed: () async {
              final raw = urlCtrl.text.trim();
              if (raw.isNotEmpty) {
                Navigator.pop(ctx);
                final dummyItem = PluginMediaItem(
                  id: 'direct_${DateTime.now().millisecondsSinceEpoch}',
                  pluginId: widget.plugin.id,
                  title: "${widget.plugin.name} Stream",
                  originalUrl: raw,
                  thumbnailUrl: widget.plugin.iconUrl,
                  category: widget.plugin.cleanDisplayName,
                );
                await PluginService.instance.playMediaItem(
                  context,
                  dummyItem,
                  plugin: widget.plugin,
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text("Stream Now"),
          ),
        ],
      ),
    );
  }

  Widget _buildMediaCard(
    BuildContext context,
    PluginMediaItem item,
    ThemeProvider theme,
  ) {
    return GestureDetector(
      onTap: () {
        if (widget.plugin.isHotPic) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => HotPicAlbumDetailScreen(
                albumUrlOrId: item.originalUrl,
                initialTitle: item.title,
                initialCoverUrl: item.thumbnailUrl,
              ),
            ),
          );
        } else if (widget.plugin.isVegaMovies) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => VegaMovieDetailScreen(
                movie: VegaMovieItem(
                  id: item.id,
                  title: item.title,
                  url: item.originalUrl,
                  posterUrl: item.thumbnailUrl,
                  category: item.category,
                ),
              ),
            ),
          );
        } else if (widget.plugin.isGaiaFlix) {
          final rawId = int.tryParse(item.id.replaceFirst('gaia_', '')) ?? 0;
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => GaiaFlixDetailScreen(
                item: GaiaFlixItem(
                  id: rawId,
                  title: item.title,
                  posterPath: item.thumbnailUrl,
                  mediaType: item.category.toLowerCase().contains('series') ? 'tv' : 'movie',
                ),
              ),
            ),
          );
        } else if (widget.plugin.isFrameXTV) {
          final rawId = int.tryParse(item.id.replaceFirst('framextv_', '')) ?? 0;
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => FrameXTVDetailScreen(
                item: FrameXTVItem(
                  id: rawId,
                  title: item.title,
                  posterPath: item.thumbnailUrl,
                  mediaType: item.category.toLowerCase().contains('series') ? 'tv' : 'movie',
                ),
              ),
            ),
          );
        } else if (widget.plugin.isKamaBaba) {
          final kbVideo = KamaBabaVideoItem(
            id: item.id.replaceFirst('kb_', ''),
            title: item.title,
            url: item.originalUrl,
            posterUrl: item.thumbnailUrl,
            directStreamUrl: (item.streamUrl != null && item.streamUrl!.isNotEmpty) ? item.streamUrl! : '',
            categories: item.category.isNotEmpty ? [item.category] : const [],
          );
          KamaBabaService.instance.playVideo(
            context,
            video: kbVideo,
          );
        } else if (widget.plugin.isDesi49) {
          final d49Video = Desi49VideoItem(
            id: item.id.replaceFirst('desi49_', ''),
            title: item.title,
            url: item.originalUrl,
            posterUrl: item.thumbnailUrl,
            directStreamUrl: (item.streamUrl != null && item.streamUrl!.isNotEmpty) ? item.streamUrl! : '',
            categories: item.category.isNotEmpty ? [item.category] : const [],
          );
          Desi49Service.instance.playVideo(
            context,
            video: d49Video,
          );

        } else if (widget.plugin.isMydesi) {
          final myVideo = MydesiVideoItem(
            id: item.id.replaceFirst('mydesi_', ''),
            title: item.title,
            url: item.originalUrl,
            posterUrl: item.thumbnailUrl,
            directStreamUrl: (item.streamUrl != null && item.streamUrl!.isNotEmpty) ? item.streamUrl! : '',
            categories: item.category.isNotEmpty ? [item.category] : const [],
          );
          MydesiService.instance.playVideo(
            context,
            video: myVideo,
          );

        } else if (widget.plugin.isPornhub) {
          final phVideo = PornhubVideoItem(
            id: item.id.replaceFirst('pornhub_', '').replaceFirst('ph_', ''),
            title: item.title,
            url: item.originalUrl,
            posterUrl: item.thumbnailUrl,
            directStreamUrl: (item.streamUrl != null && item.streamUrl!.isNotEmpty) ? item.streamUrl! : '',
            duration: item.duration,
            categories: item.category.isNotEmpty ? [item.category] : const [],
          );
          PornhubService.instance.playVideo(
            context,
            video: phVideo,
          );
        } else if (widget.plugin.isXHamster) {
          final xhVideo = XHamsterVideoItem(
            id: item.id.replaceFirst('xhamster_', '').replaceFirst('xh_', ''),
            title: item.title,
            url: item.originalUrl,
            posterUrl: item.thumbnailUrl,
            directStreamUrl: (item.streamUrl != null && item.streamUrl!.isNotEmpty) ? item.streamUrl! : '',
            duration: item.duration,
            categories: item.category.isNotEmpty ? [item.category] : const [],
          );
          XHamsterService.instance.playVideo(
            context,
            video: xhVideo,
          );
        } else if (widget.plugin.isPimpbunny) {
          final pbVideo = PimpbunnyVideoItem(
            id: item.id.replaceFirst('pimpbunny_', '').replaceFirst('pb_', ''),
            title: item.title,
            url: item.originalUrl,
            posterUrl: item.thumbnailUrl,
            directStreamUrl: (item.streamUrl != null && item.streamUrl!.isNotEmpty) ? item.streamUrl! : '',
            duration: item.duration,
            categories: item.category.isNotEmpty ? [item.category] : const [],
          );
          PimpbunnyService.instance.playVideo(
            context,
            video: pbVideo,
          );
        } else if (widget.plugin.isPWStudy) {
          if (item.extra.containsKey('batch')) {
            final batch = StudyBatch.fromJson(Map<String, dynamic>.from(item.extra['batch']));
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => BatchDetailScreen(batch: batch),
              ),
            );
          } else {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const StudyHomeScreen(),
              ),
            );
          }
        } else {
          _showItemActionSheet(item);
        }
      },
      onLongPress: () => _showItemActionSheet(item),
      child: Container(
        decoration: BoxDecoration(
          color: theme.cardBgColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.glassBorder),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Poster Image
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (item.thumbnailUrl.isNotEmpty)
                    CachedNetworkImage(
                      imageUrl: item.thumbnailUrl,
                      fit: BoxFit.cover,
                      memCacheWidth: 360,
                      maxWidthDiskCache: 600,
                      fadeInDuration: const Duration(milliseconds: 140),
                      placeholder: (_, _) => Container(color: AppColors.surfaceLight),
                      errorWidget: (_, _, _) => Container(
                        color: AppColors.surfaceLight,
                        child: const Center(
                          child: Icon(Icons.movie_rounded, color: Colors.white, size: 36),
                        ),
                      ),
                    )
                  else
                    Container(
                      color: AppColors.surfaceLight,
                      child: const Center(
                        child: Icon(Icons.movie_rounded, color: Colors.white, size: 36),
                      ),
                    ),
                  // Gradient shadow at bottom of poster
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    height: 50,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.8),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Play button badge
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        gradient: AppColors.primaryGradient,
                        shape: BoxShape.circle,
                        boxShadow: AppColors.glowShadow,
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

            // Title & Info
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.description.isNotEmpty
                        ? item.description
                        : (item.category.isNotEmpty ? item.category : widget.plugin.name),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.primaryLight,
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
