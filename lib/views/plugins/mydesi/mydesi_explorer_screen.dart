import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../models/mydesi_model.dart';
import '../../../services/mydesi_service.dart';
import '../../../utils/responsive_util.dart';
import '../../../utils/back_to_top_helper.dart';
import 'widgets/mydesi_video_card.dart';

/// Central Explorer Screen for Mydesi Adult Streams Plugin
/// Redesigned with Structured Modern Header, View Switcher (Feed/Grid),
/// Zero-Jank Virtualized Slivers, High-Speed In-Memory Caching & Instant Playback
class MydesiExplorerScreen extends StatefulWidget {
  const MydesiExplorerScreen({super.key});

  @override
  State<MydesiExplorerScreen> createState() => _MydesiExplorerScreenState();
}

class _MydesiExplorerScreenState extends State<MydesiExplorerScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _debounceTimer;

  static const Color brandPrimary = Color(0xFFE91E63);
  static const Color brandGradientEnd = Color(0xFFFF4081);
  static const Color bgDark = Color(0xFF0F0F18);

  final List<Map<String, String>> _categories = [
    {'name': 'All / Latest', 'slug': ''},
    {'name': 'Indian', 'slug': 'indian'},
    {'name': 'Desi', 'slug': 'desi'},
    {'name': 'Bhabhi', 'slug': 'bhabhi'},
    {'name': 'Exclusive', 'slug': 'exclusive'},
    {'name': 'Aunty', 'slug': 'aunty'},
    {'name': 'Hardcore', 'slug': 'hardcore'},
    {'name': 'MMS', 'slug': 'mms'},
    {'name': 'Blowjob', 'slug': 'blowjob'},
    {'name': 'Threesome', 'slug': 'threesome'},
    {'name': 'Celebrity', 'slug': 'celebrity'},
    {'name': 'Public', 'slug': 'public'},
    {'name': 'Others', 'slug': 'others'},
  ];

  List<MydesiVideoItem> _videos = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _isRefreshing = false;
  bool _isGridView = false;
  int _currentPage = 1;
  String _selectedCategorySlug = '';
  String _activeSearchQuery = '';
  bool _isSearchOpen = false;

  @override
  void initState() {
    super.initState();
    _fetchVideos();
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
    if (_scrollController.hasClients &&
        _scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 450 &&
        !_isLoading &&
        !_isLoadingMore) {
      _loadMore();
    }
  }

  Future<void> _fetchVideos({bool refresh = false}) async {
    if (refresh) {
      _currentPage = 1;
      setState(() => _isRefreshing = true);
    } else {
      setState(() => _isLoading = true);
    }

    try {
      List<MydesiVideoItem> results;
      if (_activeSearchQuery.isNotEmpty) {
        results = await MydesiService.instance.searchVideos(
          _activeSearchQuery,
          page: _currentPage,
          refresh: refresh,
        );
      } else {
        results = await MydesiService.instance.fetchVideos(
          page: _currentPage,
          categorySlug: _selectedCategorySlug.isNotEmpty ? _selectedCategorySlug : null,
          refresh: refresh,
        );
      }

      if (mounted) {
        setState(() {
          _videos = results;
          _isLoading = false;
          _isRefreshing = false;
        });
      }
    } catch (e) {
      debugPrint("Error in MydesiExplorer _fetchVideos: $e");
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isRefreshing = false;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore) return;
    setState(() => _isLoadingMore = true);

    try {
      final nextPage = _currentPage + 1;
      List<MydesiVideoItem> moreResults;

      if (_activeSearchQuery.isNotEmpty) {
        moreResults = await MydesiService.instance.searchVideos(
          _activeSearchQuery,
          page: nextPage,
        );
      } else {
        moreResults = await MydesiService.instance.fetchVideos(
          page: nextPage,
          categorySlug: _selectedCategorySlug.isNotEmpty ? _selectedCategorySlug : null,
        );
      }

      if (mounted) {
        setState(() {
          _currentPage = nextPage;
          final existingIds = _videos.map((v) => v.id).toSet();
          final uniqueMore = moreResults.where((v) => !existingIds.contains(v.id)).toList();
          _videos.addAll(uniqueMore);
          _isLoadingMore = false;
        });
      }
    } catch (e) {
      debugPrint("Error in MydesiExplorer _loadMore: $e");
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _onSearchChanged(String val) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 500), () {
      if (mounted) {
        setState(() {
          _activeSearchQuery = val.trim();
          _currentPage = 1;
        });
        _fetchVideos(refresh: true);
      }
    });
  }

  void _selectCategory(String slug) {
    if (_selectedCategorySlug == slug && _activeSearchQuery.isEmpty) return;
    setState(() {
      _selectedCategorySlug = slug;
      _activeSearchQuery = '';
      _searchController.clear();
      _isSearchOpen = false;
      _currentPage = 1;
    });
    // Scroll to top smoothly when switching categories
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    }
    _fetchVideos(refresh: false);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveBg = isDark ? bgDark : const Color(0xFFF5F5FA);

    return AutoScrollBackScope(
      controller: _scrollController,
      child: Scaffold(
        backgroundColor: effectiveBg,
        appBar: _buildAppBar(isDark),
        body: Column(
          children: [
            // Smooth Animated Search Bar when active
            _buildAnimatedSearchBar(isDark),

            // Horizontal Category Chips Bar
            _buildCategoryChips(isDark),

            // Main Video Feed / Grid with True Slivers for Silky 60/120 FPS
            Expanded(
              child: _isLoading
                  ? _buildLoadingShimmer(context, isDark)
                  : _videos.isEmpty
                      ? _buildEmptyState(isDark)
                      : RefreshIndicator(
                          color: brandPrimary,
                          onRefresh: () => _fetchVideos(refresh: true),
                          child: CustomScrollView(
                            controller: _scrollController,
                            physics: const AlwaysScrollableScrollPhysics(
                              parent: BouncingScrollPhysics(),
                            ),
                            slivers: [
                              // Header Status & Counter
                              SliverToBoxAdapter(
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: ResponsiveUtil.horizontalPadding(context),
                                    vertical: 10,
                                  ),
                                  child: _buildHeaderStatus(isDark),
                                ),
                              ),

                              // Main Video Feed or Grid
                              if (_isGridView)
                                _buildSliverGrid(context)
                              else
                                _buildSliverFeed(context),

                              // Infinite Scroll Bottom Loader
                              SliverToBoxAdapter(
                                child: _isLoadingMore
                                    ? const Padding(
                                        padding: EdgeInsets.symmetric(vertical: 24),
                                        child: Center(
                                          child: SizedBox(
                                            width: 28,
                                            height: 28,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.5,
                                              color: brandPrimary,
                                            ),
                                          ),
                                        ),
                                      )
                                    : const SizedBox(height: 28),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
  }

  /// Modern, Structured Header with safe back navigation
  PreferredSizeWidget _buildAppBar(bool isDark) {
    final canPop = Navigator.canPop(context);
    return AppBar(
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
      title: Row(
        children: [
          // 18+ Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [brandPrimary, brandGradientEnd],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(7),
              boxShadow: [
                BoxShadow(
                  color: brandPrimary.withValues(alpha: 0.4),
                  blurRadius: 7,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Text(
              "18+",
              style: TextStyle(
                color: Colors.white,
                fontSize: 10.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.5,
              ),
            ),
          ),
          const SizedBox(width: 9),
          // Brand Title & Status Indicator
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      "Mydesi",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      "Streams",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isDark ? Colors.white60 : Colors.black54,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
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
                    const Flexible(
                      child: Text(
                        "Direct 10Gbps • Active",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 9.5,
                          color: Color(0xFF00E676),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 1. Search Action Button
              _buildHeaderIcon(
                icon: Icon(
                  _isSearchOpen ? Icons.close_rounded : Icons.search_rounded,
                  color: _isSearchOpen || _activeSearchQuery.isNotEmpty
                      ? brandPrimary
                      : (isDark ? Colors.white70 : Colors.black87),
                  size: 19,
                ),
                tooltip: _isSearchOpen ? "Close Search" : "Search Videos",
                isActive: _isSearchOpen || _activeSearchQuery.isNotEmpty,
                isDark: isDark,
                onTap: () {
                  setState(() {
                    _isSearchOpen = !_isSearchOpen;
                    if (!_isSearchOpen && _activeSearchQuery.isNotEmpty) {
                      _activeSearchQuery = '';
                      _searchController.clear();
                      _fetchVideos(refresh: true);
                    }
                  });
                },
              ),
              const SizedBox(width: 6),

              // 2. View Mode Switcher Action Button (Grid vs Feed)
              _buildHeaderIcon(
                icon: Icon(
                  _isGridView ? Icons.view_agenda_rounded : Icons.grid_view_rounded,
                  color: _isGridView ? brandPrimary : (isDark ? Colors.white70 : Colors.black87),
                  size: 19,
                ),
                tooltip: _isGridView ? "Switch to Feed View" : "Switch to Grid View",
                isActive: _isGridView,
                isDark: isDark,
                onTap: () {
                  setState(() {
                    _isGridView = !_isGridView;
                  });
                },
              ),
              const SizedBox(width: 6),

              // 3. Refresh Action Button
              _buildHeaderIcon(
                icon: _isRefreshing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: brandPrimary,
                        ),
                      )
                    : Icon(
                        Icons.refresh_rounded,
                        color: isDark ? Colors.white70 : Colors.black87,
                        size: 20,
                      ),
                tooltip: "Refresh Feed",
                isDark: isDark,
                onTap: _isRefreshing
                    ? () {}
                    : () {
                        _fetchVideos(refresh: true);
                      },
              ),
              const SizedBox(width: 6),

              // 4. More Options Menu
              _buildHeaderMenu(isDark),
            ],
          ),
        ),
      ],
    );
  }

  /// Uniform, structured container for header action icons
  Widget _buildHeaderIcon({
    required Widget icon,
    required String tooltip,
    required VoidCallback onTap,
    bool isActive = false,
    required bool isDark,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            onTap();
          },
          borderRadius: BorderRadius.circular(10),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: isActive
                  ? brandPrimary.withValues(alpha: 0.15)
                  : (isDark ? const Color(0xFF1E1E2C) : const Color(0xFFEFEFF4)),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isActive
                    ? brandPrimary.withValues(alpha: 0.6)
                    : (isDark ? Colors.white12 : Colors.black12),
                width: isActive ? 1.2 : 0.8,
              ),
            ),
            alignment: Alignment.center,
            child: icon,
          ),
        ),
      ),
    );
  }

  /// Structured options menu
  Widget _buildHeaderMenu(bool isDark) {
    return Tooltip(
      message: "More Options",
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E1E2C) : const Color(0xFFEFEFF4),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isDark ? Colors.white12 : Colors.black12,
              width: 0.8,
            ),
          ),
          alignment: Alignment.center,
          child: PopupMenuButton<String>(
            padding: EdgeInsets.zero,
            icon: Icon(
              Icons.more_vert_rounded,
              color: isDark ? Colors.white70 : Colors.black87,
              size: 20,
            ),
            tooltip: "",
            color: isDark ? const Color(0xFF1E1E2C) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: isDark ? Colors.white12 : Colors.black12,
              ),
            ),
            elevation: 8,
            offset: const Offset(0, 44),
            onSelected: (val) {
              if (val == 'refresh') {
                _fetchVideos(refresh: true);
              } else if (val == 'clear_cache') {
                MydesiService.instance.clearCache();
                _fetchVideos(refresh: true);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text("Cache cleared & feed reloaded"),
                      duration: Duration(seconds: 1),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              } else if (val == 'browser') {
                MydesiService.instance.openExternalUrl("https://mydesi.net/");
              }
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(
                value: 'refresh',
                child: Row(
                  children: [
                    Icon(Icons.refresh_rounded, size: 19, color: brandPrimary),
                    SizedBox(width: 10),
                    Text(
                      "Force Reload",
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'clear_cache',
                child: Row(
                  children: [
                    Icon(Icons.cached_rounded, size: 19, color: Colors.orangeAccent),
                    SizedBox(width: 10),
                    Text(
                      "Clear Cache",
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(height: 8),
              const PopupMenuItem(
                value: 'browser',
                child: Row(
                  children: [
                    Icon(Icons.open_in_browser_rounded, size: 19, color: Color(0xFF00E676)),
                    SizedBox(width: 10),
                    Text(
                      "Open in Browser",
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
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

  /// Animated search input bar with smooth expansion
  Widget _buildAnimatedSearchBar(bool isDark) {
    final showBar = _isSearchOpen || _activeSearchQuery.isNotEmpty;
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeInOutCubic,
      child: showBar
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: isDark ? const Color(0xFF141420) : Colors.white,
              child: Container(
                height: 42,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E1E2C) : const Color(0xFFEEEEF2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: brandPrimary.withValues(alpha: 0.4),
                    width: 1,
                  ),
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  autofocus: _isSearchOpen && _activeSearchQuery.isEmpty,
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                    fontSize: 13.5,
                  ),
                  decoration: InputDecoration(
                    hintText: "Search Mydesi videos (e.g. Bhabhi, MMS, Indian)...",
                    hintStyle: TextStyle(
                      color: isDark ? Colors.white38 : Colors.black38,
                      fontSize: 13,
                    ),
                    prefixIcon: const Icon(Icons.search_rounded, color: brandPrimary, size: 20),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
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
            )
          : const SizedBox.shrink(),
    );
  }

  /// Fast horizontal category pills with smooth state update
  Widget _buildCategoryChips(bool isDark) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(vertical: 6),
      color: isDark ? const Color(0xFF141420) : Colors.white,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        itemCount: _categories.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final cat = _categories[index];
          final isSelected = _selectedCategorySlug == cat['slug'] && _activeSearchQuery.isEmpty;

          return InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              _selectCategory(cat['slug']!);
            },
            borderRadius: BorderRadius.circular(20),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                gradient: isSelected
                    ? const LinearGradient(
                        colors: [brandPrimary, brandGradientEnd],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      )
                    : null,
                color: isSelected
                    ? null
                    : (isDark ? const Color(0xFF1E1E2C) : const Color(0xFFEDEDF2)),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected
                      ? brandPrimary
                      : (isDark ? Colors.white12 : Colors.black12),
                  width: isSelected ? 1.2 : 0.8,
                ),
                boxShadow: isSelected
                    ? [
                        BoxShadow(
                          color: brandPrimary.withValues(alpha: 0.35),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: Center(
                child: Text(
                  cat['name']!,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: isSelected
                        ? Colors.white
                        : (isDark ? Colors.white70 : Colors.black87),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Category / Search status title and count pill
  Widget _buildHeaderStatus(bool isDark) {
    final title = _activeSearchQuery.isNotEmpty
        ? "Search: \"$_activeSearchQuery\""
        : _selectedCategorySlug.isNotEmpty
            ? _categories.firstWhere((c) => c['slug'] == _selectedCategorySlug, orElse: () => {'name': 'Category'})['name']!
            : "Latest Trending Desi Videos";

    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
        ),
        const SizedBox(width: 8),
        // Video count badge pill
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E1E2C) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark ? Colors.white12 : Colors.black12,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.play_arrow_rounded,
                size: 13,
                color: brandPrimary,
              ),
              const SizedBox(width: 3),
              Text(
                "${_videos.length} videos",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Virtualized Sliver List for Feed View (Large 16:9 Cards)
  Widget _buildSliverFeed(BuildContext context) {
    final hPadding = ResponsiveUtil.horizontalPadding(context);
    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: hPadding),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final video = _videos[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: MydesiVideoCard(
                key: ValueKey(video.id),
                video: video,
                playlist: _videos,
                playlistIndex: index,
                isCompactGrid: false,
              ),
            );
          },
          childCount: _videos.length,
        ),
      ),
    );
  }

  /// Virtualized Sliver Grid for Grid View (2-Column Mobile, 3-4 Column Tablet)
  Widget _buildSliverGrid(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final hPadding = ResponsiveUtil.horizontalPadding(context);
    final int crossAxisCount = screenWidth > 1100 ? 4 : (screenWidth > 680 ? 3 : 2);
    final double childAspectRatio = screenWidth < 400 ? 0.95 : 1.15;

    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: hPadding),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: childAspectRatio,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final video = _videos[index];
            return MydesiVideoCard(
              key: ValueKey(video.id),
              video: video,
              playlist: _videos,
              playlistIndex: index,
              isCompactGrid: true,
            );
          },
          childCount: _videos.length,
        ),
      ),
    );
  }

  /// Smooth shimmer skeleton loader
  Widget _buildLoadingShimmer(BuildContext context, bool isDark) {
    final screenWidth = MediaQuery.of(context).size.width;
    final hPadding = ResponsiveUtil.horizontalPadding(context);

    if (_isGridView) {
      final int crossAxisCount = screenWidth > 1100 ? 4 : (screenWidth > 680 ? 3 : 2);
      final double childAspectRatio = screenWidth < 400 ? 0.95 : 1.15;

      return Padding(
        padding: EdgeInsets.symmetric(horizontal: hPadding, vertical: 12),
        child: GridView.builder(
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 6,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: childAspectRatio,
          ),
          itemBuilder: (context, index) => _buildSkeletonCard(isDark, isCompact: true),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: hPadding, vertical: 12),
      child: ListView.separated(
        physics: const NeverScrollableScrollPhysics(),
        itemCount: 4,
        separatorBuilder: (context, index) => const SizedBox(height: 14),
        itemBuilder: (context, index) => _buildSkeletonCard(isDark, isCompact: false),
      ),
    );
  }

  Widget _buildSkeletonCard(bool isDark, {required bool isCompact}) {
    final shimmerBase = isDark ? const Color(0xFF1E1E2C) : const Color(0xFFE4E4EB);
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141422) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Container(
              decoration: BoxDecoration(
                color: shimmerBase,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(isCompact ? 8 : 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 14,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: shimmerBase,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  height: 12,
                  width: 120,
                  decoration: BoxDecoration(
                    color: shimmerBase,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.search_off_rounded,
              size: 56,
              color: Colors.white24,
            ),
            const SizedBox(height: 16),
            Text(
              "No videos found",
              style: TextStyle(
                color: isDark ? Colors.white70 : Colors.black87,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "Try searching for another keyword or check another category.",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isDark ? Colors.white38 : Colors.black45,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: () {
                _selectCategory('');
              },
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text("Show Latest Videos"),
              style: ElevatedButton.styleFrom(
                backgroundColor: brandPrimary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
