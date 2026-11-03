import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/pimpbunny_model.dart';
import '../../../services/pimpbunny_service.dart';
import 'pimpbunny_explorer_screen.dart';

/// Models & OnlyFans Creators Screen
/// Structured exactly as requested with All Models, Verified, Collab, Male filters,
/// Model Search, and Portrait Cards.
class PimpbunnyCreatorsScreen extends StatefulWidget {
  final String initialFilter;

  const PimpbunnyCreatorsScreen({
    super.key,
    this.initialFilter = 'all',
  });

  @override
  State<PimpbunnyCreatorsScreen> createState() => _PimpbunnyCreatorsScreenState();
}

class _PimpbunnyCreatorsScreenState extends State<PimpbunnyCreatorsScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _debounceTimer;

  static const Color brandPrimary = Color(0xFFFF1B79); // PimpBunny Hot Pink
  static const Color brandAccent = Color(0xFFFF4081);
  static const Color bgDark = Color(0xFF10121A);
  static const Color cardDark = Color(0xFF181A24);

  List<PimpbunnyCreatorItem> _creators = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  int _currentPage = 1;

  String _selectedFilter = 'all'; // 'all', 'verified', 'collab', 'male'
  String _selectedSort = 'video_viewed_count'; // 'video_viewed_count', 'added_date', 'title'
  String _searchQuery = '';
  bool _isSearchOpen = false;

  @override
  void initState() {
    super.initState();
    _selectedFilter = widget.initialFilter;
    _creators = List.from(PimpbunnyCreatorItem.defaultTopCreators);
    _fetchCreators();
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
            _scrollController.position.maxScrollExtent - 350 &&
        !_isLoading &&
        !_isLoadingMore) {
      _loadMore();
    }
  }

  Future<void> _fetchCreators({bool refresh = false}) async {
    if (refresh) _currentPage = 1;
    setState(() => _isLoading = true);

    try {
      final items = await PimpbunnyService.instance.fetchCreators(
        filter: _selectedFilter,
        sort: _selectedSort,
        page: _currentPage,
      );

      if (mounted) {
        setState(() {
          _creators = items.isNotEmpty ? items : (_currentPage == 1 ? PimpbunnyCreatorItem.defaultTopCreators : _creators);
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error fetching creators in screen: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore) return;
    setState(() => _isLoadingMore = true);

    try {
      final nextPage = _currentPage + 1;
      final more = await PimpbunnyService.instance.fetchCreators(
        filter: _selectedFilter,
        sort: _selectedSort,
        page: nextPage,
      );

      if (mounted) {
        setState(() {
          _currentPage = nextPage;
          final existingIds = _creators.map((c) => c.name.toLowerCase()).toSet();
          final unique = more.where((c) => !existingIds.contains(c.name.toLowerCase())).toList();
          _creators.addAll(unique);
          _isLoadingMore = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading more creators: $e");
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _onSearchChanged(String val) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) {
        setState(() => _searchQuery = val.trim().toLowerCase());
      }
    });
  }

  List<PimpbunnyCreatorItem> get _filteredCreators {
    if (_searchQuery.isEmpty) return _creators;
    return _creators.where((c) {
      return c.name.toLowerCase().contains(_searchQuery) ||
          c.searchName.toLowerCase().contains(_searchQuery);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final displayed = _filteredCreators;

    return Scaffold(
      backgroundColor: isDark ? bgDark : const Color(0xFFF7F8FA),
      appBar: _buildAppBar(isDark),
      body: Column(
        children: [
          // Filter Tabs Bar & Sort Bar
          _buildFilterBar(isDark),

          // Main Creators Grid
          Expanded(
            child: _isLoading && _creators.isEmpty
                ? const Center(
                    child: CircularProgressIndicator(
                      color: brandPrimary,
                      strokeWidth: 2.5,
                    ),
                  )
                : displayed.isEmpty
                    ? _buildEmptyState(isDark)
                    : RefreshIndicator(
                        color: brandPrimary,
                        onRefresh: () => _fetchCreators(refresh: true),
                        child: _buildGrid(displayed, isDark),
                      ),
          ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(bool isDark) {
    return AppBar(
      backgroundColor: isDark ? const Color(0xFF141620) : Colors.white,
      elevation: 0,
      leading: IconButton(
        icon: Icon(
          Icons.arrow_back_ios_new_rounded,
          color: isDark ? Colors.white : Colors.black87,
          size: 19,
        ),
        onPressed: () => Navigator.pop(context),
      ),
      title: _isSearchOpen
          ? TextField(
              controller: _searchController,
              autofocus: true,
              onChanged: _onSearchChanged,
              style: TextStyle(
                color: isDark ? Colors.white : Colors.black87,
                fontSize: 15,
              ),
              decoration: InputDecoration(
                hintText: "Model search...",
                hintStyle: TextStyle(
                  color: isDark ? Colors.white38 : Colors.black38,
                  fontSize: 14,
                ),
                border: InputBorder.none,
              ),
            )
          : _buildDropdownTitle(isDark),
      actions: [
        IconButton(
          icon: Icon(
            _isSearchOpen ? Icons.close_rounded : Icons.search_rounded,
            color: isDark ? Colors.white : Colors.black87,
          ),
          onPressed: () {
            setState(() {
              if (_isSearchOpen) {
                _isSearchOpen = false;
                _searchController.clear();
                _searchQuery = '';
              } else {
                _isSearchOpen = true;
              }
            });
          },
        ),
      ],
    );
  }

  Widget _buildDropdownTitle(bool isDark) {
    return PopupMenuButton<String>(
      onSelected: (val) {
        if (_selectedFilter == val) return;
        setState(() {
          _selectedFilter = val;
          _currentPage = 1;
        });
        _fetchCreators(refresh: true);
      },
      color: isDark ? const Color(0xFF1E202B) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      offset: const Offset(0, 40),
      itemBuilder: (ctx) => [
        _buildPopupItem('all', 'All Models', Icons.groups_rounded, isDark),
        _buildPopupItem('verified', 'Verified', Icons.verified_rounded, isDark),
        _buildPopupItem('collab', 'Open to Collab', Icons.handshake_rounded, isDark),
        _buildPopupItem('male', 'Male', Icons.male_rounded, isDark),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: brandPrimary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: brandPrimary.withValues(alpha: 0.35), width: 0.8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.star_rounded, size: 16, color: brandPrimary),
            const SizedBox(width: 6),
            Text(
              "MODELS",
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: brandPrimary,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.arrow_drop_down_rounded, size: 20, color: brandPrimary),
          ],
        ),
      ),
    );
  }

  PopupMenuItem<String> _buildPopupItem(
    String val,
    String label,
    IconData icon,
    bool isDark,
  ) {
    final isSelected = _selectedFilter == val;
    return PopupMenuItem<String>(
      value: val,
      child: Row(
        children: [
          Icon(
            icon,
            size: 18,
            color: isSelected ? brandPrimary : (isDark ? Colors.white70 : Colors.black54),
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              color: isSelected ? brandPrimary : (isDark ? Colors.white : Colors.black87),
            ),
          ),
          if (isSelected) ...[
            const Spacer(),
            const Icon(Icons.check_rounded, size: 16, color: brandPrimary),
          ],
        ],
      ),
    );
  }

  Widget _buildFilterBar(bool isDark) {
    return Container(
      color: isDark ? const Color(0xFF141620) : Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          // Row of Categories: ALL MODELS, VERIFIED, COLLAB, MALE
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                _buildFilterChip('all', 'ALL MODELS', Icons.grid_view_rounded, isDark),
                const SizedBox(width: 8),
                _buildFilterChip('verified', 'VERIFIED', Icons.verified_rounded, isDark),
                const SizedBox(width: 8),
                _buildFilterChip('collab', 'COLLAB', Icons.star_rounded, isDark),
                const SizedBox(width: 8),
                _buildFilterChip('male', 'MALE', Icons.male_rounded, isDark),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Secondary Row: Sort options
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                _buildSortPill('video_viewed_count', 'MOST VIEWED', isDark),
                const SizedBox(width: 8),
                _buildSortPill('added_date', 'RECENT', isDark),
                const SizedBox(width: 8),
                _buildSortPill('title', 'A - Z', isDark),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String key, String label, IconData icon, bool isDark) {
    final isSelected = _selectedFilter == key;
    return InkWell(
      onTap: () {
        if (_selectedFilter == key) return;
        setState(() {
          _selectedFilter = key;
          _currentPage = 1;
        });
        _fetchCreators(refresh: true);
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? brandPrimary
              : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04)),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? brandPrimary : (isDark ? Colors.white12 : Colors.black12),
            width: 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: isSelected ? Colors.white : (isDark ? Colors.white70 : Colors.black54),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected ? Colors.white : (isDark ? Colors.white : Colors.black87),
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSortPill(String sortVal, String label, bool isDark) {
    final isSelected = _selectedSort == sortVal;
    return InkWell(
      onTap: () {
        if (_selectedSort == sortVal) return;
        setState(() {
          _selectedSort = sortVal;
          _currentPage = 1;
        });
        _fetchCreators(refresh: true);
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected
              ? brandPrimary.withValues(alpha: 0.15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? brandPrimary.withValues(alpha: 0.5) : (isDark ? Colors.white10 : Colors.black12),
            width: 0.6,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? brandPrimary : (isDark ? Colors.white60 : Colors.black54),
              ),
            ),
            const SizedBox(width: 3),
            Icon(
              Icons.arrow_drop_down_rounded,
              size: 14,
              color: isSelected ? brandPrimary : (isDark ? Colors.white54 : Colors.black45),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGrid(List<PimpbunnyCreatorItem> list, bool isDark) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth > 900
            ? 4
            : (constraints.maxWidth > 600 ? 3 : 2);

        return GridView.builder(
          controller: _scrollController,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.all(14),
          
          
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 12,
            mainAxisSpacing: 14,
            childAspectRatio: 0.68,
          ),
          itemCount: list.length + (_isLoadingMore ? 1 : 0),
          itemBuilder: (context, index) {
            if (index == list.length) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(color: brandPrimary, strokeWidth: 2),
                ),
              );
            }
            final creator = list[index];
            return _buildCreatorCard(creator, isDark);
          },
        );
      },
    );
  }

  Widget _buildCreatorCard(PimpbunnyCreatorItem creator, bool isDark) {
    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
        color: isDark ? cardDark : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _openCreatorVideos(creator),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Portrait Thumbnail + Rank & View OnlyFans Overlay
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Background Image
                      creator.avatarUrl.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: creator.avatarUrl,
                              fit: BoxFit.cover,
                              memCacheWidth: 380,
                              httpHeaders: const {
                                'User-Agent':
                                    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
                                'Referer': 'https://pimpbunny.com/',
                              },
                              placeholder: (_, _) => Container(
                                color: const Color(0xFF1E202B),
                                child: const Center(
                                  child: Icon(Icons.person_rounded, size: 36, color: Colors.white24),
                                ),
                              ),
                              errorWidget: (_, _, _) => Container(
                                color: const Color(0xFF1E202B),
                                child: const Center(
                                  child: Icon(Icons.person_rounded, size: 36, color: Colors.white24),
                                ),
                              ),
                            )
                          : Container(
                              color: const Color(0xFF1E202B),
                              child: const Center(
                                child: Icon(Icons.person_rounded, size: 36, color: Colors.white24),
                              ),
                            ),

                      // Gradient Shadow Overlay
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.3),
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.75),
                              ],
                              stops: const [0.0, 0.45, 1.0],
                            ),
                          ),
                        ),
                      ),

                      // Rank Pill (Top Left)
                      if (creator.rank.isNotEmpty)
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.75),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: brandPrimary.withValues(alpha: 0.6),
                                width: 0.7,
                              ),
                            ),
                            child: Text(
                              creator.rank,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: brandPrimary,
                              ),
                            ),
                          ),
                        ),

                      // Verified Tick (Top Right)
                      if (creator.isVerified)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Container(
                            padding: const EdgeInsets.all(3.5),
                            decoration: const BoxDecoration(
                              color: brandPrimary,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.verified_rounded,
                              size: 11,
                              color: Colors.white,
                            ),
                          ),
                        ),

                      // Pink "VIEW ONLYFANS" Button Overlay at Bottom of Image (as in Image 2)
                      Positioned(
                        left: 8,
                        right: 8,
                        bottom: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 5.5),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [brandPrimary, brandAccent],
                            ),
                            borderRadius: BorderRadius.circular(8),
                            boxShadow: [
                              BoxShadow(
                                color: brandPrimary.withValues(alpha: 0.4),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.play_arrow_rounded, size: 14, color: Colors.white),
                              SizedBox(width: 3),
                              Text(
                                "VIEW VIDEOS",
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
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

                // 2. Creator Info Below Image
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Name
                      Text(
                        creator.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : Colors.black87,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 4),

                      // Stats: 305 videos • 20M views
                      Row(
                        children: [
                          if (creator.videosCount.isNotEmpty)
                            Text(
                              creator.videosCount,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                          if (creator.videosCount.isNotEmpty && creator.viewsCount.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: Text(
                                "•",
                                style: TextStyle(
                                  color: isDark ? Colors.white38 : Colors.black38,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                          if (creator.viewsCount.isNotEmpty)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.visibility_outlined,
                                  size: 11,
                                  color: isDark ? Colors.white54 : Colors.black45,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  creator.viewsCount,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w500,
                                    color: isDark ? Colors.white60 : Colors.black54,
                                  ),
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
        ),
      ),
    ),
  );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.person_search_rounded,
            size: 56,
            color: isDark ? Colors.white24 : Colors.black26,
          ),
          const SizedBox(height: 12),
          Text(
            "No creators found",
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white70 : Colors.black54,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "Try a different filter or search term",
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white38 : Colors.black38,
            ),
          ),
        ],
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
}

