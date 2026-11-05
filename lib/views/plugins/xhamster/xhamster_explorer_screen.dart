import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../../../models/xhamster_model.dart';
import '../../../services/xhamster_service.dart';
import '../../../utils/back_to_top_helper.dart';
import 'widgets/xhamster_video_card.dart';

/// Central Explorer Screen for xHamster Streams Plugin
/// Large Clean Cards, View Switcher (Feed/Grid), Search, and Direct Stream Player
class XHamsterExplorerScreen extends StatefulWidget {
  const XHamsterExplorerScreen({super.key});

  @override
  State<XHamsterExplorerScreen> createState() => _XHamsterExplorerScreenState();
}

class _XHamsterExplorerScreenState extends State<XHamsterExplorerScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _debounceTimer;

  static const Color brandPrimary = Color(0xFFFF2D55); // Iconic xHamster Crimson Red
  static const Color bgDark = Color(0xFF121212);

  final List<XHamsterCategory> _categories = XHamsterCategory.defaultCategories;

  List<XHamsterVideoItem> _videos = [];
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
      List<XHamsterVideoItem> results;
      if (_activeSearchQuery.isNotEmpty) {
        results = await XHamsterService.instance.searchVideos(
          _activeSearchQuery,
          page: _currentPage,
        );
      } else {
        results = await XHamsterService.instance.fetchVideos(
          page: _currentPage,
          categorySlug: _selectedCategorySlug.isNotEmpty ? _selectedCategorySlug : null,
        );
      }

      if (mounted) {
        setState(() {
          _videos = results;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error in XHamsterExplorer _fetchVideos: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore) return;
    setState(() => _isLoadingMore = true);

    try {
      final nextPage = _currentPage + 1;
      List<XHamsterVideoItem> moreResults;

      if (_activeSearchQuery.isNotEmpty) {
        moreResults = await XHamsterService.instance.searchVideos(
          _activeSearchQuery,
          page: nextPage,
        );
      } else {
        moreResults = await XHamsterService.instance.fetchVideos(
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
      debugPrint("Error in XHamsterExplorer _loadMore: $e");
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
          centerTitle: false,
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
          leadingWidth: canPop ? null : 0,
          title: _buildBrandTitle(isDark),
        actions: _buildHeaderActions(isDark),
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

  Widget _buildBrandTitle(bool isDark) {
    if (_isSearchOpen) {
      return SizedBox(
        width: 250,
        child: TextField(
          controller: _searchController,
          autofocus: true,
          onChanged: _onSearchChanged,
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black87,
            fontSize: 15,
          ),
          decoration: InputDecoration(
            hintText: "Search xHamster videos...",
            hintStyle: TextStyle(
              color: isDark ? Colors.white38 : Colors.black38,
              fontSize: 14,
            ),
            border: InputBorder.none,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 8),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: brandPrimary,
            borderRadius: BorderRadius.circular(5),
          ),
          child: const Text(
            "x",
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 17,
              height: 1.1,
            ),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          "Hamster",
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black87,
            fontWeight: FontWeight.w900,
            fontSize: 19,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            color: brandPrimary.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: brandPrimary.withValues(alpha: 0.4), width: 0.8),
          ),
          child: const Text(
            "4K / HD",
            style: TextStyle(
              color: brandPrimary,
              fontSize: 9.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildHeaderActions(bool isDark) {
    final iconColor = isDark ? Colors.white : Colors.black87;
    return [
      IconButton(
        icon: Icon(
          _isSearchOpen ? Icons.close_rounded : Icons.search_rounded,
          color: iconColor,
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
      const VerticalDivider(width: 1, thickness: 1),
      IconButton(
        icon: Icon(
          _isGridView ? Icons.view_agenda_rounded : Icons.grid_view_rounded,
          color: iconColor,
        ),
        tooltip: _isGridView ? "Feed View" : "Grid View",
        onPressed: () => setState(() => _isGridView = !_isGridView),
      ),
      const VerticalDivider(width: 1, thickness: 1),
      IconButton(
        icon: const Icon(Icons.refresh_rounded, size: 20),
        tooltip: "Refresh",
        color: iconColor,
        onPressed: () => _fetchVideos(refresh: true),
      ),
    ];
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
          final isSelected = _selectedCategorySlug == cat.slug;

          return InkWell(
            onTap: () {
              if (_selectedCategorySlug != cat.slug) {
                setState(() {
                  _selectedCategorySlug = cat.slug;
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
                  cat.title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: isSelected ? Colors.white : (isDark ? Colors.white70 : Colors.black87),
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
          return XHamsterVideoCard(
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
          child: XHamsterVideoCard(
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
              icon: const Icon(Icons.refresh_rounded, color: Colors.white, size: 18),
              label: const Text("Retry", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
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
