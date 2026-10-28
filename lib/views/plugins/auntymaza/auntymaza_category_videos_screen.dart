import 'dart:async';
import 'package:flutter/material.dart';
import '../../../models/auntymaza_model.dart';
import '../../../services/auntymaza_service.dart';
import '../../../utils/responsive_util.dart';
import 'widgets/auntymaza_video_card.dart';

/// Screen displaying paginated videos for a specific AuntyMaza category or tag
class AuntyMazaCategoryVideosScreen extends StatefulWidget {
  final String categoryTitle;
  final String? categorySlug;
  final String? tagSlug;
  final String? customUrl;

  const AuntyMazaCategoryVideosScreen({
    super.key,
    required this.categoryTitle,
    this.categorySlug,
    this.tagSlug,
    this.customUrl,
  });

  @override
  State<AuntyMazaCategoryVideosScreen> createState() =>
      _AuntyMazaCategoryVideosScreenState();
}

class _AuntyMazaCategoryVideosScreenState
    extends State<AuntyMazaCategoryVideosScreen> {
  final ScrollController _scrollController = ScrollController();
  List<AuntyMazaVideoItem> _videos = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  int _currentPage = 1;

  static const Color brandPrimary = Color(0xFFFF3565);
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
      final results = await AuntyMazaService.instance.fetchVideos(
        page: _currentPage,
        categorySlug: widget.categorySlug,
        tagSlug: widget.tagSlug,
        customUrl: widget.customUrl,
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
    if (_isLoadingMore) return;
    setState(() => _isLoadingMore = true);

    try {
      final nextPage = _currentPage + 1;
      final more = await AuntyMazaService.instance.fetchVideos(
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

    return Scaffold(
      backgroundColor: isDark ? bgDark : const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF13131F) : Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: isDark ? Colors.white : Colors.black87,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.categoryTitle,
              style: TextStyle(
                color: isDark ? Colors.white : Colors.black87,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Text(
              "AuntyMaza • 18+ Adult Streams",
              style: TextStyle(
                color: brandPrimary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: "Refresh",
            onPressed: () => _fetchVideos(refresh: true),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: brandPrimary),
                  SizedBox(height: 16),
                  Text("Loading videos...",
                      style: TextStyle(fontSize: 13.5, color: Colors.white70)),
                ],
              ),
            )
          : _videos.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.videocam_off_rounded,
                          size: 54,
                          color: isDark ? Colors.white24 : Colors.black26,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          "No videos found in '${widget.categoryTitle}'",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white70 : Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton.icon(
                          onPressed: () => _fetchVideos(refresh: true),
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text("Try Again"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: brandPrimary,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  color: brandPrimary,
                  onRefresh: () => _fetchVideos(refresh: true),
                  child: CustomScrollView(
                    controller: _scrollController,
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.all(12),
                        sliver: SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount:
                                ResponsiveUtil.getFeedGridColumns(context),
                            childAspectRatio: 0.78,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final video = _videos[index];
                              return AuntyMazaVideoCard(
                                video: video,
                                playlist: _videos,
                                playlistIndex: index,
                              );
                            },
                            childCount: _videos.length,
                          ),
                        ),
                      ),
                      if (_isLoadingMore)
                        const SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Center(
                              child: SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: brandPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      const SliverToBoxAdapter(child: SizedBox(height: 30)),
                    ],
                  ),
                ),
    );
  }
}
