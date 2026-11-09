import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/tikporn_model.dart';
import '../../../services/tikporn_service.dart';
import 'tikporn_all_models_screen.dart';
import 'tikporn_profile_screen.dart';
import 'widgets/tikporn_reels_player_screen.dart';

/// TikPorn Explorer Screen
/// Features:
/// 1. Top Header: Models Profile Stories Carousel (Interactive & Styled)
/// 2. Category Carousel (All, Trending, Latest, Indian, Desi, etc.)
/// 3. Systematic 3-Tab Bottom Navigation: Home | Reels | Search
/// 4. Every video plays in full-screen vertical swipe Reels format with preloading
class TikPornExplorerScreen extends StatefulWidget {
  const TikPornExplorerScreen({super.key});

  @override
  State<TikPornExplorerScreen> createState() => _TikPornExplorerScreenState();
}

class _TikPornExplorerScreenState extends State<TikPornExplorerScreen> {
  final ScrollController _homeScrollController = ScrollController();
  final ScrollController _searchScrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();

  List<TikPornVideoItem> _reels = [];
  List<TikPornModelItem> _models = [];
  List<TikPornVideoItem> _searchResults = [];
  bool _isLoading = true;
  bool _isLoadingModels = true;
  bool _isLoadingMore = false;
  bool _isSearching = false;
  int _currentPage = 1;
  int _searchPage = 1;
  int _selectedBottomIndex = 0;
  String _selectedCategory = 'All';
  String _searchQuery = '';
  Timer? _searchDebounce;

  static const Map<String, String> _cdnHeaders = {
    'Referer': 'https://tik.porn/',
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36',
  };

  static const List<String> _categories = [
    'All',
    'Trending',
    'Latest',
    'Indian',
    'Desi',
    'Amateur',
    'POV',
    'MILF',
    'Teen',
    'Solo',
    'Hardcore',
  ];

  List<String> _popularSearchTags = [
    'Indian',
    'Desi',
    'Trending',
    'Viral',
    'Teen',
    'POV',
    'Amateur',
    'Bikini',
    'Solo',
    'Anal',
    'Cosplay',
    'Russian',
  ];

  @override
  void initState() {
    super.initState();
    _fetchInitialData();
    _homeScrollController.addListener(_onHomeScroll);
  }

  @override
  void dispose() {
    _homeScrollController.dispose();
    _searchScrollController.dispose();
    _searchController.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  void _onHomeScroll() {
    if (_homeScrollController.position.pixels >=
            _homeScrollController.position.maxScrollExtent - 350 &&
        !_isLoading &&
        !_isLoadingMore) {
      _loadMoreHomeReels();
    }
  }

  Future<void> _fetchInitialData() async {
    _fetchTopModels();
    _fetchReels(refresh: true);
    _fetchTrends();
  }

  Future<void> _fetchTrends() async {
    try {
      final trends = await TikPornService.instance.fetchSearchTrends();
      if (trends.isNotEmpty && mounted) {
        setState(() => _popularSearchTags = trends);
      }
    } catch (_) {}
  }

  Future<void> _fetchTopModels() async {
    setState(() => _isLoadingModels = true);
    try {
      final models = await TikPornService.instance.fetchTopModels();
      if (mounted) {
        setState(() {
          _models = models;
          _isLoadingModels = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingModels = false);
    }
  }

  Future<void> _fetchReels({bool refresh = false}) async {
    if (refresh) _currentPage = 1;
    setState(() => _isLoading = true);

    try {
      final results = await TikPornService.instance.fetchVideos(
        page: _currentPage,
        categorySlug: _selectedCategory == 'All' ? null : _selectedCategory,
      );

      if (mounted) {
        setState(() {
          if (refresh) _reels = results;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("TikPornExplorer _fetchReels error: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMoreHomeReels() async {
    if (_isLoadingMore) return;
    setState(() => _isLoadingMore = true);

    try {
      final nextPage = _currentPage + 1;
      final moreResults = await TikPornService.instance.fetchVideos(
        page: nextPage,
        categorySlug: _selectedCategory == 'All' ? null : _selectedCategory,
      );

      if (mounted) {
        setState(() {
          _currentPage = nextPage;
          final existingIds = _reels.map((v) => v.id).toSet();
          _reels.addAll(moreResults.where((v) => !existingIds.contains(v.id)));
          _isLoadingMore = false;
        });
      }
    } catch (e) {
      debugPrint("TikPornExplorer _loadMore error: $e");
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _onSearchChanged(String val) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      final clean = val.trim();
      setState(() => _searchQuery = clean);
      if (clean.isNotEmpty) {
        _performSearch(clean, refresh: true);
      } else {
        setState(() => _searchResults = []);
      }
    });
  }

  Future<void> _performSearch(String query, {bool refresh = false}) async {
    if (refresh) _searchPage = 1;
    setState(() => _isSearching = true);

    try {
      final res = await TikPornService.instance.searchVideos(query, page: _searchPage);
      if (mounted) {
        setState(() {
          if (refresh) {
            _searchResults = res;
          } else {
            final existing = _searchResults.map((e) => e.id).toSet();
            _searchResults.addAll(res.where((e) => !existing.contains(e.id)));
          }
          _isSearching = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  // ── OPEN VIDEO IN FULL REELS FORMAT PLAYER ───────────────────────────────────

  void _openReelsPlayer({
    required List<TikPornVideoItem> playlist,
    required int initialIndex,
  }) {
    if (playlist.isEmpty || initialIndex < 0 || initialIndex >= playlist.length) {
      return;
    }
    HapticFeedback.selectionClick();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TikPornReelsPlayerScreen(
          playlist: playlist,
          initialIndex: initialIndex,
          isStandalone: true,
        ),
      ),
    );
  }

  void _openModelProfile(TikPornModelItem model) {
    HapticFeedback.selectionClick();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TikPornProfileScreen(
          modelName: model.name,
          username: model.name,
          modelSlug: model.basePath.replaceAll('/', ''),
          avatarUrl: model.avatarUrl,
        ),
      ),
    );
  }

  // ── BUILD MAIN SCREEN ───────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0D0D0D) : const Color(0xFFF9F9F9),
      body: IndexedStack(
        index: _selectedBottomIndex,
        children: [
          // Tab 0: Home (Models Header Stories + Category Chips + Reels Grid)
          _buildHomeTab(isDark),

          // Tab 1: Fullscreen Reels Vertical Scroll Feed
          _buildReelsFeedTab(),

          // Tab 2: Search Tab
          _buildSearchTab(isDark),
        ],
      ),
      bottomNavigationBar: _buildBottomNavigation(isDark),
    );
  }

  // ── TAB 0: HOME SCREEN ─────────────────────────────────────────────────────

  Widget _buildHomeTab(bool isDark) {
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: const Color(0xFFFF1744),
        onRefresh: () async {
          await _fetchTopModels();
          await _fetchReels(refresh: true);
        },
        child: CustomScrollView(
          controller: _homeScrollController,
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            // Top App Bar
            SliverToBoxAdapter(
              child: _buildTopBrandBar(isDark),
            ),

            // Models Profile Header Stories Carousel
            SliverToBoxAdapter(
              child: _buildModelsStoriesCarousel(isDark),
            ),

            // Category Chips Carousel
            SliverToBoxAdapter(
              child: _buildCategoryChips(isDark),
            ),

            // Section Title
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.local_fire_department_rounded,
                          color: Color(0xFFFF1744),
                          size: 20,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _selectedCategory == 'All'
                              ? 'Trending Reels'
                              : '$_selectedCategory Reels',
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '${_reels.length} videos',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white54 : Colors.black45,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Main Reels Portrait Grid
            _buildReelsGrid(isDark),

            // Extra space for bottom bar
            const SliverToBoxAdapter(
              child: SizedBox(height: 70),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBrandBar(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                color: isDark ? Colors.white : Colors.black87,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              const SizedBox(width: 14),
              // Logo
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFF1744), Color(0xFFFF4081)],
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 18),
              ),
              const SizedBox(width: 8),
              Text(
                'TikPorn',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              Container(
                margin: const EdgeInsets.only(left: 6),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF1744).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  '18+ REELS',
                  style: TextStyle(
                    color: Color(0xFFFF1744),
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          Row(
            children: [
              IconButton(
                icon: Icon(Icons.search_rounded, color: isDark ? Colors.white70 : Colors.black54),
                onPressed: () => setState(() => _selectedBottomIndex = 2),
              ),
              IconButton(
                icon: Icon(Icons.refresh_rounded, color: isDark ? Colors.white70 : Colors.black54),
                onPressed: () {
                  _fetchTopModels();
                  _fetchReels(refresh: true);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── HEADER: MODELS PROFILE STORIES CAROUSEL ────────────────────────────────

  Widget _buildModelsStoriesCarousel(bool isDark) {
    if (_isLoadingModels && _models.isEmpty) {
      return SizedBox(
        height: 104,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          itemCount: 6,
          itemBuilder: (context, index) => Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: isDark ? Colors.white10 : Colors.black12,
                ),
                const SizedBox(height: 6),
                Container(
                  width: 50,
                  height: 10,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white10 : Colors.black12,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Top Models & Creators',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
              InkWell(
                onTap: () => TikPornAllModelsScreen.open(context, _models),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Row(
                    children: [
                      Text(
                        'View All (${_models.length})',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFFFF1744),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 3),
                      const Icon(Icons.arrow_forward_ios_rounded, size: 11, color: Color(0xFFFF1744)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 108,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: _models.length,
            itemBuilder: (ctx, idx) {
              final model = _models[idx];
              return _buildModelStoryItem(model, isDark);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildModelStoryItem(TikPornModelItem model, bool isDark) {
    final avatar = TikPornService.proxyMediaUrl(model.avatarUrl);

    return GestureDetector(
      onTap: () => _openModelProfile(model),
      child: Container(
        width: 76,
        margin: const EdgeInsets.symmetric(horizontal: 5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Circular Avatar with Glowing Gradient Border
            Stack(
              alignment: Alignment.bottomRight,
              children: [
                Container(
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFF1744), Color(0xFFFF4081), Color(0xFF7C4DFF)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFFF1744).withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(1.5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDark ? const Color(0xFF0D0D0D) : Colors.white,
                    ),
                    child: ClipOval(
                      child: SizedBox(
                        width: 54,
                        height: 54,
                        child: avatar.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: avatar,
                                httpHeaders: _cdnHeaders,
                                fit: BoxFit.cover,
                                placeholder: (ctx, url) => Container(
                                  color: isDark ? Colors.white12 : Colors.grey[200],
                                  child: const Icon(Icons.person, color: Colors.white38, size: 26),
                                ),
                                errorWidget: (ctx, url, err) => Container(
                                  color: isDark ? Colors.white12 : Colors.grey[200],
                                  child: const Icon(Icons.person, color: Colors.white70, size: 26),
                                ),
                              )
                            : Container(
                                color: isDark ? Colors.white12 : Colors.grey[200],
                                child: const Icon(Icons.person, color: Colors.white70, size: 26),
                              ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 1,
                  right: 1,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(
                      color: Color(0xFF00B0FF),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.check, color: Colors.white, size: 9),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            // Model Name
            Text(
              model.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── CATEGORY CHIPS ─────────────────────────────────────────────────────────

  Widget _buildCategoryChips(bool isDark) {
    return SizedBox(
      height: 42,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        itemCount: _categories.length,
        itemBuilder: (ctx, idx) {
          final cat = _categories[idx];
          final isSelected = _selectedCategory == cat;

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _selectedCategory = cat;
                });
                _fetchReels(refresh: true);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  gradient: isSelected
                      ? const LinearGradient(
                          colors: [Color(0xFFFF1744), Color(0xFFFF5252)],
                        )
                      : null,
                  color: isSelected
                      ? null
                      : (isDark ? const Color(0xFF1E1E1E) : Colors.white),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected
                        ? Colors.transparent
                        : (isDark ? Colors.white12 : Colors.black12),
                  ),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: const Color(0xFFFF1744).withValues(alpha: 0.35),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  cat,
                  style: TextStyle(
                    color: isSelected
                        ? Colors.white
                        : (isDark ? Colors.white70 : Colors.black87),
                    fontSize: 12.5,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ── REELS GRID ─────────────────────────────────────────────────────────────

  Widget _buildReelsGrid(bool isDark) {
    if (_isLoading) {
      return SliverToBoxAdapter(
        child: Container(
          height: 320,
          alignment: Alignment.center,
          child: const CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFFF1744)),
          ),
        ),
      );
    }

    if (_reels.isEmpty) {
      return SliverToBoxAdapter(
        child: Container(
          padding: const EdgeInsets.all(32),
          alignment: Alignment.center,
          child: Column(
            children: [
              const Icon(Icons.videocam_off_rounded, size: 54, color: Colors.white24),
              const SizedBox(height: 14),
              Text(
                'No Reels found for $_selectedCategory',
                style: TextStyle(
                  color: isDark ? Colors.white70 : Colors.black87,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: () => _fetchReels(refresh: true),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Refresh'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF1744),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          childAspectRatio: 0.65,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        delegate: SliverChildBuilderDelegate(
          (ctx, idx) {
            final reel = _reels[idx];
            return _buildReelGridCard(reel, idx, isDark, _reels);
          },
          childCount: _reels.length,
        ),
      ),
    );
  }

  Widget _buildReelGridCard(
    TikPornVideoItem reel,
    int index,
    bool isDark,
    List<TikPornVideoItem> playlist,
  ) {
    return GestureDetector(
      onTap: () => _openReelsPlayer(playlist: playlist, initialIndex: index),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Poster
            CachedNetworkImage(
              imageUrl: reel.posterUrl,
              httpHeaders: _cdnHeaders,
              fit: BoxFit.cover,
              placeholder: (context, url) => Container(
                color: isDark ? const Color(0xFF1A1A1A) : Colors.grey[200],
              ),
              errorWidget: (context, error, stackTrace) => Container(
                color: isDark ? const Color(0xFF1A1A1A) : Colors.grey[200],
                child: const Icon(Icons.movie_rounded, color: Colors.white24, size: 36),
              ),
            ),

            // Gradient overlay
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.85),
                    ],
                    stops: const [0.45, 1.0],
                  ),
                ),
              ),
            ),

            // Duration chip (top left)
            if (reel.duration.isNotEmpty)
              Positioned(
                top: 8,
                left: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    reel.duration,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),

            // Center play circle
            const Center(
              child: CircleAvatar(
                radius: 19,
                backgroundColor: Colors.black45,
                child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 24),
              ),
            ),

            // Bottom info (Title, Creator, Likes)
            Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    reel.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          '@${reel.username}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          const Icon(Icons.favorite_rounded, color: Color(0xFFFF1744), size: 12),
                          const SizedBox(width: 3),
                          Text(
                            reel.likes > 0 ? '${reel.likes}' : 'Viral',
                            style: const TextStyle(color: Colors.white70, fontSize: 10.5),
                          ),
                        ],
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

  void _shuffleAndRefreshReels() {
    HapticFeedback.mediumImpact();
    setState(() {
      _reels.shuffle();
    });
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFFFF1744),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        margin: const EdgeInsets.only(bottom: 70, left: 24, right: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: const Row(
          children: [
            Icon(Icons.shuffle_rounded, color: Colors.white, size: 20),
            SizedBox(width: 10),
            Text('🔀 Random Reels Shuffled!', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  // ── TAB 1: FULLSCREEN REELS VERTICAL FEED ──────────────────────────────────

  Widget _buildReelsFeedTab() {
    if (_isLoading && _reels.isEmpty) {
      return Container(
        color: Colors.black,
        child: const Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFFF1744)),
          ),
        ),
      );
    }

    if (_reels.isEmpty) {
      return Container(
        color: Colors.black,
        alignment: Alignment.center,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.play_circle_outline_rounded, size: 54, color: Colors.white24),
            const SizedBox(height: 12),
            const Text(
              'No Reels loaded yet',
              style: TextStyle(color: Colors.white70, fontSize: 16),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => _fetchReels(refresh: true),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Refresh'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF1744),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              ),
            ),
          ],
        ),
      );
    }

    return GestureDetector(
      onDoubleTap: () => _shuffleAndRefreshReels(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          TikPornReelsPlayerScreen(
            key: ValueKey('reels_${_reels.firstOrNull?.id}_${_reels.length}'),
            playlist: _reels,
            initialIndex: 0,
            isStandalone: false,
          ),
          // Floating Shuffle / Randomizer button
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            right: 58,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.5),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white24, width: 0.8),
              ),
              child: IconButton(
                icon: const Icon(Icons.shuffle_rounded, color: Colors.white, size: 20),
                tooltip: 'Shuffle Random Reels',
                onPressed: _shuffleAndRefreshReels,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── TAB 2: SEARCH TAB ──────────────────────────────────────────────────────

  Widget _buildSearchTab(bool isDark) {
    return SafeArea(
      child: Column(
        children: [
          // Search Input Bar
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              autofocus: false,
              style: TextStyle(color: isDark ? Colors.white : Colors.black87),
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: 'Search TikPorn reels, models...',
                hintStyle: TextStyle(color: isDark ? Colors.white54 : Colors.black45),
                prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFFFF1744)),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded, size: 20),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _searchQuery = '';
                            _searchResults = [];
                          });
                        },
                      )
                    : null,
                filled: true,
                fillColor: isDark ? const Color(0xFF1C1C1C) : Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
            ),
          ),

          // Popular Keywords tags
          SizedBox(
            height: 38,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              itemCount: _popularSearchTags.length,
              itemBuilder: (ctx, idx) {
                final tag = _popularSearchTags[idx];
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ActionChip(
                    label: Text(tag, style: const TextStyle(fontSize: 12)),
                    backgroundColor: isDark ? const Color(0xFF222222) : Colors.grey[200],
                    labelStyle: TextStyle(color: isDark ? Colors.white70 : Colors.black87),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    side: BorderSide.none,
                    onPressed: () {
                      _searchController.text = tag;
                      _onSearchChanged(tag);
                    },
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 6),

          // Search Results
          Expanded(
            child: _isSearching
                ? const Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFFF1744)),
                    ),
                  )
                : _searchQuery.isNotEmpty && _searchResults.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.search_off_rounded, size: 54, color: Colors.white24),
                            const SizedBox(height: 12),
                            Text(
                              'No reels found for "$_searchQuery"',
                              style: TextStyle(
                                color: isDark ? Colors.white70 : Colors.black87,
                                fontSize: 16,
                              ),
                            ),
                          ],
                        ),
                      )
                    : GridView.builder(
                        controller: _searchScrollController,
                        padding: const EdgeInsets.all(14),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          childAspectRatio: 0.65,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                        ),
                        itemCount: _searchResults.isNotEmpty
                            ? _searchResults.length
                            : _reels.length,
                        itemBuilder: (ctx, idx) {
                          final list = _searchResults.isNotEmpty ? _searchResults : _reels;
                          final reel = list[idx];
                          return _buildReelGridCard(reel, idx, isDark, list);
                        },
                      ),
          ),
        ],
      ),
    );
  }

  // ── BOTTOM NAVIGATION BAR (ONLY 3 TABS: HOME | REELS | SEARCH) ─────────────

  Widget _buildBottomNavigation(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F0F0F) : Colors.white,
        border: Border(
          top: BorderSide(
            color: isDark ? Colors.white10 : Colors.black12,
            width: 0.5,
          ),
        ),
      ),
      child: BottomNavigationBar(
        currentIndex: _selectedBottomIndex,
        onTap: (idx) {
          HapticFeedback.selectionClick();
          if (idx == 1 && _reels.isNotEmpty) {
            // When user taps Reels tab, shuffle so it plays randomly and never repeats same videos
            _reels.shuffle();
          }
          setState(() => _selectedBottomIndex = idx);
        },
        backgroundColor: Colors.transparent,
        elevation: 0,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: const Color(0xFFFF1744),
        unselectedItemColor: isDark ? Colors.white38 : Colors.black38,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
        unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.normal, fontSize: 11),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_rounded),
            activeIcon: Icon(Icons.home_rounded, color: Color(0xFFFF1744)),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.play_circle_outline_rounded),
            activeIcon: Icon(Icons.play_circle_fill_rounded, color: Color(0xFFFF1744)),
            label: 'Reels',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.search_rounded),
            activeIcon: Icon(Icons.search_rounded, color: Color(0xFFFF1744)),
            label: 'Search',
          ),
        ],
      ),
    );
  }
}
