import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import '../../models/channel_model.dart';
import '../../models/link_model.dart';
import '../../models/album_model.dart';
import '../../providers/link_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/album_provider.dart';
import '../../providers/favourite_channels_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/direct_chat_provider.dart';
import '../../providers/hd_movies_provider.dart';
import '../../services/cloudflare_db_service.dart';
import '../../services/playback_settings_service.dart';
import '../../services/watch_history_service.dart';
import '../../utils/constants.dart';
import '../../utils/content_filter_util.dart';
import '../../utils/responsive_util.dart';
import '../../utils/app_router.dart';
import '../../widgets/animated_pressable.dart';
import '../../widgets/link_card.dart';
import '../../widgets/album_card.dart';
import '../../widgets/edit_link_dialog.dart';
import '../../widgets/skeleton_loader.dart';
import '../../widgets/sliver_masonry_grid.dart';
import '../../widgets/fast_network_image.dart';
import '../../widgets/in_app_notification.dart';
import '../../widgets/cnevoz_brand_header.dart';
import '../../services/app_update_service.dart';
import '../../widgets/app_update_dialog.dart';
import '../live_tv/live_tv_player_screen.dart';
import '../live_tv/live_tv_screen.dart';
import '../albums/albums_screen.dart';
import '../profile/sub_screens/extracted_links_screen.dart';
import '../player/video_player_screen.dart';
import '../watch_party/watch_party_lobby_screen.dart';
import '../chat/direct_chat_list_screen.dart';
import '../notifications/notifications_screen.dart';
import '../../services/in_app_notification_store.dart';
import '../hd_movies/hd_movies_screen.dart';
import '../hd_movies/widgets/hd_episode_quality_sheet.dart';
import '../../models/hd_media_model.dart';
import '../../providers/plugin_provider.dart';
import '../../services/hd_movies_service.dart';
import '../study/study_home_screen.dart';
import '../plugins/plugins_screen.dart';
import '../plugins/hotpic/hotpic_explorer_screen.dart';
import '../plugins/kamababa/kamababa_explorer_screen.dart';
import '../plugins/pimpbunny/pimpbunny_explorer_screen.dart';
import '../plugins/vegamovies/vegamovies_explorer_screen.dart';
import '../plugins/vegamovies/vegamovies_detail_screen.dart';
import '../../services/vegamovies_service.dart';
import '../../models/vegamovies_model.dart';
import '../plugins/gaiaflix/gaiaflix_explorer_screen.dart';
import '../plugins/gaiaflix/gaiaflix_detail_screen.dart';
import '../plugins/framextv/framextv_explorer_screen.dart';
import '../../services/gaiaflix_service.dart';
import '../../models/gaiaflix_model.dart';
import '../../models/plugin_model.dart';
import '../../services/plugin_service.dart';
import '../../widgets/plugin_feed_card.dart';
import '../../widgets/home_installed_plugins_section.dart';
import 'widgets/home_plugin_search_view.dart';
import 'history_screen.dart';

class HomeFeedScreen extends StatefulWidget {
  final void Function(int)? onSelectTab;
  const HomeFeedScreen({super.key, this.onSelectTab});

  /// Global key to access HomeFeedScreenState from bottom navigation or any other screen
  static final GlobalKey<HomeFeedScreenState> globalKey = GlobalKey<HomeFeedScreenState>();

  /// Scroll Home feed smoothly to the top
  static void scrollToTop() {
    globalKey.currentState?.scrollToTop();
  }

  /// Checks whether Home feed is currently scrolled down past threshold
  static bool isCurrentScrolledDown() {
    return globalKey.currentState?.isScrolledDown ?? false;
  }

  @override
  State<HomeFeedScreen> createState() => HomeFeedScreenState();
}

class HomeFeedScreenState extends State<HomeFeedScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ScrollController _searchScrollController = ScrollController();
  final ValueNotifier<bool> _headerVisibleNotifier = ValueNotifier<bool>(true);
  final ValueNotifier<int> _historyRefreshTick = ValueNotifier<int>(0);
  double _lastScrollOffset = 0;
  Timer? _scrollStopTimer;

  ScrollController get scrollController => _scrollController;
  bool get isScrolledDown {
    if (_isSearching && _searchScrollController.hasClients) {
      return _searchScrollController.offset > 25.0;
    }
    return _scrollController.hasClients && _scrollController.offset > 25.0;
  }

  /// Smoothly scrolls the Home feed to the top and ensures header & bottom navigation are visible
  void scrollToTop() {
    final activeCtrl = (_isSearching && _searchScrollController.hasClients)
        ? _searchScrollController
        : _scrollController;
    if (activeCtrl.hasClients) {
      scrollBarVisible.value = true;
      _headerVisibleNotifier.value = true;
      if (activeCtrl.offset > 2400) {
        activeCtrl.jumpTo(1000);
      }
      activeCtrl.animateTo(
        0.0,
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
      );
    }
  }

  // ── Public Feed Pinning ──────────────────────────────────────────────
  final CloudflareDbService _dbService = CloudflareDbService.instance;
  List<String> _pinnedFeedIds = [];
  StreamSubscription<List<String>>? _pinnedSub;
  HdMoviesProvider? _hdMoviesProv;
  int _lastSyncedHdCatalogLen = -1;

  // ── Multi-Plugin Mixed Feed & Category Sub-Header State ─────────────
  String _selectedFeedFilter = 'all'; // 'all', 'public_posts', or plugin.id
  bool _isCompactFeedGrid = false;
  final Map<String, List<PluginMediaItem>> _pluginFeedItems = {};
  bool _isLoadingPlugins = true;
  bool _initialDataLoaded = false;
  final Set<String> _loadedPluginIds = {};
  final bool _feedShuffled = false;
  final int _shuffleSeed = 0;

  // ── Lazy Loading & Infinite Pagination ──────────────────────────────
  static const int _initialBatchSize = 14;
  static const int _batchIncrement = 12;
  int _displayedCount = _initialBatchSize;
  bool _isLoadingMore = false;
  int _totalFeedItemsAvailable = 0;
  int _masonryCacheGeneration = 0;

  String? _lastTrackedCategory;
  String? _lastTrackedFilter;
  String? _lastTrackedSearch;

  // ── Feed & Filter Memoization Cache ────────────────────────────────────
  // Avoids recomputing expensive filtering, sorting, and plugin interleaving
  // on every rebuild when underlying inputs haven't changed.
  List<LinkModel> _cachedFilteredLinks = const [];
  List<AlbumModel> _cachedFilteredAlbums = const [];
  List<_FeedEntry>? _cachedFeedEntries;
  int _cacheSearchVersion = -1;
  int _cacheCategoryVersion = -1;
  int _cacheFilterVersion = -1;
  int _cachePinnedVersion = -1;
  int _pinnedSeq = 0;
  int _cacheAuthUidVersion = -1;
  int _cacheLinksVersion = -1;
  int _cacheAlbumsVersion = -1;
  int _cacheAdultFilterVersion = -1;
  int _cachePluginVersion = -1;
  int _pluginDataSeq = 0;

  void _bumpCacheVersion() {
    _pluginDataSeq++;
    _cachedFeedEntries = null;
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    // Subscribe to pinned public feed IDs from database
    _pinnedSub = _dbService.getPinnedPublicFeedItemIdsStream().listen((ids) {
      if (mounted) {
        setState(() {
          _pinnedFeedIds = ids;
          _pinnedSeq++;
          _masonryCacheGeneration++;
          _bumpCacheVersion();
        });
      }
    });
    // Sync HdMoviesProvider updates via listener instead of mutating state inside build()
    _hdMoviesProv = context.read<HdMoviesProvider>();
    _hdMoviesProv?.addListener(_onHdMoviesCatalogChanged);
    _syncHdMoviesFromProvider(notify: false);

    // Pre-load HD movies so trending is ready immediately & fetch active plugins
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final hdProv = _hdMoviesProv;
      if (hdProv != null && hdProv.catalog.isEmpty) {
        hdProv.loadCatalog();
      }
      _loadEnabledPluginsFeed();
      _checkAutoUpdateOnStartup();
    });
  }

  void _onHdMoviesCatalogChanged() {
    if (!mounted) return;
    _syncHdMoviesFromProvider(notify: true);
  }

  void _syncHdMoviesFromProvider({required bool notify}) {
    final catalog = _hdMoviesProv?.catalog ?? const [];
    if (catalog.isEmpty) return;
    if (_lastSyncedHdCatalogLen == catalog.length &&
        (_pluginFeedItems['in.stream.hdhub4u']?.isNotEmpty ?? false)) {
      return;
    }
    _lastSyncedHdCatalogLen = catalog.length;
    _pluginFeedItems['in.stream.hdhub4u'] = catalog
        .map(
          (m) => PluginMediaItem(
            id: 'hd_${m.id}',
            pluginId: 'in.stream.hdhub4u',
            title: m.cleanTitle.isNotEmpty ? m.cleanTitle : m.title,
            originalUrl: m.postUrl,
            thumbnailUrl: m.posterUrl,
            description: "${m.category} • ${m.year} • ${m.rating} ★",
            category: m.category,
            extra: {'hdMediaItem': m.toJson()},
          ),
        )
        .toList();
    _loadedPluginIds.add('in.stream.hdhub4u');
    _bumpCacheVersion();
    if (notify && mounted) {
      setState(() {});
    }
  }

  Future<void> _checkAutoUpdateOnStartup() async {
    try {
      await Future.delayed(const Duration(milliseconds: 2000));
      if (!mounted) return;
      final update = await AppUpdateService.instance.checkForUpdate();
      if (update != null && mounted) {
        showAppUpdateDialog(context, update: update, isMandatory: update.isMandatory);
      }
    } catch (e) {
      debugPrint("Startup update check error: $e");
    }
  }

  Future<void> _loadLocalHistory() async {
    try {
      await WatchHistoryService.loadDeduped(includeTemp: true);
      if (mounted) {
        _historyRefreshTick.value++;
      }
    } catch (e) {
      debugPrint("HomeFeedScreen _loadLocalHistory note: $e");
    }
  }

  /// Fetches media catalog from all currently enabled plugins in parallel
  Future<void> _loadEnabledPluginsFeed({bool force = false}) async {
    if (!mounted) return;
    final pluginProv = context.read<PluginProvider>();
    final bool hide18PlusInPublicFeed =
        PlaybackSettingsService.filterPublicFeed18Plus ||
        PlaybackSettingsService.hideAllApp18Plus ||
        PlaybackSettingsService.hidePlugins18Plus;
    final active = pluginProv.activePlugins
        .where((p) =>
            !p.isDailyMotion &&
            !p.isArchiveOrg &&
            (!hide18PlusInPublicFeed || !p.is18Plus))
        .toList();
    if (active.isEmpty) return;

    // Seed HDHub4u movies immediately from HdMoviesProvider if ready
    final hdProv = context.read<HdMoviesProvider>();
    if (hdProv.catalog.isNotEmpty &&
        (_pluginFeedItems['in.stream.hdhub4u'] == null || force)) {
      final hdList = hdProv.catalog
          .map(
            (m) => PluginMediaItem(
              id: 'hd_${m.id}',
              pluginId: 'in.stream.hdhub4u',
              title: m.cleanTitle.isNotEmpty ? m.cleanTitle : m.title,
              originalUrl: m.postUrl,
              thumbnailUrl: m.posterUrl,
              description: "${m.category} • ${m.year} • ${m.rating} ★",
              category: m.category,
              extra: {'hdMediaItem': m.toJson()},
            ),
          )
          .toList();
      _pluginFeedItems['in.stream.hdhub4u'] = hdList;
      _loadedPluginIds.add('in.stream.hdhub4u');
    }

    // Seed FrameXTV trending movies & series immediately if ready
    if (_pluginFeedItems['in.stream.framextv'] == null || force) {
      try {
        final fxTrending = await FrameXTVService.instance.fetchTrending(page: 1);
        if (fxTrending.isNotEmpty) {
          final fxList = fxTrending
              .map(
                (it) => PluginMediaItem(
                  id: 'framextv_${it.id}',
                  pluginId: 'in.stream.framextv',
                  title: it.title,
                  originalUrl: it.embedUrl,
                  streamUrl: it.embedUrl,
                  thumbnailUrl: it.posterUrl.isNotEmpty ? it.posterUrl : it.backdropUrl,
                  description: "${it.isTv ? 'TV Series' : 'Movie'} • ${it.ratingFormatted} ★ • ${it.year}",
                  category: it.isTv ? 'TV Series' : 'Movies',
                  extra: {'frameXTVItem': it.toJson()},
                ),
              )
              .toList();
          _pluginFeedItems['in.stream.framextv'] = fxList;
          _loadedPluginIds.add('in.stream.framextv');
        }
      } catch (e) {
        debugPrint("FrameXTV home feed pre-seed note: $e");
      }
    }

    final pluginsToFetch = active
        .where(
          (p) =>
              force ||
              !_loadedPluginIds.contains(p.id) ||
              (_pluginFeedItems[p.id]?.isEmpty ?? true),
        )
        .toList();

    if (pluginsToFetch.isEmpty) {
      if (mounted) {
        setState(() {
          _isLoadingPlugins = false;
          _initialDataLoaded = true;
        });
      }
      return;
    }

    if (mounted) setState(() => _isLoadingPlugins = true);

    await Future.wait(
      pluginsToFetch.map((plugin) async {
        try {
          final items = await PluginService.instance
              .fetchCatalog(plugin, page: 1)
              .timeout(const Duration(seconds: 8));
          if (items.isNotEmpty) {
            _pluginFeedItems[plugin.id] = items;
            _loadedPluginIds.add(plugin.id);
          }
        } catch (e) {
          debugPrint("Plugin feed fetch note for ${plugin.name}: $e");
        }
      }),
    );

    if (mounted) {
      setState(() {
        _isLoadingPlugins = false;
        _initialDataLoaded = true;
      });
      _bumpCacheVersion();
    }
  }

  void _onScroll() {
    final offset = _scrollController.offset;
    final delta = offset - _lastScrollOffset;
    _lastScrollOffset = offset;

    _scrollStopTimer?.cancel();

    // Hide header + bottom bar when scrolling down, show when scrolling up
    if (delta > 4 && _headerVisibleNotifier.value && offset > 60) {
      _headerVisibleNotifier.value = false;
      scrollBarVisible.value = false;
    } else if (delta < -4 && !_headerVisibleNotifier.value) {
      _headerVisibleNotifier.value = true;
      scrollBarVisible.value = true;
    }

    // Smoothly reappear header & bottom bar when scroll pauses!
    _scrollStopTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted && !_headerVisibleNotifier.value) {
        _headerVisibleNotifier.value = true;
        scrollBarVisible.value = true;
      }
    });

    // ⚡ Automatic Lazy Loading: loads more items when approaching bottom of feed
    if (_scrollController.hasClients) {
      final maxScroll = _scrollController.position.maxScrollExtent;
      final currentScroll = _scrollController.position.pixels;
      if (maxScroll - currentScroll <= 500) {
        _loadMoreItems();
      }
    }
  }

  void _loadMoreItems() {
    if (_isLoadingMore || _displayedCount >= _totalFeedItemsAvailable) return;
    setState(() {
      _isLoadingMore = true;
    });

    Future.delayed(const Duration(milliseconds: 140), () {
      if (mounted) {
        setState(() {
          _displayedCount = (_displayedCount + _batchIncrement).clamp(0, _totalFeedItemsAvailable);
          _isLoadingMore = false;
        });
      }
    });
  }

  void _triggerExtract(BuildContext context, link) async {
    final provider = context.read<LinkProvider>();
    InAppNotification.show(
      context,
      title: "Extracting Stream",
      message: "Extracting direct MP4 stream URL...",
      type: NotificationType.info,
    );
    final result = await provider.extractMp4ForLink(link);
    if (context.mounted) {
      InAppNotification.show(
        context,
        title: result.success ? "Extraction Complete" : "Extraction Failed",
        message: result.message,
        type: result.success
            ? NotificationType.success
            : NotificationType.error,
      );
    }
  }

  void _openPlayer(BuildContext context, LinkModel link) {
    Navigator.push(context, VideoPlayerScreen.route(link: link));
  }

  // ── Memoized Feed Builder ──────────────────────────────────────────────
  // Recomputes filtered/sorted links, albums, and feedEntries only when
  // underlying data changes, avoiding O(n) work on every frame during scroll.
  List<_FeedEntry> _buildCachedFeedEntries({
    required List<LinkModel> rawPublicLinks,
    required List<AlbumModel> rawPublicAlbums,
    required List<PluginModel> activePlugins,
    required String selectedCategory,
    required String searchQuery,
    required String authUid,
    required bool isSearchActive,
  }) {
    final currentSearchVersion = searchQuery.hashCode;
    final currentCategoryVersion = selectedCategory.hashCode;
    final currentFilterVersion = _selectedFeedFilter.hashCode;
    final currentPinnedVersion = _pinnedSeq;
    final currentAuthUidVersion = authUid.hashCode;
    final currentLinksVersion = Object.hash(
      rawPublicLinks.length,
      rawPublicLinks.isNotEmpty ? rawPublicLinks.first.id : '',
      rawPublicLinks.isNotEmpty ? rawPublicLinks.last.id : '',
    );
    final currentAlbumsVersion = Object.hash(
      rawPublicAlbums.length,
      rawPublicAlbums.isNotEmpty ? rawPublicAlbums.first.id : '',
      rawPublicAlbums.isNotEmpty ? rawPublicAlbums.last.id : '',
    );
    final bool hide18PlusInPublicFeed =
        PlaybackSettingsService.filterPublicFeed18Plus ||
        PlaybackSettingsService.hideAllApp18Plus ||
        PlaybackSettingsService.hidePlugins18Plus;
    final currentAdultFilterVersion =
        (PlaybackSettingsService.filterPublicFeed18Plus ? 1 : 0) |
        (PlaybackSettingsService.hideAllApp18Plus ? 2 : 0) |
        (PlaybackSettingsService.hidePlugins18Plus ? 4 : 0);
    final currentPluginVersion = Object.hash(
      _pluginDataSeq,
      _pluginFeedItems.length,
      activePlugins.length,
    );

    final needsRebuild = _cachedFeedEntries == null ||
        _cacheSearchVersion != currentSearchVersion ||
        _cacheCategoryVersion != currentCategoryVersion ||
        _cacheFilterVersion != currentFilterVersion ||
        _cachePinnedVersion != currentPinnedVersion ||
        _cacheAuthUidVersion != currentAuthUidVersion ||
        _cacheLinksVersion != currentLinksVersion ||
        _cacheAlbumsVersion != currentAlbumsVersion ||
        _cacheAdultFilterVersion != currentAdultFilterVersion ||
        _cachePluginVersion != currentPluginVersion;

    if (!needsRebuild && _cachedFeedEntries != null) {
      return _cachedFeedEntries!;
    }

    _cacheSearchVersion = currentSearchVersion;
    _cacheCategoryVersion = currentCategoryVersion;
    _cacheFilterVersion = currentFilterVersion;
    _cachePinnedVersion = currentPinnedVersion;
    _cacheAuthUidVersion = currentAuthUidVersion;
    _cacheLinksVersion = currentLinksVersion;
    _cacheAlbumsVersion = currentAlbumsVersion;
    _cacheAdultFilterVersion = currentAdultFilterVersion;
    _cachePluginVersion = currentPluginVersion;

    // O(1) pinned index lookup map instead of _pinnedFeedIds.indexOf() inside .sort()
    final Map<String, int> pinnedIndexMap = {
      for (int i = 0; i < _pinnedFeedIds.length; i++) _pinnedFeedIds[i]: i,
    };

    final isAllCategory = selectedCategory == 'All';
    final lowerQuery = searchQuery.trim().toLowerCase();

    // 1. Filter & sort public links (including ContentFilterUtil visibility check
    // BEFORE building feedEntries so SliverMasonryGrid never lays out empty slots)
    final List<LinkModel> sortedLinks = [];
    for (final l in rawPublicLinks) {
      if (!l.isPublic || LinkModel.isTempId(l.id)) continue;
      final isOwner = authUid.isNotEmpty && l.userId == authUid;
      if (!ContentFilterUtil.isLinkVisible(
        l,
        isPublicContext: l.isPublic && !isOwner,
        currentUserId: authUid,
      )) {
        continue;
      }
      if (!isAllCategory && l.category != selectedCategory) continue;
      if (lowerQuery.isNotEmpty &&
          !l.title.toLowerCase().contains(lowerQuery) &&
          !l.originalUrl.toLowerCase().contains(lowerQuery)) {
        continue;
      }
      if (isAllCategory) {
        final cat = l.category.toLowerCase();
        final title = l.title.toLowerCase();
        if (cat.contains('live tv') ||
            cat.contains('iptv') ||
            cat == 'live' ||
            title.contains('live tv')) {
          continue;
        }
      }
      sortedLinks.add(l);
    }

    sortedLinks.sort((a, b) {
      final aIdx = pinnedIndexMap[a.id];
      final bIdx = pinnedIndexMap[b.id];
      if (aIdx != null && bIdx == null) return -1;
      if (aIdx == null && bIdx != null) return 1;
      if (aIdx != null && bIdx != null) return aIdx.compareTo(bIdx);
      return 0;
    });
    _cachedFilteredLinks = sortedLinks;

    // 2. Filter & sort public albums
    final allRawLinks = context.read<LinkProvider>().allRawLinks;
    final Set<String> seenAlbumIds = {};
    final List<AlbumModel> sortedAlbums = [];
    for (final album in rawPublicAlbums) {
      if (!(album.isPublic || album.isPaid)) continue;
      if (seenAlbumIds.contains(album.id)) continue;
      if (!ContentFilterUtil.isAlbumVisible(
        album,
        allRawLinks,
        isPublicContext: true,
        currentUserId: authUid,
        allAlbums: rawPublicAlbums,
      )) {
        continue;
      }
      seenAlbumIds.add(album.id);
      if (lowerQuery.isNotEmpty) {
        final matches =
            album.title.toLowerCase().contains(lowerQuery) ||
            album.userName.toLowerCase().contains(lowerQuery) ||
            album.description.toLowerCase().contains(lowerQuery);
        if (!matches) continue;
      }
      if (isAllCategory) {
        final title = album.title.toLowerCase();
        final desc = album.description.toLowerCase();
        if (title.contains('live tv') ||
            title.contains('iptv') ||
            desc.contains('live tv')) {
          continue;
        }
      }
      sortedAlbums.add(album);
    }

    sortedAlbums.sort((a, b) {
      final aIdx = pinnedIndexMap[a.id];
      final bIdx = pinnedIndexMap[b.id];
      if (aIdx != null && bIdx == null) return -1;
      if (aIdx == null && bIdx != null) return 1;
      if (aIdx != null && bIdx != null) return aIdx.compareTo(bIdx);
      return 0;
    });
    _cachedFilteredAlbums = sortedAlbums;

    // 3. Build interleaved feed entries with unique keys
    final feedEntries = <_FeedEntry>[];
    final Set<String> seenEntryKeys = {};

    void addEntryIfUnique(_FeedEntry entry) {
      if (seenEntryKeys.add(entry.uniqueKey)) {
        feedEntries.add(entry);
      }
    }

    final effectiveSelectedFilter =
        (hide18PlusInPublicFeed &&
            _selectedFeedFilter != 'all' &&
            _selectedFeedFilter != 'public_posts' &&
            !activePlugins.any((p) => p.id == _selectedFeedFilter))
        ? 'all'
        : _selectedFeedFilter;

    if (effectiveSelectedFilter == 'public_posts') {
      // ── Show only user public links and albums ──
      int linkIdx = 0;
      int albumIdx = 0;
      while (linkIdx < sortedLinks.length || albumIdx < sortedAlbums.length) {
        for (int i = 0; i < 3 && linkIdx < sortedLinks.length; i++) {
          addEntryIfUnique(_FeedEntry(link: sortedLinks[linkIdx++]));
        }
        if (albumIdx < sortedAlbums.length) {
          addEntryIfUnique(_FeedEntry(album: sortedAlbums[albumIdx++]));
        }
        if (linkIdx >= sortedLinks.length && albumIdx < sortedAlbums.length) {
          addEntryIfUnique(_FeedEntry(album: sortedAlbums[albumIdx++]));
        }
      }
    } else if (effectiveSelectedFilter != 'all') {
      // ── Show only items from the selected enabled plugin ──
      PluginModel? targetPlugin;
      for (final p in activePlugins) {
        if (p.id == effectiveSelectedFilter) {
          targetPlugin = p;
          break;
        }
      }
      if (targetPlugin != null && (!hide18PlusInPublicFeed || !targetPlugin.is18Plus)) {
        final rawItems = _pluginFeedItems[targetPlugin.id] ?? [];
        final items = isSearchActive
            ? rawItems.where((it) {
                return it.title.toLowerCase().contains(lowerQuery) ||
                    it.category.toLowerCase().contains(lowerQuery) ||
                    it.description.toLowerCase().contains(lowerQuery);
              }).toList()
            : rawItems;

        for (final it in items) {
          addEntryIfUnique(_FeedEntry(pluginItem: it, plugin: targetPlugin));
        }
      }
    } else {
      // ── "All" Mode: mixed feed ──
      final List<List<PluginMediaItem>> activePluginQueues = [];
      final List<PluginModel> activePluginQueueModels = [];

      for (final p in activePlugins) {
        if (hide18PlusInPublicFeed && p.is18Plus) {
          continue;
        }
        if (p.isIptv ||
            p.id.toLowerCase().contains('livetv') ||
            p.id.toLowerCase().contains('iptv')) {
          continue;
        }

        final rawItems = _pluginFeedItems[p.id];
        if (rawItems != null && rawItems.isNotEmpty) {
          final items = (isSearchActive
                  ? rawItems.where((it) {
                      return it.title.toLowerCase().contains(lowerQuery) ||
                          it.category.toLowerCase().contains(lowerQuery) ||
                          it.description.toLowerCase().contains(lowerQuery);
                    }).toList()
                  : rawItems)
              .where((it) {
            final cat = it.category.toLowerCase();
            final title = it.title.toLowerCase();
            return !cat.contains('live tv') &&
                !cat.contains('iptv') &&
                cat != 'live' &&
                !title.contains('live tv');
          })
              .toList();

          if (items.isNotEmpty) {
            activePluginQueues.add(items);
            activePluginQueueModels.add(p);
          }
        }
      }

      int linkIdx = 0;
      int albumIdx = 0;
      final List<int> pluginPointers = List.filled(
        activePluginQueues.length,
        0,
      );
      int rotatingPluginIdx = 0;

      bool hasMore() {
        if (linkIdx < sortedLinks.length) return true;
        if (albumIdx < sortedAlbums.length) return true;
        for (int i = 0; i < activePluginQueues.length; i++) {
          if (pluginPointers[i] < activePluginQueues[i].length) return true;
        }
        return false;
      }

      while (hasMore()) {
        for (int i = 0; i < 2 && linkIdx < sortedLinks.length; i++) {
          addEntryIfUnique(_FeedEntry(link: sortedLinks[linkIdx++]));
        }

        if (activePluginQueues.isNotEmpty) {
          int attempts = 0;
          while (attempts < activePluginQueues.length) {
            final pIdx = rotatingPluginIdx % activePluginQueues.length;
            rotatingPluginIdx++;
            attempts++;
            if (pluginPointers[pIdx] < activePluginQueues[pIdx].length) {
              final plugin = activePluginQueueModels[pIdx];
              final isMoviePlugin = plugin.id.contains('hdhub') ||
                  plugin.id.contains('framextv') ||
                  plugin.id.contains('vegamovie') ||
                  plugin.id.contains('gaiaflix');
              final countToTake = isMoviePlugin ? 2 : 1;
              for (int k = 0;
                  k < countToTake &&
                      pluginPointers[pIdx] < activePluginQueues[pIdx].length;
                  k++) {
                final item = activePluginQueues[pIdx][pluginPointers[pIdx]++];
                addEntryIfUnique(_FeedEntry(pluginItem: item, plugin: plugin));
              }
              break;
            }
          }
        }

        if (albumIdx < sortedAlbums.length) {
          addEntryIfUnique(_FeedEntry(album: sortedAlbums[albumIdx++]));
        }

        if (linkIdx >= sortedLinks.length && activePluginQueues.isNotEmpty) {
          int attempts = 0;
          while (attempts < activePluginQueues.length) {
            final pIdx = rotatingPluginIdx % activePluginQueues.length;
            rotatingPluginIdx++;
            attempts++;
            if (pluginPointers[pIdx] < activePluginQueues[pIdx].length) {
              final plugin = activePluginQueueModels[pIdx];
              final isMoviePlugin = plugin.id.contains('hdhub') ||
                  plugin.id.contains('framextv') ||
                  plugin.id.contains('vegamovie') ||
                  plugin.id.contains('gaiaflix');
              final countToTake = isMoviePlugin ? 2 : 1;
              for (int k = 0;
                  k < countToTake &&
                      pluginPointers[pIdx] < activePluginQueues[pIdx].length;
                  k++) {
                final item = activePluginQueues[pIdx][pluginPointers[pIdx]++];
                addEntryIfUnique(_FeedEntry(pluginItem: item, plugin: plugin));
              }
              break;
            }
          }
        }
      }
    }

    if (_feedShuffled && feedEntries.isNotEmpty) {
      final pinnedEntries = feedEntries.where((e) {
        if (e.link != null) return pinnedIndexMap.containsKey(e.link!.id);
        if (e.album != null) return pinnedIndexMap.containsKey(e.album!.id);
        return false;
      }).toList();
      final pinnedSet = pinnedEntries.toSet();
      final nonPinned = feedEntries
          .where((e) => !pinnedSet.contains(e))
          .toList();
      nonPinned.shuffle(Random(_shuffleSeed));
      feedEntries.clear();
      feedEntries.addAll(pinnedEntries);
      feedEntries.addAll(nonPinned);
    }

    _cachedFeedEntries = feedEntries;
    return feedEntries;
  }

  void _openChannel(BuildContext context, ChannelModel channel) {
    AppRouter.push(
      context,
      LiveTvPlayerScreen(
        channel: channel,
        channelList: context.read<FavouriteChannelsProvider>().favourites,
      ),
    );
  }

  @override
  void dispose() {
    _hdMoviesProv?.removeListener(_onHdMoviesCatalogChanged);
    _scrollStopTimer?.cancel();
    _pinnedSub?.cancel();
    _searchController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchScrollController.dispose();
    _headerVisibleNotifier.dispose();
    _historyRefreshTick.dispose();
    super.dispose();
  }

  void _confirmDeleteLink(BuildContext context, LinkModel item) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          "Delete Uploaded Link?",
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          "Are you sure you want to delete '${item.title}'? This action cannot be undone.",
          style: TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            child: Text("Cancel", style: TextStyle(color: AppColors.textMuted)),
            onPressed: () => Navigator.pop(ctx),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text("Delete", style: TextStyle(color: Colors.white)),
            onPressed: () {
              Navigator.pop(ctx);
              if (mounted) {
                setState(() {
                  _bumpCacheVersion();
                });
              }
              context.read<LinkProvider>().deleteLink(item.id);
              context.read<AlbumProvider>().removeCachedLinkFromAlbums(item.id);
              InAppNotification.show(
                context,
                title: "Link Deleted",
                message: "Link has been deleted from public feed.",
                type: NotificationType.info,
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFeedCard({
    required BuildContext context,
    required _FeedEntry entry,
    required bool inPortraitGrid,
    required bool inGrid,
    required String authUid,
    required bool isAdmin,
  }) {
    if (entry.link != null) {
      final item = entry.link!;
      final isPinned = _pinnedFeedIds.contains(item.id);
      final isOwner = authUid.isNotEmpty && item.userId == authUid;
      return LinkCard(
        pinterestMode: true,
        link: item,
        inGrid: inGrid,
        inPortraitGrid: inPortraitGrid,
        isOwner: isOwner,
        showManagementOptions: isOwner,
        onExtractTap: () => _triggerExtract(context, item),
        onEditTap: isOwner ? () => showEditLinkDialog(context, item) : null,
        onDeleteTap: isOwner ? () => _confirmDeleteLink(context, item) : null,
        showPublicPinOption: isAdmin,
        isPublicPinned: isPinned,
        onTogglePublicPin:
            isAdmin ? () => _togglePinFeedItem(context, item.id) : null,
      );
    } else if (entry.album != null) {
      final album = entry.album!;
      final isPinned = _pinnedFeedIds.contains(album.id);
      return AlbumCard(
        compactLibrary: true,
        album: album,
        isGrid: inGrid || inPortraitGrid,
        showPublicPinOption: isAdmin,
        isPublicPinned: isPinned,
        onTogglePublicPin:
            isAdmin ? () => _togglePinFeedItem(context, album.id) : null,
      );
    } else {
      return PluginFeedCard(
        item: entry.pluginItem!,
        plugin: entry.plugin,
        inGrid: inGrid || inPortraitGrid,
        pinterestMode: true,
      );
    }
  }

  List<Widget> _buildSectionSlivers({
    required BuildContext context,
    required List<_FeedEntry> feedEntries,
    required int columns,
    required bool isDesktop,
    required bool isTablet,
    required double hPad,
    required String authUid,
    required bool isAdmin,
  }) {
    final int colCount = isDesktop ? 4 : (isTablet ? 3 : 2);
    final double colSpacing = isDesktop ? 14.0 : 10.0;

    return [
      SliverPadding(
        padding: EdgeInsets.symmetric(
          horizontal: isDesktop ? 20 : 10,
          vertical: 6,
        ),
        sliver: SliverMasonryGrid(
          crossAxisCount: colCount,
          crossAxisSpacing: colSpacing,
          mainAxisSpacing: 4.0,
          cacheGeneration: _masonryCacheGeneration,
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              final entry = feedEntries[index];
              final bool isPortraitEntry =
                  entry.isPortraitMovie || (entry.link?.isPortrait == true);

              return _FeedItemAnimator(
                key: ValueKey(entry.uniqueKey),
                index: index,
                child: _buildFeedCard(
                  context: context,
                  entry: entry,
                  inPortraitGrid: isPortraitEntry,
                  inGrid: true,
                  authUid: authUid,
                  isAdmin: isAdmin,
                ),
              );
            },
            childCount: feedEntries.length,
            addAutomaticKeepAlives: false,
            addRepaintBoundaries: true,
          ),
        ),
      ),
    ];
  }

  Widget _buildPinterestSkeletonSliver({
    required bool isDesktop,
    required bool isTablet,
    int rowsPerCol = 3,
  }) {
    final int colCount = isDesktop ? 4 : (isTablet ? 3 : 2);
    final double colSpacing = isDesktop ? 14.0 : 10.0;
    return SliverPadding(
      padding: EdgeInsets.symmetric(
        horizontal: isDesktop ? 20 : 10,
        vertical: 6,
      ),
      sliver: SliverToBoxAdapter(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (int c = 0; c < colCount; c++) ...[
              if (c > 0) SizedBox(width: colSpacing),
              Expanded(
                child: Column(
                  children: [
                    for (int r = 0; r < rowsPerCol; r++)
                      _PinterestSkeletonCard(
                        aspectRatio: ((c + r) % 2 == 0) ? 0.68 : (16 / 10),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final rawPublicLinks = context.select<LinkProvider, List<LinkModel>>(
      (p) => p.publicLinks,
    );
    final selectedCategory = context.select<LinkProvider, String>(
      (p) => p.selectedCategory,
    );
    final searchQuery = context.select<LinkProvider, String>(
      (p) => p.searchQuery,
    );
    final isLinksLoading = context.select<LinkProvider, bool>(
      (p) => p.isLoading,
    );
    final authUid = context.select<AuthProvider, String>(
      (a) => a.userModel.uid,
    );
    final isAdmin = context.select<AuthProvider, bool>((a) => a.isAdmin);
    final rawPublicAlbums = context.select<AlbumProvider, List<AlbumModel>>(
      (a) => a.publicAlbums,
    );
    final theme = context.watch<ThemeProvider>();
    final isDesktop = ResponsiveUtil.isDesktop(context);
    final isTablet = ResponsiveUtil.isTablet(context);
    final bool isSearchActive =
        searchQuery.isNotEmpty ||
        (_isSearching && _searchController.text.trim().isNotEmpty);

    final activePluginsRaw = context.select<PluginProvider, List<PluginModel>>(
      (p) => p.activePlugins,
    );
    final bool hide18PlusInPublicFeed =
        PlaybackSettingsService.filterPublicFeed18Plus ||
        PlaybackSettingsService.hideAllApp18Plus ||
        PlaybackSettingsService.hidePlugins18Plus;
    final activePlugins = activePluginsRaw
        .where((p) =>
            !p.isDailyMotion &&
            !p.isArchiveOrg &&
            (!hide18PlusInPublicFeed || !p.is18Plus))
        .toList();

    // Trigger background load if newly activated plugins need fetching
    final hasNewActivePlugins = activePlugins.any(
      (p) => !_loadedPluginIds.contains(p.id),
    );
    if (hasNewActivePlugins && !_isLoadingPlugins) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadEnabledPluginsFeed();
      });
    }

    // Build feed entries according to selected filter (memoized for buttery-smooth scrolling)
    final List<_FeedEntry> feedEntries = _buildCachedFeedEntries(
      rawPublicLinks: rawPublicLinks,
      rawPublicAlbums: rawPublicAlbums,
      activePlugins: activePlugins,
      selectedCategory: selectedCategory,
      searchQuery: searchQuery,
      authUid: authUid,
      isSearchActive: isSearchActive,
    );

    _totalFeedItemsAvailable = feedEntries.length;

    // Reset pagination & invalidate masonry cache when category, filter, or search changes
    if (_lastTrackedCategory != selectedCategory ||
        _lastTrackedFilter != _selectedFeedFilter ||
        _lastTrackedSearch != searchQuery) {
      _lastTrackedCategory = selectedCategory;
      _lastTrackedFilter = _selectedFeedFilter;
      _lastTrackedSearch = searchQuery;
      _displayedCount = _initialBatchSize;
      _masonryCacheGeneration++;
    }

    final visibleEntries = isSearchActive
        ? feedEntries
        : feedEntries.take(_displayedCount).toList();

    final int columns = ResponsiveUtil.getFeedGridColumns(context);
    final double hPad = ResponsiveUtil.horizontalPadding(context);

    return PopScope(
      canPop:
          !_isSearching &&
          searchQuery.isEmpty &&
          _searchController.text.trim().isEmpty &&
          !isScrolledDown,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_isSearching ||
            searchQuery.isNotEmpty ||
            _searchController.text.trim().isNotEmpty) {
          FocusScope.of(context).unfocus();
          setState(() {
            _isSearching = false;
            _searchController.clear();
          });
          context.read<LinkProvider>().setSearchQuery("");
          return;
        }
        if (isScrolledDown) {
          scrollToTop();
        }
      },
      child: Scaffold(
        backgroundColor: theme.backgroundColor,
        body: Stack(
          children: [
            // ── Scrollable Feed with Pull-To-Refresh ──────────────────────
            RefreshIndicator(
              color: theme.primaryColor,
              backgroundColor: theme.cardBgColor,
              displacement: isDesktop ? 30.0 : (70.0 + MediaQuery.of(context).padding.top),
              onRefresh: () async {
                HapticFeedback.mediumImpact();
                if (mounted) {
                  setState(() {
                    _displayedCount = _initialBatchSize;
                    _masonryCacheGeneration++;
                    _bumpCacheVersion();
                  });
                }
                final lp = context.read<LinkProvider>();
                await Future.wait([
                  _loadEnabledPluginsFeed(),
                  _loadLocalHistory(),
                ]);
                if (mounted && lp.currentUserId.isNotEmpty) {
                  lp.listenToStreams(lp.currentUserId);
                }
              },
              child: NotificationListener<ScrollNotification>(
                onNotification: (scrollNotification) {
                  if (scrollNotification is ScrollEndNotification) {
                    _scrollStopTimer?.cancel();
                    _scrollStopTimer = Timer(
                      const Duration(milliseconds: 150),
                      () {
                        if (mounted && !_headerVisibleNotifier.value) {
                          _headerVisibleNotifier.value = true;
                          scrollBarVisible.value = true;
                        }
                      },
                    );
                  }
                  return false;
                },
                child: ShimmerScope(
                  child: isSearchActive
                      ? HomePluginSearchView(
                          key: const ValueKey('home_plugin_search'),
                          scrollController: _searchScrollController,
                          topPadding: isDesktop
                              ? 16.0
                              : (72.0 + MediaQuery.of(context).padding.top),
                          bottomPadding:
                              84.0 + MediaQuery.of(context).padding.bottom,
                          searchQuery: _searchController.text.trim().isNotEmpty
                              ? _searchController.text.trim()
                              : searchQuery.trim(),
                          publicLinks: _cachedFilteredLinks,
                          publicAlbums: _cachedFilteredAlbums,
                          onOpenLink: (link) => _openPlayer(context, link),
                          onClearSearch: () {
                            FocusScope.of(context).unfocus();
                            setState(() {
                              _isSearching = false;
                              _searchController.clear();
                            });
                            context.read<LinkProvider>().setSearchQuery("");
                          },
                        )
                      : CustomScrollView(
                          key: const ValueKey('home_feed_scroll'),
                          physics: const BouncingScrollPhysics(
                            parent: AlwaysScrollableScrollPhysics(),
                          ),
                          scrollCacheExtent: const ScrollCacheExtent.pixels(1000.0),
                          controller: _scrollController,
                          slivers: [
                  // Spacer for normal top header on mobile (58px header + 14px gap), or compact top spacing on desktop
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: isDesktop
                          ? 16
                          : (72.0 + MediaQuery.of(context).padding.top),
                    ),
                  ),

                  // ── Quick Search Chips on Phone when Search Box is Open ───
                  if (!isDesktop && _isSearching)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.bolt_rounded,
                                  size: 14,
                                  color: theme.primaryColor,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  "Quick Search",
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: theme.textSecondaryColor,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              physics: const BouncingScrollPhysics(),
                              child: Row(
                                children: const [
                                  'Movies',
                                  'Hindi',
                                  'Anime',
                                  'Series',
                                  'Action',
                                  'Comedy',
                                  'Thriller',
                                  'Live TV',
                                ].map((tag) {
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: GestureDetector(
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        _searchController.text = tag;
                                        _searchController.selection =
                                            TextSelection.fromPosition(
                                          TextPosition(offset: tag.length),
                                        );
                                        context
                                            .read<LinkProvider>()
                                            .setSearchQuery(tag);
                                        setState(() {});
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: theme.cardBgColor,
                                          borderRadius: BorderRadius.circular(16),
                                          border: Border.all(
                                            color: theme.glassBorderColor,
                                            width: 0.9,
                                          ),
                                        ),
                                        child: Text(
                                          tag,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: theme.textPrimaryColor,
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // ── Stationary Desktop Category Pills Bar ──────────────────
                  if (isDesktop && !isSearchActive)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: AppConstants.categories.map((cat) {
                              final isSelected = selectedCategory == cat;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: AnimatedPressable(
                                  scaleFactor: 0.93,
                                  borderRadius: BorderRadius.circular(20),
                                  onTap: () {
                                    if (cat == "Movies") {
                                      AppRouter.push(
                                        context,
                                        const FrameXTVCatalogScreen(
                                          initialCategory:
                                              FrameXTVCategoryType.movies,
                                        ),
                                      );
                                    } else if (cat == "Series") {
                                      AppRouter.push(
                                        context,
                                        const FrameXTVCatalogScreen(
                                          initialCategory:
                                              FrameXTVCategoryType.series,
                                        ),
                                      );
                                    } else if (cat == "Anime") {
                                      AppRouter.push(
                                        context,
                                        const FrameXTVCatalogScreen(
                                          initialCategory:
                                              FrameXTVCategoryType.anime,
                                        ),
                                      );
                                    } else if (cat == "Live") {
                                      AppRouter.push(
                                        context,
                                        const LiveTvScreen(),
                                      );
                                    } else if (cat == "Party") {
                                      AppRouter.push(
                                        context,
                                        const WatchPartyLobbyScreen(),
                                      );
                                    } else {
                                      context.read<LinkProvider>().setCategory(cat);
                                    }
                                  },
                                  child: AnimatedContainer(
                                    duration: const Duration(
                                      milliseconds: 180,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? AppColors.primary
                                          : theme.cardBgColor,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: isSelected
                                            ? AppColors.secondary
                                            : theme.glassBorderColor,
                                        width: isSelected ? 1.4 : 1.0,
                                      ),
                                      boxShadow: isSelected
                                          ? AppColors.glowShadow
                                          : null,
                                    ),
                                    child: Text(
                                      cat,
                                      style: TextStyle(
                                        color: isSelected
                                            ? Colors.white
                                            : AppColors.textSecondary,
                                        fontWeight: isSelected
                                            ? FontWeight.bold
                                            : FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    ),

                  // ── Desktop Features Navigation Grid ───────────────────────
                  if (isDesktop && !isSearchActive)
                    SliverToBoxAdapter(
                      child: _HomeNavigationGrid(
                        onSelectTab: widget.onSelectTab,
                      ),
                    ),

                  // ── CNEVOZ Homepage Sections Matching Screenshot 3 ────────
                  // 1. Categories Icons Row (All, Movies, Series, Anime, Live, Party)
                  SliverToBoxAdapter(
                    child: _CnevozCategoryIconsRow(
                      selectedCategory: selectedCategory,
                      onSelectCategory: (cat) {
                        if (cat == "Movies") {
                          AppRouter.push(
                            context,
                            const FrameXTVCatalogScreen(
                              initialCategory: FrameXTVCategoryType.movies,
                            ),
                          );
                        } else if (cat == "Series") {
                          AppRouter.push(
                            context,
                            const FrameXTVCatalogScreen(
                              initialCategory: FrameXTVCategoryType.series,
                            ),
                          );
                        } else if (cat == "Anime") {
                          AppRouter.push(
                            context,
                            const FrameXTVCatalogScreen(
                              initialCategory: FrameXTVCategoryType.anime,
                            ),
                          );
                        } else if (cat == "Live") {
                          AppRouter.push(
                            context,
                            const LiveTvScreen(),
                          );
                        } else if (cat == "Party") {
                          AppRouter.push(
                            context,
                            const WatchPartyLobbyScreen(),
                          );
                        } else {
                          context.read<LinkProvider>().setCategory(cat);
                        }
                      },
                    ),
                  ),

                  // 2. Continue Watching Section (isolated provider & history observer)
                  SliverToBoxAdapter(
                    child: _CnevozContinueWatchingSection(
                      refreshSignal: _historyRefreshTick,
                      topSpacing: (!isDesktop && !isTablet) ? 12 : 18,
                      onOpenLink: (link) => _openPlayer(context, link),
                    ),
                  ),

                  SliverToBoxAdapter(
                    child: SizedBox(height: (!isDesktop && !isTablet) ? 12 : 18),
                  ),

                  // 3. Trending Now Section
                  const SliverToBoxAdapter(
                    child: _CnevozTrendingNowSection(),
                  ),

                  SliverToBoxAdapter(
                    child: SizedBox(height: (!isDesktop && !isTablet) ? 14 : 20),
                  ),

                  // 4. Installed Plugins & Extensions Section
                  SliverToBoxAdapter(
                    child: HomeInstalledPluginsSection(
                      onManagePlugins: () {
                        AppRouter.push(
                          context,
                          const PluginsScreen(),
                        ).then((_) {
                          if (mounted) {
                            setState(() {});
                            _loadEnabledPluginsFeed();
                          }
                        });
                      },
                    ),
                  ),

                  // ── Favourite Channels Section (Shown when Live category selected, isolated) ────────
                  if (selectedCategory == "Live")
                    SliverToBoxAdapter(
                      child: _FavouriteChannelsSliverSection(
                        onOpenChannel: (ch) => _openChannel(context, ch),
                      ),
                    ),

                  // ── History Section (Desktop Only, isolated) ──────────────────────────
                  if (isDesktop)
                    SliverToBoxAdapter(
                      child: _DesktopRecentlyViewedSection(
                        refreshSignal: _historyRefreshTick,
                        onOpenLink: (link) => _openPlayer(context, link),
                      ),
                    ),

                  // ── Public Feed Section Header ────────────────────────
                  SliverToBoxAdapter(
                    child: _SectionHeader(
                      icon: Icons.public_rounded,
                      title: "Public Feed",
                      subtitle: "",
                      color: theme.primaryColor,
                      actionLabel: (!isDesktop && !isTablet)
                          ? (_isCompactFeedGrid ? "List" : "Grid")
                          : null,
                      actionIcon: (!isDesktop && !isTablet)
                          ? (_isCompactFeedGrid
                                ? Icons.view_agenda_rounded
                                : Icons.grid_view_rounded)
                          : null,
                      onViewAll: (!isDesktop && !isTablet)
                          ? () {
                              HapticFeedback.selectionClick();
                              setState(() {
                                _isCompactFeedGrid = !_isCompactFeedGrid;
                              });
                            }
                          : null,
                    ),
                  ),

                  // ── Public Feed Categories & Active Plugins Sub-Header ──
                  SliverToBoxAdapter(
                    child: _PublicFeedPluginsSubHeader(
                      activePlugins: activePlugins,
                      selectedFilter: _selectedFeedFilter,
                      isLoadingPlugins: _isLoadingPlugins,
                      onSelectFilter: (filterId) {
                        setState(() {
                          _selectedFeedFilter = filterId;
                          _masonryCacheGeneration++;
                          _bumpCacheVersion();
                        });
                      },
                      onManagePlugins: () {
                        AppRouter.push(
                          context,
                          const PluginsScreen(),
                        ).then((_) {
                          if (mounted) _loadEnabledPluginsFeed();
                        });
                      },
                    ),
                  ),

                  // ── Public Feed List (Video Links + Public Albums + Plugins Interspersed) ──
                  if ((isLinksLoading || _isLoadingPlugins || !_initialDataLoaded) &&
                      feedEntries.isEmpty) ...[
                    _buildPinterestSkeletonSliver(
                      isDesktop: isDesktop,
                      isTablet: isTablet,
                      rowsPerCol: 3,
                    ),
                  ] else if (feedEntries.isEmpty) ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: isDesktop ? hPad : 16,
                          vertical: isDesktop ? 32 : 36,
                        ),
                        child: Center(
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 540),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 28,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.cardBg,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: AppColors.glassBorder,
                                width: 1.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.shadowColor,
                                  blurRadius: 20,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 64,
                                  height: 64,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: LinearGradient(
                                      colors: [
                                        AppColors.primary.withValues(
                                          alpha: 0.25,
                                        ),
                                        AppColors.primaryLight.withValues(
                                          alpha: 0.10,
                                        ),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    border: Border.all(
                                      color: AppColors.primary.withValues(
                                        alpha: 0.35,
                                      ),
                                      width: 1.2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppColors.primary.withValues(
                                          alpha: 0.25,
                                        ),
                                        blurRadius: 16,
                                        spreadRadius: 1,
                                      ),
                                    ],
                                  ),
                                  child: Center(
                                    child: Icon(
                                      Icons.play_circle_outline_rounded,
                                      size: 32,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  "No items available in '$selectedCategory'",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  "Explore HD Movies, stream Live TV channels, or extract your own video streams to get started.",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 13,
                                    height: 1.45,
                                  ),
                                ),
                                const SizedBox(height: 22),
                                Wrap(
                                  spacing: 12,
                                  runSpacing: 10,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: theme.primaryColor,
                                        foregroundColor: Colors.white,
                                        elevation: 4,
                                        shadowColor: theme.primaryColor.withValues(
                                          alpha: 0.35,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 18,
                                          vertical: 11,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.movie_filter_rounded,
                                        size: 18,
                                      ),
                                      label: const Text(
                                        "HD Movies",
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                      onPressed: () => AppRouter.push(
                                        context,
                                        const HdMoviesScreen(),
                                      ),
                                    ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        backgroundColor: theme.cardBgColor,
                                        foregroundColor: AppColors.textPrimary,
                                        side: BorderSide(
                                          color: theme.glassBorderColor,
                                          width: 1.1,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 18,
                                          vertical: 11,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                      ),
                                      icon: Icon(
                                        Icons.live_tv_rounded,
                                        size: 18,
                                        color: theme.primaryColor,
                                      ),
                                      label: const Text(
                                        "Live TV",
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                      onPressed: () => AppRouter.push(
                                        context,
                                        const LiveTvScreen(),
                                      ),
                                    ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        backgroundColor: theme.cardBgColor,
                                        foregroundColor: AppColors.textPrimary,
                                        side: BorderSide(
                                          color: theme.glassBorderColor,
                                          width: 1.1,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 18,
                                          vertical: 11,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                      ),
                                      icon: Icon(
                                        Icons.extension_rounded,
                                        size: 18,
                                        color: theme.primaryColor,
                                      ),
                                      label: const Text(
                                        "Plugins",
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                      onPressed: () => AppRouter.push(
                                        context,
                                        const PluginsScreen(),
                                      ),
                                    ),
                                    if (selectedCategory != "All")
                                      OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: AppColors.primary,
                                          side: BorderSide(
                                            color: AppColors.primary,
                                            width: 1.2,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 11,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                          ),
                                        ),
                                        icon: const Icon(
                                          Icons.refresh_rounded,
                                          size: 17,
                                        ),
                                        label: const Text(
                                          "Show All",
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13,
                                          ),
                                        ),
                                        onPressed: () => context
                                            .read<LinkProvider>()
                                            .setCategory("All"),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ] else ...[
                    ..._buildSectionSlivers(
                      context: context,
                      feedEntries: visibleEntries,
                      columns: columns,
                      isDesktop: isDesktop,
                      isTablet: isTablet,
                      hPad: hPad,
                      authUid: authUid,
                      isAdmin: isAdmin,
                    ),

                    // ── Infinite Scroll Loading Skeleton / Indicator ──
                    if (_isLoadingMore) ...[
                      _buildPinterestSkeletonSliver(
                        isDesktop: isDesktop,
                        isTablet: isTablet,
                        rowsPerCol: 1,
                      ),
                    ] else if (_displayedCount < feedEntries.length)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 22),
                          child: Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: theme.primaryColor,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  "Loading more videos...",
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else if (feedEntries.isNotEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                              decoration: BoxDecoration(
                                color: theme.cardBgColor,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: theme.glassBorderColor, width: 0.8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.check_circle_outline_rounded, size: 14, color: theme.primaryColor),
                                  const SizedBox(width: 6),
                                  Text(
                                    "You're all caught up • ${feedEntries.length} items",
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AppColors.textSecondary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],

                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 84 + MediaQuery.of(context).padding.bottom,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

            // ── Standard Full-Width Top Header (Mobile Only) ────────
            if (!isDesktop)
              ValueListenableBuilder<bool>(
                valueListenable: _headerVisibleNotifier,
                builder: (context, isHeaderVisible, child) {
                  final topPadding = MediaQuery.of(context).padding.top;
                  final totalHeight = 58.0 + topPadding;
                  return AnimatedPositioned(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeInOut,
                    top: isHeaderVisible ? 0 : -totalHeight,
                    left: 0,
                    right: 0,
                    child: child!,
                  );
                },
                child: Builder(
                  builder: (context) {
                    final topPadding = MediaQuery.of(context).padding.top;
                    final isLight = theme.isLightTheme;
                    return Container(
                      height: 58.0 + topPadding,
                      padding: EdgeInsets.fromLTRB(
                        16,
                        topPadding + 4,
                        16,
                        6,
                      ),
                      decoration: BoxDecoration(
                        color: theme.surfaceColor.withValues(
                          alpha: isLight ? 0.98 : 0.97,
                        ),
                        border: Border(
                          bottom: BorderSide(
                            color: AppColors.glassBorder,
                            width: 1.0,
                          ),
                        ),
                      ),
                      child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            transitionBuilder:
                                (Widget child, Animation<double> animation) {
                                  return FadeTransition(
                                    opacity: animation,
                                    child: SizeTransition(
                                      sizeFactor: animation,
                                      alignment: Alignment.center,
                                      child: child,
                                    ),
                                  );
                                },
                            child: _isSearching
                                ? KeyedSubtree(
                                    key: const ValueKey('search_active'),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Container(
                                            height: 38,
                                            decoration: BoxDecoration(
                                              color: isLight
                                                  ? const Color(0xFFF1F5F9)
                                                  : const Color(0xFF1E293B),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              border: Border.all(
                                                color: isLight
                                                    ? const Color(0xFFE2E8F0)
                                                    : const Color(0xFF334155),
                                                width: 1.0,
                                              ),
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(
                                                  Icons.search_rounded,
                                                  color: AppColors.primary,
                                                  size: 19,
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: TextField(
                                                    controller:
                                                        _searchController,
                                                    autofocus: true,
                                                    onChanged: (val) {
                                                      setState(() {
                                                        context
                                                            .read<LinkProvider>()
                                                            .setSearchQuery(
                                                              val,
                                                            );
                                                      });
                                                      if (val
                                                              .trim()
                                                              .isNotEmpty &&
                                                          _scrollController
                                                              .hasClients &&
                                                          _scrollController
                                                                  .offset >
                                                              0) {
                                                        _scrollController
                                                            .animateTo(
                                                              0,
                                                              duration:
                                                                  const Duration(
                                                                    milliseconds:
                                                                        250,
                                                                  ),
                                                              curve: Curves
                                                                  .easeOut,
                                                            );
                                                      }
                                                    },
                                                    style: TextStyle(
                                                      color: theme
                                                          .textPrimaryColor,
                                                      fontSize: 13.5,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                    ),
                                                    decoration: InputDecoration(
                                                      hintText:
                                                          "Search videos, MP4 links, albums...",
                                                      hintStyle: TextStyle(
                                                        color: theme
                                                            .textMutedColor,
                                                        fontSize: 13,
                                                      ),
                                                      border: InputBorder.none,
                                                      enabledBorder:
                                                          InputBorder.none,
                                                      focusedBorder:
                                                          InputBorder.none,
                                                      isDense: true,
                                                      contentPadding:
                                                          const EdgeInsets.symmetric(
                                                            vertical: 8,
                                                          ),
                                                    ),
                                                  ),
                                                ),
                                                if (_searchController
                                                    .text
                                                    .isNotEmpty)
                                                  GestureDetector(
                                                    onTap: () {
                                                      _searchController.clear();
                                                      context
                                                          .read<LinkProvider>()
                                                          .setSearchQuery("");
                                                      setState(() {});
                                                    },
                                                    child: Padding(
                                                      padding:
                                                          const EdgeInsets.all(
                                                            4,
                                                          ),
                                                      child: Icon(
                                                        Icons.close_rounded,
                                                        color: theme
                                                            .textMutedColor,
                                                        size: 16,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        GestureDetector(
                                          onTap: () {
                                            FocusScope.of(context).unfocus();
                                            setState(() {
                                              _isSearching = false;
                                              _searchController.clear();
                                            });
                                            context
                                                .read<LinkProvider>()
                                                .setSearchQuery("");
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 8,
                                            ),
                                            child: Text(
                                              "Cancel",
                                              style: TextStyle(
                                                color: AppColors.primary,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                : KeyedSubtree(
                                    key: const ValueKey('header_normal'),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        AnimatedPressable(
                                          scaleFactor: 0.95,
                                          onTap: scrollToTop,
                                          child: const CnevozBrandHeader(
                                            iconSize: 36,
                                            fontSize: 19,
                                            showBadge: true,
                                            showTag: true,
                                            showSubtitle: true,
                                            subtitle: "Watch Anywhere",
                                          ),
                                        ),
                                        const Spacer(),
                                        // Search Button
                                        _HeaderActionButton(
                                          icon: Icons.search_rounded,
                                          tooltip: "Search",
                                          onTap: () => setState(
                                            () => _isSearching = true,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        // Notification Bell with Realtime Count Badge
                                        Consumer2<DirectChatProvider, InAppNotificationStore>(
                                          builder: (context, chatProv, notifStore, _) {
                                            final incomingCount = chatProv
                                                .getPendingRequestsCount(
                                                  authUid,
                                                );
                                            final totalBadge = incomingCount + notifStore.unreadCount;

                                            return _HeaderActionButton(
                                              icon: Icons
                                                  .notifications_none_rounded,
                                              tooltip:
                                                  "Notifications & Requests",
                                              badgeCount: totalBadge,
                                              onTap: () {
                                                notifStore.markAllAsRead();
                                                AppRouter.push(
                                                  context,
                                                  const NotificationsScreen(),
                                                );
                                              },
                                            );
                                          },
                                        ),
                                      ],
                                    ),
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
  }

  void _togglePinFeedItem(BuildContext context, String itemId) async {
    try {
      await _dbService.togglePinPublicFeedItem(itemId);
      final isPinned = !_pinnedFeedIds.contains(itemId);
      if (context.mounted) {
        InAppNotification.show(
          context,
          title: isPinned ? "📌 Pinned to Top!" : "Unpinned",
          message: isPinned
              ? "This item will appear at the top of the Public Feed."
              : "Item removed from pinned top.",
          type: NotificationType.success,
        );
      }
    } catch (e) {
      if (context.mounted) {
        InAppNotification.show(
          context,
          title: "Error",
          message: "Failed to update pin: $e",
          type: NotificationType.error,
        );
      }
    }
  }
}

/// Structured circular/squircle action button for Header actions (Search, Notifications)
class _HeaderActionButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final int badgeCount;

  const _HeaderActionButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.badgeCount = 0,
  });

  @override
  State<_HeaderActionButton> createState() => _HeaderActionButtonState();
}

class _HeaderActionButtonState extends State<_HeaderActionButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    if (widget.badgeCount > 0) {
      _pulseCtrl.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant _HeaderActionButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.badgeCount > 0 && !_pulseCtrl.isAnimating) {
      _pulseCtrl.repeat(reverse: true);
    } else if (widget.badgeCount <= 0 && _pulseCtrl.isAnimating) {
      _pulseCtrl.stop();
    }
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final isLight = theme.isLightTheme;

    return Tooltip(
      message: widget.tooltip,
      child: AnimatedPressable(
        scaleFactor: 0.88,
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: isLight
                ? const Color(0xFFF1F5F9)
                : const Color(0xFF1E293B),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isLight
                  ? const Color(0xFFE2E8F0)
                  : const Color(0xFF334155),
              width: 1,
            ),
            boxShadow: isLight
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2),
                      blurRadius: 4,
                      offset: const Offset(0, 1.5),
                    ),
                  ],
          ),
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              Icon(
                widget.icon,
                color: isLight
                    ? const Color(0xFF1E293B)
                    : const Color(0xFFF1F5F9),
                size: 20,
              ),
              if (widget.badgeCount > 0)
                Positioned(
                  top: 5,
                  right: 5,
                  child: AnimatedBuilder(
                    animation: _pulseCtrl,
                    builder: (context, _) {
                      final scale = 0.85 + (_pulseCtrl.value * 0.35);
                      return Stack(
                        alignment: Alignment.center,
                        children: [
                          Transform.scale(
                            scale: scale,
                            child: Container(
                              width: 11,
                              height: 11,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0xFF1689D5).withValues(
                                  alpha: 0.35 * (1 - _pulseCtrl.value * 0.4),
                                ),
                              ),
                            ),
                          ),
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: const Color(0xFF1689D5),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.surface,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Feed Entry Data Class ──────────────────────────────────────────────────
class _FeedEntry {
  final LinkModel? link;
  final AlbumModel? album;
  final PluginMediaItem? pluginItem;
  final PluginModel? plugin;

  _FeedEntry({this.link, this.album, this.pluginItem, this.plugin})
    : assert(link != null || album != null || pluginItem != null);

  String get uniqueKey {
    if (link != null) {
      final id = link!.id.isNotEmpty ? link!.id : link!.originalUrl;
      return 'link_$id';
    }
    if (album != null) {
      return 'album_${album!.id}';
    }
    final p = pluginItem!;
    final id = p.id.isNotEmpty ? p.id : p.originalUrl;
    return 'plugin_${p.pluginId}_$id';
  }

  /// Returns true if this entry represents a Movie, TV Series, or vertical portrait item.
  bool get isPortraitMovie {
    if (link != null) {
      final l = link!;
      if (l.isPortrait) return true;
      final cat = l.category.trim().toLowerCase();
      if (cat == 'movies' ||
          cat == 'movie' ||
          cat == 'series' ||
          cat == 'tv series' ||
          cat == 'anime') {
        return true;
      }
      final lowTitle = l.title.toLowerCase();
      final lowUrl = l.originalUrl.toLowerCase();
      final lowThumb = l.thumbnailUrl.toLowerCase();
      if (lowThumb.contains('portrait') ||
          lowUrl.contains('/shorts/') ||
          lowUrl.contains('/reel/') ||
          lowUrl.contains('tiktok') ||
          lowTitle.contains('movie') ||
          lowTitle.contains('season') ||
          l.id.startsWith('hd_') ||
          l.id.startsWith('framextv_') ||
          l.id.startsWith('vm_') ||
          l.id.startsWith('gaia_')) {
        return true;
      }
    } else if (album != null) {
      final a = album!;
      if (a.thumbnailIsPortrait) return true;
      final lowTitle = a.title.toLowerCase();
      final lowDesc = a.description.toLowerCase();
      if (lowTitle.contains('movie') ||
          lowTitle.contains('series') ||
          lowDesc.contains('movie') ||
          lowDesc.contains('series')) {
        return true;
      }
      final lowCover = a.coverUrl.toLowerCase();
      if (lowCover.contains('portrait') ||
          lowCover.contains('/shorts/') ||
          lowCover.contains('/reel/') ||
          lowCover.contains('tiktok')) {
        return true;
      }
    } else if (pluginItem != null) {
      final p = pluginItem!;
      final cat = p.category.trim().toLowerCase();
      if (cat == 'movies' ||
          cat == 'movie' ||
          cat == 'series' ||
          cat == 'tv series' ||
          cat == 'anime') {
        return true;
      }
      final pId = p.pluginId.toLowerCase();
      if (pId.contains('hdhub') ||
          pId.contains('framextv') ||
          pId.contains('vegamovie') ||
          pId.contains('gaiaflix')) {
        return true;
      }
      if (p.id.startsWith('hd_') ||
          p.id.startsWith('framextv_') ||
          p.id.startsWith('vm_') ||
          p.id.startsWith('gaia_')) {
        return true;
      }
    }
    return false;
  }
}

/// Clustered segment in the Public Feed (Portrait 2*2 Grid vs Landscape Cards)
class _FeedSectionData {
  final bool isPortrait;
  final List<_FeedEntry> entries;
  final int globalStartIndex;

  _FeedSectionData({
    required this.isPortrait,
    required this.entries,
    required this.globalStartIndex,
  });
}

/// Groups consecutive feed entries into Portrait Movie 2*2 Grid blocks and Landscape Card blocks
List<_FeedSectionData> _buildFeedSections(List<_FeedEntry> allEntries) {
  if (allEntries.isEmpty) return const [];
  final sections = <_FeedSectionData>[];
  bool? currentIsPortrait;
  List<_FeedEntry> currentList = [];
  int startIndex = 0;

  for (int i = 0; i < allEntries.length; i++) {
    final entry = allEntries[i];
    final isPort = entry.isPortraitMovie;
    if (currentIsPortrait == null) {
      currentIsPortrait = isPort;
      currentList.add(entry);
    } else if (currentIsPortrait == isPort) {
      currentList.add(entry);
    } else {
      sections.add(_FeedSectionData(
        isPortrait: currentIsPortrait,
        entries: currentList,
        globalStartIndex: startIndex,
      ));
      currentIsPortrait = isPort;
      currentList = [entry];
      startIndex = i;
    }
  }
  if (currentList.isNotEmpty && currentIsPortrait != null) {
    sections.add(_FeedSectionData(
      isPortrait: currentIsPortrait,
      entries: currentList,
      globalStartIndex: startIndex,
    ));
  }
  return sections;
}

// ── Public Feed Active Plugins Sub-Header Widget ───────────────────────────
class _PublicFeedPluginsSubHeader extends StatelessWidget {
  final List<PluginModel> activePlugins;
  final String selectedFilter;
  final bool isLoadingPlugins;
  final ValueChanged<String> onSelectFilter;
  final VoidCallback onManagePlugins;

  const _PublicFeedPluginsSubHeader({
    required this.activePlugins,
    required this.selectedFilter,
    required this.isLoadingPlugins,
    required this.onSelectFilter,
    required this.onManagePlugins,
  });

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final isDesktop = ResponsiveUtil.isDesktop(context);
    final visiblePlugins = activePlugins
        .where((p) => !p.isDailyMotion && !p.isArchiveOrg)
        .toList();

    return Container(
      margin: const EdgeInsets.only(top: 0, bottom: 8),
      height: 33,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(
          horizontal: isDesktop
              ? ResponsiveUtil.horizontalPadding(context)
              : 14,
        ),
        physics: const BouncingScrollPhysics(),
        children: [
          // 1. "All" Pill
          _buildPill(
            context: context,
            theme: theme,
            id: 'all',
            label: "All",
            icon: Icons.auto_awesome_rounded,
            isSelected: selectedFilter == 'all',
            accentColor: theme.primaryColor,
            onTap: () => onSelectFilter('all'),
          ),

          const SizedBox(width: 6),

          // 2. "Public Posts" Pill
          _buildPill(
            context: context,
            theme: theme,
            id: 'public_posts',
            label: "Public Posts",
            icon: Icons.public_rounded,
            isSelected: selectedFilter == 'public_posts',
            accentColor: theme.primaryColor,
            onTap: () => onSelectFilter('public_posts'),
          ),

          const SizedBox(width: 6),

          // 3. Each Enabled Plugin Pill (excluding Dailymotion & Archive.org)
          for (final plugin in visiblePlugins) ...[
            _buildPluginPill(
              context: context,
              theme: theme,
              plugin: plugin,
              isSelected: selectedFilter == plugin.id,
              onTap: () => onSelectFilter(plugin.id),
            ),
            const SizedBox(width: 6),
          ],

          // 4. Manage Plugins Button / Shortcut
          _buildManagePill(context, theme),
        ],
      ),
    );
  }

  Widget _buildPill({
    required BuildContext context,
    required ThemeProvider theme,
    required String id,
    required String label,
    required IconData icon,
    required bool isSelected,
    required Color accentColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
        decoration: BoxDecoration(
          color: isSelected
              ? accentColor.withValues(alpha: 0.18)
              : theme.cardBgColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? accentColor.withValues(alpha: 0.85)
                : theme.glassBorderColor.withValues(alpha: 0.6),
            width: isSelected ? 1.4 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: accentColor.withValues(alpha: 0.28),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 12.5,
              color: isSelected ? accentColor : AppColors.textSecondary,
            ),
            const SizedBox(width: 4.5),
            Text(
              label,
              style: TextStyle(
                color: isSelected
                    ? (theme.isLightMode ? accentColor : AppColors.textPrimary)
                    : AppColors.textSecondary,
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                letterSpacing: 0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPluginPill({
    required BuildContext context,
    required ThemeProvider theme,
    required PluginModel plugin,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final Color accentColor = theme.primaryColor;
    IconData icon = Icons.extension_rounded;

    if (plugin.isHdhub) {
      icon = Icons.movie_filter_rounded;
    } else if (plugin.isIptv) {
      icon = Icons.live_tv_rounded;
    } else if (plugin.isVegaMovies) {
      icon = Icons.hd_rounded;
    } else if (plugin.isGaiaFlix) {
      icon = Icons.video_library_rounded;
    } else if (plugin.isFrameXTV) {
      icon = Icons.movie_filter_rounded;
    } else if (plugin.isHotPic) {
      icon = Icons.photo_library_rounded;
    } else if (plugin.isKamaBaba) {
      icon = Icons.play_circle_fill_rounded;
    } else if (plugin.isMydesi) {
      icon = Icons.local_fire_department_rounded;
    } else if (plugin.isDesi49) {
      icon = Icons.bolt_rounded;
    } else if (plugin.isTikPorn) {
      icon = Icons.video_collection_rounded;
    } else if (plugin.isPWStudy) {
      icon = Icons.school_rounded;
    }

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
        decoration: BoxDecoration(
          color: isSelected
              ? accentColor.withValues(alpha: 0.18)
              : theme.cardBgColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? accentColor.withValues(alpha: 0.85)
                : theme.glassBorderColor.withValues(alpha: 0.6),
            width: isSelected ? 1.4 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: accentColor.withValues(alpha: 0.28),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Live dot indicator
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected
                    ? accentColor
                    : accentColor.withValues(alpha: 0.6),
                boxShadow: isSelected
                    ? [
                        BoxShadow(
                          color: accentColor.withValues(alpha: 0.6),
                          blurRadius: 3,
                        ),
                      ]
                    : null,
              ),
            ),
            const SizedBox(width: 5),
            Icon(
              icon,
              size: 12.5,
              color: isSelected ? accentColor : AppColors.textSecondary,
            ),
            const SizedBox(width: 4.5),
            Text(
              plugin.cleanDisplayName,
              style: TextStyle(
                color: isSelected
                    ? (theme.isLightMode ? accentColor : AppColors.textPrimary)
                    : AppColors.textSecondary,
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                letterSpacing: 0.1,
              ),
            ),
            if (isLoadingPlugins) ...[
              const SizedBox(width: 4.5),
              SizedBox(
                width: 9,
                height: 9,
                child: CircularProgressIndicator(
                  strokeWidth: 1.2,
                  valueColor: AlwaysStoppedAnimation<Color>(accentColor),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildManagePill(BuildContext context, ThemeProvider theme) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onManagePlugins();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
        decoration: BoxDecoration(
          color: theme.cardBgColor.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: theme.glassBorderColor.withValues(alpha: 0.4),
            width: 1.0,
            style: BorderStyle.solid,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.tune_rounded, size: 12, color: AppColors.textMuted),
            const SizedBox(width: 4),
            Text(
              "Manage",
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// â”€â”€ Staggered Fade+Slide Animation Wrapper â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class _PinterestSkeletonCard extends StatefulWidget {
  final double aspectRatio;
  const _PinterestSkeletonCard({required this.aspectRatio});

  @override
  State<_PinterestSkeletonCard> createState() => _PinterestSkeletonCardState();
}

class _PinterestSkeletonCardState extends State<_PinterestSkeletonCard>
    with SingleTickerProviderStateMixin {
  AnimationController? _localCtrl;

  @override
  void dispose() {
    _localCtrl?.dispose();
    super.dispose();
  }

  AnimationController _getOrCreateLocalController() {
    return _localCtrl ??= AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  Widget build(BuildContext context) {
    final scopedAnim = ShimmerScope.maybeOf(context);
    final Animation<double> activeAnim =
        scopedAnim ?? _getOrCreateLocalController();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = isDark ? const Color(0xFF171A26) : Colors.grey.shade200;
    final highlight = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.white.withValues(alpha: 0.8);

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: AspectRatio(
              aspectRatio: widget.aspectRatio,
              child: AnimatedBuilder(
                animation: activeAnim,
                builder: (context, _) {
                  final double t = scopedAnim != null
                      ? ((activeAnim.value + 1.5) / 4.0).clamp(0.0, 1.0)
                      : activeAnim.value;
                  final slide = (t * 2.4) - 1.2;
                  return Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment(slide - 0.8, -0.3),
                        end: Alignment(slide + 0.8, 0.3),
                        colors: [base, highlight, base],
                        stops: const [0.0, 0.5, 1.0],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          SizedBox(
            height: 26,
            child: Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Container(
                  width: 18,
                  height: 5,
                  decoration: BoxDecoration(
                    color: base,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedItemAnimator extends StatefulWidget {
  final int index;
  final Widget child;
  const _FeedItemAnimator({super.key, required this.index, required this.child});

  @override
  State<_FeedItemAnimator> createState() => _FeedItemAnimatorState();
}

class _FeedItemAnimatorState extends State<_FeedItemAnimator>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;
  Animation<double>? _opacity;
  Animation<Offset>? _slide;
  Animation<double>? _scale;

  @override
  void initState() {
    super.initState();
    // Only animate the first 8 items on initial load; items >= 8 skip animation entirely
    if (widget.index < 8) {
      final delay = Duration(milliseconds: widget.index * 40);
      _ctrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 320),
      );
      _opacity = CurvedAnimation(
        parent: _ctrl!,
        curve: const Interval(0.0, 0.8, curve: Curves.easeOut),
      );
      _slide = Tween<Offset>(
        begin: const Offset(0, 0.04),
        end: Offset.zero,
      ).animate(CurvedAnimation(
        parent: _ctrl!,
        curve: Curves.fastEaseInToSlowEaseOut,
      ));
      _scale = Tween<double>(begin: 0.95, end: 1.0).animate(
        CurvedAnimation(
          parent: _ctrl!,
          curve: Curves.easeOutCubic,
        ),
      );
      Future.delayed(delay, () {
        if (mounted && _ctrl != null) _ctrl!.forward();
      });
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.index >= 8 ||
        _ctrl == null ||
        _opacity == null ||
        _slide == null ||
        _scale == null) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _opacity!,
      child: SlideTransition(
        position: _slide!,
        child: ScaleTransition(
          scale: _scale!,
          child: widget.child,
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// CNEVOZ SCREENSHOT 3 EXACT SYSTEMATIC HOME SCREEN WIDGETS
// ═══════════════════════════════════════════════════════════════════════════

class _CategoryItem {
  final String id;
  final String label;
  final IconData icon;
  final bool isSelected;

  const _CategoryItem({
    required this.id,
    required this.label,
    required this.icon,
    required this.isSelected,
  });
}

/// 1. Categories Icons Row (All, Movies, Series, Anime, Live, Party)
class _CnevozCategoryIconsRow extends StatelessWidget {
  final String selectedCategory;
  final ValueChanged<String> onSelectCategory;

  const _CnevozCategoryIconsRow({
    required this.selectedCategory,
    required this.onSelectCategory,
  });

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final items = [
      _CategoryItem(
        id: "All",
        label: "Home",
        icon: Icons.home_rounded,
        isSelected: selectedCategory == "All",
      ),
      _CategoryItem(
        id: "Movies",
        label: "Movies",
        icon: Icons.movie_creation_outlined,
        isSelected: selectedCategory == "Movies",
      ),
      _CategoryItem(
        id: "Series",
        label: "Series",
        icon: Icons.tv_rounded,
        isSelected: selectedCategory == "Series",
      ),
      _CategoryItem(
        id: "Anime",
        label: "Anime",
        icon: Icons.sports_esports_outlined,
        isSelected: selectedCategory == "Anime",
      ),
      _CategoryItem(
        id: "Live",
        label: "Live",
        icon: Icons.live_tv_outlined,
        isSelected: selectedCategory == "Live",
      ),
      _CategoryItem(
        id: "Party",
        label: "Party",
        icon: Icons.celebration_rounded,
        isSelected: selectedCategory == "Party",
      ),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: items.map((item) {
          final isSelected = item.isSelected;
          final activeBg = theme.isLightTheme
              ? theme.primaryColor.withValues(alpha: 0.16)
              : theme.primaryColor.withValues(alpha: 0.22);
          final inactiveBg = AppColors.cardBg;
          final activeBorder = theme.isLightTheme
              ? theme.primaryColor.withValues(alpha: 0.40)
              : theme.primaryColor.withValues(alpha: 0.55);
          final inactiveBorder = AppColors.glassBorder;
          final activeColor = theme.primaryColor;
          final inactiveColor = AppColors.textSecondary;
          final textColor = isSelected
              ? AppColors.textPrimary
              : AppColors.textSecondary;

          return AnimatedPressable(
            scaleFactor: 0.90,
            borderRadius: BorderRadius.circular(16),
            onTap: () => onSelectCategory(item.id),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedScale(
                  scale: isSelected ? 1.06 : 1.0,
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: isSelected ? activeBg : inactiveBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isSelected ? activeBorder : inactiveBorder,
                        width: isSelected ? 1.5 : 1.0,
                      ),
                      boxShadow: [
                        if (isSelected)
                          BoxShadow(
                            color: activeColor.withValues(alpha: 0.35),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          )
                        else if (theme.isLightTheme)
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                      ],
                    ),
                    child: Center(
                      child: Icon(
                        item.icon,
                        color: isSelected ? activeColor : inactiveColor,
                        size: isSelected ? 23 : 21,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  item.label,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 11.5,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _ContinueWatchingData {
  final String title;
  final String subtitle;
  final double progress;
  final String imageUrl;
  final String? videoUrl;
  final LinkModel? link;

  const _ContinueWatchingData({
    required this.title,
    required this.subtitle,
    required this.progress,
    required this.imageUrl,
    this.videoUrl,
    this.link,
  });
}

/// Shared helper to merge local WatchHistoryService entries with provider history
List<LinkModel> _mergeWatchHistory(
  List<WatchEntry> localEntries,
  List<LinkModel> providerHistory,
) {
  final syncLocal = WatchHistoryService.getDedupedEntriesSync(includeTemp: true);
  final activeLocal = (syncLocal.isEmpty && providerHistory.isEmpty)
      ? <WatchEntry>[]
      : (localEntries.isNotEmpty ? localEntries : syncLocal);

  final Map<String, LinkModel> mergedHistoryMap = {};
  for (final e in activeLocal) {
    if (e.title.isNotEmpty || e.originalUrl.isNotEmpty) {
      final lm = e.toLinkModel();
      final key = lm.id.isNotEmpty ? lm.id : lm.originalUrl;
      if (key.isNotEmpty) mergedHistoryMap[key] = lm;
    }
  }
  for (final l in providerHistory) {
    final key = l.id.isNotEmpty ? l.id : l.originalUrl;
    if (key.isNotEmpty && !mergedHistoryMap.containsKey(key)) {
      mergedHistoryMap[key] = l;
    }
  }
  return mergedHistoryMap.values.take(12).toList();
}

/// 2. Continue Watching Horizontal Cards Section (Isolated Watch History Observer)
class _CnevozContinueWatchingSection extends StatefulWidget {
  final ValueNotifier<int> refreshSignal;
  final double topSpacing;
  final ValueChanged<LinkModel> onOpenLink;

  const _CnevozContinueWatchingSection({
    required this.refreshSignal,
    required this.topSpacing,
    required this.onOpenLink,
  });

  @override
  State<_CnevozContinueWatchingSection> createState() =>
      _CnevozContinueWatchingSectionState();
}

class _CnevozContinueWatchingSectionState
    extends State<_CnevozContinueWatchingSection> {
  List<WatchEntry> _localHistory =
      WatchHistoryService.getDedupedEntriesSync(includeTemp: true);

  @override
  void initState() {
    super.initState();
    WatchHistoryService.onHistoryChanged.addListener(_onHistoryChanged);
    widget.refreshSignal.addListener(_reloadHistory);
    _reloadHistory();
  }

  @override
  void dispose() {
    WatchHistoryService.onHistoryChanged.removeListener(_onHistoryChanged);
    widget.refreshSignal.removeListener(_reloadHistory);
    super.dispose();
  }

  void _onHistoryChanged() {
    if (!mounted) return;
    setState(() {
      _localHistory = WatchHistoryService.getDedupedEntriesSync(
        includeTemp: true,
      );
    });
    _reloadHistory();
  }

  Future<void> _reloadHistory() async {
    try {
      final entries = await WatchHistoryService.loadDeduped(includeTemp: true);
      if (mounted) {
        setState(() => _localHistory = entries);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final providerHistory = context.select<LinkProvider, List<LinkModel>>(
      (p) => p.watchHistoryLinks,
    );
    final history = _mergeWatchHistory(_localHistory, providerHistory);
    if (history.isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = context.watch<ThemeProvider>();

    // Process real user watch history items systematically
    final List<_ContinueWatchingData> cards = [];

    for (final link in history) {
      final entry = WatchHistoryService.getCachedEntry(
        link.id,
        originalUrl: link.originalUrl,
      );

      final displayTitle = link.cleanTitle.isNotEmpty
          ? link.cleanTitle
          : link.title;

      String subtitle = "Continue watching";
      double progress = 0.45;

      if (entry != null && entry.totalDurationMs > 0) {
        final leftMs = entry.totalDurationMs - entry.positionMs;
        if (leftMs > 0) {
          final leftMins = (leftMs / 60000).ceil();
          subtitle = "$leftMins min left";
        } else {
          subtitle = "Completed";
        }
        progress = (entry.positionMs / entry.totalDurationMs).clamp(0.04, 1.0);
      } else if (link.duration != null && link.duration!.trim().isNotEmpty) {
        subtitle = "${link.duration!.trim()} • Resume";
      }

      // Try extracting Season/Episode from title if present (e.g. S1 E2, Ep 4, etc.)
      final epRegex = RegExp(r'(S\d+\s*E\d+|EP?\s*\d+)', caseSensitive: false);
      final match = epRegex.firstMatch(displayTitle);
      if (match != null) {
        subtitle = "${match.group(0)!.toUpperCase()} • $subtitle";
      }

      cards.add(
        _ContinueWatchingData(
          title: displayTitle,
          subtitle: subtitle,
          progress: progress,
          imageUrl: link.thumbnailUrl,
          videoUrl: link.extractedMp4Url ?? link.originalUrl,
          link: link,
        ),
      );
    }

    if (cards.isEmpty) {
      return const SizedBox.shrink();
    }

    final accentActionColor = theme.primaryColor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(height: widget.topSpacing),
        // Section Header Row
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Continue Watching",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: theme.textPrimaryColor,
                  letterSpacing: -0.2,
                ),
              ),
              GestureDetector(
                onTap: () {
                  AppRouter.push(
                    context,
                    const HistoryScreen(),
                  ).then((_) => _reloadHistory());
                },
                behavior: HitTestBehavior.opaque,
                child: Row(
                  children: [
                    Text(
                      "See All",
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: accentActionColor,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: accentActionColor,
                      size: 16,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Cards horizontal scroll
        SizedBox(
          height: 162,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: cards.length,
            itemBuilder: (context, index) {
              final item = cards[index];
              return AnimatedPressable(
                scaleFactor: 0.96,
                borderRadius: BorderRadius.circular(18),
                onTap: () {
                  if (item.link != null) {
                    widget.onOpenLink(item.link!);
                  }
                },
                child: Container(
                  width: 260,
                  margin: const EdgeInsets.only(right: 14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    color: const Color(0xFF111827),
                    border: Border.all(
                      color: theme.glassBorderColor.withValues(alpha: 0.5),
                      width: 0.8,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.14),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        FastNetworkImage(
                          imageUrl: item.imageUrl,
                          videoUrl: item.videoUrl,
                          fit: BoxFit.cover,
                          showFullWithBlur: false,
                          enhanceQuality: false,
                          memCacheWidth: 480,
                        ),
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.black.withValues(alpha: 0.30),
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: 0.65),
                                  Colors.black.withValues(alpha: 0.94),
                                ],
                                stops: const [0.0, 0.35, 0.65, 1.0],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 10,
                          right: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.2),
                                width: 0.5,
                              ),
                            ),
                            child: const Text(
                              "HD",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 10,
                          right: 12,
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.primary.withValues(alpha: 0.9),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black45,
                                  blurRadius: 6,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 10,
                          left: 12,
                          right: 12,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.1,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                item.subtitle,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.80),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 7),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(2),
                                child: Container(
                                  height: 3,
                                  color: Colors.white24,
                                  child: FractionallySizedBox(
                                    alignment: Alignment.centerLeft,
                                    widthFactor: item.progress,
                                    child: Container(
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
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

/// 3. Trending Now Section (Powered by FrameXTV & HDHub)
class _CnevozTrendingNowSection extends StatefulWidget {
  const _CnevozTrendingNowSection();

  @override
  State<_CnevozTrendingNowSection> createState() =>
      _CnevozTrendingNowSectionState();
}

class _CnevozTrendingNowSectionState extends State<_CnevozTrendingNowSection> {
  List<FrameXTVItem> _frameXItems = [];
  bool _isLoadingFrameX = true;
  String _selectedFilter = 'All'; // 'All', 'FrameX', 'HDHub'

  @override
  void initState() {
    super.initState();
    _loadFrameXTrending();
  }

  Future<void> _loadFrameXTrending() async {
    try {
      final items = await FrameXTVService.instance.fetchTrending(page: 1);
      if (mounted) {
        setState(() {
          _frameXItems = items;
          _isLoadingFrameX = false;
        });
      }
    } catch (e) {
      debugPrint("FrameXTV trending load error in Home: $e");
      if (mounted) {
        setState(() => _isLoadingFrameX = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final hdProv = context.watch<HdMoviesProvider>();
    final hdItems = hdProv.trending.isNotEmpty
        ? hdProv.trending
        : hdProv.catalog.take(12).toList();

    final isDesktop = ResponsiveUtil.isDesktop(context);
    final cardWidth = isDesktop ? 144.0 : 126.0;
    final posterHeight = isDesktop ? 204.0 : 178.0;
    final listHeight = isDesktop ? 258.0 : 228.0;
    final accentActionColor = theme.primaryColor;

    // Combine or filter items based on _selectedFilter
    final List<_TrendingItemEntry> displayItems = [];

    if (_selectedFilter == 'FrameX') {
      for (final fx in _frameXItems) {
        displayItems.add(_TrendingItemEntry.fromFrameX(fx));
      }
    } else if (_selectedFilter == 'HDHub') {
      for (final hd in hdItems) {
        displayItems.add(_TrendingItemEntry.fromHdHub(hd));
      }
    } else {
      // 'All' mode: Interleave FrameX and HDHub (FrameX first, then HDHub)
      final maxLen = _frameXItems.length > hdItems.length
          ? _frameXItems.length
          : hdItems.length;
      for (int i = 0; i < maxLen; i++) {
        if (i < _frameXItems.length) {
          displayItems.add(_TrendingItemEntry.fromFrameX(_frameXItems[i]));
        }
        if (i < hdItems.length) {
          displayItems.add(_TrendingItemEntry.fromHdHub(hdItems[i]));
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Header Row
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.local_fire_department_rounded,
                      color: Color(0xFFEF4444),
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    "Trending Now",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: theme.textPrimaryColor,
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
              ),
              GestureDetector(
                onTap: () {
                  if (_selectedFilter == 'HDHub') {
                    AppRouter.push(context, const HdMoviesScreen());
                  } else {
                    AppRouter.push(
                      context,
                      const FrameXTVCatalogScreen(
                        initialCategory: FrameXTVCategoryType.movies,
                      ),
                    );
                  }
                },
                behavior: HitTestBehavior.opaque,
                child: Row(
                  children: [
                    Text(
                      "See All",
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: accentActionColor,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: accentActionColor,
                      size: 16,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 10),

        // Source Filter Chips: [ 🔥 All, ⚡ FrameX (4K), 🎬 HD Hub ]
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              _buildFilterChip(
                label: "All Trending",
                icon: Icons.trending_up_rounded,
                selected: _selectedFilter == 'All',
                theme: theme,
                onTap: () => setState(() => _selectedFilter = 'All'),
              ),
              const SizedBox(width: 8),
              _buildFilterChip(
                label: "FrameX Streams",
                icon: Icons.movie_filter_rounded,
                selected: _selectedFilter == 'FrameX',
                theme: theme,
                accentColor: const Color(0xFF6366F1),
                onTap: () => setState(() => _selectedFilter = 'FrameX'),
              ),
              const SizedBox(width: 8),
              _buildFilterChip(
                label: "HD Hub",
                icon: Icons.hd_rounded,
                selected: _selectedFilter == 'HDHub',
                theme: theme,
                accentColor: const Color(0xFFE50914),
                onTap: () => setState(() => _selectedFilter = 'HDHub'),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Trending Items or Loading Shimmer
        if (displayItems.isEmpty && _isLoadingFrameX)
          SizedBox(
            height: listHeight,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: 6,
              itemBuilder: (context, index) {
                return SkeletonTrendingCard(
                  cardWidth: cardWidth,
                  posterHeight: posterHeight,
                );
              },
            ),
          )
        else if (displayItems.isNotEmpty)
          SizedBox(
            height: listHeight,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: displayItems.length,
              itemBuilder: (context, index) {
                final entry = displayItems[index];
                return AnimatedPressable(
                  scaleFactor: 0.95,
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    if (entry.isFrameX) {
                      AppRouter.push(
                        context,
                        FrameXTVDetailScreen(item: entry.frameXItem!),
                      );
                    } else if (entry.hdMediaItem != null) {
                      HdEpisodeQualitySheet.show(context, entry.hdMediaItem!);
                    }
                  },
                  child: Container(
                    width: cardWidth,
                    margin: const EdgeInsets.only(right: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Fixed Size Poster Card
                        Container(
                          height: posterHeight,
                          width: cardWidth,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            color: const Color(0xFF1F2937),
                            border: Border.all(
                              color: theme.isLightTheme
                                  ? const Color(0xFFE5E7EB)
                                  : theme.glassBorderColor,
                              width: 1.0,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.14),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(13),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                FastNetworkImage(
                                  imageUrl: entry.posterUrl,
                                  fit: BoxFit.cover,
                                  showFullWithBlur: false,
                                  memCacheWidth: 400,
                                ),
                                Positioned.fill(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Colors.transparent,
                                          Colors.black.withValues(alpha: 0.70),
                                        ],
                                        stops: const [0.55, 1.0],
                                      ),
                                    ),
                                  ),
                                ),
                                // Top Right Source/Quality Badge
                                Positioned(
                                  top: 6,
                                  right: 6,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: entry.badgeColor,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      entry.badge,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                                // Top Left Rating Badge
                                if (entry.rating.isNotEmpty &&
                                    entry.rating != '0' &&
                                    entry.rating != '0.0')
                                  Positioned(
                                    top: 6,
                                    left: 6,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4.5,
                                        vertical: 1.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFD97706)
                                            .withValues(alpha: 0.90),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.star_rounded,
                                            size: 10,
                                            color: Colors.white,
                                          ),
                                          const SizedBox(width: 1.5),
                                          Text(
                                            entry.rating,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 8.5,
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
                        const SizedBox(height: 6),
                        // Title
                        Text(
                          entry.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: theme.textPrimaryColor,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.1,
                          ),
                        ),
                        const SizedBox(height: 3),
                        // Year & Category Row
                        Row(
                          children: [
                            if (entry.year.isNotEmpty) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4.5,
                                  vertical: 1.2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceLight,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  entry.year,
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 5),
                            ],
                            Expanded(
                              child: Text(
                                entry.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: theme.textSecondaryColor,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          )
        else
          // Fallback if catalog failed to load
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.glassBorder,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.movie_filter_rounded,
                    color: accentActionColor,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      "Explore trending movies and series on FrameX & HDHub",
                      style: TextStyle(
                        color: theme.textSecondaryColor,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      _loadFrameXTrending();
                      hdProv.loadCatalog(refresh: true);
                    },
                    child: Text(
                      "Retry",
                      style: TextStyle(
                        color: accentActionColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildFilterChip({
    required String label,
    required IconData icon,
    required bool selected,
    required ThemeProvider theme,
    Color? accentColor,
    required VoidCallback onTap,
  }) {
    final activeColor = accentColor ?? theme.primaryColor;
    return AnimatedPressable(
      scaleFactor: 0.93,
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? activeColor.withValues(alpha: 0.18)
              : (theme.isLightTheme
                  ? const Color(0xFFF1F5F9)
                  : theme.cardBgColor),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? activeColor
                : (theme.isLightTheme
                    ? const Color(0xFFE2E8F0)
                    : theme.glassBorderColor),
            width: selected ? 1.2 : 1.0,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: activeColor.withValues(alpha: 0.25),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: selected ? activeColor : theme.textSecondaryColor,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? activeColor : theme.textSecondaryColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Unified entry model for the Trending Now carousel
class _TrendingItemEntry {
  final String title;
  final String posterUrl;
  final String rating;
  final String year;
  final String subtitle;
  final String badge;
  final Color badgeColor;
  final FrameXTVItem? frameXItem;
  final HdMediaItem? hdMediaItem;

  bool get isFrameX => frameXItem != null;

  _TrendingItemEntry({
    required this.title,
    required this.posterUrl,
    required this.rating,
    required this.year,
    required this.subtitle,
    required this.badge,
    required this.badgeColor,
    this.frameXItem,
    this.hdMediaItem,
  });

  factory _TrendingItemEntry.fromFrameX(FrameXTVItem item) {
    return _TrendingItemEntry(
      title: item.title,
      posterUrl: item.posterUrl,
      rating: item.ratingFormatted == 'NR' ? '' : item.ratingFormatted,
      year: item.year,
      subtitle: item.isTv ? "TV Series" : "FrameX Movie",
      badge: item.isTv ? "FrameX TV" : "FrameX 4K",
      badgeColor: const Color(0xFF6366F1),
      frameXItem: item,
    );
  }

  factory _TrendingItemEntry.fromHdHub(HdMediaItem item) {
    return _TrendingItemEntry(
      title: item.cleanTitle,
      posterUrl: item.posterUrl,
      rating: item.rating,
      year: item.year,
      subtitle: item.category.isNotEmpty
          ? item.category
          : (item.audioLanguage.isNotEmpty ? item.audioLanguage : "HD Movie"),
      badge: "HD",
      badgeColor: const Color(0xFF1F2937),
      hdMediaItem: item,
    );
  }
}

// ── Section Header Widget ──────────────────────────────────────────────
class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback? onViewAll;
  final String? actionLabel;
  final IconData? actionIcon;
  final bool isTrailingActionIcon;
  final EdgeInsetsGeometry? padding;

  const _SectionHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    this.onViewAll,
    this.actionLabel = "View All",
    this.actionIcon,
    this.isTrailingActionIcon = false,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding ?? const EdgeInsets.fromLTRB(16, 16, 16, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  color.withValues(alpha: 0.25),
                  color.withValues(alpha: 0.08),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: color.withValues(alpha: 0.35),
                width: 1,
              ),
            ),
            child: Center(child: Icon(icon, color: color, size: 16)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
                if (subtitle.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitle,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w400,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (onViewAll != null &&
              ((actionLabel != null && actionLabel!.isNotEmpty) ||
                  actionIcon != null))
            GestureDetector(
              onTap: onViewAll,
              child: Container(
                padding: (actionLabel != null && actionLabel!.isNotEmpty)
                    ? const EdgeInsets.symmetric(horizontal: 12, vertical: 6)
                    : const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular(
                    (actionLabel != null && actionLabel!.isNotEmpty) ? 18 : 12,
                  ),
                  border: Border.all(
                    color: color.withValues(alpha: 0.35),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.1),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (actionIcon != null && !isTrailingActionIcon) ...[
                      Icon(
                        actionIcon,
                        color: color,
                        size: (actionLabel != null && actionLabel!.isNotEmpty)
                            ? 13
                            : 18,
                      ),
                      if (actionLabel != null && actionLabel!.isNotEmpty)
                        const SizedBox(width: 5),
                    ],
                    if (actionLabel != null && actionLabel!.isNotEmpty)
                      Text(
                        actionLabel!,
                        style: TextStyle(
                          color: color,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    if (actionIcon != null && isTrailingActionIcon) ...[
                      if (actionLabel != null && actionLabel!.isNotEmpty)
                        const SizedBox(width: 4),
                      Icon(
                        actionIcon,
                        color: color,
                        size: (actionLabel != null && actionLabel!.isNotEmpty)
                            ? 16
                            : 18,
                      ),
                    ] else if (actionIcon == null &&
                        (actionLabel != null && actionLabel!.isNotEmpty)) ...[
                      const SizedBox(width: 4),
                      Icon(Icons.chevron_right_rounded, color: color, size: 15),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Portrait Scroll Card Widget (Recently Viewed History) ────────────
class _HorizontalCard extends StatefulWidget {
  final LinkModel link;
  final String badge;
  final IconData? badgeIcon;
  final Color badgeColor;
  final VoidCallback onTap;

  const _HorizontalCard({
    required this.link,
    required this.badge,
    this.badgeIcon,
    required this.badgeColor,
    required this.onTap,
  });

  @override
  State<_HorizontalCard> createState() => _HorizontalCardState();
}

class _HorizontalCardState extends State<_HorizontalCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final link = widget.link;
    final hasThumb = link.thumbnailUrl.isNotEmpty;

    // Retrieve cached watch progress from memory
    final entry = WatchHistoryService.getCachedEntry(
      link.id,
      originalUrl: link.originalUrl,
    );
    final progressPct = entry?.watchProgressPercentage ?? 0.0;
    final hasProgress = progressPct > 2.0 && progressPct < 96.0;

    // Formatted duration string
    String durationStr = '';
    if (entry != null && entry.totalDurationMs > 0) {
      final secs = (entry.totalDurationMs / 1000).round();
      final m = secs ~/ 60;
      final s = secs % 60;
      final h = m ~/ 60;
      final remM = m % 60;
      durationStr = h > 0
          ? '$h:${remM.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}'
          : '$m:${s.toString().padLeft(2, '0')}';
    } else if (link.duration != null && link.duration!.trim().isNotEmpty) {
      durationStr = link.duration!.trim();
    }

    final displayTitle = link.cleanTitle.isNotEmpty
        ? link.cleanTitle
        : link.title;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedPressable(
        scaleFactor: 0.95,
        borderRadius: BorderRadius.circular(18),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _isHovered ? 1.025 : 1.0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: Container(
            width: 136,
            height: 206,
            margin: const EdgeInsets.only(right: 12, bottom: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              color: AppColors.cardBg,
              border: Border.all(
                color: _isHovered
                    ? const Color(0xFF818CF8).withValues(alpha: 0.6)
                    : AppColors.glassBorder,
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: _isHovered
                      ? const Color(0xFF818CF8).withValues(alpha: 0.20)
                      : AppColors.shadowColor,
                  blurRadius: _isHovered ? 12 : 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // 1. Portrait Thumbnail / Cover
                  hasThumb
                      ? FastNetworkImage(
                          imageUrl: link.thumbnailUrl,
                          fit: BoxFit.cover,
                          showFullWithBlur: false,
                          enhanceQuality: false,
                          memCacheWidth: 400,
                        )
                      : _PlaceholderThumb(
                          color: widget.badgeColor,
                          title: displayTitle,
                        ),

                  // 2. Multi-Stop Gradient Scrim (Cinematic Contrast)
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.45),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.65),
                            Colors.black.withValues(alpha: 0.95),
                          ],
                          stops: const [0.0, 0.32, 0.65, 1.0],
                        ),
                      ),
                    ),
                  ),

                  // 3. Top Badges
                  // Top-Left: Status / Resume / History Pill
                  Positioned(
                    top: 7,
                    left: 7,
                    child: hasProgress
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF818CF8), Color(0xFF6366F1)],
                              ),
                              borderRadius: BorderRadius.circular(6),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black45,
                                  blurRadius: 4,
                                  offset: Offset(0, 1),
                                ),
                              ],
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.play_arrow_rounded,
                                  color: Colors.white,
                                  size: 10,
                                ),
                                SizedBox(width: 2),
                                Text(
                                  "RESUME",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: widget.badgeColor.withValues(alpha: 0.9),
                              borderRadius: BorderRadius.circular(6),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black45,
                                  blurRadius: 4,
                                  offset: Offset(0, 1),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  widget.badgeIcon ?? Icons.history_rounded,
                                  color: Colors.white,
                                  size: 10,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  widget.badge,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),

                  // Top-Right: Duration / HD Tag
                  if (durationStr.isNotEmpty || link.isExtracted)
                    Positioned(
                      top: 7,
                      right: 7,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.2),
                            width: 0.6,
                          ),
                        ),
                        child: Text(
                          durationStr.isNotEmpty ? durationStr : "HD",
                          style: TextStyle(
                            color: durationStr.isNotEmpty
                                ? Colors.white
                                : const Color(0xFF38BDF8),
                            fontSize: 8.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),

                  // 4. Smooth Hover-Only Play Indicator (Keeps Poster Artwork Clean)
                  if (_isHovered)
                    Center(
                      child: AnimatedScale(
                        scale: 1.05,
                        duration: const Duration(milliseconds: 180),
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.primary.withValues(alpha: 0.90),
                            border: Border.all(color: Colors.white, width: 1.2),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.4),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ),
                    ),

                  // 5. Bottom Metadata Block (Title + Watch Progress / Category)
                  Positioned(
                    bottom: 8,
                    left: 8,
                    right: 8,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          displayTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                            letterSpacing: 0.1,
                            shadows: [
                              Shadow(
                                color: Colors.black,
                                blurRadius: 4,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                        ),
                        if (hasProgress) ...[
                          const SizedBox(height: 5),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: LinearProgressIndicator(
                              value: (progressPct / 100.0).clamp(0.0, 1.0),
                              minHeight: 3,
                              backgroundColor: Colors.white24,
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                Color(0xFF818CF8),
                              ),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                "${progressPct.toInt()}% watched",
                                style: const TextStyle(
                                  color: Color(0xFF818CF8),
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (durationStr.isNotEmpty)
                                Text(
                                  durationStr,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.6),
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                            ],
                          ),
                        ] else ...[
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(
                                Icons.play_circle_outline_rounded,
                                size: 10,
                                color: Colors.white.withValues(alpha: 0.6),
                              ),
                              const SizedBox(width: 3),
                              Expanded(
                                child: Text(
                                  link.category.isNotEmpty &&
                                          link.category != 'Other'
                                      ? link.category
                                      : 'Stream',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.65),
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Isolated Favourite Channels Section (watches FavouriteChannelsProvider only)
class _FavouriteChannelsSliverSection extends StatelessWidget {
  final ValueChanged<ChannelModel> onOpenChannel;
  const _FavouriteChannelsSliverSection({required this.onOpenChannel});

  @override
  Widget build(BuildContext context) {
    final favouriteChannels = context.select<FavouriteChannelsProvider, List<ChannelModel>>(
      (p) => p.favourites,
    );
    if (favouriteChannels.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _SectionHeader(
          icon: Icons.favorite_rounded,
          title: "Favourite Channels",
          subtitle: "${favouriteChannels.length} saved channels",
          color: const Color(0xFFF43F5E),
        ),
        SizedBox(
          height: 110,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(left: 14, right: 6),
            itemCount: favouriteChannels.length,
            itemBuilder: (context, index) {
              final ch = favouriteChannels[index];
              return _FavChannelCard(
                channel: ch,
                onTap: () => onOpenChannel(ch),
              );
            },
          ),
        ),
        const SizedBox(height: 6),
      ],
    );
  }
}

/// Isolated Desktop Recently Viewed Section (watches watchHistoryLinks only)
class _DesktopRecentlyViewedSection extends StatefulWidget {
  final ValueNotifier<int> refreshSignal;
  final ValueChanged<LinkModel> onOpenLink;
  const _DesktopRecentlyViewedSection({
    required this.refreshSignal,
    required this.onOpenLink,
  });

  @override
  State<_DesktopRecentlyViewedSection> createState() =>
      _DesktopRecentlyViewedSectionState();
}

class _DesktopRecentlyViewedSectionState
    extends State<_DesktopRecentlyViewedSection> {
  List<WatchEntry> _localHistory =
      WatchHistoryService.getDedupedEntriesSync(includeTemp: true);

  @override
  void initState() {
    super.initState();
    WatchHistoryService.onHistoryChanged.addListener(_onHistoryChanged);
    widget.refreshSignal.addListener(_reloadHistory);
  }

  @override
  void dispose() {
    WatchHistoryService.onHistoryChanged.removeListener(_onHistoryChanged);
    widget.refreshSignal.removeListener(_reloadHistory);
    super.dispose();
  }

  void _onHistoryChanged() {
    if (!mounted) return;
    setState(() {
      _localHistory = WatchHistoryService.getDedupedEntriesSync(
        includeTemp: true,
      );
    });
  }

  Future<void> _reloadHistory() async {
    try {
      final entries = await WatchHistoryService.loadDeduped(includeTemp: true);
      if (mounted) {
        setState(() => _localHistory = entries);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final providerHistory = context.select<LinkProvider, List<LinkModel>>(
      (p) => p.watchHistoryLinks,
    );
    final history = _mergeWatchHistory(_localHistory, providerHistory);
    if (history.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _SectionHeader(
          icon: Icons.history_rounded,
          title: "Recently Viewed",
          subtitle: "${history.length} recent streams",
          color: const Color(0xFF818CF8),
          actionLabel: "History",
          actionIcon: Icons.history_rounded,
          onViewAll: () => AppRouter.push(context, const HistoryScreen()),
        ),
        SizedBox(
          height: 220,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(left: 14, right: 6),
            itemCount: history.length,
            itemBuilder: (context, index) => _HorizontalCard(
              link: history[index],
              badge: "RECENT",
              badgeIcon: Icons.history_rounded,
              badgeColor: const Color(0xFF818CF8),
              onTap: () => widget.onOpenLink(history[index]),
            ),
          ),
        ),
        const SizedBox(height: 6),
      ],
    );
  }
}

// ── Placeholder Thumbnail ─────────────────────────────────────────────
class _PlaceholderThumb extends StatelessWidget {
  final Color color;
  final String? title;
  const _PlaceholderThumb({required this.color, this.title});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF1E1E2E),
            color.withValues(alpha: 0.25),
            const Color(0xFF0F0F1A),
          ],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                shape: BoxShape.circle,
                border: Border.all(
                  color: color.withValues(alpha: 0.3),
                  width: 1,
                ),
              ),
              child: Icon(
                Icons.movie_creation_outlined,
                color: color,
                size: 26,
              ),
            ),
            if (title != null && title!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  title!,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.7),
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Favourite Channel Card ────────────────────────────────────────────
class _FavChannelCard extends StatefulWidget {
  final ChannelModel channel;
  final VoidCallback onTap;

  const _FavChannelCard({required this.channel, required this.onTap});

  @override
  State<_FavChannelCard> createState() => _FavChannelCardState();
}

class _FavChannelCardState extends State<_FavChannelCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedPressable(
        scaleFactor: 0.94,
        borderRadius: BorderRadius.circular(16),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          transform: _isHovered
              ? Matrix4.translationValues(0.0, -3.0, 0.0)
              : Matrix4.identity(),
          width: 106,
          margin: const EdgeInsets.only(right: 12, bottom: 4),
          decoration: BoxDecoration(
            color: _isHovered ? AppColors.surfaceLight : AppColors.cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _isHovered
                  ? Colors.orangeAccent.withValues(alpha: 0.8)
                  : AppColors.glassBorder,
              width: _isHovered ? 1.4 : 0.8,
            ),
            boxShadow: [
              BoxShadow(
                color: _isHovered
                    ? Colors.orange.withValues(alpha: 0.25)
                    : AppColors.shadowColor,
                blurRadius: _isHovered ? 12 : 6,
                offset: _isHovered ? const Offset(0, 5) : const Offset(0, 3),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 10,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.glassBorder,
                            width: 0.8,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: FastNetworkImage(
                            imageUrl: widget.channel.logoUrl,
                            width: 46,
                            height: 46,
                            memCacheWidth: 100,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.channel.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _isHovered
                              ? Colors.orangeAccent
                              : AppColors.textPrimary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFF2A2A), Color(0xFFB70000)],
                      ),
                      borderRadius: BorderRadius.circular(5),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.redAccent.withValues(alpha: 0.4),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.circle, color: Colors.white, size: 3.5),
                        SizedBox(width: 2.5),
                        Text(
                          "LIVE",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 7.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.4,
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
      ),
    );
  }
}

// ── Quick Feature Navigation Grid Widget ─────────────────────────────
class _HomeNavigationGrid extends StatefulWidget {
  final void Function(int)? onSelectTab;
  const _HomeNavigationGrid({this.onSelectTab});

  @override
  State<_HomeNavigationGrid> createState() => _HomeNavigationGridState();
}

class _HomeNavigationGridState extends State<_HomeNavigationGrid> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final albumProvider = context.watch<AlbumProvider>();
    final linkProvider = context.watch<LinkProvider>();
    final isDesktop = ResponsiveUtil.isDesktop(context);
    final double hPad = ResponsiveUtil.horizontalPadding(context);
    final width = MediaQuery.sizeOf(context).width;

    final allAlbumsSet = <String>{
      ...albumProvider.publicAlbums.map((a) => a.id),
      ...albumProvider.userAlbums.map((a) => a.id),
    };
    final userAlbumCount = allAlbumsSet.length;
    final currentUserId = context.watch<AuthProvider>().userModel.uid;
    final extractedCount = linkProvider.uploadedLinks
        .where((l) => l.userId == currentUserId && !LinkModel.isTempId(l.id))
        .length;

    final pluginProv = context.watch<PluginProvider>();
    final isPWStudyActive =
        pluginProv.isPluginActive('in.stream.pwstudy') ||
        pluginProv.activePlugins.any((p) => p.isPWStudy);

    // 1. Primary 2 Default Feature Cards (HD Movies & Direct Chats)
    final hdMoviesCard = _BigFeatureCard(
      title: "HD Movies",
      subtitle: "4K & 1080p Streams",
      icon: Icons.movie_filter_rounded,
      badgeText: "Direct CDN",
      gradientColors: const [Color(0xFFE50914)],
      onTap: () {
        AppRouter.push(
          context,
          const FrameXTVCatalogScreen(
            initialCategory: FrameXTVCategoryType.movies,
          ),
        );
      },
    );

    final directChatsCard = _BigFeatureCard(
      title: "Direct Chats",
      subtitle: "E2EE Encrypted",
      icon: Icons.chat_rounded,
      badgeText: "Chat & Call",
      gradientColors: const [Color(0xFF38BDF8)],
      onTap: () {
        if (widget.onSelectTab != null) {
          widget.onSelectTab!(1);
        } else {
          AppRouter.push(context, const DirectChatListScreen());
        }
      },
    );

    // 2. Extra Feature Cards (Revealed on View More)
    final pwCoursesCard = _BigFeatureCard(
      title: "PW Courses",
      subtitle: "Live Batches & DPPs",
      icon: Icons.school_rounded,
      badgeText: "PW Live",
      gradientColors: const [Color(0xFF6366F1)],
      onTap: () {
        AppRouter.push(context, const StudyHomeScreen());
      },
    );

    final albumsCard = _BigFeatureCard(
      title: "Albums",
      subtitle: "$userAlbumCount Collections",
      icon: Icons.folder_special_rounded,
      badgeText: "Public & Private",
      gradientColors: const [Color(0xFF8B5CF6)],
      onTap: () {
        AppRouter.push(context, const AlbumsScreen());
      },
    );

    final recentAddedCard = _BigFeatureCard(
      title: "Recent Added",
      subtitle: "$extractedCount Extracted",
      icon: Icons.flash_on_rounded,
      badgeText: "Direct MP4s",
      gradientColors: const [Color(0xFF10B981)],
      onTap: () {
        if (widget.onSelectTab != null) {
          widget.onSelectTab!(8);
        } else {
          AppRouter.push(context, const ExtractedLinksScreen());
        }
      },
    );

    final watchPartyCard = _BigFeatureCard(
      title: "Watch Party",
      subtitle: "Live Stream Sync",
      icon: Icons.celebration_rounded,
      badgeText: "Party Room",
      gradientColors: const [Color(0xFFF97316)],
      onTap: () {
        AppRouter.push(context, const WatchPartyLobbyScreen());
      },
    );

    final liveTvCard = _BigFeatureCard(
      title: "Live TV Channels",
      subtitle: "300+ Live Channels",
      icon: Icons.live_tv_rounded,
      badgeText: "Live Stream",
      gradientColors: const [Color(0xFFFF8C00)],
      onTap: () {
        AppRouter.push(context, const LiveTvScreen());
      },
    );

    final pluginsCard = _BigFeatureCard(
      title: "Plugins & Extensions",
      subtitle: "Community Scrapers",
      icon: Icons.extension_rounded,
      badgeText: "Public Git",
      gradientColors: const [Color(0xFF6366F1)],
      onTap: () {
        AppRouter.push(context, const PluginsScreen());
      },
    );

    final allDesktopFeatures = [
      hdMoviesCard,
      directChatsCard,
      if (isPWStudyActive) pwCoursesCard,
      albumsCard,
      recentAddedCard,
      watchPartyCard,
      liveTvCard,
      pluginsCard,
    ];

    if (isDesktop) {
      final int cols = width >= 1500 ? 7 : (width >= 1050 ? 4 : 3);
      final displayedFeatures = _isExpanded
          ? allDesktopFeatures
          : [hdMoviesCard, directChatsCard];

      return Padding(
        padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionHeader(
              icon: Icons.dashboard_customize_rounded,
              title: "Quick Access & Features",
              subtitle: _isExpanded
                  ? "All 7 features & direct shortcuts"
                  : "Quick access features & shortcuts",
              color: AppColors.primary,
              actionLabel: null,
              actionIcon: _isExpanded
                  ? Icons.keyboard_arrow_up_rounded
                  : Icons.keyboard_arrow_down_rounded,
              isTrailingActionIcon: true,
              padding: const EdgeInsets.fromLTRB(0, 8, 0, 10),
              onViewAll: () => setState(() => _isExpanded = !_isExpanded),
            ),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: displayedFeatures.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: _isExpanded ? cols : 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                mainAxisExtent: 114,
              ),
              itemBuilder: (context, index) => displayedFeatures[index],
            ),
          ],
        ),
      );
    }

    // ── Mobile Responsive Layout (Default 2 Cards + View More Toggle) ──
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeader(
            icon: Icons.widgets_rounded,
            title: "Quick Library & Features",
            subtitle: "Access saved collections & shortcuts",
            color: AppColors.primary,
            actionLabel: null,
            actionIcon: _isExpanded
                ? Icons.keyboard_arrow_up_rounded
                : Icons.keyboard_arrow_down_rounded,
            isTrailingActionIcon: true,
            padding: const EdgeInsets.fromLTRB(2, 8, 2, 10),
            onViewAll: () {
              setState(() => _isExpanded = !_isExpanded);
            },
          ),

          // Default Row: 1. HD Movies + 2. Direct Chats
          Row(
            children: [
              Expanded(child: hdMoviesCard),
              const SizedBox(width: 10),
              Expanded(child: directChatsCard),
            ],
          ),

          // Expandable Remaining Features Section
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 260),
            crossFadeState: _isExpanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: const SizedBox.shrink(),
            secondChild: Column(
              children: [
                const SizedBox(height: 10),
                if (isPWStudyActive) ...[
                  Row(
                    children: [
                      Expanded(child: pwCoursesCard),
                      const SizedBox(width: 10),
                      Expanded(child: albumsCard),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: recentAddedCard),
                      const SizedBox(width: 10),
                      Expanded(child: watchPartyCard),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(children: [Expanded(child: liveTvCard)]),
                ] else ...[
                  Row(
                    children: [
                      Expanded(child: albumsCard),
                      const SizedBox(width: 10),
                      Expanded(child: recentAddedCard),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: watchPartyCard),
                      const SizedBox(width: 10),
                      Expanded(child: liveTvCard),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                // Collapse icon button at bottom when expanded
                Center(
                  child: GestureDetector(
                    onTap: () {
                      setState(() => _isExpanded = false);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceLight.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppColors.glassBorder,
                          width: 1,
                        ),
                      ),
                      child: Icon(
                        Icons.keyboard_arrow_up_rounded,
                        color: AppColors.textSecondary,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _BigFeatureCard extends StatefulWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final String badgeText;
  final List<Color> gradientColors;
  final VoidCallback onTap;

  const _BigFeatureCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.badgeText,
    required this.gradientColors,
    required this.onTap,
  });

  @override
  State<_BigFeatureCard> createState() => _BigFeatureCardState();
}

class _BigFeatureCardState extends State<_BigFeatureCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final color = widget.gradientColors.first;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedPressable(
        scaleFactor: 0.96,
        borderRadius: BorderRadius.circular(16),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          transform: _isHovered
              ? Matrix4.translationValues(0.0, -3.0, 0.0)
              : Matrix4.identity(),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: AppColors.cardBg,
            border: Border.all(
              color: _isHovered
                  ? color.withValues(alpha: 0.8)
                  : AppColors.glassBorder,
              width: _isHovered ? 1.4 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: _isHovered
                    ? color.withValues(alpha: 0.25)
                    : AppColors.shadowColor,
                blurRadius: _isHovered ? 14 : 8,
                offset: _isHovered ? const Offset(0, 6) : const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: color.withValues(alpha: 0.4),
                        width: 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: color.withValues(alpha: 0.15),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: Center(
                      child: Icon(widget.icon, color: color, size: 18),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: color.withValues(alpha: 0.35),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      widget.badgeText,
                      style: TextStyle(
                        color: color,
                        fontSize: 9.0,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _isHovered ? color : AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      letterSpacing: 0.1,
                    ),
                  ),
                  const SizedBox(height: 1.5),
                  Text(
                    widget.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Instagram-Style Story Bar Component ──────────────────────────────
class _InstagramStoryBar extends StatefulWidget {
  const _InstagramStoryBar();

  @override
  State<_InstagramStoryBar> createState() => _InstagramStoryBarState();
}

class _InstagramStoryBarState extends State<_InstagramStoryBar> {
  List<HdMediaItem> _featuredMovies = [];
  bool _isLoading = true;
  List<VegaMovieItem> _vegaFeaturedMovies = [];
  bool _isLoadingVega = false;
  bool _hasFetchedVega = false;
  List<GaiaFlixItem> _gaiaFeaturedMovies = [];
  bool _isLoadingGaia = false;
  bool _hasFetchedGaia = false;

  @override
  void initState() {
    super.initState();
    _loadFeaturedMovies();
  }

  String _cleanStoryTitle(String title) {
    var t = title
        .replaceAll(RegExp(r'^Download\s+', caseSensitive: false), '')
        .trim();
    final match = RegExp(r'^(.*?\(\d{4}\))').firstMatch(t);
    if (match != null) {
      return match.group(1)!.trim();
    }
    return t;
  }

  Future<void> _loadFeaturedMovies() async {
    try {
      final movies = await HdMoviesService.instance.fetchCatalog(
        page: 1,
        category: 'All',
      );
      if (mounted) {
        setState(() {
          _featuredMovies = movies.take(5).toList();
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadVegaMovies() async {
    if (_isLoadingVega) return;
    _isLoadingVega = true;
    try {
      final movies = await VegaMoviesService.instance.fetchMovies(page: 1);
      if (mounted) {
        setState(() {
          _vegaFeaturedMovies = movies.take(5).toList();
          _isLoadingVega = false;
          _hasFetchedVega = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingVega = false;
          _hasFetchedVega = true;
        });
      }
    }
  }

  Future<void> _loadGaiaMovies() async {
    if (_isLoadingGaia) return;
    _isLoadingGaia = true;
    try {
      final movies = await GaiaFlixService.instance.fetchTrending(page: 1);
      if (mounted) {
        setState(() {
          _gaiaFeaturedMovies = movies.take(5).toList();
          _isLoadingGaia = false;
          _hasFetchedGaia = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingGaia = false;
          _hasFetchedGaia = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pluginProv = context.watch<PluginProvider>();
    final bool hide18PlusInStories =
        PlaybackSettingsService.filterPublicFeed18Plus ||
        PlaybackSettingsService.hideAllApp18Plus ||
        PlaybackSettingsService.hidePlugins18Plus;
    final isHotPicActive = !hide18PlusInStories &&
        (pluginProv.isPluginActive('com.community.hotpic') ||
        pluginProv.activePlugins.any((p) => p.isHotPic));
    final isKamaBabaActive = !hide18PlusInStories &&
        (pluginProv.isPluginActive('com.community.kamababa') ||
        pluginProv.activePlugins.any((p) => p.isKamaBaba));
    final isPimpbunnyActive = !hide18PlusInStories &&
        (pluginProv.isPluginActive('com.community.pimpbunny') ||
        pluginProv.activePlugins.any((p) => p.isPimpbunny) ||
        pluginProv.installedPlugins.any((p) => p.isPimpbunny && p.isEnabled));
    final isPWStudyActive =
        pluginProv.isPluginActive('in.stream.pwstudy') ||
        pluginProv.activePlugins.any((p) => p.isPWStudy);
    final isVegaMoviesActive =
        pluginProv.isPluginActive('in.stream.vegamovies') ||
        pluginProv.activePlugins.any((p) => p.isVegaMovies) ||
        pluginProv.installedPlugins.any((p) => p.isVegaMovies && p.isEnabled);
    final isGaiaFlixActive =
        pluginProv.isPluginActive('in.stream.gaiaflix') ||
        pluginProv.activePlugins.any((p) => p.isGaiaFlix) ||
        pluginProv.installedPlugins.any((p) => p.isGaiaFlix && p.isEnabled);
    final isFrameXTVActive =
        pluginProv.isPluginActive('in.stream.framextv') ||
        pluginProv.activePlugins.any((p) => p.isFrameXTV) ||
        pluginProv.installedPlugins.any((p) => p.isFrameXTV && p.isEnabled);

    if (isVegaMoviesActive && !_hasFetchedVega && !_isLoadingVega) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadVegaMovies();
      });
    }

    if (isGaiaFlixActive && !_hasFetchedGaia && !_isLoadingGaia) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadGaiaMovies();
      });
    }

    return Container(
      height: 114,
      margin: const EdgeInsets.only(top: 6, bottom: 8),
      child: ListView(
        clipBehavior: Clip.none,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
        children: [
          // 1. Watch Party Story Avatar (PARTY Badge)
          _StoryAvatar(
            title: "Party",
            icon: Icons.celebration_rounded,
            badgeText: "PARTY",
            badgeGradientColors: const [Color(0xFF8B5CF6), Color(0xFFEC4899)],
            gradientColors: const [Color(0xFF8B5CF6), Color(0xFFEC4899)],
            isParty: true,
            onTap: () {
              AppRouter.push(
                context,
                const WatchPartyLobbyScreen(),
              );
            },
          ),

          // 2. HD Movies Story Avatar (HD Badge)
          _StoryAvatar(
            title: "HD Movies",
            icon: Icons.movie_filter_rounded,
            badgeText: "HD",
            badgeGradientColors: const [Color(0xFFE50914), Color(0xFFFF5252)],
            gradientColors: const [Color(0xFFE50914), Color(0xFFFF5252)],
            onTap: () {
              AppRouter.push(
                context,
                const HdMoviesScreen(),
              );
            },
          ),

          // 3. VegaMovies Story Avatar (VEGA Badge) - Shown when VegaMovies is installed & active
          if (isVegaMoviesActive)
            _StoryAvatar(
              title: "VegaMovies",
              icon: Icons.movie_creation_rounded,
              badgeText: "VEGA",
              badgeGradientColors: const [Color(0xFFE50914), Color(0xFFFF3366)],
              gradientColors: const [
                Color(0xFFE50914),
                Color(0xFFFF3366),
                Color(0xFFFF8C00),
              ],
              onTap: () {
                AppRouter.push(
                  context,
                  const VegaMoviesExplorerScreen(),
                );
              },
            ),

          // 3b. GaiaFlix Story Avatar (GAIA Badge) - Shown when GaiaFlix is installed & active
          if (isGaiaFlixActive)
            _StoryAvatar(
              title: "GaiaFlix",
              icon: Icons.movie_creation_rounded,
              badgeText: "GAIA",
              badgeGradientColors: const [Color(0xFF6366F1), Color(0xFFE50914)],
              gradientColors: const [
                Color(0xFF6366F1),
                Color(0xFF8B5CF6),
                Color(0xFFE50914),
              ],
              onTap: () {
                AppRouter.push(
                  context,
                  const GaiaFlixExplorerScreen(),
                );
              },
            ),

          // 3c. FrameXTV Story Avatar (FRAME Badge) - Shown when FrameXTV is active
          if (isFrameXTVActive)
            _StoryAvatar(
              title: "FrameXTV",
              icon: Icons.movie_filter_rounded,
              badgeText: "FRAME",
              badgeGradientColors: const [Color(0xFF6366F1), Color(0xFF38BDF8)],
              gradientColors: const [
                Color(0xFF6366F1),
                Color(0xFF818CF8),
                Color(0xFF38BDF8),
              ],
              onTap: () {
                AppRouter.push(
                  context,
                  const FrameXTVExplorerScreen(),
                );
              },
            ),

          // 4. HotPic Story Avatar (18+ Badge)
          if (isHotPicActive)
            _StoryAvatar(
              title: "HotPic",
              icon: Icons.local_fire_department_rounded,
              badgeText: "18+",
              badgeGradientColors: const [Color(0xFFFF1744), Color(0xFFFF8C00)],
              gradientColors: const [
                Color(0xFFFF1744),
                Color(0xFFFF5252),
                Color(0xFFFF8C00),
              ],
              onTap: () {
                AppRouter.push(
                  context,
                  const HotPicExplorerScreen(),
                );
              },
            ),

          // 5. KamaBaba Story Avatar (18+ Badge)
          if (isKamaBabaActive)
            _StoryAvatar(
              title: "KamaBaba",
              icon: Icons.whatshot_rounded,
              badgeText: "18+",
              badgeGradientColors: const [Color(0xFFFF6D00), Color(0xFFFF3D00)],
              gradientColors: const [
                Color(0xFFFF6D00),
                Color(0xFFFF9100),
                Color(0xFFFF3D00),
              ],
              onTap: () {
                AppRouter.push(
                  context,
                  const KamaBabaExplorerScreen(),
                );
              },
            ),

          // 5b. PimpBunny Story Avatar (18+ Badge)
          if (isPimpbunnyActive)
            _StoryAvatar(
              title: "PimpBunny",
              icon: Icons.play_circle_fill_rounded,
              badgeText: "18+",
              badgeGradientColors: const [Color(0xFFFF1744), Color(0xFFFF4081)],
              gradientColors: const [
                Color(0xFFE91E63),
                Color(0xFFFF4081),
                Color(0xFF880E4F),
              ],
              onTap: () {
                AppRouter.push(
                  context,
                  const PimpbunnyExplorerScreen(),
                );
              },
            ),

          // 6. PW Study Story Avatar (STUDY Badge) - Only visible when PW Study plugin is installed & active
          if (isPWStudyActive)
            _StoryAvatar(
              title: "PW Study",
              icon: Icons.school_rounded,
              badgeText: "STUDY",
              badgeGradientColors: const [Color(0xFF6366F1), Color(0xFF8B5CF6)],
              gradientColors: const [Color(0xFF6366F1), Color(0xFF8B5CF6)],
              onTap: () {
                AppRouter.push(context, const StudyHomeScreen());
              },
            ),

          // 7. Top VegaMovies Stories (VEGA Badge) - Shown when VegaMovies is installed & active
          if (isVegaMoviesActive && _vegaFeaturedMovies.isNotEmpty)
            ..._vegaFeaturedMovies.map((movie) {
              return _StoryAvatar(
                title: _cleanStoryTitle(movie.title),
                imageUrl: VegaMoviesService.getDisplayPosterUrl(
                  movie.posterUrl,
                ),
                isMovie: true,
                badgeText: "VEGA",
                badgeGradientColors: const [
                  Color(0xFFE50914),
                  Color(0xFFFF3366),
                ],
                gradientColors: const [
                  Color(0xFFE50914),
                  Color(0xFFFF3366),
                  Color(0xFFFF8C00),
                ],
                onTap: () {
                  AppRouter.push(
                    context,
                    VegaMovieDetailScreen(movie: movie),
                  );
                },
              );
            }),

          // 7b. Top GaiaFlix Stories (GAIA Badge) - Shown when GaiaFlix is installed & active
          if (isGaiaFlixActive && _gaiaFeaturedMovies.isNotEmpty)
            ..._gaiaFeaturedMovies.map((item) {
              return _StoryAvatar(
                title: item.displayTitle,
                imageUrl: item.posterUrl,
                isMovie: true,
                badgeText: "GAIA",
                badgeGradientColors: const [
                  Color(0xFF6366F1),
                  Color(0xFFE50914),
                ],
                gradientColors: const [
                  Color(0xFF6366F1),
                  Color(0xFF8B5CF6),
                  Color(0xFFE50914),
                ],
                onTap: () {
                  AppRouter.push(
                    context,
                    GaiaFlixDetailScreen(item: item),
                  );
                },
              );
            }),

          // 8. Top 5 HD Movies (HD Badge)
          if (_isLoading && _featuredMovies.isEmpty)
            ...List.generate(
              5,
              (index) => const Padding(
                padding: EdgeInsets.only(right: 12),
                child: Column(
                  children: [
                    ShimmerBox(width: 58, height: 58, borderRadius: 29),
                    SizedBox(height: 6),
                    ShimmerBox(width: 48, height: 10, borderRadius: 5),
                  ],
                ),
              ),
            )
          else
            ..._featuredMovies.map((movie) {
              return _StoryAvatar(
                title: movie.title,
                imageUrl: movie.posterUrl,
                isMovie: true,
                badgeText: "HD",
                badgeGradientColors: const [
                  Color(0xFFE50914),
                  Color(0xFFFF5252),
                ],
                gradientColors: const [
                  Color(0xFFE50914),
                  Color(0xFFFF3366),
                  Color(0xFFFF8C00),
                ],
                onTap: () {
                  HdEpisodeQualitySheet.show(context, movie);
                },
              );
            }),
        ],
      ),
    );
  }
}

// ── Instagram Story Avatar Item Widget ───────────────────────────────
class _StoryAvatar extends StatefulWidget {
  final String title;
  final IconData? icon;
  final String? imageUrl;
  final List<Color> gradientColors;
  final List<Color>? badgeGradientColors;
  final bool isParty;
  final bool isMovie;
  final String? badgeText;
  final VoidCallback onTap;

  const _StoryAvatar({
    required this.title,
    this.icon,
    this.imageUrl,
    required this.gradientColors,
    this.badgeGradientColors,
    this.isParty = false,
    this.isMovie = false,
    this.badgeText,
    required this.onTap,
  });

  @override
  State<_StoryAvatar> createState() => _StoryAvatarState();
}

class _StoryAvatarState extends State<_StoryAvatar>
    with SingleTickerProviderStateMixin {
  AnimationController? _pulseController;
  Animation<double>? _pulseAnimation;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    if (widget.badgeText == 'LIVE') {
      _initPulse();
    }
  }

  void _initPulse() {
    if (_pulseController != null) return;
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.65, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController!, curve: Curves.easeInOut),
    );
  }

  @override
  void didUpdateWidget(covariant _StoryAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.badgeText == 'LIVE' && oldWidget.badgeText != 'LIVE') {
      _initPulse();
    } else if (widget.badgeText != 'LIVE' && _pulseController != null) {
      _pulseController!.dispose();
      _pulseController = null;
      _pulseAnimation = null;
    }
  }

  @override
  void dispose() {
    _pulseController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasImage =
        widget.imageUrl != null && widget.imageUrl!.trim().isNotEmpty;
    final isLiveTvAll = widget.title == "Live TV";
    final isLiveBadge = widget.badgeText == "LIVE";
    final hasBadge =
        widget.badgeText != null && widget.badgeText!.trim().isNotEmpty;

    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) => setState(() => _isPressed = false),
      onTapCancel: () => setState(() => _isPressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _isPressed ? 0.92 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: Container(
          width: 74,
          margin: const EdgeInsets.only(right: 12),
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    padding: const EdgeInsets.all(2.5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: widget.gradientColors,
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: widget.gradientColors.first.withValues(
                            alpha: 0.4,
                          ),
                          blurRadius: 8,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(2.2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.background,
                      ),
                      child: CircleAvatar(
                        radius: 26,
                        backgroundColor: widget.isParty
                            ? const Color(0xFF1E1035)
                            : AppColors.surface,
                        child: widget.isParty
                            ? Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFF8B5CF6),
                                      Color(0xFFEC4899),
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(
                                        0xFFEC4899,
                                      ).withValues(alpha: 0.45),
                                      blurRadius: 8,
                                    ),
                                  ],
                                ),
                                child: const Center(
                                  child: Icon(
                                    Icons.groups_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                              )
                            : isLiveTvAll
                            ? ClipOval(
                                child: Container(
                                  color: AppColors.surfaceLight,
                                  child: Image.asset(
                                    'assets/images/Live_TV.png',
                                    width: 52,
                                    height: 52,
                                    fit: BoxFit.cover,
                                    errorBuilder: (context, error, stackTrace) {
                                      return Container(
                                        width: 38,
                                        height: 38,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: LinearGradient(
                                            colors: [
                                              Colors.orange.withValues(
                                                alpha: 0.3,
                                              ),
                                              Colors.deepOrange.withValues(
                                                alpha: 0.1,
                                              ),
                                            ],
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.live_tv_rounded,
                                          color: Colors.orangeAccent,
                                          size: 24,
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              )
                            : hasImage
                            ? ClipOval(
                                child: Container(
                                  color: AppColors.surfaceLight,
                                  child: FastNetworkImage(
                                    imageUrl: widget.imageUrl!,
                                    width: 52,
                                    height: 52,
                                    memCacheWidth: 120,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              )
                            : Icon(
                                widget.icon ?? Icons.tv_rounded,
                                color: Colors.orangeAccent,
                                size: 24,
                              ),
                      ),
                    ),
                  ),
                  if (hasBadge)
                    Positioned(
                      top: -1,
                      right: -3,
                      child: (isLiveBadge && _pulseAnimation != null)
                          ? AnimatedBuilder(
                              animation: _pulseAnimation!,
                              builder: (context, child) {
                                final pulseVal = _pulseAnimation!.value;
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        Colors.redAccent,
                                        Color.lerp(
                                          Colors.redAccent,
                                          Colors.red[900],
                                          pulseVal,
                                        )!,
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.redAccent.withValues(
                                          alpha: 0.4 * pulseVal,
                                        ),
                                        blurRadius: 6 * pulseVal,
                                        spreadRadius: 0.5,
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Opacity(
                                        opacity: pulseVal,
                                        child: const Icon(
                                          Icons.circle,
                                          color: Colors.white,
                                          size: 4,
                                        ),
                                      ),
                                      const SizedBox(width: 2.5),
                                      const Text(
                                        "LIVE",
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 7.5,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            )
                          : Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors:
                                      widget.badgeGradientColors ??
                                      widget.gradientColors,
                                ),
                                borderRadius: BorderRadius.circular(6),
                                boxShadow: [
                                  BoxShadow(
                                    color:
                                        (widget.badgeGradientColors?.first ??
                                                widget.gradientColors.first)
                                            .withValues(alpha: 0.5),
                                    blurRadius: 4,
                                    spreadRadius: 0.5,
                                  ),
                                ],
                              ),
                              child: Text(
                                widget.badgeText!,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 7.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
