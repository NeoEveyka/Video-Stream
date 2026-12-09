import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/gaiaflix_model.dart';
import '../../../models/link_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../services/gaiaflix_service.dart';
import '../../../services/watch_history_service.dart';
import '../../../utils/responsive_util.dart';
import '../../../utils/back_to_top_helper.dart';
import '../../player/video_player_screen.dart';
import 'gaiaflix_detail_screen.dart';
import 'package:provider/provider.dart';

class GaiaFlixExplorerScreen extends StatefulWidget {
  const GaiaFlixExplorerScreen({super.key});

  @override
  State<GaiaFlixExplorerScreen> createState() => _GaiaFlixExplorerScreenState();
}

class _GaiaFlixExplorerScreenState extends State<GaiaFlixExplorerScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _debounceTimer;

  late TabController _tabController;
  final List<String> _tabs = [
    'All Categories',
    'Movies',
    'Series',
    'Anime',
    'Cartoons',
    'Sports',
  ];

  // Common Genres with TMDB Genre IDs
  final List<Map<String, dynamic>> _genreFilters = [
    {'name': 'All Genres', 'id': null},
    {'name': 'Action', 'id': 28},
    {'name': 'Sci-Fi', 'id': 878},
    {'name': 'Horror', 'id': 27},
    {'name': 'Comedy', 'id': 35},
    {'name': 'Thriller', 'id': 53},
    {'name': 'Drama', 'id': 18},
    {'name': 'Adventure', 'id': 12},
    {'name': 'Crime', 'id': 80},
  ];
  int? _selectedGenreId;

  // Shelf data for "All Categories" view
  List<GaiaFlixItem> _trendingItems = [];
  List<GaiaFlixItem> _popularMovies = [];
  List<GaiaFlixItem> _popularSeries = [];
  List<GaiaFlixItem> _topAnime = [];
  List<GaiaFlixItem> _topCartoons = [];

  // Dedicated Category Items (pre-seeded from initial load & independently paginated)
  List<GaiaFlixItem> _movieItems = [];
  List<GaiaFlixItem> _seriesItems = [];
  List<GaiaFlixItem> _animeItems = [];
  List<GaiaFlixItem> _cartoonItems = [];

  // Search Results
  List<GaiaFlixItem> _searchResults = [];

  Map<String, List<GaiaFlixSportsEvent>> _sportsData = {
    'live': [],
    'upcoming': [],
    'channels': [],
  };

  bool _isLoading = true;
  bool _isLoadingMore = false;
  int _loadingCategoryIndex = -1;
  int _moviePage = 1;
  int _seriesPage = 1;
  int _animePage = 1;
  int _cartoonPage = 1;
  String _activeQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _tabController.addListener(_handleTabChange);
    _loadAllCategoriesView();
  }

  @override
  void dispose() {
    _tabController.removeListener(_handleTabChange);
    _tabController.dispose();
    _scrollController.dispose();
    _searchController.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  void _handleTabChange() {
    if (!_tabController.indexIsChanging) {
      _ensureCategoryLoaded(_tabController.index);
      setState(() {});
    }
  }

  void _onTabTapped(int index) {
    _ensureCategoryLoaded(index);
    setState(() {});
  }

  Future<void> _ensureCategoryLoaded(int index) async {
    try {
      if (index == 1 && _movieItems.isEmpty) {
        final res = await GaiaFlixService.instance.fetchMovies(page: 1, genreId: _selectedGenreId);
        if (mounted) setState(() => _movieItems = res);
      } else if (index == 2 && _seriesItems.isEmpty) {
        final res = await GaiaFlixService.instance.fetchSeries(page: 1);
        if (mounted) setState(() => _seriesItems = res);
      } else if (index == 3 && _animeItems.isEmpty) {
        final res = await GaiaFlixService.instance.fetchAnime(page: 1);
        if (mounted) setState(() => _animeItems = res);
      } else if (index == 4 && _cartoonItems.isEmpty) {
        final res = await GaiaFlixService.instance.fetchCartoons(page: 1);
        if (mounted) setState(() => _cartoonItems = res);
      } else if (index == 5 && (_sportsData['live']?.isEmpty ?? true)) {
        final res = await GaiaFlixService.instance.fetchSportsCatalog();
        if (mounted) setState(() => _sportsData = res);
      }
    } catch (e) {
      debugPrint("GaiaFlix ensure category loaded error: $e");
    }
  }

  /// Loads systematically divided category shelves in parallel for the home view
  Future<void> _loadAllCategoriesView() async {
    setState(() => _isLoading = true);
    try {
      final futures = await Future.wait([
        GaiaFlixService.instance.fetchTrending(page: 1),
        GaiaFlixService.instance.fetchPopularMovies(page: 1),
        GaiaFlixService.instance.fetchPopularSeries(page: 1),
        GaiaFlixService.instance.fetchAnime(page: 1),
        GaiaFlixService.instance.fetchCartoons(page: 1),
        GaiaFlixService.instance.fetchSportsCatalog(),
      ]);

      if (mounted) {
        setState(() {
          _trendingItems = futures[0] as List<GaiaFlixItem>;
          _popularMovies = futures[1] as List<GaiaFlixItem>;
          _popularSeries = futures[2] as List<GaiaFlixItem>;
          _topAnime = futures[3] as List<GaiaFlixItem>;
          _topCartoons = futures[4] as List<GaiaFlixItem>;
          _sportsData = futures[5] as Map<String, List<GaiaFlixSportsEvent>>;

          // Pre-seed dedicated category tabs immediately so selecting any tab displays content with zero delay!
          if (_movieItems.isEmpty) _movieItems = List.from(_popularMovies);
          if (_seriesItems.isEmpty) _seriesItems = List.from(_popularSeries);
          if (_animeItems.isEmpty) _animeItems = List.from(_topAnime);
          if (_cartoonItems.isEmpty) _cartoonItems = List.from(_topCartoons);

          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("GaiaFlix shelves load error: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMoreForCategory(int categoryIndex) async {
    if (_isLoadingMore || _activeQuery.isNotEmpty) return;
    setState(() {
      _isLoadingMore = true;
      _loadingCategoryIndex = categoryIndex;
    });

    try {
      switch (categoryIndex) {
        case 1:
          _moviePage++;
          final res = await GaiaFlixService.instance.fetchMovies(
            page: _moviePage,
            genreId: _selectedGenreId,
          );
          if (mounted && res.isNotEmpty) {
            setState(() => _movieItems.addAll(res));
          }
          break;
        case 2:
          _seriesPage++;
          final res = await GaiaFlixService.instance.fetchSeries(page: _seriesPage);
          if (mounted && res.isNotEmpty) {
            setState(() => _seriesItems.addAll(res));
          }
          break;
        case 3:
          _animePage++;
          final res = await GaiaFlixService.instance.fetchAnime(page: _animePage);
          if (mounted && res.isNotEmpty) {
            setState(() => _animeItems.addAll(res));
          }
          break;
        case 4:
          _cartoonPage++;
          final res = await GaiaFlixService.instance.fetchCartoons(page: _cartoonPage);
          if (mounted && res.isNotEmpty) {
            setState(() => _cartoonItems.addAll(res));
          }
          break;
      }
    } catch (e) {
      debugPrint("GaiaFlix load more error: $e");
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingMore = false;
          _loadingCategoryIndex = -1;
        });
      }
    }
  }

  Future<void> _filterByGenre(int? genreId) async {
    setState(() {
      _selectedGenreId = genreId;
      _moviePage = 1;
      _isLoading = true;
    });
    if (_tabController.index != 1) {
      _tabController.animateTo(1);
    }
    try {
      final res = await GaiaFlixService.instance.fetchMovies(
        page: 1,
        genreId: genreId,
      );
      if (mounted) {
        setState(() {
          _movieItems = res;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Filter genre error: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onSearchChanged(String val) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 350), () async {
      final q = val.trim();
      if (_activeQuery != q) {
        setState(() {
          _activeQuery = q;
        });
        if (q.isNotEmpty) {
          try {
            final res = await GaiaFlixService.instance.searchCatalog(q, page: 1);
            if (mounted) {
              setState(() {
                _searchResults = res;
              });
            }
          } catch (_) {}
        }
      }
    });
  }

  void _openDetail(GaiaFlixItem item) {
    HapticFeedback.lightImpact();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GaiaFlixDetailScreen(item: item),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = ResponsiveUtil.isDesktop(context);

    return AutoScrollBackScope(
      controller: _scrollController,
      child: Scaffold(
        backgroundColor: const Color(0xFF08090C),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0D0F15),
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
            onPressed: () => BackToTopHelper.pop(context, controller: _scrollController),
          ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF6366F1), Color(0xFFE50914)],
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                "GAIAFLIX",
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              "Streaming Hub",
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 17,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: "Open gaiaflix.live in Browser",
            icon: const Icon(Icons.open_in_browser_rounded, color: Colors.white70),
            onPressed: () => GaiaFlixService.instance.openExternalUrl('https://gaiaflix.live'),
          ),
          IconButton(
            tooltip: "Refresh Catalog",
            icon: const Icon(Icons.refresh_rounded, color: Colors.white70),
            onPressed: () {
              if (_tabController.index == 0) {
                _loadAllCategoriesView();
              } else {
                _ensureCategoryLoaded(_tabController.index);
              }
            },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(100),
          child: Column(
            children: [
              // Search input
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                child: Container(
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFF161A23),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.1),
                    ),
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: _onSearchChanged,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                    cursorColor: const Color(0xFF6366F1),
                    decoration: InputDecoration(
                      hintText: "Search movies, series, anime, cartoons...",
                      hintStyle: TextStyle(
                        color: Colors.white.withValues(alpha: 0.4),
                      ),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: Color(0xFF6366F1),
                        size: 20,
                      ),
                      suffixIcon: _activeQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                _onSearchChanged('');
                              },
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
              ),

              // Categories TabBar
              TabBar(
                controller: _tabController,
                onTap: _onTabTapped,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                indicatorColor: const Color(0xFFE50914),
                indicatorWeight: 3,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white54,
                labelStyle: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontWeight: FontWeight.normal,
                  fontSize: 13,
                ),
                tabs: _tabs.map((tab) => Tab(text: tab)).toList(),
              ),
            ],
          ),
        ),
      ),
      body: _isLoading
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(
                    strokeWidth: 3,
                    valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF6366F1)),
                  ),
                  SizedBox(height: 16),
                  Text(
                    "Connecting to GaiaFlix...",
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            )
          : RefreshIndicator(
              color: const Color(0xFF6366F1),
              backgroundColor: const Color(0xFF161A23),
              onRefresh: () async {
                if (_activeQuery.isNotEmpty) {
                  final res = await GaiaFlixService.instance.searchCatalog(_activeQuery, page: 1);
                  if (mounted) setState(() => _searchResults = res);
                } else if (_tabController.index == 0) {
                  await _loadAllCategoriesView();
                } else if (_tabController.index == 1) {
                  _moviePage = 1;
                  final res = await GaiaFlixService.instance.fetchMovies(page: 1, genreId: _selectedGenreId);
                  if (mounted) setState(() => _movieItems = res);
                } else if (_tabController.index == 2) {
                  _seriesPage = 1;
                  final res = await GaiaFlixService.instance.fetchSeries(page: 1);
                  if (mounted) setState(() => _seriesItems = res);
                } else if (_tabController.index == 3) {
                  _animePage = 1;
                  final res = await GaiaFlixService.instance.fetchAnime(page: 1);
                  if (mounted) setState(() => _animeItems = res);
                } else if (_tabController.index == 4) {
                  _cartoonPage = 1;
                  final res = await GaiaFlixService.instance.fetchCartoons(page: 1);
                  if (mounted) setState(() => _cartoonItems = res);
                } else if (_tabController.index == 5) {
                  final res = await GaiaFlixService.instance.fetchSportsCatalog();
                  if (mounted) setState(() => _sportsData = res);
                }
              },
              child: _activeQuery.isNotEmpty
                  ? _buildSearchResultsGrid(isDesktop)
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _buildAllCategoriesShelvesView(isDesktop),
                        _buildDedicatedTabGrid(
                          items: _movieItems,
                          isDesktop: isDesktop,
                          showGenreFilter: true,
                          categoryIndex: 1,
                        ),
                        _buildDedicatedTabGrid(
                          items: _seriesItems,
                          isDesktop: isDesktop,
                          showGenreFilter: false,
                          categoryIndex: 2,
                        ),
                        _buildDedicatedTabGrid(
                          items: _animeItems,
                          isDesktop: isDesktop,
                          showGenreFilter: false,
                          categoryIndex: 3,
                        ),
                        _buildDedicatedTabGrid(
                          items: _cartoonItems,
                          isDesktop: isDesktop,
                          showGenreFilter: false,
                          categoryIndex: 4,
                        ),
                        _buildSportsView(),
                      ],
                    ),
            ),
    ),
    );
  }

  /// Systematically Divided Shelves / Reels for "All Categories" Tab
  Widget _buildAllCategoriesShelvesView(bool isDesktop) {
    final heroItem = _trendingItems.isNotEmpty ? _trendingItems.first : null;

    return ListView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 30),
      children: [
        // 1. Featured Hero Banner
        if (heroItem != null) _buildHeroBanner(heroItem),

        // 2. Genre Quick Filters Row
        _buildGenreChipsRow(),

        // 3. 🔥 Trending This Week
        if (_trendingItems.isNotEmpty)
          _buildCategoryShelf(
            title: "🔥 Trending This Week",
            subtitle: "Top watched movies & shows worldwide",
            items: _trendingItems.skip(1).toList(),
            onSeeAll: () => _tabController.animateTo(1),
          ),

        // 4. 🎬 Blockbuster Movies
        if (_popularMovies.isNotEmpty)
          _buildCategoryShelf(
            title: "🎬 Popular Movies",
            subtitle: "Hollywood & International hits",
            items: _popularMovies,
            onSeeAll: () => _tabController.animateTo(1),
          ),

        // 5. 📺 Binge-Worthy TV Series
        if (_popularSeries.isNotEmpty)
          _buildCategoryShelf(
            title: "📺 Trending TV Series",
            subtitle: "Full seasons & episodes available",
            items: _popularSeries,
            onSeeAll: () => _tabController.animateTo(2),
          ),

        // 6. ⚔️ Top Japanese Anime
        if (_topAnime.isNotEmpty)
          _buildCategoryShelf(
            title: "⚔️ Japanese Anime",
            subtitle: "Subtitled & Hindi/English Dubbed",
            items: _topAnime,
            onSeeAll: () => _tabController.animateTo(3),
          ),

        // 7. 🎨 Cartoons & Animation
        if (_topCartoons.isNotEmpty)
          _buildCategoryShelf(
            title: "🎨 Cartoons & Animation",
            subtitle: "Family & animated adventures",
            items: _topCartoons,
            onSeeAll: () => _tabController.animateTo(4),
          ),

        // 8. 🔴 Live Sports Quick Glance
        if (_sportsData['live'] != null && _sportsData['live']!.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Text(
                      "🔴 Live Sports Now",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                TextButton(
                  onPressed: () => _tabController.animateTo(5),
                  child: const Text("See All Feeds", style: TextStyle(color: Color(0xFF818CF8), fontSize: 12)),
                ),
              ],
            ),
          ),
          ..._sportsData['live']!.take(3).map((ev) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: _buildSportsCard(ev, isLive: true),
              )),
        ],
      ],
    );
  }

  Widget _buildGenreChipsRow() {
    return Container(
      height: 38,
      margin: const EdgeInsets.symmetric(vertical: 10),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        itemCount: _genreFilters.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final g = _genreFilters[index];
          final isSelected = _selectedGenreId == g['id'];
          return GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              _filterByGenre(g['id']);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected
                    ? const Color(0xFF6366F1)
                    : const Color(0xFF161A23),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected ? const Color(0xFF818CF8) : Colors.white12,
                ),
              ),
              child: Center(
                child: Text(
                  g['name'],
                  style: TextStyle(
                    color: isSelected ? Colors.white : Colors.white70,
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Horizontal category shelf for movies/series
  Widget _buildCategoryShelf({
    required String title,
    required String subtitle,
    required List<GaiaFlixItem> items,
    required VoidCallback onSeeAll,
  }) {
    if (items.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.5),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
              GestureDetector(
                onTap: onSeeAll,
                child: const Row(
                  children: [
                    Text(
                      "See All",
                      style: TextStyle(
                        color: Color(0xFF818CF8),
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: Color(0xFF818CF8), size: 18),
                  ],
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 200,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final item = items[index];
              return SizedBox(
                width: 115,
                child: _buildMediaCard(item),
              );
            },
          ),
        ),
      ],
    );
  }

  /// Full 3-column Grid for Dedicated Tabs (Movies, Series, Anime, Cartoons)
  Widget _buildDedicatedTabGrid({
    required List<GaiaFlixItem> items,
    required bool isDesktop,
    bool showGenreFilter = false,
    required int categoryIndex,
  }) {
    if (items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.movie_filter_outlined, size: 64, color: Colors.white.withValues(alpha: 0.3)),
            const SizedBox(height: 12),
            const Text("No titles found", style: TextStyle(color: Colors.white70, fontSize: 16)),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () => _ensureCategoryLoaded(categoryIndex),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF6366F1)),
              child: const Text("Retry Loading", style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
    }

    final crossAxisCount = isDesktop ? 6 : 3;

    return NotificationListener<ScrollNotification>(
      onNotification: (ScrollNotification scrollInfo) {
        if (scrollInfo.metrics.pixels >= scrollInfo.metrics.maxScrollExtent - 400) {
          if (!_isLoadingMore && _activeQuery.isEmpty) {
            _loadMoreForCategory(categoryIndex);
          }
        }
        return false;
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (showGenreFilter)
            SliverToBoxAdapter(child: _buildGenreChipsRow()),

          SliverPadding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 24),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                childAspectRatio: 0.58,
                crossAxisSpacing: 10,
                mainAxisSpacing: 12,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) => _buildMediaCard(items[index]),
                childCount: items.length,
              ),
            ),
          ),

          if (_isLoadingMore && _loadingCategoryIndex == categoryIndex)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF6366F1)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSearchResultsGrid(bool isDesktop) {
    if (_searchResults.isEmpty) {
      return Center(
        child: Text("No search results for '$_activeQuery'", style: const TextStyle(color: Colors.white70)),
      );
    }

    final crossAxisCount = isDesktop ? 6 : 3;
    return GridView.builder(
      cacheExtent: 750,
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 24),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        childAspectRatio: 0.58,
        crossAxisSpacing: 10,
        mainAxisSpacing: 12,
      ),
      itemCount: _searchResults.length,
      itemBuilder: (context, index) => _buildMediaCard(_searchResults[index]),
    );
  }

  Widget _buildHeroBanner(GaiaFlixItem item) {
    return GestureDetector(
      onTap: () => _openDetail(item),
      child: Container(
        height: 220,
        margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.6),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CachedNetworkImage(
                imageUrl: item.backdropUrl,
                fit: BoxFit.cover,
                memCacheWidth: 900,
                maxWidthDiskCache: 1200,
                fadeInDuration: const Duration(milliseconds: 150),
                placeholder: (_, _) => Container(color: const Color(0xFF161A23)),
                errorWidget: (_, _, _) => Container(color: const Color(0xFF161A23)),
              ),
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.4),
                      Colors.black.withValues(alpha: 0.95),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: 14,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE50914),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            item.isTv ? "SERIES" : "FEATURED MOVIE",
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (item.voteAverage > 0)
                          Row(
                            children: [
                              const Icon(Icons.star_rounded, color: Colors.amber, size: 14),
                              const SizedBox(width: 2),
                              Text(
                                item.ratingFormatted,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        if (item.year.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Text(
                            item.year,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.7),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (item.overview != null && item.overview!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.overview!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                          fontSize: 11,
                          height: 1.25,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF6366F1), Color(0xFFE50914)],
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.play_arrow_rounded, color: Colors.white, size: 18),
                              SizedBox(width: 4),
                              Text(
                                "Watch Now",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMediaCard(GaiaFlixItem item) {
    return GestureDetector(
      onTap: () => _openDetail(item),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: const Color(0xFF12151D),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.06),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CachedNetworkImage(
                    imageUrl: item.posterUrl,
                    fit: BoxFit.cover,
                    memCacheWidth: 320,
                    maxWidthDiskCache: 600,
                    fadeInDuration: const Duration(milliseconds: 140),
                    placeholder: (_, _) => Container(
                      color: const Color(0xFF161A23),
                      child: const Center(
                        child: Icon(Icons.movie_rounded, color: Colors.white24, size: 28),
                      ),
                    ),
                    errorWidget: (_, _, _) => Container(
                      color: const Color(0xFF161A23),
                      child: const Center(
                        child: Icon(Icons.broken_image_rounded, color: Colors.white24, size: 28),
                      ),
                    ),
                  ),

                  // Rating pill
                  if (item.voteAverage > 0)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: Colors.amber.withValues(alpha: 0.5),
                            width: 0.8,
                          ),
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
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Type pill
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: item.isTv
                            ? const Color(0xFF6366F1).withValues(alpha: 0.85)
                            : const Color(0xFFE50914).withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        item.isTv ? "TV" : "HD",
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        item.year,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.5),
                          fontSize: 10,
                        ),
                      ),
                      Text(
                        item.isTv ? "Series" : "Movie",
                        style: TextStyle(
                          color: const Color(0xFF6366F1).withValues(alpha: 0.8),
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSportsView() {
    final live = _sportsData['live'] ?? [];
    final upcoming = _sportsData['upcoming'] ?? [];
    final channels = _sportsData['channels'] ?? [];

    if (live.isEmpty && upcoming.isEmpty && channels.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.sports_soccer_rounded, size: 56, color: Colors.white24),
            const SizedBox(height: 12),
            const Text(
              "No live sports matches scheduled right now",
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: () => _ensureCategoryLoaded(5),
              child: const Text("Refresh BinTV Schedule"),
            ),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      children: [
        if (live.isNotEmpty) ...[
          _buildSportsSectionHeader("🔴 LIVE MATCHES NOW", const Color(0xFFEF4444)),
          const SizedBox(height: 10),
          ...live.map((event) => _buildSportsCard(event, isLive: true)),
          const SizedBox(height: 24),
        ],

        if (upcoming.isNotEmpty) ...[
          _buildSportsSectionHeader("📅 UPCOMING EVENTS", const Color(0xFF6366F1)),
          const SizedBox(height: 10),
          ...upcoming.map((event) => _buildSportsCard(event, isLive: false)),
          const SizedBox(height: 24),
        ],

        if (channels.isNotEmpty) ...[
          _buildSportsSectionHeader("📺 24/7 SPORTS CHANNELS", Colors.amber),
          const SizedBox(height: 10),
          ...channels.map((event) => _buildSportsCard(event, isLive: false)),
          const SizedBox(height: 24),
        ],
      ],
    );
  }

  Widget _buildSportsSectionHeader(String title, Color accent) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: accent,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
          ),
        ),
      ],
    );
  }

  Widget _buildSportsCard(GaiaFlixSportsEvent event, {required bool isLive}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF12151D),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isLive
              ? const Color(0xFFEF4444).withValues(alpha: 0.4)
              : Colors.white.withValues(alpha: 0.08),
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: isLive
                ? const Color(0xFFEF4444).withValues(alpha: 0.15)
                : const Color(0xFF1E222D),
            shape: BoxShape.circle,
          ),
          child: Icon(
            isLive ? Icons.live_tv_rounded : Icons.sports_rounded,
            color: isLive ? const Color(0xFFEF4444) : Colors.white70,
            size: 22,
          ),
        ),
        title: Text(
          event.title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  event.category,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.7),
                    fontSize: 10,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                "${event.sources.length} Feeds available",
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.5),
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
        trailing: ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: isLive ? const Color(0xFFEF4444) : const Color(0xFF6366F1),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          onPressed: () => _openSportsFeedsDialog(event),
          child: Text(
            isLive ? "STREAM" : "FEEDS",
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }

  void _openSportsFeedsDialog(GaiaFlixSportsEvent event) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F121A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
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
            const SizedBox(height: 14),
            Text(
              event.title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              "Select a live sports stream source:",
              style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 13),
            ),
            const SizedBox(height: 16),
            ...event.sources.map((src) {
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF161A23),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white12),
                ),
                child: ListTile(
                  leading: const Icon(Icons.play_circle_fill_rounded, color: Color(0xFF6366F1), size: 28),
                  title: Text(
                    src.name,
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    "${src.language} • ${src.hd ? 'HD Feed' : 'Standard'}",
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 11),
                  ),
                  trailing: const Icon(Icons.play_arrow_rounded, color: Color(0xFF6366F1), size: 22),
                  onTap: () {
                    Navigator.pop(ctx);
                    final auth = context.read<AuthProvider>().userModel;
                    final link = LinkModel(
                      id: 'sports_${event.id}_${src.name.replaceAll(RegExp(r'\s+'), '_')}',
                      userId: auth.uid,
                      userName: auth.displayName,
                      userAvatar: auth.photoUrl,
                      title: "${event.title} • ${src.name}",
                      description: "${event.category} • ${src.language} • ${src.hd ? 'HD' : 'SD'}",
                      originalUrl: src.embedUrl,
                      extractedMp4Url: src.embedUrl,
                      thumbnailUrl: event.poster,
                      category: 'Live Sports',
                      createdAt: DateTime.now(),
                    );

                    WatchHistoryService.record(link.id, link: link);
                    Navigator.push(
                      context,
                      VideoPlayerScreen.route(link: link, isTempPlayback: true),
                    );
                  },
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
