import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../models/hd_media_model.dart';
import '../models/link_model.dart';
import '../services/hd_movies_service.dart';
import '../views/player/video_player_screen.dart';

class HdMoviesProvider extends ChangeNotifier {
  final HdMoviesService _service = HdMoviesService.instance;

  List<HdMediaItem> _catalog = [];
  List<HdMediaItem> _trending = [];
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  final bool _isResolvingStream = false;
  String _selectedCategory = 'All';
  String _searchQuery = '';
  String? _resolvingTitle;
  String? _resolvingQuality;
  int _currentPage = 1;
  int _searchRequestId = 0;

  List<HdMediaItem> get catalog => _catalog;
  List<HdMediaItem> get trending => _trending;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  bool get hasMore => _hasMore;
  bool get isResolvingStream => _isResolvingStream;
  String get selectedCategory => _selectedCategory;
  String get searchQuery => _searchQuery;
  String? get resolvingTitle => _resolvingTitle;
  String? get resolvingQuality => _resolvingQuality;
  int get currentPage => _currentPage;

  static const List<String> categories = [
    'All',
    'Bollywood',
    'Hollywood',
    'Web Series',
    'Hindi Dubbed',
    '4K UHD',
    'South Hindi',
  ];

  HdMoviesProvider();

  @override
  void notifyListeners() {
    if (WidgetsBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        super.notifyListeners();
      });
    } else {
      super.notifyListeners();
    }
  }

  /// Initial catalog & trending load
  Future<void> loadCatalog({bool refresh = false, int? requestId}) async {
    if (_isLoading && !refresh) return;
    if (refresh) {
      _currentPage = 1;
      _hasMore = true;
    }

    _isLoading = true;
    notifyListeners();

    try {
      final items = await _service.fetchCatalog(
        category: _selectedCategory,
        searchQuery: _searchQuery,
        page: _currentPage,
      );

      // Stale response check: discard if newer search/category was triggered
      if (requestId != null && requestId != _searchRequestId) {
        return;
      }

      _catalog = items;
      _hasMore = items.length >= 8;

      // Extract top 5 for hero banner carousel if in 'All' category and no active search
      if (_selectedCategory == 'All' && _searchQuery.isEmpty && _trending.isEmpty) {
        _trending = items.take(5).toList();
      }
    } catch (e) {
      debugPrint("HdMoviesProvider loadCatalog error: $e");
    } finally {
      if (requestId == null || requestId == _searchRequestId) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Infinite Scrolling: Automatically loads next page items when user scrolls down
  Future<void> loadMore() async {
    if (_isLoading || _isLoadingMore || !_hasMore) return;
    _isLoadingMore = true;
    notifyListeners();

    try {
      final nextPage = _currentPage + 1;
      final newItems = await _service.fetchCatalog(
        category: _selectedCategory,
        searchQuery: _searchQuery,
        page: nextPage,
      );

      if (newItems.isEmpty) {
        _hasMore = false;
      } else {
        _currentPage = nextPage;
        final existingIds = _catalog.map((e) => e.id).toSet();
        final filtered = newItems.where((e) => !existingIds.contains(e.id)).toList();
        if (filtered.isEmpty) {
          _hasMore = false;
        } else {
          _catalog.addAll(filtered);
        }
      }
    } catch (e) {
      debugPrint("HdMoviesProvider loadMore error: $e");
    } finally {
      _isLoadingMore = false;
      notifyListeners();
    }
  }

  /// Direct Page Navigation (e.g. Page 1, 2, 3...)
  Future<void> goToPage(int page) async {
    if (page < 1 || _isLoading || _isLoadingMore || _currentPage == page) return;
    _currentPage = page;
    _hasMore = true;
    _isLoading = true;
    notifyListeners();

    try {
      final items = await _service.fetchCatalog(
        category: _selectedCategory,
        searchQuery: _searchQuery,
        page: _currentPage,
      );
      _catalog = items;
      _hasMore = items.length >= 8;
    } catch (e) {
      debugPrint("HdMoviesProvider goToPage error: $e");
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Switch category filter
  void setCategory(String category) {
    if (_selectedCategory == category && _searchQuery.isEmpty) return;
    _selectedCategory = category;
    _searchQuery = '';
    _currentPage = 1;
    _hasMore = true;
    _catalog = [];
    _searchRequestId++;
    loadCatalog(refresh: true, requestId: _searchRequestId);
  }

  /// Search movies and web series
  void search(String query) {
    final clean = query.trim();
    if (_searchQuery == clean && _catalog.isNotEmpty) return;
    _searchQuery = clean;
    _currentPage = 1;
    _hasMore = true;
    _catalog = [];
    _searchRequestId++;
    loadCatalog(refresh: true, requestId: _searchRequestId);
  }

  /// Fetch full details with real episodes & quality options
  Future<HdMediaItem> getOrFetchMediaDetails(HdMediaItem item) async {
    if (item.qualities.isNotEmpty || item.episodes.isNotEmpty) {
      return item;
    }

    try {
      final detailed = await _service.fetchMediaDetails(item);
      final index = _catalog.indexWhere((element) => element.id == item.id);
      if (index != -1) {
        _catalog[index] = detailed;
        notifyListeners();
      }
      return detailed;
    } catch (e) {
      debugPrint("getOrFetchMediaDetails error: $e");
      return item;
    }
  }

  /// Fetch episode qualities by bypassing mediator to HubLinks
  Future<HdEpisodeItem> fetchEpisodeQualities(HdEpisodeItem episode) async {
    return await _service.fetchEpisodeQualitiesViaHubLinks(episode);
  }

  /// Get related movies or series for recommendations
  List<HdMediaItem> getRelatedMedia(HdMediaItem currentItem) {
    final isSeries = currentItem.isSeries || currentItem.category.toLowerCase().contains('series');
    if (isSeries) {
      return _catalog
          .where((m) => m.id != currentItem.id && (m.isSeries || m.category.toLowerCase().contains('series')))
          .take(12)
          .toList();
    } else {
      final currentCategoryLower = currentItem.category.trim().toLowerCase();
      final sameCat = _catalog
          .where((m) => m.id != currentItem.id && !m.isSeries && !m.category.toLowerCase().contains('series') && m.category.trim().toLowerCase() == currentCategoryLower)
          .toList();
      final otherCat = _catalog
          .where((m) => m.id != currentItem.id && !m.isSeries && !m.category.toLowerCase().contains('series') && m.category.trim().toLowerCase() != currentCategoryLower)
          .toList();
      return [...sameCat, ...otherCat].take(16).toList();
    }
  }

  /// Resolve HubCloud / Direct URL into playable MP4 stream and launch VideoPlayerScreen
  Future<bool> resolveAndPlayStream(
    BuildContext context, {
    required HdMediaItem mediaItem,
    required HdQualityOption quality,
    HdEpisodeItem? episode,
  }) async {
    final epLabel = episode != null ? " - ${episode.title}" : "";
    final mediaTitle = "${mediaItem.title}$epLabel [${quality.quality}]";

    // Build immediate LinkModel for VideoPlayerScreen
    final linkModel = LinkModel(
      id: "hd_${mediaItem.id}_${DateTime.now().millisecondsSinceEpoch}",
      userId: "system_hd_movies",
      userName: "HD Hub Movies",
      title: mediaTitle,
      originalUrl: quality.url,
      // If quality.url is already direct media (.mp4, .m3u8), pass it, else let player resolve live
      extractedMp4Url: null,
      thumbnailUrl: mediaItem.posterUrl,
      category: mediaItem.category,
      description: "${quality.quality} • ${quality.audio} • ${quality.size} • ${quality.sourceName}",
      createdAt: DateTime.now(),
    );

    final initialQualitiesMap = <String, String>{};
    final qualitiesList = episode != null && episode.qualities.isNotEmpty
        ? episode.qualities
        : mediaItem.qualities;
    for (final q in qualitiesList) {
      initialQualitiesMap[q.quality] = q.url;
    }

    // Pre-warm HubCloud / Gamerxyt resolution immediately so it runs in parallel with page transition
    final allServerUrls = <String>{
      ...quality.serverUrls,
      for (final q in qualitiesList) ...[
        if (q.url.isNotEmpty) q.url,
        ...q.serverUrls,
      ],
    }.toList();
    final epTargetTitle =
        "${mediaItem.cleanTitle}$epLabel (${quality.quality})";
    _service.prefetchStreamUrl(
      quality.url,
      title: epTargetTitle,
      serverUrls: allServerUrls,
    );

    // Immediately navigate to player with smooth transition
    if (context.mounted) {
      Navigator.push(
        context,
        VideoPlayerScreen.route(
          link: linkModel,
          isTempPlayback: true,
          hdMediaItem: mediaItem,
          currentHdEpisode: episode,
          initialQualities: initialQualitiesMap.isNotEmpty ? initialQualitiesMap : null,
        ),
      );
      return true;
    }
    return false;
  }
}
