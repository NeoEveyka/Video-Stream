import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/kamababa_model.dart';
import '../../../services/kamababa_service.dart';
import '../../../utils/constants.dart';
import '../../../utils/responsive_util.dart';
import '../../../utils/back_to_top_helper.dart';
import 'kamababa_category_videos_screen.dart';
import 'widgets/kamababa_video_card.dart';

/// Central Explorer Screen for KamaBaba Plugin
class KamaBabaExplorerScreen extends StatefulWidget {
  const KamaBabaExplorerScreen({super.key});

  @override
  State<KamaBabaExplorerScreen> createState() => _KamaBabaExplorerScreenState();
}

class _KamaBabaExplorerScreenState extends State<KamaBabaExplorerScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _debounceTimer;

  static const Color brandPrimary = Color(0xFFFF6D00); // KamaBaba flame orange
  static const Color brandDark = Color(0xFFC75214);
  static const Color bgDark = Color(0xFF0F0F18);
  static const Color cardDark = Color(0xFF161624);

  final List<Map<String, String>> _filterOptions = [
    {'id': 'latest', 'label': 'Newest', 'icon': '🔥'},
    {'id': 'popular', 'label': 'Best', 'icon': '👍'},
    {'id': 'most-viewed', 'label': 'Most Viewed', 'icon': '👁️'},
    {'id': 'longest', 'label': 'Longest', 'icon': '⏱️'},
    {'id': 'random', 'label': 'Random', 'icon': '🎲'},
  ];

  final List<Map<String, String>> _quickCategories = [
    {'name': 'All', 'slug': ''},
    {'name': 'Desi', 'slug': 'desi'},
    {'name': 'Bhabhi', 'slug': 'bhabhi'},
    {'name': 'Aunty', 'slug': 'aunty'},
    {'name': 'Bangla XXX', 'slug': 'bangla-sex'},
    {'name': 'Hardcore', 'slug': 'hardcore'},
    {'name': 'HD Sex', 'slug': 'hd-sex'},
    {'name': 'Actress', 'slug': 'actress'},
    {'name': 'Indian Sex', 'slug': 'indian-sex'},
    {'name': 'Hindi Sexy', 'slug': 'hindi-sexy-videos'},
    {'name': 'Anal', 'slug': 'anal'},
    {'name': 'Blowjob', 'slug': 'blowjob'},
    {'name': 'Maid', 'slug': 'maid'},
    {'name': 'Lesbian', 'slug': 'lesbian'},
    {'name': 'Outdoor', 'slug': 'outdoor'},
    {'name': 'Nude Girls', 'slug': 'nude-girls'},
    {'name': 'Bathroom', 'slug': 'bathroom'},
    {'name': 'Gay', 'slug': 'gay'},
    {'name': 'Groupsex', 'slug': 'groupsex'},
    {'name': 'Desi Hidden', 'slug': 'desi-hidden-sex'},
    {'name': 'Indian', 'slug': 'indian'},
  ];

  List<KamaBabaVideoItem> _videos = [];
  List<KamaBabaCategory> _categories = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _isRefreshing = false;
  int _currentPage = 1;
  String _selectedFilter = 'latest';
  String _selectedCategorySlug = '';
  String _activeSearchQuery = '';
  bool _isSearchOpen = false;
  bool _isGridView =
      false; // false = Immersive Feed View, true = 2-Column Grid View

  @override
  void initState() {
    super.initState();
    _fetchVideos();
    _fetchCategories();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 400 &&
        !_isLoading &&
        !_isLoadingMore) {
      _loadMore();
    }
  }

  Future<void> _fetchCategories() async {
    try {
      final cats = await KamaBabaService.instance.fetchCategories();
      if (mounted) setState(() => _categories = cats);
    } catch (e) {
      debugPrint("Error fetching categories: $e");
    }
  }

  Future<void> _fetchVideos({bool refresh = false}) async {
    if (refresh) {
      _currentPage = 1;
      if (mounted) setState(() => _isRefreshing = true);
    }
    if (_videos.isEmpty) {
      setState(() => _isLoading = true);
    }

    try {
      List<KamaBabaVideoItem> results;
      if (_activeSearchQuery.isNotEmpty) {
        results = await KamaBabaService.instance.searchVideos(
          _activeSearchQuery,
          page: 1,
          forceRefresh: refresh,
        );
      } else {
        results = await KamaBabaService.instance.fetchVideos(
          page: 1,
          filter: _selectedFilter,
          categorySlug: _selectedCategorySlug.isNotEmpty
              ? _selectedCategorySlug
              : null,
          forceRefresh: refresh,
        );
      }

      if (mounted) {
        setState(() {
          _videos = results;
          _isLoading = false;
          _isRefreshing = false;
          _currentPage = 1;
        });
      }
    } catch (e) {
      debugPrint("Error fetching KamaBaba videos: $e");
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isRefreshing = false;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || _isLoading) return;
    setState(() => _isLoadingMore = true);

    try {
      final nextPage = _currentPage + 1;
      List<KamaBabaVideoItem> results;
      if (_activeSearchQuery.isNotEmpty) {
        results = await KamaBabaService.instance.searchVideos(
          _activeSearchQuery,
          page: nextPage,
        );
      } else {
        results = await KamaBabaService.instance.fetchVideos(
          page: nextPage,
          filter: _selectedFilter,
          categorySlug: _selectedCategorySlug.isNotEmpty
              ? _selectedCategorySlug
              : null,
        );
      }

      if (mounted) {
        setState(() {
          _currentPage = nextPage;
          final existingUrls = _videos.map((v) => v.url).toSet();
          final uniqueMore = results
              .where((v) => !existingUrls.contains(v.url))
              .toList();
          _videos.addAll(uniqueMore);
          _isLoadingMore = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading more KamaBaba videos: $e");
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _onSearchChanged(String val) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 400), () {
      if (_activeSearchQuery != val.trim()) {
        setState(() {
          _activeSearchQuery = val.trim();
        });
        _fetchVideos(refresh: true);
      }
    });
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {
      _activeSearchQuery = '';
      _isSearchOpen = false;
    });
    _fetchVideos(refresh: true);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final canPop = Navigator.canPop(context);

    return AutoScrollBackScope(
      controller: _scrollController,
      child: Scaffold(
        backgroundColor: isDark ? bgDark : const Color(0xFFF5F5FA),
        appBar: AppBar(
          backgroundColor: isDark ? const Color(0xFF141420) : Colors.white,
          elevation: 0,
          automaticallyImplyLeading: false,
          leading: canPop
              ? IconButton(
                  icon: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: isDark ? Colors.white : Colors.black87,
                    size: 20,
                  ),
                  onPressed: () => BackToTopHelper.pop(context, controller: _scrollController),
                )
              : null,
          titleSpacing: canPop ? 0 : 16,
          title: _buildBrandHeaderTitle(isDark),
          actions: [_buildStructuredHeaderActions(isDark)],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Container(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.black.withValues(alpha: 0.05),
              height: 1,
            ),
          ),
        ),
        body: Column(
          children: [
            // Smooth Animated Search Bar when active
            _buildAnimatedSearchBar(isDark),

            // Active Search Chip Banner if search is active
            if (_activeSearchQuery.isNotEmpty) _buildActiveSearchBanner(isDark),

            // Filter & Categories Header (Visible when not actively searching)
            if (_activeSearchQuery.isEmpty) ...[
              _buildFiltersBar(isDark),
              _buildCategoriesCarousel(isDark),
            ],

            // Main Videos Feed Grid
            Expanded(
              child: _isLoading
                  ? _buildLoadingGrid(context, isDark)
                  : _videos.isEmpty
                  ? _buildEmptyState(isDark)
                  : RefreshIndicator(
                      color: brandPrimary,
                      onRefresh: () => _fetchVideos(refresh: true),
                      child: _buildVideosGrid(context),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// Modern Brand Header Title with KamaBaba flame badge and category indicator
  Widget _buildBrandHeaderTitle(bool isDark) {
    String currentCategoryName = '';
    if (_selectedCategorySlug.isNotEmpty) {
      final matched = _quickCategories.firstWhere(
        (c) => c['slug'] == _selectedCategorySlug,
        orElse: () => {'name': _selectedCategorySlug},
      );
      currentCategoryName = matched['name']!;
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Flame Icon Badge
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFFF3D00), Color(0xFFFF6D00)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(9),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFFF6D00).withValues(alpha: 0.35),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: const Icon(
            Icons.local_fire_department_rounded,
            color: Colors.white,
            size: 16,
          ),
        ),
        const SizedBox(width: 8),

        // Brand Text and Tag
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    "KamaBaba",
                    style: TextStyle(
                      color: isDark ? Colors.white : Colors.black87,
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFF1744), Color(0xFFFF5252)],
                      ),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      "18+",
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 9.5,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 1),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 5.5,
                    height: 5.5,
                    decoration: BoxDecoration(
                      color: const Color(0xFF00E676),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF00E676).withValues(alpha: 0.6),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      currentCategoryName.isNotEmpty
                          ? currentCategoryName
                          : "Desi MMS & HD Streams",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isDark ? Colors.white60 : Colors.black54,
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
      ],
    );
  }

  /// Animated search input bar with smooth expansion
  Widget _buildAnimatedSearchBar(bool isDark) {
    final showBar = _isSearchOpen || _activeSearchQuery.isNotEmpty;
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeInOutCubic,
      child: showBar
          ? Container(
              padding: EdgeInsets.symmetric(
                horizontal: ResponsiveUtil.horizontalPadding(context),
                vertical: 8,
              ),
              color: isDark ? const Color(0xFF141420) : Colors.white,
              child: Container(
                height: 42,
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.07)
                      : const Color(0xFFF0F0F5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: brandPrimary.withValues(alpha: 0.5),
                    width: 1,
                  ),
                ),
                child: TextField(
                  controller: _searchController,
                  autofocus: _isSearchOpen && _activeSearchQuery.isEmpty,
                  onChanged: _onSearchChanged,
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                    fontSize: 13.5,
                  ),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      size: 19,
                      color: brandPrimary,
                    ),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 16),
                            color: isDark ? Colors.white54 : Colors.black54,
                            onPressed: _clearSearch,
                          )
                        : null,
                    hintText: "Search KamaBaba videos (e.g. Desi, Bhabhi, MMS)...",
                    hintStyle: TextStyle(
                      color: isDark ? Colors.white38 : Colors.black38,
                      fontSize: 12.5,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 8,
                    ),
                  ),
                ),
              ),
            )
          : const SizedBox.shrink(),
    );
  }

  /// Proper structured action icons bar in the header
  Widget _buildStructuredHeaderActions(bool isDark) {
    return Container(
      margin: const EdgeInsets.only(right: 12),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.black.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. Search Toggle
          _buildStructuredIconBtn(
            tooltip: _isSearchOpen ? "Close Search" : "Search Videos",
            icon: Icon(
              _isSearchOpen ? Icons.close_rounded : Icons.search_rounded,
              size: 18,
              color: _isSearchOpen || _activeSearchQuery.isNotEmpty
                  ? brandPrimary
                  : (isDark ? Colors.white : Colors.black87),
            ),
            isActive: _isSearchOpen || _activeSearchQuery.isNotEmpty,
            onTap: () {
              setState(() {
                _isSearchOpen = !_isSearchOpen;
                if (!_isSearchOpen && _activeSearchQuery.isNotEmpty) {
                  _clearSearch();
                }
              });
            },
          ),
          _buildActionDivider(isDark),

          // 2. Feed vs Grid View Toggle
          _buildStructuredIconBtn(
            tooltip: _isGridView ? "Feed View" : "Grid View",
            icon: Icon(
              _isGridView ? Icons.view_agenda_rounded : Icons.grid_view_rounded,
              size: 18,
              color: _isGridView
                  ? brandPrimary
                  : (isDark ? Colors.white : Colors.black87),
            ),
            isActive: _isGridView,
            onTap: () {
              setState(() => _isGridView = !_isGridView);
            },
          ),
          _buildActionDivider(isDark),

          // 3. All Categories
          _buildStructuredIconBtn(
            tooltip: "All Categories",
            icon: const Icon(
              Icons.category_rounded,
              size: 18,
              color: brandPrimary,
            ),
            onTap: () => _showAllCategoriesSheet(context, isDark),
          ),
          _buildActionDivider(isDark),

          // 4. Refresh Feed
          _buildStructuredIconBtn(
            tooltip: "Refresh Feed",
            icon: _isRefreshing
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: brandPrimary,
                    ),
                  )
                : Icon(
                    Icons.refresh_rounded,
                    size: 18,
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
            onTap: () => _fetchVideos(refresh: true),
          ),
        ],
      ),
    );
  }

  Widget _buildStructuredIconBtn({
    required Widget icon,
    required String tooltip,
    required VoidCallback onTap,
    bool isActive = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: isActive
                ? brandPrimary.withValues(alpha: 0.18)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: icon,
        ),
      ),
    );
  }

  Widget _buildActionDivider(bool isDark) {
    return Container(
      height: 14,
      width: 1,
      margin: const EdgeInsets.symmetric(horizontal: 2),
      color: isDark
          ? Colors.white.withValues(alpha: 0.08)
          : Colors.black.withValues(alpha: 0.06),
    );
  }

  /// Banner displayed when search results are filtered
  Widget _buildActiveSearchBanner(bool isDark) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: ResponsiveUtil.horizontalPadding(context),
        vertical: 8,
      ),
      color: brandPrimary.withValues(alpha: 0.1),
      child: Row(
        children: [
          const Icon(Icons.search_rounded, size: 15, color: brandPrimary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Search: "$_activeSearchQuery"',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: brandPrimary,
              ),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _clearSearch,
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(Icons.close_rounded, size: 16, color: brandPrimary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFiltersBar(bool isDark) {
    return Container(
      height: 44,
      padding: EdgeInsets.symmetric(
        horizontal: ResponsiveUtil.horizontalPadding(context),
      ),
      color: isDark ? const Color(0xFF141420) : Colors.white,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: _filterOptions.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, idx) {
          final opt = _filterOptions[idx];
          final isSelected =
              _selectedFilter == opt['id'] && _selectedCategorySlug.isEmpty;

          return Center(
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _selectedFilter = opt['id']!;
                  _selectedCategorySlug = '';
                });
                _fetchVideos(refresh: true);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? brandPrimary
                      : (isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : Colors.grey.shade200),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(opt['icon']!, style: const TextStyle(fontSize: 12)),
                    const SizedBox(width: 4),
                    Text(
                      opt['label']!,
                      style: TextStyle(
                        color: isSelected
                            ? Colors.white
                            : (isDark ? Colors.white70 : Colors.black87),
                        fontSize: 12,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCategoriesCarousel(bool isDark) {
    return Container(
      height: 42,
      padding: EdgeInsets.symmetric(
        horizontal: ResponsiveUtil.horizontalPadding(context),
      ),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141420) : Colors.white,
        border: Border(
          bottom: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.06),
          ),
        ),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: _quickCategories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, idx) {
          final cat = _quickCategories[idx];
          final isSelected = _selectedCategorySlug == cat['slug'];

          return Center(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _selectedCategorySlug = cat['slug']!;
                });
                _fetchVideos(refresh: true);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? brandDark
                      : (isDark
                            ? Colors.white.withValues(alpha: 0.04)
                            : Colors.grey.shade100),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isSelected ? brandPrimary : Colors.transparent,
                  ),
                ),
                child: Text(
                  cat['name']!,
                  style: TextStyle(
                    color: isSelected
                        ? Colors.white
                        : (isDark ? Colors.white70 : Colors.black87),
                    fontSize: 11.5,
                    fontWeight: isSelected
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildVideosGrid(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        int cols;
        if (_isGridView) {
          cols = width > 1300 ? 4 : (width > 850 ? 3 : (width > 550 ? 2 : 2));
        } else {
          // Immersive Feed View: 1 card wide on phones, 2 on tablets, 3 on large desktop
          cols = width > 1100 ? 3 : (width > 700 ? 2 : 1);
        }
        final childAspectRatio = cols == 1 ? 1.25 : 1.10;

        return CustomScrollView(
          scrollCacheExtent: ScrollCacheExtent.pixels(800.0),
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            SliverPadding(
              padding: EdgeInsets.symmetric(
                horizontal: ResponsiveUtil.horizontalPadding(context),
                vertical: 12,
              ),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: childAspectRatio,
                ),
                delegate: SliverChildBuilderDelegate(
                  (ctx, idx) {
                    final vid = _videos[idx];
                    return KamaBabaVideoCard(
                      key: ValueKey(vid.url),
                      video: vid,
                      playlist: _videos,
                      playlistIndex: idx,
                    );
                  },
                  childCount: _videos.length,
                  addAutomaticKeepAlives: true,
                  addRepaintBoundaries: true,
                ),
              ),
            ),
            if (_isLoadingMore)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: CircularProgressIndicator(
                      color: brandPrimary,
                      strokeWidth: 2.5,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildLoadingGrid(BuildContext context, bool isDark) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth > 1300
            ? 4
            : (constraints.maxWidth > 850
                  ? 3
                  : (constraints.maxWidth > 550 ? 2 : 1));

        return GridView.builder(
          padding: EdgeInsets.symmetric(
            horizontal: ResponsiveUtil.horizontalPadding(context),
            vertical: 14,
          ),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
            childAspectRatio: cols == 1 ? 1.25 : 1.12,
          ),
          itemCount: 8,
          itemBuilder: (context, index) => Container(
            decoration: BoxDecoration(
              color: isDark ? cardDark : Colors.white,
              borderRadius: BorderRadius.circular(AppConstants.borderRadius),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Container(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.04)
                        : Colors.grey.shade200,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 14,
                        width: double.infinity,
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.05)
                            : Colors.grey.shade200,
                      ),
                      const SizedBox(height: 6),
                      Container(
                        height: 12,
                        width: 120,
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.03)
                            : Colors.grey.shade200,
                      ),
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

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.video_library_outlined,
            size: 64,
            color: isDark ? Colors.white24 : Colors.black26,
          ),
          const SizedBox(height: 16),
          Text(
            _activeSearchQuery.isNotEmpty
                ? "No videos found for \"$_activeSearchQuery\""
                : "No videos found",
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: () => _fetchVideos(refresh: true),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text("Refresh Feed"),
            style: ElevatedButton.styleFrom(
              backgroundColor: brandPrimary,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  void _showAllCategoriesSheet(BuildContext context, bool isDark) {
    HapticFeedback.lightImpact();
    final allCats = _categories.isNotEmpty
        ? _categories
        : KamaBabaService.defaultCategories;
    String catFilter = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF141420) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final displayCats = catFilter.isEmpty
              ? allCats
              : allCats
                    .where(
                      (c) =>
                          c.title.toLowerCase().contains(catFilter) ||
                          c.slug.toLowerCase().contains(catFilter),
                    )
                    .toList();

          return DraggableScrollableSheet(
            initialChildSize: 0.8,
            minChildSize: 0.45,
            maxChildSize: 0.94,
            expand: false,
            builder: (_, scrollController) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white24 : Colors.black26,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(
                        Icons.category_rounded,
                        color: brandPrimary,
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        "All Categories (${displayCats.length})",
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // Category Search Field
                  TextField(
                    onChanged: (val) {
                      setSheetState(() => catFilter = val.trim().toLowerCase());
                    },
                    style: TextStyle(
                      color: isDark ? Colors.white : Colors.black87,
                      fontSize: 13.5,
                    ),
                    decoration: InputDecoration(
                      hintText: "Search categories...",
                      hintStyle: TextStyle(
                        color: isDark ? Colors.white38 : Colors.black38,
                        fontSize: 13,
                      ),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: brandPrimary,
                        size: 18,
                      ),
                      filled: true,
                      fillColor: isDark ? cardDark : Colors.grey.shade100,
                      contentPadding: const EdgeInsets.symmetric(
                        vertical: 0,
                        horizontal: 14,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Expanded(
                    child: displayCats.isEmpty
                        ? Center(
                            child: Text(
                              "No category found matching \"$catFilter\"",
                              style: TextStyle(
                                color: isDark ? Colors.white54 : Colors.black45,
                                fontSize: 13.5,
                              ),
                            ),
                          )
                        : GridView.builder(
                            controller: scrollController,
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  crossAxisSpacing: 12,
                                  mainAxisSpacing: 12,
                                  childAspectRatio: 1.4,
                                ),
                            itemCount: displayCats.length,
                            itemBuilder: (ctx, idx) {
                              final cat = displayCats[idx];
                              return InkWell(
                                borderRadius: BorderRadius.circular(
                                  AppConstants.borderRadius,
                                ),
                                onTap: () {
                                  Navigator.pop(ctx);
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          KamaBabaCategoryVideosScreen(
                                            title: cat.title,
                                            categorySlug: cat.slug,
                                          ),
                                    ),
                                  );
                                },
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    AppConstants.borderRadius,
                                  ),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      if (cat.thumbnailUrl.isNotEmpty)
                                        CachedNetworkImage(
                                          imageUrl: cat.thumbnailUrl,
                                          fit: BoxFit.cover,
                                          errorWidget: (context, url, error) =>
                                              Container(color: cardDark),
                                        )
                                      else
                                        Container(color: cardDark),

                                      // Overlay
                                      Container(
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                              Colors.black.withValues(
                                                alpha: 0.2,
                                              ),
                                              Colors.black.withValues(
                                                alpha: 0.75,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),

                                      // Title
                                      Center(
                                        child: Padding(
                                          padding: const EdgeInsets.all(8),
                                          child: Text(
                                            cat.title,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 15,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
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
      ),
    );
  }
}
