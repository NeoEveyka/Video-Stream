import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/pimpbunny_model.dart';
import '../../../services/pimpbunny_service.dart';
import 'pimpbunny_creators_screen.dart';
import 'widgets/pimpbunny_video_card.dart';

/// Central Explorer Screen for PimpBunny Streams Plugin
/// Large Clean Cards, View Switcher (Feed/Grid), Search, Sort & Categories
class PimpbunnyExplorerScreen extends StatefulWidget {
  final String? initialSearchQuery;
  final String? initialCategorySlug;
  final String? initialCategoryTitle;
  final String? titleOverride;

  const PimpbunnyExplorerScreen({
    super.key,
    this.initialSearchQuery,
    this.initialCategorySlug,
    this.initialCategoryTitle,
    this.titleOverride,
  });

  @override
  State<PimpbunnyExplorerScreen> createState() => _PimpbunnyExplorerScreenState();
}

class _PimpbunnyExplorerScreenState extends State<PimpbunnyExplorerScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _debounceTimer;

  static const Color brandPrimary = Color(0xFFFF1B79); // Vibrant PimpBunny Pink
  static const Color brandAccent = Color(0xFFFF4081);
  static const Color bgDark = Color(0xFF10121A);

  final List<PimpbunnyCategory> _categories = PimpbunnyCategory.defaultCategories;

  List<PimpbunnyVideoItem> _videos = [];
  List<PimpbunnyCreatorItem> _topCreators = List.from(PimpbunnyCreatorItem.defaultTopCreators);
  bool _isLoading = true;
  bool _isLoadingMore = false;
  int _currentPage = 1;
  String _selectedCategorySlug = '';
  String _selectedSort = ''; // '', 'video_viewed', 'rating'
  String _activeSearchQuery = '';
  bool _isSearchOpen = false;
  bool _isGridView = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialSearchQuery != null && widget.initialSearchQuery!.isNotEmpty) {
      _activeSearchQuery = widget.initialSearchQuery!;
      _searchController.text = widget.initialSearchQuery!;
    } else if (widget.initialCategorySlug != null && widget.initialCategorySlug!.isNotEmpty) {
      _selectedCategorySlug = widget.initialCategorySlug!;
    }
    _fetchVideos();
    _fetchTopCreators();
    _scrollController.addListener(_onScroll);
  }

  Future<void> _fetchTopCreators() async {
    try {
      final items = await PimpbunnyService.instance.fetchCreators(filter: 'all', page: 1);
      if (items.isNotEmpty && mounted) {
        setState(() => _topCreators = items);
      }
    } catch (e) {
      debugPrint("Error fetching top creators: $e");
    }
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

  Future<void> _fetchVideos({bool refresh = false}) async {
    if (refresh) _currentPage = 1;
    setState(() => _isLoading = true);

    try {
      List<PimpbunnyVideoItem> results;
      if (_activeSearchQuery.isNotEmpty) {
        results = await PimpbunnyService.instance.searchVideos(
          _activeSearchQuery,
          page: _currentPage,
        );
      } else {
        results = await PimpbunnyService.instance.fetchVideos(
          page: _currentPage,
          categorySlug: _selectedCategorySlug.isNotEmpty ? _selectedCategorySlug : null,
          sort: _selectedSort.isNotEmpty ? _selectedSort : null,
        );
      }

      if (mounted) {
        setState(() {
          _videos = results;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error in PimpbunnyExplorer _fetchVideos: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore) return;
    setState(() => _isLoadingMore = true);

    try {
      final nextPage = _currentPage + 1;
      List<PimpbunnyVideoItem> moreResults;

      if (_activeSearchQuery.isNotEmpty) {
        moreResults = await PimpbunnyService.instance.searchVideos(
          _activeSearchQuery,
          page: nextPage,
        );
      } else {
        moreResults = await PimpbunnyService.instance.fetchVideos(
          page: nextPage,
          categorySlug: _selectedCategorySlug.isNotEmpty ? _selectedCategorySlug : null,
          sort: _selectedSort.isNotEmpty ? _selectedSort : null,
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
      debugPrint("Error in PimpbunnyExplorer _loadMore: $e");
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _onSearchChanged(String val) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 600), () {
      if (mounted) {
        setState(() {
          _activeSearchQuery = val.trim();
          _currentPage = 1;
        });
        _fetchVideos(refresh: true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveBg = isDark ? bgDark : const Color(0xFFF7F8FA);

    return Scaffold(
      backgroundColor: effectiveBg,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF141620) : Colors.white,
        elevation: 0,
        // BACK BUTTON:
        // Removed from the main explorer screen as requested!
        // Only shown when opened from a nested filter/creator view and Navigator can pop.
        leading: ((widget.titleOverride != null ||
                    widget.initialCategorySlug != null ||
                    widget.initialSearchQuery != null) &&
                Navigator.canPop(context))
            ? IconButton(
                icon: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: isDark ? Colors.white : Colors.black87,
                  size: 19,
                ),
                onPressed: () => Navigator.pop(context),
              )
            : null,
        automaticallyImplyLeading: false,
        title: _isSearchOpen
            ? Container(
                height: 40,
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: brandPrimary.withValues(alpha: 0.4),
                    width: 0.8,
                  ),
                ),
                child: TextField(
                  controller: _searchController,
                  autofocus: true,
                  onChanged: _onSearchChanged,
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                    fontSize: 14,
                  ),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      size: 18,
                      color: brandPrimary,
                    ),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 16),
                            color: isDark ? Colors.white54 : Colors.black54,
                            onPressed: () {
                              _searchController.clear();
                              _onSearchChanged('');
                            },
                          )
                        : null,
                    hintText: "Search videos, creators...",
                    hintStyle: TextStyle(
                      color: isDark ? Colors.white38 : Colors.black38,
                      fontSize: 13,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 9),
                  ),
                ),
              )
            : _buildBrandTitle(isDark),
        actions: [
          IconButton(
            icon: Icon(
              _isSearchOpen ? Icons.close_rounded : Icons.search_rounded,
              color: isDark ? Colors.white : Colors.black87,
            ),
            tooltip: _isSearchOpen ? "Close Search" : "Search",
            onPressed: () {
              setState(() {
                if (_isSearchOpen) {
                  _searchController.clear();
                  _activeSearchQuery = '';
                  _isSearchOpen = false;
                  _fetchVideos(refresh: true);
                } else {
                  _isSearchOpen = true;
                }
              });
            },
          ),
          IconButton(
            icon: const Icon(
              Icons.stars_rounded,
              color: brandPrimary,
            ),
            tooltip: "OnlyFans Creators",
            onPressed: _openAllCreators,
          ),
          IconButton(
            icon: Icon(
              _isGridView ? Icons.view_agenda_rounded : Icons.grid_view_rounded,
              color: isDark ? Colors.white : Colors.black87,
            ),
            tooltip: _isGridView ? "Feed View" : "Grid View",
            onPressed: () => setState(() => _isGridView = !_isGridView),
          ),
        ],
      ),
      body: Column(
        children: [
          // 1. Horizontal Categories Bar (Pinned under header for quick category switching)
          if (!_isSearchOpen) _buildCategoryBar(isDark),

          // 2. Main Scrollable Area (Includes OnlyFans Creators row so it scrolls with the video feed)
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(
                      color: brandPrimary,
                      strokeWidth: 2.5,
                    ),
                  )
                : _videos.isEmpty
                    ? _buildEmptyState(isDark)
                    : RefreshIndicator(
                        onRefresh: () => _fetchVideos(refresh: true),
                        color: brandPrimary,
                        child: _buildScrollableFeed(context, isDark),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildBrandTitle(bool isDark) {
    if (widget.titleOverride != null && widget.titleOverride!.isNotEmpty) {
      final isCategory = widget.initialCategorySlug != null;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
            decoration: BoxDecoration(
              color: brandPrimary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: brandPrimary.withValues(alpha: 0.4),
                width: 0.8,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isCategory ? Icons.category_rounded : Icons.person_rounded,
                  size: 14,
                  color: brandPrimary,
                ),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 190),
                  child: Text(
                    widget.titleOverride!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : Colors.black87,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [brandPrimary, brandAccent],
            ),
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: brandPrimary.withValues(alpha: 0.35),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: const Icon(
            Icons.favorite_rounded,
            color: Colors.white,
            size: 16,
          ),
        ),
        const SizedBox(width: 8),
        RichText(
          text: TextSpan(
            children: [
              TextSpan(
                text: "Pimp",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: isDark ? Colors.white : Colors.black87,
                  letterSpacing: -0.5,
                ),
              ),
              const TextSpan(
                text: "Bunny",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: brandPrimary,
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
          decoration: BoxDecoration(
            color: brandPrimary.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: brandPrimary.withValues(alpha: 0.4), width: 0.5),
          ),
          child: const Text(
            "18+",
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.bold,
              color: brandPrimary,
            ),
          ),
        ),
      ],
    );
  }

  // ── OnlyFans Creators Horizontal Story-like Row ──────────────────────────

  Widget _buildCreatorsSection(bool isDark) {
    if (_topCreators.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(top: 8, bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Header: Hot Pink Icon + "OnlyFans Creators" + "View All >"
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: brandPrimary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(
                    Icons.stars_rounded,
                    size: 15,
                    color: brandPrimary,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  "OnlyFans Creators",
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white : Colors.black87,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: brandPrimary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: brandPrimary.withValues(alpha: 0.35),
                      width: 0.6,
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.verified_rounded, size: 9, color: brandPrimary),
                      SizedBox(width: 2.5),
                      Text(
                        "Verified",
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: brandPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: _openAllCreators,
                  borderRadius: BorderRadius.circular(12),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          "View All",
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: brandPrimary,
                          ),
                        ),
                        SizedBox(width: 2),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 10,
                          color: brandPrimary,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),

          // Horizontal List of 10 Compact Portrait Cards
          SizedBox(
            height: 134,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: _topCreators.length > 10 ? 10 : _topCreators.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final creator = _topCreators[index];
                return _buildCompactCreatorCard(creator, isDark);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactCreatorCard(PimpbunnyCreatorItem creator, bool isDark) {
    return Container(
      width: 86,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF181A24) : Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: brandPrimary.withValues(alpha: 0.3),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: brandPrimary.withValues(alpha: 0.12),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _openCreatorVideos(creator),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Image
                creator.avatarUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: creator.avatarUrl,
                        fit: BoxFit.cover,
                        memCacheWidth: 200,
                        httpHeaders: const {
                          'User-Agent':
                              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
                          'Referer': 'https://pimpbunny.com/',
                        },
                        placeholder: (_, _) => Container(
                          color: const Color(0xFF1E202B),
                          child: const Center(
                            child: Icon(Icons.person_rounded, size: 24, color: Colors.white24),
                          ),
                        ),
                        errorWidget: (_, _, _) => Container(
                          color: const Color(0xFF1E202B),
                          child: const Center(
                            child: Icon(Icons.person_rounded, size: 24, color: Colors.white24),
                          ),
                        ),
                      )
                    : Container(
                        color: const Color(0xFF1E202B),
                        child: const Center(
                          child: Icon(Icons.person_rounded, size: 24, color: Colors.white24),
                        ),
                      ),

                // Dark Bottom Gradient Overlay
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.2),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.88),
                        ],
                        stops: const [0.0, 0.45, 1.0],
                      ),
                    ),
                  ),
                ),

                // Top-Left Rank Tag
                if (creator.rank.isNotEmpty)
                  Positioned(
                    top: 5,
                    left: 5,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color: brandPrimary.withValues(alpha: 0.5),
                          width: 0.6,
                        ),
                      ),
                      child: Text(
                        creator.rank,
                        style: const TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w900,
                          color: brandPrimary,
                        ),
                      ),
                    ),
                  ),

                // Top-Right Verified Tick
                if (creator.isVerified)
                  Positioned(
                    top: 5,
                    right: 5,
                    child: Container(
                      padding: const EdgeInsets.all(2.5),
                      decoration: const BoxDecoration(
                        color: brandPrimary,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.verified_rounded,
                        size: 9,
                        color: Colors.white,
                      ),
                    ),
                  ),

                // Bottom Content: Name & Videos
                Positioned(
                  left: 6,
                  right: 6,
                  bottom: 6,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        creator.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(
                            Icons.play_circle_fill_rounded,
                            size: 9,
                            color: brandPrimary,
                          ),
                          const SizedBox(width: 2.5),
                          Expanded(
                            child: Text(
                              creator.videosCount.isNotEmpty
                                  ? creator.videosCount.replaceAll(' videos', ' vids')
                                  : (creator.viewsCount.isNotEmpty ? creator.viewsCount : "Videos"),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: brandPrimary,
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
          ),
        ),
      ),
    );
  }

  void _openCreatorVideos(PimpbunnyCreatorItem creator) {
    HapticFeedback.lightImpact();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PimpbunnyExplorerScreen(
          initialSearchQuery: creator.searchName,
          titleOverride: creator.name,
        ),
      ),
    );
  }

  void _openAllCreators() {
    HapticFeedback.lightImpact();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const PimpbunnyCreatorsScreen(),
      ),
    );
  }

  Widget _buildCategoryBar(bool isDark) {
    return Container(
      height: 46,
      color: isDark ? const Color(0xFF141620) : Colors.white,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: _categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final cat = _categories[index];
          final isSelected = _selectedCategorySlug == cat.slug;

          return InkWell(
            onTap: () {
              if (_selectedCategorySlug == cat.slug) return;
              setState(() {
                _selectedCategorySlug = cat.slug;
                _selectedSort = cat.filter;
                _currentPage = 1;
              });
              _fetchVideos(refresh: true);
            },
            borderRadius: BorderRadius.circular(20),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                gradient: isSelected
                    ? const LinearGradient(colors: [brandPrimary, brandAccent])
                    : null,
                color: isSelected
                    ? null
                    : (isDark
                        ? const Color(0xFF1E202B)
                        : const Color(0xFFEEEEEE)),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected
                      ? brandPrimary
                      : (isDark ? Colors.white12 : Colors.black12),
                  width: 0.8,
                ),
              ),
              child: Center(
                child: Text(
                  cat.title,
                  style: TextStyle(
                    fontSize: 12,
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

  Widget _buildScrollableFeed(BuildContext context, bool isDark) {
    final showCreators =
        !_isSearchOpen && _activeSearchQuery.isEmpty && widget.titleOverride == null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth > 900
            ? 4
            : (constraints.maxWidth > 600 ? 3 : 2);

        return CustomScrollView(
          controller: _scrollController,
          physics: const BouncingScrollPhysics(),
          slivers: [
            // OnlyFans Creators Row (Now scrolls naturally with the video feed)
            if (showCreators)
              SliverToBoxAdapter(
                child: _buildCreatorsSection(isDark),
              ),

            // Video Cards (Grid or Feed list view)
            if (_isGridView)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.69,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      return PimpbunnyVideoCard(
                        video: _videos[index],
                        playlist: _videos,
                        playlistIndex: index,
                        isCompactGrid: true,
                      );
                    },
                    childCount: _videos.length,
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: PimpbunnyVideoCard(
                          video: _videos[index],
                          playlist: _videos,
                          playlistIndex: index,
                        ),
                      );
                      },
                      childCount: _videos.length,
                    ),
                  ),
                ),

            // Bottom loading indicator for pagination
            if (_isLoadingMore)
              const SliverToBoxAdapter(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: CircularProgressIndicator(
                      color: brandPrimary,
                      strokeWidth: 2,
                    ),
                  ),
                ),
              ),
          ],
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
            Icons.search_off_rounded,
            size: 64,
            color: isDark ? Colors.white24 : Colors.black26,
          ),
          const SizedBox(height: 16),
          Text(
            _activeSearchQuery.isNotEmpty
                ? "No videos found for \"$_activeSearchQuery\""
                : "No videos found in this category",
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white60 : Colors.black54,
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () {
              setState(() {
                _searchController.clear();
                _activeSearchQuery = '';
                _selectedCategorySlug = '';
                _selectedSort = '';
              });
              _fetchVideos(refresh: true);
            },
            icon: const Icon(Icons.refresh_rounded),
            label: const Text("Reset Filters"),
            style: ElevatedButton.styleFrom(
              backgroundColor: brandPrimary,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
