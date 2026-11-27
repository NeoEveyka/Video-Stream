import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../models/desi49_model.dart';
import '../../../services/desi49_service.dart';
import '../../../utils/responsive_util.dart';
import '../../../utils/back_to_top_helper.dart';
import '../../../widgets/skeleton_loader.dart';
import 'widgets/desi49_video_card.dart';

/// Central Explorer Screen for Desi49 Adult Streams Plugin
/// Redesigned with Structured Modern Header, View Switcher (Feed/Grid),
/// Zero-Jank Virtualized Slivers, High-Speed In-Memory Caching & Instant Playback
class Desi49ExplorerScreen extends StatefulWidget {
  const Desi49ExplorerScreen({super.key});

  @override
  State<Desi49ExplorerScreen> createState() => _Desi49ExplorerScreenState();
}

class _Desi49ExplorerScreenState extends State<Desi49ExplorerScreen> {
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

  List<Desi49VideoItem> _videos = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _isRefreshing = false;
  bool _hasMore = true;
  bool _isGridView = false;
  int _currentPage = 1;
  int _requestId = 0;
  String _selectedCategorySlug = '';
  String _activeSearchQuery = '';
  bool _isSearchOpen = false;

  static const List<String> _quickSearchTags = [
    'Indian',
    'Desi',
    'Bhabhi',
    'Aunty',
    'MMS',
    'Hardcore',
    'Exclusive',
    'Threesome',
  ];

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
        !_isLoadingMore &&
        _hasMore) {
      _loadMore();
    }
  }

  void _checkAndAutoLoadMoreIfViewportNotFull() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_scrollController.hasClients ||
          _isLoading ||
          _isLoadingMore ||
          !_hasMore) {
        return;
      }
      if (_scrollController.position.maxScrollExtent <= 120) {
        _loadMore();
      }
    });
  }

  Future<void> _fetchVideos({bool refresh = false, bool showSkeleton = false}) async {
    final reqId = ++_requestId;
    final reqQuery = _activeSearchQuery;
    final reqCat = _selectedCategorySlug;

    if (refresh) {
      _currentPage = 1;
      _hasMore = true;
    }

    setState(() {
      if (showSkeleton || !refresh || _videos.isEmpty) {
        _isLoading = true;
        if (showSkeleton) _videos = [];
      } else {
        _isRefreshing = true;
      }
    });

    try {
      List<Desi49VideoItem> results;
      if (reqQuery.isNotEmpty) {
        results = await Desi49Service.instance.searchVideos(
          reqQuery,
          page: _currentPage,
          refresh: refresh,
        );
      } else {
        results = await Desi49Service.instance.fetchVideos(
          page: _currentPage,
          categorySlug: reqCat.isNotEmpty ? reqCat : null,
          refresh: refresh,
        );
      }

      if (mounted && reqId == _requestId && reqQuery == _activeSearchQuery && reqCat == _selectedCategorySlug) {
        setState(() {
          _videos = results;
          _hasMore = results.isNotEmpty;
          _isLoading = false;
          _isRefreshing = false;
        });
        _checkAndAutoLoadMoreIfViewportNotFull();
      }
    } catch (e) {
      debugPrint("Error in Desi49Explorer _fetchVideos: $e");
      if (mounted && reqId == _requestId) {
        setState(() {
          _isLoading = false;
          _isRefreshing = false;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || !_hasMore) return;
    final reqId = _requestId;
    final reqQuery = _activeSearchQuery;
    final reqCat = _selectedCategorySlug;
    final nextPage = _currentPage + 1;

    setState(() => _isLoadingMore = true);

    try {
      List<Desi49VideoItem> moreResults;

      if (reqQuery.isNotEmpty) {
        moreResults = await Desi49Service.instance.searchVideos(
          reqQuery,
          page: nextPage,
        );
      } else {
        moreResults = await Desi49Service.instance.fetchVideos(
          page: nextPage,
          categorySlug: reqCat.isNotEmpty ? reqCat : null,
        );
      }

      if (!mounted || reqId != _requestId || reqQuery != _activeSearchQuery || reqCat != _selectedCategorySlug) {
        if (mounted) setState(() => _isLoadingMore = false);
        return;
      }

      setState(() {
        if (moreResults.isEmpty) {
          _hasMore = false;
        } else {
          final existingIds = _videos.map((v) => v.id).toSet();
          final uniqueMore = moreResults.where((v) => !existingIds.contains(v.id)).toList();
          if (uniqueMore.isEmpty) {
            _hasMore = false;
          } else {
            _currentPage = nextPage;
            _videos.addAll(uniqueMore);
          }
        }
        _isLoadingMore = false;
      });
    } catch (e) {
      debugPrint("Error in Desi49Explorer _loadMore: $e");
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _onSearchChanged(String val, {bool immediate = false}) {
    setState(() {});
    _debounceTimer?.cancel();
    final trimmed = val.trim();
    _debounceTimer = Timer(
      immediate ? Duration.zero : const Duration(milliseconds: 420),
      () {
        if (!mounted) return;
        if (trimmed == _activeSearchQuery && _videos.isNotEmpty) return;
        setState(() {
          _activeSearchQuery = trimmed;
          _currentPage = 1;
          _hasMore = true;
          _videos = [];
          _isLoading = true;
        });
        _fetchVideos(refresh: true, showSkeleton: true);
      },
    );
  }

  void _selectCategory(String slug) {
    if (_selectedCategorySlug == slug && _activeSearchQuery.isEmpty) return;
    _debounceTimer?.cancel();
    setState(() {
      _selectedCategorySlug = slug;
      _activeSearchQuery = '';
      _searchController.clear();
      _isSearchOpen = false;
      _currentPage = 1;
      _hasMore = true;
      _videos = [];
      _isLoading = true;
    });
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
    _fetchVideos(refresh: false, showSkeleton: true);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveBg = isDark ? bgDark : const Color(0xFFF5F5FA);

    return PopScope(
      canPop: !_isSearchOpen && _activeSearchQuery.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_isSearchOpen || _activeSearchQuery.isNotEmpty) {
          FocusScope.of(context).unfocus();
          final hadQuery = _activeSearchQuery.isNotEmpty;
          setState(() {
            _isSearchOpen = false;
            _activeSearchQuery = '';
            _searchController.clear();
          });
          if (hadQuery) {
            _fetchVideos(refresh: true, showSkeleton: true);
          }
        }
      },
      child: AutoScrollBackScope(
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

                            // Infinite Scroll Bottom Loader / End Footer
                            SliverToBoxAdapter(
                              child: _isLoadingMore
                                  ? Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 20),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.2,
                                              color: brandPrimary,
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            _activeSearchQuery.isNotEmpty
                                                ? "Loading search page ${_currentPage + 1}..."
                                                : "Loading page ${_currentPage + 1}...",
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: isDark ? Colors.white60 : Colors.black54,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  : (!_hasMore && _videos.isNotEmpty)
                                      ? Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 18),
                                          child: Center(
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                              decoration: BoxDecoration(
                                                color: isDark
                                                    ? Colors.white.withValues(alpha: 0.05)
                                                    : Colors.black.withValues(alpha: 0.04),
                                                borderRadius: BorderRadius.circular(16),
                                              ),
                                              child: Text(
                                                "End of results • ${_videos.length} videos",
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: isDark ? Colors.white54 : Colors.black54,
                                                ),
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
    ),
    );
  }

  /// Slim, Structured Header (No back icon)
  PreferredSizeWidget _buildAppBar(bool isDark) {
    return AppBar(
      backgroundColor: isDark ? const Color(0xFF141420) : Colors.white,
      toolbarHeight: 50,
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
      leading: null,
      titleSpacing: 14,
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
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(
                  color: brandPrimary.withValues(alpha: 0.35),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Text(
              "18+",
              style: TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.4,
              ),
            ),
          ),
          const SizedBox(width: 9),
          // Brand Title & Live Pill
          Expanded(
            child: Row(
              children: [
                Text(
                  "Desi49",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(width: 7),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00E676).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFF00E676).withValues(alpha: 0.35),
                      width: 0.7,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 5,
                        height: 5,
                        decoration: const BoxDecoration(
                          color: Color(0xFF00E676),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Text(
                        "LIVE",
                        style: TextStyle(
                          fontSize: 9.5,
                          color: Color(0xFF00E676),
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        // Structured Icons Action Bar Cluster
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
            width: 34,
            height: 34,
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
          width: 34,
          height: 34,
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
                Desi49Service.instance.clearCache();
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
                Desi49Service.instance.openExternalUrl("https://www.desi49.nl/");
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

  /// Animated search input bar with quick search tags
  Widget _buildAnimatedSearchBar(bool isDark) {
    final showBar = _isSearchOpen || _activeSearchQuery.isNotEmpty;
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeInOutCubic,
      child: showBar
          ? Container(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
              color: isDark ? const Color(0xFF141420) : Colors.white,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: 38,
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E1E2C) : const Color(0xFFEEEEF2),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: brandPrimary.withValues(alpha: 0.45),
                        width: 1,
                      ),
                    ),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (val) => _onSearchChanged(val),
                      onSubmitted: (val) => _onSearchChanged(val, immediate: true),
                      textInputAction: TextInputAction.search,
                      autofocus: _isSearchOpen && _activeSearchQuery.isEmpty,
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87,
                        fontSize: 13.5,
                      ),
                      decoration: InputDecoration(
                        hintText: "Search Desi49 videos (e.g. Bhabhi, MMS, Indian)...",
                        hintStyle: TextStyle(
                          color: isDark ? Colors.white38 : Colors.black38,
                          fontSize: 12.5,
                        ),
                        prefixIcon: const Icon(Icons.search_rounded, color: brandPrimary, size: 19),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded, size: 17),
                                onPressed: () {
                                  _searchController.clear();
                                  _onSearchChanged('', immediate: true);
                                },
                              )
                            : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 9),
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  SizedBox(
                    height: 28,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      itemCount: _quickSearchTags.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (context, idx) {
                        final tag = _quickSearchTags[idx];
                        final isSelected = _activeSearchQuery.toLowerCase() == tag.toLowerCase();
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            _searchController.text = tag;
                            _searchController.selection = TextSelection.fromPosition(
                              TextPosition(offset: tag.length),
                            );
                            _onSearchChanged(tag, immediate: true);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? brandPrimary
                                  : (isDark ? const Color(0xFF1E1E2C) : const Color(0xFFEEEEF2)),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSelected
                                    ? brandPrimary
                                    : (isDark ? Colors.white12 : Colors.black12),
                                width: 0.8,
                              ),
                            ),
                            child: Center(
                              child: Text(
                                "#$tag",
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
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
                  ),
                ],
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
              child: Desi49VideoCard(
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
            return Desi49VideoCard(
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

      return ShimmerScope(
        child: Padding(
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
        ),
      );
    }

    return ShimmerScope(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: hPadding, vertical: 12),
        child: ListView.separated(
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 4,
          separatorBuilder: (context, index) => const SizedBox(height: 14),
          itemBuilder: (context, index) => _buildSkeletonCard(isDark, isCompact: false),
        ),
      ),
    );
  }

  Widget _buildSkeletonCard(bool isDark, {required bool isCompact}) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141422) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AspectRatio(
            aspectRatio: 16 / 9,
            child: ShimmerBox(
              width: double.infinity,
              height: double.infinity,
              borderRadius: 0,
            ),
          ),
          Padding(
            padding: EdgeInsets.all(isCompact ? 8 : 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                ShimmerBox(
                  height: 13,
                  width: double.infinity,
                  borderRadius: 4,
                ),
                SizedBox(height: 6),
                ShimmerBox(
                  height: 11,
                  width: 120,
                  borderRadius: 4,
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
