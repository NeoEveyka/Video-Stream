import 'dart:async';
import 'package:flutter/material.dart';
import '../../../models/auntymaza_model.dart';
import '../../../services/auntymaza_service.dart';
import '../../../utils/responsive_util.dart';
import 'widgets/auntymaza_video_card.dart';

/// Central Explorer Screen for AuntyMaza 18+ Adult Streams Plugin
/// Redesigned with Large Clean Cards, View Switcher (Feed/Grid), and Direct Stream Player
class AuntyMazaExplorerScreen extends StatefulWidget {
  const AuntyMazaExplorerScreen({super.key});

  @override
  State<AuntyMazaExplorerScreen> createState() => _AuntyMazaExplorerScreenState();
}

class _AuntyMazaExplorerScreenState extends State<AuntyMazaExplorerScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _debounceTimer;

  static const Color brandPrimary = Color(0xFFFF3565);
  static const Color brandGradientEnd = Color(0xFFFF6080);
  static const Color bgDark = Color(0xFF0F0F18);

  final List<Map<String, String>> _categories = [
    {'name': 'All / Latest', 'slug': ''},
    {'name': 'Best Indian', 'slug': 'best-indian-porn-videos'},
    {'name': 'Viral MMS', 'slug': 'viral-mms-porn'},
    {'name': 'Doggy Style', 'slug': 'doggy-fuck'},
    {'name': 'Web Series', 'slug': 'latest-web-series'},
    {'name': 'Desi MMS', 'slug': 'desi-mms-video'},
    {'name': 'Desi Porn', 'slug': 'desi-porn-videos'},
    {'name': 'Actress Hot', 'slug': 'actress-porn-video'},
    {'name': 'App Content', 'slug': 'app-content'},
    {'name': 'Mature', 'slug': 'mature'},
    {'name': 'Model Hot', 'slug': 'model-sex-video'},
    {'name': 'Lesbian', 'slug': 'lesbian'},
    {'name': 'Ibamovies', 'slug': 'ibamovies'},
  ];

  List<AuntyMazaVideoItem> _videos = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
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
      List<AuntyMazaVideoItem> results;
      if (_activeSearchQuery.isNotEmpty) {
        results = await AuntyMazaService.instance.searchVideos(
          _activeSearchQuery,
          page: _currentPage,
        );
      } else {
        results = await AuntyMazaService.instance.fetchVideos(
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
      debugPrint("Error in AuntyMazaExplorer _fetchVideos: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore) return;
    setState(() => _isLoadingMore = true);

    try {
      final nextPage = _currentPage + 1;
      List<AuntyMazaVideoItem> moreResults;

      if (_activeSearchQuery.isNotEmpty) {
        moreResults = await AuntyMazaService.instance.searchVideos(
          _activeSearchQuery,
          page: nextPage,
        );
      } else {
        moreResults = await AuntyMazaService.instance.fetchVideos(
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
      debugPrint("Error in AuntyMazaExplorer _loadMore: $e");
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

  void _selectCategory(String slug) {
    if (_selectedCategorySlug == slug && _activeSearchQuery.isEmpty) return;
    setState(() {
      _selectedCategorySlug = slug;
      _activeSearchQuery = '';
      _searchController.clear();
      _isSearchOpen = false;
      _currentPage = 1;
    });
    _fetchVideos(refresh: true);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveBg = isDark ? bgDark : const Color(0xFFF5F5FA);

    return Scaffold(
      backgroundColor: effectiveBg,
      appBar: _buildAppBar(isDark),
      body: Column(
        children: [
          // Search input bar when toggled or active
          if (_isSearchOpen || _activeSearchQuery.isNotEmpty)
            _buildSearchBar(isDark),

          // Horizontal Category Chips
          _buildCategoryChips(isDark),

          // Main Video Feed / Grid
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: brandPrimary),
                  )
                : _videos.isEmpty
                    ? _buildEmptyState(isDark)
                    : RefreshIndicator(
                        color: brandPrimary,
                        onRefresh: () => _fetchVideos(refresh: true),
                        child: SingleChildScrollView(
                          controller: _scrollController,
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.symmetric(
                            horizontal: ResponsiveUtil.horizontalPadding(context),
                            vertical: 12,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildHeaderStatus(isDark),
                              const SizedBox(height: 12),
                              _buildVideoView(context),
                              if (_isLoadingMore) ...[
                                const SizedBox(height: 24),
                                const Center(
                                  child: SizedBox(
                                    width: 28,
                                    height: 28,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: brandPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 24),
                              ],
                            ],
                          ),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(bool isDark) {
    return AppBar(
      backgroundColor: isDark ? const Color(0xFF141420) : Colors.white,
      elevation: 0,
      leading: IconButton(
        icon: Icon(
          Icons.arrow_back_ios_new_rounded,
          color: isDark ? Colors.white : Colors.black87,
          size: 20,
        ),
        onPressed: () => Navigator.pop(context),
      ),
      titleSpacing: 0,
      title: Row(
        children: [
          // 18+ Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [brandPrimary, brandGradientEnd],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(6),
              boxShadow: [
                BoxShadow(
                  color: brandPrimary.withValues(alpha: 0.4),
                  blurRadius: 6,
                ),
              ],
            ),
            child: const Text(
              "18+",
              style: TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.5,
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Brand Title (Expanded to prevent any overflow on narrow mobile screens)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "AuntyMaza Streams",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                    fontSize: 15.5,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.2,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: Color(0xFF00E676),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Flexible(
                      child: Text(
                        "High-Speed Go Engine • Active",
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
        // Search Button
        IconButton(
          icon: Icon(
            _isSearchOpen ? Icons.close_rounded : Icons.search_rounded,
            color: isDark ? Colors.white70 : Colors.black87,
            size: 21,
          ),
          tooltip: _isSearchOpen ? "Close Search" : "Search",
          onPressed: () {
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
        // 3-Lines Menu Button (Unequal lines: "3 line chota bra")
        PopupMenuButton<String>(
          icon: Icon(
            Icons.notes_rounded,
            color: isDark ? Colors.white70 : Colors.black87,
            size: 23,
          ),
          tooltip: "Options",
          color: isDark ? const Color(0xFF1E1E2C) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: isDark ? Colors.white12 : Colors.black12,
            ),
          ),
          elevation: 6,
          offset: const Offset(0, 48),
          onSelected: (val) {
            if (val == 'refresh') {
              _fetchVideos(refresh: true);
            } else if (val == 'browser') {
              AuntyMazaService.instance.openExternalUrl(AuntyMazaService.defaultBaseUrl);
            }
          },
          itemBuilder: (ctx) => [
            const PopupMenuItem(
              value: 'refresh',
              child: Row(
                children: [
                  Icon(Icons.refresh_rounded, size: 20, color: brandPrimary),
                  SizedBox(width: 12),
                  Text(
                    "Refresh Feed",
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
                  Icon(Icons.open_in_browser_rounded, size: 20, color: Color(0xFF00E676)),
                  SizedBox(width: 12),
                  Text(
                    "Open in Chrome",
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(width: 6),
      ],
    );
  }

  Widget _buildSearchBar(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: isDark ? const Color(0xFF141420) : Colors.white,
      child: Container(
        height: 42,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E1E2C) : const Color(0xFFEEEEF2),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: brandPrimary.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: TextField(
          controller: _searchController,
          onChanged: _onSearchChanged,
          autofocus: true,
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black87,
            fontSize: 13.5,
          ),
          decoration: InputDecoration(
            hintText: "Search AuntyMaza videos (e.g. Desi, MMS, Indian)...",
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
    );
  }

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
            onTap: () => _selectCategory(cat['slug']!),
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

  Widget _buildHeaderStatus(bool isDark) {
    final title = _activeSearchQuery.isNotEmpty
        ? "Search: \"$_activeSearchQuery\""
        : _selectedCategorySlug.isNotEmpty
            ? _categories.firstWhere((c) => c['slug'] == _selectedCategorySlug, orElse: () => {'name': 'Category'})['name']!
            : "Latest Trending Indian Videos";

    return Row(
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        const Spacer(),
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

  Widget _buildVideoView(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;

    // Permanent large widescreen card feed on mobile screens
    if (screenWidth < 680) {
      return ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: _videos.length,
        separatorBuilder: (context, index) => const SizedBox(height: 14),
        itemBuilder: (context, index) {
          final video = _videos[index];
          return AuntyMazaVideoCard(
            video: video,
            playlist: _videos,
            playlistIndex: index,
            isCompactGrid: false,
          );
        },
      );
    }

    // Responsive multi-column layout for tablets / desktop
    final int crossAxisCount = screenWidth > 1100 ? 4 : (screenWidth > 680 ? 3 : 2);

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _videos.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.25,
      ),
      itemBuilder: (context, index) {
        final video = _videos[index];
        return AuntyMazaVideoCard(
          video: video,
          playlist: _videos,
          playlistIndex: index,
          isCompactGrid: crossAxisCount > 2,
        );
      },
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
          ],
        ),
      ),
    );
  }
}
