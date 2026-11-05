import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../models/desi49_model.dart';
import '../../../services/desi49_service.dart';
import '../../../utils/responsive_util.dart';
import '../../../utils/back_to_top_helper.dart';
import 'widgets/desi49_video_card.dart';

/// Screen displaying paginated videos for a specific Desi49 category or tag
/// Virtualized sliver grid with high-speed caching and structured header UI
class Desi49CategoryVideosScreen extends StatefulWidget {
  final String categoryTitle;
  final String? categorySlug;
  final String? tagSlug;
  final String? customUrl;

  const Desi49CategoryVideosScreen({
    super.key,
    required this.categoryTitle,
    this.categorySlug,
    this.tagSlug,
    this.customUrl,
  });

  @override
  State<Desi49CategoryVideosScreen> createState() =>
      _Desi49CategoryVideosScreenState();
}

class _Desi49CategoryVideosScreenState extends State<Desi49CategoryVideosScreen> {
  final ScrollController _scrollController = ScrollController();
  List<Desi49VideoItem> _videos = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _isRefreshing = false;
  int _currentPage = 1;

  static const Color brandPrimary = Color(0xFFE91E63);
  static const Color brandGradientEnd = Color(0xFFFF4081);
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
    if (_scrollController.hasClients &&
        _scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 400 &&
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
      final results = await Desi49Service.instance.fetchVideos(
        page: _currentPage,
        categorySlug: widget.categorySlug,
        tagSlug: widget.tagSlug,
        customUrl: widget.customUrl,
        refresh: refresh,
      );

      if (mounted) {
        setState(() {
          _videos = results;
          _isLoading = false;
          _isRefreshing = false;
        });
      }
    } catch (e) {
      debugPrint("Error fetching category videos: $e");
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
      final more = await Desi49Service.instance.fetchVideos(
        page: nextPage,
        categorySlug: widget.categorySlug,
        tagSlug: widget.tagSlug,
        customUrl: widget.customUrl,
      );

      if (mounted) {
        setState(() {
          if (more.isNotEmpty) {
            _videos.addAll(more);
            _currentPage = nextPage;
          }
          _isLoadingMore = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading more category videos: $e");
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hPadding = ResponsiveUtil.horizontalPadding(context);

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
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [brandPrimary, brandGradientEnd],
                ),
                borderRadius: BorderRadius.circular(6),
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
            Expanded(
              child: Text(
                widget.categoryTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black87,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Tooltip(
              message: "Refresh Category",
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: _isRefreshing
                      ? () {}
                      : () {
                          HapticFeedback.lightImpact();
                          _fetchVideos(refresh: true);
                        },
                  borderRadius: BorderRadius.circular(10),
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
                    child: _isRefreshing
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
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: brandPrimary),
            )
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
                      SliverPadding(
                        padding: EdgeInsets.symmetric(
                          horizontal: hPadding,
                          vertical: 14,
                        ),
                        sliver: _buildSliverGrid(context),
                      ),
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
    );
  }

  Widget _buildSliverGrid(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    int crossAxisCount = 2;
    if (screenWidth > 1100) {
      crossAxisCount = 4;
    } else if (screenWidth > 680) {
      crossAxisCount = 3;
    }
    final double childAspectRatio = screenWidth < 400 ? 0.95 : 1.15;

    return SliverGrid(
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
              Icons.movie_filter_outlined,
              size: 56,
              color: Colors.white24,
            ),
            const SizedBox(height: 16),
            Text(
              "No videos found in this category",
              style: TextStyle(
                color: isDark ? Colors.white70 : Colors.black87,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => _fetchVideos(refresh: true),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text("Retry"),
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
