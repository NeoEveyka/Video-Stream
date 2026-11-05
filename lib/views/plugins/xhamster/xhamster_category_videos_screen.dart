import 'package:flutter/material.dart';
import '../../../models/xhamster_model.dart';
import '../../../services/xhamster_service.dart';
import '../../../utils/back_to_top_helper.dart';
import 'widgets/xhamster_video_card.dart';

/// Screen displaying paginated videos for a specific xHamster category or tag
class XHamsterCategoryVideosScreen extends StatefulWidget {
  final String categoryName;
  final String? categorySlug;
  final String? customUrl;

  const XHamsterCategoryVideosScreen({
    super.key,
    required this.categoryName,
    this.categorySlug,
    this.customUrl,
  });

  @override
  State<XHamsterCategoryVideosScreen> createState() =>
      _XHamsterCategoryVideosScreenState();
}

class _XHamsterCategoryVideosScreenState
    extends State<XHamsterCategoryVideosScreen> {
  final ScrollController _scrollController = ScrollController();
  List<XHamsterVideoItem> _videos = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  int _currentPage = 1;

  static const Color brandPrimary = Color(0xFFFF2D55);
  static const Color bgDark = Color(0xFF121212);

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
            _scrollController.position.maxScrollExtent - 350 &&
        !_isLoading &&
        !_isLoadingMore) {
      _loadMore();
    }
  }

  Future<void> _fetchVideos({bool refresh = false}) async {
    if (refresh) _currentPage = 1;
    setState(() => _isLoading = true);

    try {
      final results = await XHamsterService.instance.fetchVideos(
        page: _currentPage,
        categorySlug: widget.categorySlug,
        customUrl: widget.customUrl,
      );

      if (mounted) {
        setState(() {
          _videos = results;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error fetching xHamster category videos: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore) return;
    setState(() => _isLoadingMore = true);

    try {
      final nextPage = _currentPage + 1;
      final more = await XHamsterService.instance.fetchVideos(
        page: nextPage,
        categorySlug: widget.categorySlug,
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
      debugPrint("Error loading more xHamster category videos: $e");
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveBg = isDark ? bgDark : const Color(0xFFF6F6F6);

    return AutoScrollBackScope(
      controller: _scrollController,
      child: Scaffold(
        backgroundColor: effectiveBg,
        appBar: AppBar(
          backgroundColor: isDark ? const Color(0xFF181818) : Colors.white,
          elevation: 0,
          centerTitle: false,
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: isDark ? Colors.white : Colors.black87,
              size: 20,
            ),
            onPressed: () => BackToTopHelper.pop(context, controller: _scrollController),
          ),
          title: Row(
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
              widget.categoryName,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, size: 20),
            tooltip: "Refresh",
            color: isDark ? Colors.white : Colors.black87,
            onPressed: () => _fetchVideos(refresh: true),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                color: brandPrimary,
                strokeWidth: 2.5,
              ),
            )
          : RefreshIndicator(
              color: brandPrimary,
              onRefresh: () => _fetchVideos(refresh: true),
              child: _videos.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.video_library_outlined, size: 52, color: isDark ? Colors.white24 : Colors.black26),
                          const SizedBox(height: 12),
                          Text(
                            "No videos found in this category",
                            style: TextStyle(
                              color: isDark ? Colors.white60 : Colors.black54,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            onPressed: () => _fetchVideos(refresh: true),
                            icon: const Icon(Icons.refresh_rounded, color: Colors.white, size: 18),
                            label: const Text("Retry", style: TextStyle(color: Colors.white)),
                            style: ElevatedButton.styleFrom(backgroundColor: brandPrimary),
                          ),
                        ],
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.maxWidth;
                        final crossAxisCount = width > 1100 ? 4 : (width > 680 ? 3 : 2);
                        return GridView.builder(
                          controller: _scrollController,
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(12),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            childAspectRatio: 0.85,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                          ),
                          itemCount: _videos.length + (_isLoadingMore ? crossAxisCount : 0),
                          itemBuilder: (ctx, idx) {
                            if (idx >= _videos.length) {
                              return const Center(
                                child: CircularProgressIndicator(
                                  color: brandPrimary,
                                  strokeWidth: 2,
                                ),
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
                      },
                    ),
            ),
      ),
    );
  }
}
