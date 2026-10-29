import 'dart:async';
import 'package:flutter/material.dart';
import '../../../models/pimpbunny_model.dart';
import '../../../services/pimpbunny_service.dart';
import 'widgets/pimpbunny_video_card.dart';

/// Central Explorer Screen for PimpBunny Streams Plugin
/// Large Clean Cards, View Switcher (Feed/Grid), Search, Sort & Categories
class PimpbunnyExplorerScreen extends StatefulWidget {
  const PimpbunnyExplorerScreen({super.key});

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
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: isDark ? Colors.white : Colors.black87,
            size: 20,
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
                  hintText: "Search PimpBunny videos...",
                  hintStyle: TextStyle(
                    color: isDark ? Colors.white38 : Colors.black38,
                    fontSize: 14,
                  ),
                  border: InputBorder.none,
                ),
              )
            : _buildBrandTitle(isDark),
        actions: [
          IconButton(
            icon: Icon(
              _isSearchOpen ? Icons.close_rounded : Icons.search_rounded,
              color: isDark ? Colors.white : Colors.black87,
            ),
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
          // Sort & Quick Filters Bar
          if (!_isSearchOpen) _buildSortBar(isDark),

          // Horizontal Categories Bar
          if (!_isSearchOpen) _buildCategoryBar(isDark),

          // Main Video Feed / Grid Area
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
                        child: _isGridView
                            ? _buildGridView(context)
                            : _buildFeedView(context),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildBrandTitle(bool isDark) {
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

  Widget _buildSortBar(bool isDark) {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      color: isDark ? const Color(0xFF141620) : Colors.white,
      child: Row(
        children: [
          _buildSortChip("Most Recent", '', isDark),
          const SizedBox(width: 8),
          _buildSortChip("Most Viewed", 'video_viewed', isDark),
          const SizedBox(width: 8),
          _buildSortChip("Best Rated", 'rating', isDark),
        ],
      ),
    );
  }

  Widget _buildSortChip(String label, String sortVal, bool isDark) {
    final isSelected = _selectedSort == sortVal && _selectedCategorySlug.isEmpty;
    return InkWell(
      onTap: () {
        if (_selectedSort == sortVal && _selectedCategorySlug.isEmpty) return;
        setState(() {
          _selectedSort = sortVal;
          _selectedCategorySlug = '';
          _currentPage = 1;
        });
        _fetchVideos(refresh: true);
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected
              ? brandPrimary.withValues(alpha: 0.15)
              : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04)),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? brandPrimary : (isDark ? Colors.white10 : Colors.black12),
            width: isSelected ? 1.2 : 0.6,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected ? brandPrimary : (isDark ? Colors.white70 : Colors.black87),
          ),
        ),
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
                _selectedSort = '';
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

  Widget _buildFeedView(BuildContext context) {
    return ListView.builder(
      controller: _scrollController,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: _videos.length + (_isLoadingMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _videos.length) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(color: brandPrimary, strokeWidth: 2),
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: PimpbunnyVideoCard(
            video: _videos[index],
            playlist: _videos,
            playlistIndex: index,
          ),
        );
      },
    );
  }

  Widget _buildGridView(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth > 900
            ? 4
            : (constraints.maxWidth > 600 ? 3 : 2);

        return GridView.builder(
          controller: _scrollController,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 0.74,
          ),
          itemCount: _videos.length + (_isLoadingMore ? 1 : 0),
          itemBuilder: (context, index) {
            if (index == _videos.length) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(color: brandPrimary, strokeWidth: 2),
                ),
              );
            }
            return PimpbunnyVideoCard(
              video: _videos[index],
              playlist: _videos,
              playlistIndex: index,
              isCompactGrid: true,
            );
          },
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
