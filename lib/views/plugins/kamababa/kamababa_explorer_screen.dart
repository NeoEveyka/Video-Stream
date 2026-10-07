import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/kamababa_model.dart';
import '../../../services/kamababa_service.dart';
import '../../../utils/constants.dart';
import '../../../utils/responsive_util.dart';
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
    {'name': 'Viral MMS', 'slug': 'viral-mms'},
    {'name': 'MILF', 'slug': 'milf'},
    {'name': 'Family', 'slug': 'family'},
    {'name': 'MOM', 'slug': 'mom'},
    {'name': 'Hardcore', 'slug': 'hardcore'},
    {'name': 'JAV', 'slug': 'jav'},
    {'name': 'Nepali Girl', 'slug': 'nepali-girl'},
    {'name': 'Nude Girls', 'slug': 'nude-girls'},
    {'name': 'Outdoor', 'slug': 'outdoor'},
    {'name': 'Pakistani', 'slug': 'pakistani-porn'},
    {'name': 'StepDaddy', 'slug': 'stepdaddy'},
    {'name': 'Tamil XXX', 'slug': 'tamil-xxx-videos'},
  ];

  List<KamaBabaVideoItem> _videos = [];
  List<KamaBabaCategory> _categories = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  int _currentPage = 1;
  String _selectedFilter = 'latest';
  String _selectedCategorySlug = '';
  String _activeSearchQuery = '';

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
            _scrollController.position.maxScrollExtent - 350 &&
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
    if (refresh) _currentPage = 1;
    setState(() => _isLoading = true);

    try {
      List<KamaBabaVideoItem> results;
      if (_activeSearchQuery.isNotEmpty) {
        results = await KamaBabaService.instance.searchVideos(
          _activeSearchQuery,
          page: _currentPage,
        );
      } else {
        results = await KamaBabaService.instance.fetchVideos(
          page: _currentPage,
          filter: _selectedFilter,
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
      debugPrint("Error fetching KamaBaba videos: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMore() async {
    setState(() => _isLoadingMore = true);
    _currentPage++;

    try {
      List<KamaBabaVideoItem> results;
      if (_activeSearchQuery.isNotEmpty) {
        results = await KamaBabaService.instance.searchVideos(
          _activeSearchQuery,
          page: _currentPage,
        );
      } else {
        results = await KamaBabaService.instance.fetchVideos(
          page: _currentPage,
          filter: _selectedFilter,
          categorySlug: _selectedCategorySlug.isNotEmpty ? _selectedCategorySlug : null,
        );
      }

      if (mounted) {
        setState(() {
          _videos.addAll(results);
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
    _debounceTimer = Timer(const Duration(milliseconds: 450), () {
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
    });
    _fetchVideos(refresh: true);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? bgDark : const Color(0xFFF5F5FA),
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF141420) : Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded,
              color: isDark ? Colors.white : Colors.black87, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFF3D00), Color(0xFFFF6D00)],
                ),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                "KamaBaba",
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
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
                  fontSize: 10,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                "Desi MMS & Streams",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isDark ? Colors.white70 : Colors.black87,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.category_rounded, color: brandPrimary),
            tooltip: "Browse All Categories",
            onPressed: () => _showAllCategoriesSheet(context, isDark),
          ),
          IconButton(
            icon: Icon(Icons.open_in_browser_rounded, color: isDark ? Colors.white70 : Colors.black87),
            tooltip: "Open kamababa.cam in Browser",
            onPressed: () => KamaBabaService.instance.openExternalUrl('https://kamababa.cam/'),
          ),
        ],
      ),
      body: Column(
        children: [
          // 1. Search Bar
          _buildSearchBar(isDark),

          // 2. Filter & Categories Header (Hidden during search)
          if (_activeSearchQuery.isEmpty) ...[
            _buildFiltersBar(isDark),
            _buildCategoriesCarousel(isDark),
          ],

          // 3. Main Videos Feed Grid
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
    );
  }

  Widget _buildSearchBar(bool isDark) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: ResponsiveUtil.horizontalPadding(context),
        vertical: 8,
      ),
      color: isDark ? const Color(0xFF141420) : Colors.white,
      child: TextField(
        controller: _searchController,
        onChanged: _onSearchChanged,
        style: TextStyle(color: isDark ? Colors.white : Colors.black87, fontSize: 14),
        decoration: InputDecoration(
          hintText: "Search KamaBaba videos, MMS clips, actresses...",
          hintStyle: TextStyle(color: isDark ? Colors.white38 : Colors.black38, fontSize: 13),
          prefixIcon: const Icon(Icons.search_rounded, color: brandPrimary, size: 20),
          suffixIcon: _activeSearchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear_rounded, size: 18),
                  onPressed: _clearSearch,
                )
              : null,
          filled: true,
          fillColor: isDark ? cardDark : Colors.grey.shade100,
          contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppConstants.borderRadius),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  Widget _buildFiltersBar(bool isDark) {
    return Container(
      height: 44,
      padding: EdgeInsets.symmetric(horizontal: ResponsiveUtil.horizontalPadding(context)),
      color: isDark ? const Color(0xFF141420) : Colors.white,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _filterOptions.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, idx) {
          final opt = _filterOptions[idx];
          final isSelected = _selectedFilter == opt['id'] && _selectedCategorySlug.isEmpty;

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
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: isSelected
                      ? brandPrimary
                      : (isDark ? Colors.white.withValues(alpha: 0.06) : Colors.grey.shade200),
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
                        color: isSelected ? Colors.white : (isDark ? Colors.white70 : Colors.black87),
                        fontSize: 12,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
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
      padding: EdgeInsets.symmetric(horizontal: ResponsiveUtil.horizontalPadding(context)),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141420) : Colors.white,
        border: Border(
          bottom: BorderSide(
            color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.06),
          ),
        ),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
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
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isSelected
                      ? brandDark
                      : (isDark ? Colors.white.withValues(alpha: 0.04) : Colors.grey.shade100),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isSelected ? brandPrimary : Colors.transparent,
                  ),
                ),
                child: Text(
                  cat['name']!,
                  style: TextStyle(
                    color: isSelected ? Colors.white : (isDark ? Colors.white60 : Colors.black54),
                    fontSize: 11.5,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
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
        final cols = constraints.maxWidth > 1300
            ? 4
            : (constraints.maxWidth > 850
                ? 3
                : (constraints.maxWidth > 550 ? 2 : 1));

        return CustomScrollView(
          controller: _scrollController,
          slivers: [
            SliverPadding(
              padding: EdgeInsets.symmetric(
                horizontal: ResponsiveUtil.horizontalPadding(context),
                vertical: 14,
              ),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                  childAspectRatio: cols == 1 ? 1.25 : 1.12,
                ),
                delegate: SliverChildBuilderDelegate(
                  (ctx, idx) {
                    final vid = _videos[idx];
                    return KamaBabaVideoCard(
                      video: vid,
                      playlist: _videos,
                      playlistIndex: idx,
                    );
                  },
                  childCount: _videos.length,
                ),
              ),
            ),
            if (_isLoadingMore)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: CircularProgressIndicator(color: brandPrimary),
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
                    color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.grey.shade200,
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
                        color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.grey.shade200,
                      ),
                      const SizedBox(height: 6),
                      Container(
                        height: 12,
                        width: 120,
                        color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.grey.shade200,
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
          Icon(Icons.video_library_outlined, size: 64, color: isDark ? Colors.white24 : Colors.black26),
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
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF141420) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.75,
        minChildSize: 0.4,
        maxChildSize: 0.92,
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
                  const Icon(Icons.category_rounded, color: brandPrimary, size: 22),
                  const SizedBox(width: 8),
                  Text(
                    "All Categories",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Expanded(
                child: GridView.builder(
                  controller: scrollController,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 1.4,
                  ),
                  itemCount: _categories.length,
                  itemBuilder: (ctx, idx) {
                    final cat = _categories[idx];
                    return InkWell(
                      borderRadius: BorderRadius.circular(AppConstants.borderRadius),
                      onTap: () {
                        Navigator.pop(ctx);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => KamaBabaCategoryVideosScreen(
                              title: cat.title,
                              categorySlug: cat.slug,
                            ),
                          ),
                        );
                      },
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AppConstants.borderRadius),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (cat.thumbnailUrl.isNotEmpty)
                              CachedNetworkImage(
                                imageUrl: cat.thumbnailUrl,
                                fit: BoxFit.cover,
                                errorWidget: (context, url, error) => Container(color: cardDark),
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
                                    Colors.black.withValues(alpha: 0.2),
                                    Colors.black.withValues(alpha: 0.75),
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
      ),
    );
  }
}
