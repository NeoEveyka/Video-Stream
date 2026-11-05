import 'package:flutter/material.dart';
import '../../../models/pornhub_model.dart';
import '../../../services/pornhub_service.dart';
import '../../../utils/back_to_top_helper.dart';
import 'widgets/pornhub_video_card.dart';

/// Screen displaying paginated videos for a specific Pornhub category or tag
class PornhubCategoryVideosScreen extends StatefulWidget {
  final String categoryName;
  final String? categorySlug;
  final String? customUrl;

  const PornhubCategoryVideosScreen({
    super.key,
    required this.categoryName,
    this.categorySlug,
    this.customUrl,
  });

  @override
  State<PornhubCategoryVideosScreen> createState() =>
      _PornhubCategoryVideosScreenState();
}

class _PornhubCategoryVideosScreenState
    extends State<PornhubCategoryVideosScreen> {
  final ScrollController _scrollController = ScrollController();
  List<PornhubVideoItem> _videos = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  int _currentPage = 1;

  static const Color brandPrimary = Color(0xFFFFA31A);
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
      final results = await PornhubService.instance.fetchVideos(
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
      debugPrint("Error fetching Pornhub category videos: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore) return;
    setState(() => _isLoadingMore = true);

    try {
      final nextPage = _currentPage + 1;
      final more = await PornhubService.instance.fetchVideos(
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
      debugPrint("Error loading more Pornhub category videos: $e");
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
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: isDark ? Colors.white : Colors.black87,
              size: 20,
            ),
            onPressed: () => BackToTopHelper.pop(context, controller: _scrollController),
          ),
          title: Text(
            widget.categoryName,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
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
                            "No videos found in ${widget.categoryName}",
                            style: TextStyle(
                              fontSize: 14,
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: () => _fetchVideos(refresh: true),
                            style: ElevatedButton.styleFrom(backgroundColor: brandPrimary),
                            child: const Text("Retry", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      itemCount: _videos.length + (_isLoadingMore ? 1 : 0),
                      itemBuilder: (ctx, idx) {
                        if (idx >= _videos.length) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Center(
                              child: CircularProgressIndicator(
                                color: brandPrimary,
                                strokeWidth: 2,
                              ),
                            ),
                          );
                        }
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: PornhubVideoCard(
                            video: _videos[idx],
                            playlist: _videos,
                            playlistIndex: idx,
                          ),
                        );
                      },
                    ),
            ),
      ),
    );
  }
}
