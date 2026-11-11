import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../models/mydesi_model.dart';
import '../../../services/mydesi_service.dart';
import '../../../utils/responsive_util.dart';
import '../../../utils/back_to_top_helper.dart';
import 'widgets/mydesi_video_card.dart';

/// Screen displaying paginated videos for a specific Mydesi category or tag
/// Virtualized sliver grid with high-speed caching and structured header UI
class MydesiCategoryVideosScreen extends StatefulWidget {
  final String categoryTitle;
  final String? categorySlug;
  final String? tagSlug;
  final String? customUrl;

  const MydesiCategoryVideosScreen({
    super.key,
    required this.categoryTitle,
    this.categorySlug,
    this.tagSlug,
    this.customUrl,
  });

  @override
  State<MydesiCategoryVideosScreen> createState() =>
      _MydesiCategoryVideosScreenState();
}

class _MydesiCategoryVideosScreenState extends State<MydesiCategoryVideosScreen> {
  final ScrollController _scrollController = ScrollController();
  List<MydesiVideoItem> _videos = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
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
    } else {
      setState(() => _isLoading = true);
    }

    try {
      final results = await MydesiService.instance.fetchVideos(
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
        });
      }
    } catch (e) {
      debugPrint("Error in MydesiCategoryVideos _fetchVideos: $e");
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore) return;
    setState(() => _isLoadingMore = true);

    try {
      final nextPage = _currentPage + 1;
      final moreResults = await MydesiService.instance.fetchVideos(
        page: nextPage,
        categorySlug: widget.categorySlug,
        tagSlug: widget.tagSlug,
        customUrl: widget.customUrl,
      );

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
      debugPrint("Error in MydesiCategoryVideos _loadMore: $e");
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveBg = isDark ? bgDark : const Color(0xFFF5F5FA);

    return AutoScrollBackScope(
      controller: _scrollController,
      child: Scaffold(
        backgroundColor: effectiveBg,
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
        title: Text(
          widget.categoryTitle,
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black87,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: Column(
        children: [
          // Horizontal Category Chips Bar (quick switch)
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(vertical: 6),
            color: isDark ? const Color(0xFF141420) : Colors.white,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              itemCount: MydesiService.instance.getCategories().length,
              separatorBuilder: (context, index) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final cat = MydesiService.instance.getCategories()[index];
                final isSelected = widget.categorySlug == cat.slug ||
                    (widget.tagSlug != null && cat.slug == widget.tagSlug!.replaceAll('-', ' '));

                return InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                        builder: (_) => MydesiCategoryVideosScreen(
                          categoryTitle: cat.title,
                          categorySlug: cat.slug.isEmpty ? null : cat.slug,
                        ),
                      ),
                    );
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
                    ),
                    child: Center(
                      child: Text(
                        cat.title,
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
          ),

          // Main Video Feed with True Slivers
          Expanded(
            child: _isLoading
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: brandPrimary.withValues(alpha: 0.15),
                              shape: BoxShape.circle,
                            ),
                            child: const Center(
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: brandPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            "Loading ${widget.categoryTitle}...",
                            style: TextStyle(
                              color: isDark ? Colors.white70 : Colors.black87,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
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
                            // Header Status & Counter
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: ResponsiveUtil.horizontalPadding(context),
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        widget.categoryTitle,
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
                                ),
                              ),
                            ),

                            // Main Video Grid
                            SliverPadding(
                              padding: EdgeInsets.symmetric(
                                horizontal: ResponsiveUtil.horizontalPadding(context),
                              ),
                              sliver: SliverGrid(
                                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: MediaQuery.sizeOf(context).width > 1100
                                      ? 4
                                      : (MediaQuery.sizeOf(context).width > 680 ? 3 : 2),
                                  mainAxisSpacing: 12,
                                  crossAxisSpacing: 12,
                                  childAspectRatio: 0.92,
                                ),
                                delegate: SliverChildBuilderDelegate(
                                  (context, index) {
                                    final video = _videos[index];
                                    return MydesiVideoCard(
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
                            ),

                            // Infinite Scroll Bottom Loader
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
        ],
      ),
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
              Icons.video_label_rounded,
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
              "Try another category or search for a keyword.",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isDark ? Colors.white38 : Colors.black45,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: () => _fetchVideos(refresh: true),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text("Reload"),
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
