import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../../../models/pornhub_model.dart';
import '../../../services/pornhub_service.dart';
import '../../../utils/back_to_top_helper.dart';
import 'widgets/pornhub_video_card.dart';

/// Central Explorer Screen for Pornhub Streams Plugin
/// Redesigned with Large Clean Cards, View Switcher (Feed/Grid), Search, and Direct Stream Player
class PornhubExplorerScreen extends StatefulWidget {
  const PornhubExplorerScreen({super.key});

  @override
  State<PornhubExplorerScreen> createState() => _PornhubExplorerScreenState();
}

class _PornhubExplorerScreenState extends State<PornhubExplorerScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _debounceTimer;

  static const Color brandPrimary = Color(0xFFFFA31A); // Iconic Pornhub Amber
  static const Color bgDark = Color(0xFF121212);

  final List<Map<String, String>> _categories = [
    {'name': 'All / Latest', 'slug': ''},
    {'name': 'Trending', 'slug': 'trending'},
    {'name': 'Most Viewed', 'slug': 'most-viewed'},
    {'name': 'Top Rated', 'slug': 'top-rated'},
    {'name': 'Indian', 'slug': 'indian'},
    {'name': 'Desi', 'slug': 'desi'},
    {'name': 'HD 1080p', 'slug': 'hd'},
    {'name': 'Amateur', 'slug': 'amateur'},
    {'name': 'Verified Amateurs', 'slug': 'verified-amateurs'},
    {'name': 'POV', 'slug': 'pov'},
    {'name': 'Blowjob', 'slug': 'blowjob'},
    {'name': 'Lesbian', 'slug': 'lesbian'},
    {'name': 'MILF', 'slug': 'milf'},
    {'name': 'Teen', 'slug': 'teen'},
    {'name': 'Threesome', 'slug': 'threesome'},
    {'name': 'Anal', 'slug': 'anal'},
    {'name': 'Mature', 'slug': 'mature'},
    {'name': 'Japanese', 'slug': 'japanese'},
  ];

  List<PornhubVideoItem> _videos = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  int _currentPage = 1;
  String _selectedCategorySlug = '';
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
      List<PornhubVideoItem> results;
      if (_activeSearchQuery.isNotEmpty) {
        results = await PornhubService.instance.searchVideos(
          _activeSearchQuery,
          page: _currentPage,
          baseUrl: PornhubService.deBaseUrl,
        );
      } else {
        results = await PornhubService.instance.fetchVideos(
          page: _currentPage,
          categorySlug: _selectedCategorySlug.isNotEmpty ? _selectedCategorySlug : null,
          baseUrl: PornhubService.deBaseUrl,
        );
      }

      if (mounted) {
        setState(() {
          _videos = results;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error in PornhubExplorer _fetchVideos: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore) return;
    setState(() => _isLoadingMore = true);

    try {
      final nextPage = _currentPage + 1;
      List<PornhubVideoItem> moreResults;

      if (_activeSearchQuery.isNotEmpty) {
        moreResults = await PornhubService.instance.searchVideos(
          _activeSearchQuery,
          page: nextPage,
          baseUrl: PornhubService.deBaseUrl,
        );
      } else {
        moreResults = await PornhubService.instance.fetchVideos(
          page: nextPage,
          categorySlug: _selectedCategorySlug.isNotEmpty ? _selectedCategorySlug : null,
          baseUrl: PornhubService.deBaseUrl,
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
      debugPrint("Error in PornhubExplorer _loadMore: $e");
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
    final effectiveBg = isDark ? bgDark : const Color(0xFFF6F6F6);
    final canPop = Navigator.canPop(context);

    return AutoScrollBackScope(
      controller: _scrollController,
      child: Scaffold(
        backgroundColor: effectiveBg,
        appBar: AppBar(
          backgroundColor: isDark ? const Color(0xFF181818) : Colors.white,
          elevation: 0,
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
                  hintText: "Search Pornhub videos...",
                  hintStyle: TextStyle(
                    color: isDark ? Colors.white38 : Colors.black38,
                    fontSize: 14,
                  ),
                  border: InputBorder.none,
                ),
              )
            : _buildBrandTitle(),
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
          IconButton(
            icon: Icon(
              Icons.refresh_rounded,
              color: isDark ? Colors.white : Colors.black87,
            ),
            onPressed: () => _fetchVideos(refresh: true),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: _buildCategoryBar(isDark),
        ),
      ),
      body: RefreshIndicator(
        color: brandPrimary,
        onRefresh: () => _fetchVideos(refresh: true),
        child: _isLoading
            ? const Center(
                child: CircularProgressIndicator(
                  color: brandPrimary,
                  strokeWidth: 2.5,
                ),
              )
            : _videos.isEmpty
                ? _buildEmptyState(isDark)
                : _buildVideoList(context),
        ),
      ),
    );
  }

  Widget _buildBrandTitle() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          "Porn",
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 20,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(width: 2),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: brandPrimary,
            borderRadius: BorderRadius.circular(4),
          ),
          child: const Text(
            "hub",
            style: TextStyle(
              color: Colors.black,
              fontWeight: FontWeight.w900,
              fontSize: 16,
              letterSpacing: -0.5,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white10,
            borderRadius: BorderRadius.circular(4),
          ),
          child: const Text(
            "HD",
            style: TextStyle(
              color: brandPrimary,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryBar(bool isDark) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141414) : const Color(0xFFF0F0F0),
        border: Border(
          bottom: BorderSide(
            color: isDark ? Colors.white10 : Colors.black12,
            width: 0.8,
          ),
        ),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        itemCount: _categories.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (ctx, idx) {
          final cat = _categories[idx];
          final isSelected = _selectedCategorySlug == cat['slug'];

          return InkWell(
            onTap: () {
              if (_selectedCategorySlug != cat['slug']) {
                setState(() {
                  _selectedCategorySlug = cat['slug']!;
                  _currentPage = 1;
                });
                _fetchVideos(refresh: true);
              }
            },
            borderRadius: BorderRadius.circular(20),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                color: isSelected ? brandPrimary : (isDark ? const Color(0xFF222222) : Colors.white),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected ? brandPrimary : (isDark ? Colors.white10 : Colors.black12),
                  width: 1,
                ),
              ),
              child: Center(
                child: Text(
                  cat['name']!,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: isSelected ? Colors.black : (isDark ? Colors.white70 : Colors.black87),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildVideoList(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;

    if (_isGridView || screenWidth >= 680) {
      final crossAxisCount = screenWidth > 1200 ? 4 : (screenWidth > 680 ? 3 : 2);
      return GridView.builder(
        controller: _scrollController,
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        scrollCacheExtent: const ScrollCacheExtent.pixels(600.0),
        padding: const EdgeInsets.all(12),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          childAspectRatio: 0.85,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
        ),
        itemCount: _videos.length + (_isLoadingMore ? 2 : 0),
        itemBuilder: (ctx, idx) {
          if (idx >= _videos.length) {
            return const Center(
              child: CircularProgressIndicator(color: brandPrimary, strokeWidth: 2),
            );
          }
          return PornhubVideoCard(
            video: _videos[idx],
            playlist: _videos,
            playlistIndex: idx,
            isCompactGrid: true,
          );
        },
      );
    }

    return ListView.builder(
      controller: _scrollController,
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      scrollCacheExtent: const ScrollCacheExtent.pixels(600.0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      itemCount: _videos.length + (_isLoadingMore ? 1 : 0),
      itemBuilder: (ctx, idx) {
        if (idx >= _videos.length) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: CircularProgressIndicator(color: brandPrimary, strokeWidth: 2),
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: PornhubVideoCard(
            video: _videos[idx],
            playlist: _videos,
            playlistIndex: idx,
            isCompactGrid: false,
          ),
        );
      },
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.videocam_off_rounded,
              size: 64,
              color: isDark ? Colors.white24 : Colors.black26,
            ),
            const SizedBox(height: 16),
            Text(
              _activeSearchQuery.isNotEmpty
                  ? "No results found for '$_activeSearchQuery'"
                  : "No videos loaded",
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "Check your connection or try another category",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white38 : Colors.black45,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: () => _fetchVideos(refresh: true),
              icon: const Icon(Icons.refresh_rounded, color: Colors.black, size: 18),
              label: const Text("Retry", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: brandPrimary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
