import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../../../models/kamababa_model.dart';
import '../../../services/kamababa_service.dart';
import '../../../utils/responsive_util.dart';
import '../../../utils/back_to_top_helper.dart';
import 'widgets/kamababa_video_card.dart';

/// Screen displaying videos for a specific KamaBaba category or tag
class KamaBabaCategoryVideosScreen extends StatefulWidget {
  final String title;
  final String? categorySlug;
  final String? tagSlug;

  const KamaBabaCategoryVideosScreen({
    super.key,
    required this.title,
    this.categorySlug,
    this.tagSlug,
  });

  @override
  State<KamaBabaCategoryVideosScreen> createState() =>
      _KamaBabaCategoryVideosScreenState();
}

class _KamaBabaCategoryVideosScreenState
    extends State<KamaBabaCategoryVideosScreen> {
  final ScrollController _scrollController = ScrollController();

  List<KamaBabaVideoItem> _videos = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  int _currentPage = 1;

  String _selectedFilter = 'latest';

  final List<Map<String, String>> _filterOptions = [
    {'id': 'latest', 'label': 'Newest', 'icon': '🔥'},
    {'id': 'popular', 'label': 'Best', 'icon': '👍'},
    {'id': 'most-viewed', 'label': 'Most Viewed', 'icon': '👁️'},
    {'id': 'longest', 'label': 'Longest', 'icon': '⏱️'},
    {'id': 'random', 'label': 'Random', 'icon': '🎲'},
  ];

  static const Color brandPrimary = Color(0xFFFF6D00);
  static const Color bgDark = Color(0xFF0F0F18);

  @override
  void initState() {
    super.initState();
    _fetchVideos();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 300 &&
        !_isLoading &&
        !_isLoadingMore) {
      _loadMore();
    }
  }

  Future<void> _fetchVideos({bool refresh = false}) async {
    if (refresh) _currentPage = 1;
    setState(() => _isLoading = true);

    try {
      final results = await KamaBabaService.instance.fetchVideos(
        page: _currentPage,
        filter: _selectedFilter,
        categorySlug: widget.categorySlug,
        tagSlug: widget.tagSlug,
      );

      if (mounted) {
        setState(() {
          _videos = results;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error fetching category videos: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || _isLoading) return;
    setState(() => _isLoadingMore = true);
    final nextPage = _currentPage + 1;

    try {
      final results = await KamaBabaService.instance.fetchVideos(
        page: nextPage,
        filter: _selectedFilter,
        categorySlug: widget.categorySlug,
        tagSlug: widget.tagSlug,
      );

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
      debugPrint("Error loading more category videos: $e");
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  Widget _buildFiltersBar(bool isDark) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      color: isDark ? const Color(0xFF141420) : Colors.white,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _filterOptions.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, idx) {
          final opt = _filterOptions[idx];
          final isSelected = _selectedFilter == opt['id'];

          return Center(
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () {
                setState(() {
                  _selectedFilter = opt['id']!;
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AutoScrollBackScope(
      controller: _scrollController,
      child: Scaffold(
        backgroundColor: isDark ? bgDark : const Color(0xFFF5F5FA),
        appBar: AppBar(
          backgroundColor: isDark ? const Color(0xFF141420) : Colors.white,
          elevation: 0,
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: isDark ? Colors.white : Colors.black87,
              size: 20,
            ),
            onPressed: () => BackToTopHelper.pop(context, controller: _scrollController),
          ),
        title: Row(
          children: [
            Icon(
              widget.categorySlug != null
                  ? Icons.folder_rounded
                  : Icons.tag_rounded,
              color: brandPrimary,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.title,
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black87,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          _buildFiltersBar(isDark),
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
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: ResponsiveUtil.horizontalPadding(context),
                        vertical: 12,
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final cols = constraints.maxWidth > 1200
                              ? 4
                              : (constraints.maxWidth > 850
                                    ? 3
                                    : (constraints.maxWidth > 550 ? 2 : 1));

                          return CustomScrollView(
                            scrollCacheExtent: ScrollCacheExtent.pixels(800.0),
                            controller: _scrollController,
                            physics: const AlwaysScrollableScrollPhysics(
                              parent: BouncingScrollPhysics(),
                            ),
                            slivers: [
                              SliverGrid(
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: cols,
                                      crossAxisSpacing: 14,
                                      mainAxisSpacing: 14,
                                      childAspectRatio: cols == 1 ? 1.25 : 1.12,
                                    ),
                                delegate: SliverChildBuilderDelegate((
                                  ctx,
                                  idx,
                                ) {
                                  final vid = _videos[idx];
                                  return KamaBabaVideoCard(
                                    video: vid,
                                    playlist: _videos,
                                    playlistIndex: idx,
                                  );
                                }, childCount: _videos.length),
                              ),
                              if (_isLoadingMore)
                                const SliverToBoxAdapter(
                                  child: Padding(
                                    padding: EdgeInsets.symmetric(vertical: 24),
                                    child: Center(
                                      child: CircularProgressIndicator(
                                        color: brandPrimary,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
          ),
        ],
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
            Icons.video_library_outlined,
            size: 56,
            color: isDark ? Colors.white24 : Colors.black26,
          ),
          const SizedBox(height: 14),
          Text(
            "No videos found in this category",
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white70 : Colors.black54,
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: () => _fetchVideos(refresh: true),
            style: ElevatedButton.styleFrom(backgroundColor: brandPrimary),
            child: const Text("Refresh", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
