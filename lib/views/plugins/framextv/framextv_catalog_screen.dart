import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/framextv_model.dart';
import '../../../services/framextv_service.dart';
import '../../../utils/constants.dart';
import '../../../utils/back_to_top_helper.dart';
import 'framextv_detail_screen.dart';

/// Primary Category Mode for FrameXTV catalog
enum FrameXTVCategoryType {
  movies,
  series,
  anime,
}

/// Next-Generation Structured FrameXTV Catalog Screen
/// Systematic, high-performance UI displaying:
/// - Hero Featured Carousel
/// - Dynamic Top Trending, Popular, & Top-Rated Shelves
/// - Genre & Curated Filter Pills
/// - Infinite Scrolling 3-Column / Multi-Column Grid
/// - Dedicated Real-Time Category-Filtered Search
class FrameXTVCatalogScreen extends StatefulWidget {
  final FrameXTVCategoryType initialCategory;

  const FrameXTVCatalogScreen({
    super.key,
    this.initialCategory = FrameXTVCategoryType.movies,
  });

  @override
  State<FrameXTVCatalogScreen> createState() => _FrameXTVCatalogScreenState();
}

class _FrameXTVCatalogScreenState extends State<FrameXTVCatalogScreen> {
  late FrameXTVCategoryType _currentCategory;
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final PageController _heroPageController = PageController();

  Timer? _debounceTimer;
  Timer? _heroAutoSlideTimer;

  // Active sub-filter index within the current category
  int _selectedFilterIndex = 0;
  int _heroCurrentIndex = 0;
  int _categoryLoadSeq = 0;
  int _searchSeq = 0;
  int _pageLoadSeq = 0;

  // Shelves data (loaded for initial / trending view)
  List<FrameXTVItem> _heroItems = [];
  List<FrameXTVItem> _trendingShelf = [];
  List<FrameXTVItem> _popularShelf = [];
  List<FrameXTVItem> _topRatedShelf = [];
  List<FrameXTVItem> _spotlightShelf = [];

  // Main browse list and pagination
  List<FrameXTVItem> _gridItems = [];
  List<FrameXTVItem> _searchResults = [];
  int _currentPage = 1;
  bool _isLoadingInitial = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  bool _isSearching = false;
  String _activeQuery = '';

  @override
  void initState() {
    super.initState();
    _currentCategory = widget.initialCategory;
    _scrollController.addListener(_onScroll);
    _loadCategoryData();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _heroAutoSlideTimer?.cancel();
    _scrollController.removeListener(_onScroll);
    _searchController.dispose();
    _scrollController.dispose();
    _heroPageController.dispose();
    super.dispose();
  }

  void _startHeroTimer() {
    _heroAutoSlideTimer?.cancel();
    if (_heroItems.length > 1) {
      _heroAutoSlideTimer = Timer.periodic(const Duration(seconds: 6), (timer) {
        if (_heroPageController.hasClients && mounted && _activeQuery.isEmpty && _selectedFilterIndex == 0) {
          final nextIdx = (_heroCurrentIndex + 1) % _heroItems.length;
          _heroPageController.animateToPage(
            nextIdx,
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeInOutCubic,
          );
        }
      });
    }
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 450 &&
        !_isLoadingInitial &&
        !_isLoadingMore &&
        _hasMore &&
        _activeQuery.isEmpty) {
      _loadMoreItems();
    }
  }

  List<String> get _currentFilterTabs {
    switch (_currentCategory) {
      case FrameXTVCategoryType.movies:
        return [
          '🔥 All Trending',
          '⭐ Most Popular',
          '🏆 Top Rated',
          '🎬 Bollywood (Hindi)',
          '💥 Action',
          '🚀 Sci-Fi',
          '🍿 Comedy',
          '😱 Horror',
          '💖 Romance',
        ];
      case FrameXTVCategoryType.series:
        return [
          '🔥 Trending Shows',
          '⭐ Popular Series',
          '🏆 Top Rated TV',
          '🎭 Drama',
          '💥 Action & Adventure',
          '🚀 Sci-Fi & Fantasy',
          '🔍 Mystery & Crime',
          '🍿 Comedy',
        ];
      case FrameXTVCategoryType.anime:
        return [
          '🔥 Trending Anime',
          '⭐ All-Time Popular',
          '🏆 Top Rated',
          '🎬 Anime Movies',
          '💥 Shonen & Action',
          '🔮 Fantasy',
          '💖 Romance & Drama',
        ];
    }
  }

  String get _categoryTitle {
    switch (_currentCategory) {
      case FrameXTVCategoryType.movies:
        return 'FrameX Movies';
      case FrameXTVCategoryType.series:
        return 'FrameX TV Series';
      case FrameXTVCategoryType.anime:
        return 'FrameX Anime';
    }
  }

  String get _categorySubtitle {
    switch (_currentCategory) {
      case FrameXTVCategoryType.movies:
        return 'Official 4K & HD Streams • Movies Only';
      case FrameXTVCategoryType.series:
        return 'All Seasons & Episodes • TV Series Only';
      case FrameXTVCategoryType.anime:
        return 'Japanese Animation & Sub/Dub • Anime Only';
    }
  }

  Color get _categoryAccentColor {
    switch (_currentCategory) {
      case FrameXTVCategoryType.movies:
        return const Color(0xFFEF4444); // Cinematic Red
      case FrameXTVCategoryType.series:
        return const Color(0xFF8B5CF6); // Royal Violet
      case FrameXTVCategoryType.anime:
        return const Color(0xFFEC4899); // Sakura Pink
    }
  }

  /// Initial load or when switching category mode
  Future<void> _loadCategoryData() async {
    final loadSeq = ++_categoryLoadSeq;
    _pageLoadSeq++;
    _searchSeq++;
    _debounceTimer?.cancel();
    _heroAutoSlideTimer?.cancel();

    final category = _currentCategory;

    setState(() {
      _isLoadingInitial = true;
      _isLoadingMore = false;
      _isSearching = false;
      _selectedFilterIndex = 0;
      _heroCurrentIndex = 0;
      _currentPage = 1;
      _hasMore = true;
      _activeQuery = '';
      _searchResults = [];
      _searchController.clear();
    });

    if (_heroPageController.hasClients) {
      _heroPageController.jumpToPage(0);
    }

    final service = FrameXTVService.instance;

    try {
      List<FrameXTVItem> trending;
      List<FrameXTVItem> popular;
      List<FrameXTVItem> topRated;
      List<FrameXTVItem> spotlight;

      if (category == FrameXTVCategoryType.movies) {
        final results = await Future.wait([
          service.fetchTrendingMovies(page: 1),
          service.fetchPopularMovies(page: 1),
          service.fetchTopRatedMovies(page: 1),
          service.fetchHindiMovies(page: 1),
        ]);
        trending = results[0];
        popular = results[1];
        topRated = results[2];
        spotlight = results[3];
      } else if (category == FrameXTVCategoryType.series) {
        final results = await Future.wait([
          service.fetchTrendingSeries(page: 1),
          service.fetchPopularSeries(page: 1),
          service.fetchTopRatedSeries(page: 1),
          service.fetchByGenre(genreId: 10765, mediaType: 'tv', page: 1), // Sci-Fi & Fantasy
        ]);
        trending = results[0];
        popular = results[1];
        topRated = results[2];
        spotlight = results[3];
      } else {
        // Anime
        final results = await Future.wait([
          service.fetchAnime(page: 1),
          service.fetchTopRatedAnime(page: 1),
          service.fetchAnimeMovies(page: 1),
          service.fetchAnimeBySubGenre(genreId: 10759, page: 1), // Action/Adventure Shonen
        ]);
        trending = results[0];
        popular = results[3];
        topRated = results[1];
        spotlight = results[2];
      }

      if (!mounted || loadSeq != _categoryLoadSeq) return;

      setState(() {
        _trendingShelf = trending;
        _popularShelf = popular;
        _topRatedShelf = topRated;
        _spotlightShelf = spotlight;
        _heroItems = trending.take(5).toList();
        _heroCurrentIndex = 0;
        _gridItems = List.from(trending);
        _isLoadingInitial = false;
      });
      if (_heroPageController.hasClients) {
        _heroPageController.jumpToPage(0);
      }
      _startHeroTimer();
    } catch (e) {
      debugPrint("Error loading FrameXTV category data: $e");
      if (mounted && loadSeq == _categoryLoadSeq) {
        setState(() => _isLoadingInitial = false);
      }
    }
  }

  /// Switch category filter tab
  Future<void> _onFilterTabSelected(int index) async {
    if (_selectedFilterIndex == index) return;

    final loadSeq = _categoryLoadSeq;
    final pageSeq = ++_pageLoadSeq;
    final category = _currentCategory;

    setState(() {
      _selectedFilterIndex = index;
      _isLoadingInitial = true;
      _isLoadingMore = false;
      _currentPage = 1;
      _hasMore = true;
    });

    try {
      final items = await _fetchItemsForCurrentFilter(
        1,
        category: category,
        filterIndex: index,
      );

      if (!mounted || loadSeq != _categoryLoadSeq || pageSeq != _pageLoadSeq) return;

      setState(() {
        _gridItems = items;
        _isLoadingInitial = false;
      });
      if (_scrollController.hasClients) {
        _scrollController.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    } catch (e) {
      debugPrint("Error switching FrameXTV filter tab: $e");
      if (mounted && loadSeq == _categoryLoadSeq && pageSeq == _pageLoadSeq) {
        setState(() => _isLoadingInitial = false);
      }
    }
  }

  Future<List<FrameXTVItem>> _fetchItemsForCurrentFilter(
    int page, {
    FrameXTVCategoryType? category,
    int? filterIndex,
  }) async {
    final service = FrameXTVService.instance;
    final activeCategory = category ?? _currentCategory;
    final activeFilter = filterIndex ?? _selectedFilterIndex;

    if (activeCategory == FrameXTVCategoryType.movies) {
      switch (activeFilter) {
        case 0: // All Trending
          return await service.fetchTrendingMovies(page: page);
        case 1: // Popular
          return await service.fetchPopularMovies(page: page);
        case 2: // Top Rated
          return await service.fetchTopRatedMovies(page: page);
        case 3: // Bollywood
          return await service.fetchHindiMovies(page: page);
        case 4: // Action
          return await service.fetchByGenre(genreId: 28, mediaType: 'movie', page: page);
        case 5: // Sci-Fi
          return await service.fetchByGenre(genreId: 878, mediaType: 'movie', page: page);
        case 6: // Comedy
          return await service.fetchByGenre(genreId: 35, mediaType: 'movie', page: page);
        case 7: // Horror
          return await service.fetchByGenre(genreId: 27, mediaType: 'movie', page: page);
        case 8: // Romance
          return await service.fetchByGenre(genreId: 10749, mediaType: 'movie', page: page);
        default:
          return await service.fetchTrendingMovies(page: page);
      }
    } else if (activeCategory == FrameXTVCategoryType.series) {
      switch (activeFilter) {
        case 0: // Trending
          return await service.fetchTrendingSeries(page: page);
        case 1: // Popular
          return await service.fetchPopularSeries(page: page);
        case 2: // Top Rated
          return await service.fetchTopRatedSeries(page: page);
        case 3: // Drama
          return await service.fetchByGenre(genreId: 18, mediaType: 'tv', page: page);
        case 4: // Action & Adventure
          return await service.fetchByGenre(genreId: 10759, mediaType: 'tv', page: page);
        case 5: // Sci-Fi & Fantasy
          return await service.fetchByGenre(genreId: 10765, mediaType: 'tv', page: page);
        case 6: // Mystery & Crime
          return await service.fetchByGenre(genreId: 80, mediaType: 'tv', page: page);
        case 7: // Comedy
          return await service.fetchByGenre(genreId: 35, mediaType: 'tv', page: page);
        default:
          return await service.fetchTrendingSeries(page: page);
      }
    } else {
      // Anime
      switch (activeFilter) {
        case 0: // Trending
          return await service.fetchAnime(page: page);
        case 1: // Popular
          return await service.fetchAnime(page: page);
        case 2: // Top Rated
          return await service.fetchTopRatedAnime(page: page);
        case 3: // Anime Movies
          return await service.fetchAnimeMovies(page: page);
        case 4: // Shonen Action
          return await service.fetchAnimeBySubGenre(genreId: 10759, page: page);
        case 5: // Fantasy
          return await service.fetchAnimeBySubGenre(genreId: 10765, page: page);
        case 6: // Romance & Drama
          return await service.fetchAnimeBySubGenre(genreId: 18, page: page);
        default:
          return await service.fetchAnime(page: page);
      }
    }
  }

  Future<void> _loadMoreItems() async {
    if (_isLoadingMore || !_hasMore) return;
    final loadSeq = _categoryLoadSeq;
    final pageSeq = _pageLoadSeq;
    final category = _currentCategory;
    final filterIndex = _selectedFilterIndex;
    final nextPage = _currentPage + 1;

    setState(() => _isLoadingMore = true);

    try {
      final newItems = await _fetchItemsForCurrentFilter(
        nextPage,
        category: category,
        filterIndex: filterIndex,
      );

      if (!mounted || loadSeq != _categoryLoadSeq || pageSeq != _pageLoadSeq) return;

      setState(() {
        _currentPage = nextPage;
        if (newItems.isEmpty) {
          _hasMore = false;
        } else {
          final existingIds = _gridItems.map((e) => e.id).toSet();
          final uniqueNew = newItems.where((item) => existingIds.add(item.id)).toList();
          if (uniqueNew.isNotEmpty) {
            _gridItems.addAll(uniqueNew);
          } else {
            _hasMore = false;
          }
        }
      });
    } catch (e) {
      debugPrint("Error loading more FrameXTV items: $e");
    } finally {
      if (mounted && loadSeq == _categoryLoadSeq && pageSeq == _pageLoadSeq) {
        setState(() => _isLoadingMore = false);
      }
    }
  }

  void _onSearchChanged(String val) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 380), () async {
      if (!mounted) return;
      final q = val.trim();
      if (q == _activeQuery) return;

      final searchSeq = ++_searchSeq;
      final category = _currentCategory;

      setState(() {
        _activeQuery = q;
        _isSearching = q.isNotEmpty;
      });

      if (q.isEmpty) {
        if (mounted) {
          setState(() => _searchResults = []);
        }
        return;
      }

      try {
        final service = FrameXTVService.instance;
        List<FrameXTVItem> results = [];

        if (category == FrameXTVCategoryType.movies) {
          results = await service.searchMovies(query: q);
        } else if (category == FrameXTVCategoryType.series) {
          results = await service.searchSeries(query: q);
        } else {
          results = await service.searchAnime(query: q);
        }

        if (!mounted || searchSeq != _searchSeq || category != _currentCategory) return;

        setState(() {
          _searchResults = results;
          _isSearching = false;
        });
      } catch (e) {
        debugPrint("Error searching FrameXTV catalog: $e");
        if (mounted && searchSeq == _searchSeq) {
          setState(() => _isSearching = false);
        }
      }
    });
  }

  void _clearSearch() {
    _debounceTimer?.cancel();
    _searchSeq++;
    _searchController.clear();
    if (mounted) {
      setState(() {
        _activeQuery = '';
        _isSearching = false;
        _searchResults = [];
      });
    }
    FocusScope.of(context).unfocus();
  }

  void _openDetail(FrameXTVItem item) {
    HapticFeedback.selectionClick();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FrameXTVDetailScreen(item: item),
      ),
    );
  }

  int _getCrossAxisCount(double width) {
    if (width >= 1600) return 7;
    if (width >= 1300) return 6;
    if (width >= 1000) return 5;
    if (width >= 700) return 4;
    return 3;
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final crossAxisCount = _getCrossAxisCount(width);
    final accent = _categoryAccentColor;

    return AutoScrollBackScope(
      controller: _scrollController,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
            onPressed: () => BackToTopHelper.pop(context, controller: _scrollController),
          ),
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: accent.withValues(alpha: 0.6), width: 1.2),
              ),
              child: Icon(
                _currentCategory == FrameXTVCategoryType.movies
                    ? Icons.movie_creation_rounded
                    : _currentCategory == FrameXTVCategoryType.series
                        ? Icons.tv_rounded
                        : Icons.sports_esports_rounded,
                color: accent,
                size: 19,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _categoryTitle,
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  Text(
                    _categorySubtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: AppColors.textMuted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          // Category Quick Switcher Menu
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: PopupMenuButton<FrameXTVCategoryType>(
              tooltip: "Switch Category",
              icon: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.surfaceLight,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.glassBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _currentCategory == FrameXTVCategoryType.movies
                          ? "Movies"
                          : _currentCategory == FrameXTVCategoryType.series
                              ? "Series"
                              : "Anime",
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.arrow_drop_down_rounded, size: 18),
                  ],
                ),
              ),
              color: AppColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: AppColors.glassBorder),
              ),
              onSelected: (mode) {
                if (mode != _currentCategory) {
                  setState(() => _currentCategory = mode);
                  _loadCategoryData();
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: FrameXTVCategoryType.movies,
                  child: Row(
                    children: [
                      Icon(Icons.movie_creation_rounded, size: 18, color: Color(0xFFEF4444)),
                      SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          "Movies (4K / HD)",
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: FrameXTVCategoryType.series,
                  child: Row(
                    children: [
                      Icon(Icons.tv_rounded, size: 18, color: Color(0xFF8B5CF6)),
                      SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          "TV Series (All Seasons)",
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: FrameXTVCategoryType.anime,
                  child: Row(
                    children: [
                      Icon(Icons.sports_esports_rounded, size: 18, color: Color(0xFFEC4899)),
                      SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          "Japanese Anime",
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Container(
              height: 42,
              decoration: BoxDecoration(
                color: AppColors.surfaceLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _activeQuery.isNotEmpty ? accent.withValues(alpha: 0.6) : AppColors.glassBorder,
                  width: _activeQuery.isNotEmpty ? 1.4 : 1.0,
                ),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                style: TextStyle(color: AppColors.textPrimary, fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: _currentCategory == FrameXTVCategoryType.movies
                      ? "Search movies (e.g. Inception, Marvel, Animal)..."
                      : _currentCategory == FrameXTVCategoryType.series
                          ? "Search TV shows (e.g. Breaking Bad, Loki, Dark)..."
                          : "Search anime (e.g. Naruto, Jujutsu Kaisen, One Piece)...",
                  hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 19,
                    color: _activeQuery.isNotEmpty ? accent : AppColors.textMuted,
                  ),
                  suffixIcon: _activeQuery.isNotEmpty
                      ? IconButton(
                          icon: Icon(Icons.close_rounded, size: 17, color: AppColors.textMuted),
                          onPressed: _clearSearch,
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ),
        ),
      ),
      body: RefreshIndicator(
        color: accent,
        onRefresh: _loadCategoryData,
        child: _isLoadingInitial
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: accent, strokeWidth: 3),
                    const SizedBox(height: 14),
                    Text(
                      "Extracting from FrameXTV...",
                      style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                    ),
                  ],
                ),
              )
            : _activeQuery.isNotEmpty
                ? _buildSearchResultsView(crossAxisCount)
                : _buildStructuredContentView(crossAxisCount),
      ),
    ),
    );
  }

  /// When live search is active
  Widget _buildSearchResultsView(int crossAxisCount) {
    if (_isSearching) {
      return Center(
        child: CircularProgressIndicator(color: _categoryAccentColor, strokeWidth: 2.5),
      );
    }

    if (_searchResults.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_off_rounded, size: 54, color: AppColors.textMuted),
            const SizedBox(height: 14),
            Text(
              "No ${_categoryTitle.replaceAll('FrameX ', '')} found for '$_activeQuery'",
              style: TextStyle(color: AppColors.textMuted, fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              "Try searching with another title or keyword",
              style: TextStyle(color: AppColors.textMuted.withValues(alpha: 0.6), fontSize: 12),
            ),
          ],
        ),
      );
    }

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Row(
              children: [
                Text(
                  "Found ${_searchResults.length} results for ",
                  style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                ),
                Text(
                  '"$_activeQuery"',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.textPrimary),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              childAspectRatio: 0.58,
              crossAxisSpacing: 10,
              mainAxisSpacing: 14,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final item = _searchResults[index];
                return _buildCatalogCard(item);
              },
              childCount: _searchResults.length,
              addRepaintBoundaries: true,
            ),
          ),
        ),
      ],
    );
  }

  /// Structured Home Content: Hero Carousel + Shelves + Infinite Grid
  Widget _buildStructuredContentView(int crossAxisCount) {
    final tabs = _currentFilterTabs;
    final isDefaultView = _selectedFilterIndex == 0;

    return CustomScrollView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      slivers: [
        // 1. Featured Top Trending Hero Banner (when on default trending tab)
        if (isDefaultView && _heroItems.isNotEmpty)
          SliverToBoxAdapter(
            child: _buildHeroCarousel(),
          ),

        // 2. Filter Pills Navigation Bar
        SliverToBoxAdapter(
          child: _buildFilterPills(tabs),
        ),

        // 3. Structured Horizontal Shelves (Rendered when on the default "Trending" tab)
        if (isDefaultView) ...[
          // Shelf 1: Top Trending
          if (_trendingShelf.isNotEmpty)
            SliverToBoxAdapter(
              child: _buildShelf(
                title: "🔥 Top Trending Today",
                subtitle: "Most watched by users right now",
                items: _trendingShelf,
              ),
            ),

          // Shelf 2: Most Popular
          if (_popularShelf.isNotEmpty)
            SliverToBoxAdapter(
              child: _buildShelf(
                title: "⭐ All-Time Popular",
                subtitle: "Highest viewership on FrameXTV",
                items: _popularShelf,
              ),
            ),

          // Shelf 3: Top Rated
          if (_topRatedShelf.isNotEmpty)
            SliverToBoxAdapter(
              child: _buildShelf(
                title: "🏆 Critically Acclaimed & Top Rated",
                subtitle: "Highest user ratings worldwide",
                items: _topRatedShelf,
              ),
            ),

          // Shelf 4: Spotlight (Bollywood / Sci-Fi / Anime Movies)
          if (_spotlightShelf.isNotEmpty)
            SliverToBoxAdapter(
              child: _buildShelf(
                title: _currentCategory == FrameXTVCategoryType.movies
                    ? "🎬 Indian Hindi & Bollywood Cinema"
                    : _currentCategory == FrameXTVCategoryType.series
                        ? "🚀 Sci-Fi & Fantasy TV Shows"
                        : "🎬 Acclaimed Anime Feature Movies",
                subtitle: "Curated collection",
                items: _spotlightShelf,
              ),
            ),

          // Header for "Browse All" Grid
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 22, 14, 8),
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 18,
                    decoration: BoxDecoration(
                      color: _categoryAccentColor,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    "Browse All ${_categoryTitle.replaceAll('FrameX ', '')}",
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],

        // 4. Infinite Scrolling Grid for Current Filter
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              childAspectRatio: 0.58,
              crossAxisSpacing: 10,
              mainAxisSpacing: 14,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                if (index >= _gridItems.length) {
                  return Container(
                    decoration: BoxDecoration(
                      color: AppColors.surfaceLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  );
                }
                final item = _gridItems[index];
                return _buildCatalogCard(item);
              },
              childCount: _gridItems.length + (_isLoadingMore ? crossAxisCount : 0),
            ),
          ),
        ),

        // Bottom Loading Indicator
        if (_isLoadingMore)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: CircularProgressIndicator(
                  color: _categoryAccentColor,
                  strokeWidth: 2.5,
                ),
              ),
            ),
          ),

        const SliverToBoxAdapter(child: SizedBox(height: 36)),
      ],
    );
  }

  /// 1. Top Featured Hero Carousel
  Widget _buildHeroCarousel() {
    final accent = _categoryAccentColor;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
      child: AspectRatio(
        aspectRatio: 16 / 9.2,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                controller: _heroPageController,
                itemCount: _heroItems.length,
                onPageChanged: (idx) {
                  setState(() => _heroCurrentIndex = idx);
                },
                itemBuilder: (context, idx) {
                  final item = _heroItems[idx];
                  return GestureDetector(
                    onTap: () => _openDetail(item),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // Backdrop Image
                        CachedNetworkImage(
                          imageUrl: item.backdropUrl,
                          fit: BoxFit.cover,
                          memCacheWidth: 1000,
                          placeholder: (context, url) => Container(color: AppColors.surfaceLight),
                          errorWidget: (context, url, error) => Container(
                            color: AppColors.surfaceLight,
                            child: Icon(Icons.broken_image_rounded, color: AppColors.textMuted),
                          ),
                        ),

                        // Vignette & Bottom Gradient
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                stops: const [0.0, 0.45, 0.85, 1.0],
                                colors: [
                                  Colors.black.withValues(alpha: 0.15),
                                  Colors.black.withValues(alpha: 0.40),
                                  Colors.black.withValues(alpha: 0.85),
                                  Colors.black.withValues(alpha: 0.98),
                                ],
                              ),
                            ),
                          ),
                        ),

                        // Hero Info Overlay
                        Positioned(
                          left: 14,
                          right: 14,
                          bottom: 12,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Top Badges (Rating + HD + Type)
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: Colors.amber.withValues(alpha: 0.9),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.star_rounded, color: Colors.black, size: 12),
                                        const SizedBox(width: 3),
                                        Text(
                                          item.ratingFormatted,
                                          style: const TextStyle(
                                            color: Colors.black,
                                            fontWeight: FontWeight.w900,
                                            fontSize: 10.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: accent,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      item.isTv ? "TV SERIES" : "4K UHD",
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 9.5,
                                        letterSpacing: 0.4,
                                      ),
                                    ),
                                  ),
                                  if (item.year.isNotEmpty) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      item.year,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 6),

                              // Title
                              Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.4,
                                  shadows: [
                                    Shadow(color: Colors.black, blurRadius: 4),
                                  ],
                                ),
                              ),

                              const SizedBox(height: 8),

                              // Action Buttons
                              Row(
                                children: [
                                  // Watch Now Button
                                  ElevatedButton.icon(
                                    onPressed: () => _openDetail(item),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: accent,
                                      foregroundColor: Colors.white,
                                      elevation: 4,
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                                    label: const Text(
                                      "Watch Now",
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                    ),
                                  ),
                                  const SizedBox(width: 10),

                                  // Details Button
                                  OutlinedButton.icon(
                                    onPressed: () => _openDetail(item),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.white,
                                      side: const BorderSide(color: Colors.white38),
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                    icon: const Icon(Icons.info_outline_rounded, size: 16),
                                    label: const Text(
                                      "Details",
                                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),

              // Page Indicator Dots
              Positioned(
                top: 10,
                right: 12,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(_heroItems.length, (i) {
                    final isCurrent = i == _heroCurrentIndex;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.symmetric(horizontal: 2.5),
                      width: isCurrent ? 16 : 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: isCurrent ? accent : Colors.white38,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 2. Interactive Filter Chips Bar
  Widget _buildFilterPills(List<String> tabs) {
    final accent = _categoryAccentColor;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: tabs.asMap().entries.map((entry) {
          final idx = entry.key;
          final title = entry.value;
          final isSelected = _selectedFilterIndex == idx;

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: InkWell(
              onTap: () => _onFilterTabSelected(idx),
              borderRadius: BorderRadius.circular(20),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: isSelected ? accent : AppColors.surfaceLight,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected ? accent : AppColors.glassBorder,
                    width: isSelected ? 1.4 : 1.0,
                  ),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: accent.withValues(alpha: 0.35),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  title,
                  style: TextStyle(
                    color: isSelected ? Colors.white : AppColors.textSecondary,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  /// 3. Curated Horizontal Shelf with Title and Subtitle
  Widget _buildShelf({
    required String title,
    required String subtitle,
    required List<FrameXTVItem> items,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 18, 14, 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                  ),
                ],
              ),
            ],
          ),
        ),
        SizedBox(
          height: 215,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: items.length,
            itemBuilder: (context, idx) {
              final item = items[idx];
              return Container(
                width: 122,
                margin: const EdgeInsets.only(right: 10),
                child: _buildCatalogCard(item),
              );
            },
          ),
        ),
      ],
    );
  }

  /// 4. Structured Poster Card with Star Rating & Badges
  Widget _buildCatalogCard(FrameXTVItem item) {
    final accent = _categoryAccentColor;

    return RepaintBoundary(
      child: InkWell(
        onTap: () => _openDetail(item),
        borderRadius: BorderRadius.circular(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Poster Image with Badges
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: CachedNetworkImage(
                    imageUrl: item.posterUrl,
                    fit: BoxFit.cover,
                    memCacheWidth: 320,
                    maxWidthDiskCache: 600,
                    fadeInDuration: const Duration(milliseconds: 140),
                    placeholder: (context, url) => Container(color: AppColors.surfaceLight),
                    errorWidget: (context, url, error) => Container(
                      color: AppColors.surfaceLight,
                      child: Icon(Icons.broken_image_rounded, color: AppColors.textMuted),
                    ),
                  ),
                ),

                // Top Star Rating Badge
                Positioned(
                  top: 5,
                  right: 5,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.white24, width: 0.5),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.star_rounded, color: Colors.amber, size: 11),
                        const SizedBox(width: 2),
                        Text(
                          item.ratingFormatted,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Bottom Left Media Type Tag (TV / HD)
                Positioned(
                  bottom: 5,
                  left: 5,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.90),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      item.isTv ? "TV" : "HD",
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 8.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 5),

          // Title
          Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.bold,
              fontSize: 11.5,
            ),
          ),

          // Release Year / Season info
          if (item.year.isNotEmpty)
            Text(
              item.isTv && item.numberOfSeasons != null && item.numberOfSeasons! > 0
                  ? "${item.year} • ${item.numberOfSeasons}S"
                  : item.year,
              style: TextStyle(color: AppColors.textMuted, fontSize: 10),
            ),
        ],
      ),
    ),
  );
}
}
