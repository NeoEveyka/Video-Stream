import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/hotpic_model.dart';
import '../../../models/link_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../services/hotpic_service.dart';
import '../../../utils/constants.dart';
import '../../../utils/back_to_top_helper.dart';
import '../../../widgets/fast_network_image.dart';
import '../../../widgets/in_app_notification.dart';
import '../../../widgets/skeleton_loader.dart';
import '../../player/video_player_screen.dart';

/// Screen displaying all videos from a specific HotPic Creator / User Folder
class HotPicUserVideosScreen extends StatefulWidget {
  final String username;
  final String? initialCoverUrl;
  final List<HotPicAlbumItem>? initialVideos;

  const HotPicUserVideosScreen({
    super.key,
    required this.username,
    this.initialCoverUrl,
    this.initialVideos,
  });

  @override
  State<HotPicUserVideosScreen> createState() => _HotPicUserVideosScreenState();
}

class _HotPicUserVideosScreenState extends State<HotPicUserVideosScreen> {
  final List<HotPicAlbumItem> _videos = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  int _currentPage = 1;
  String? _errorMessage;
  String _filterQuery = '';
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    if (widget.initialVideos != null && widget.initialVideos!.isNotEmpty) {
      _videos.addAll(widget.initialVideos!);
      _isLoading = false;
    }
    _fetchUserVideos();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 400 &&
        !_isLoading &&
        !_isLoadingMore &&
        _hasMore &&
        _filterQuery.isEmpty) {
      _loadMoreVideos();
    }
  }

  Future<void> _fetchUserVideos({bool refresh = false}) async {
    if (refresh) {
      _currentPage = 1;
      _hasMore = true;
    }
    try {
      final fetched = await HotPicService.instance.fetchUserVideos(
        widget.username,
        page: _currentPage,
      );
      if (mounted) {
        setState(() {
          if (refresh) {
            _videos.clear();
          }
          final Set<String> existingIds = _videos.map((v) => v.id).toSet();
          for (final item in fetched) {
            if (!existingIds.contains(item.id)) {
              _videos.add(item);
              existingIds.add(item.id);
            }
          }
          if (fetched.length < 20) {
            _hasMore = false;
          }
          _isLoading = false;
          _errorMessage = null;
        });

        // Eagerly pre-load page 2 if page 1 gave 20 items so the user gets 40+ videos immediately
        if (_hasMore && _currentPage == 1 && _videos.length <= 20) {
          _loadMoreVideos();
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          if (_videos.isEmpty) {
            _errorMessage = "Failed to load creator videos: $e";
          }
        });
      }
    }
  }

  Future<void> _loadMoreVideos() async {
    if (_isLoadingMore || !_hasMore) return;
    setState(() => _isLoadingMore = true);
    final nextPage = _currentPage + 1;

    try {
      final fetched = await HotPicService.instance.fetchUserVideos(
        widget.username,
        page: nextPage,
      );

      if (mounted) {
        setState(() {
          _currentPage = nextPage;
          if (fetched.isEmpty) {
            _hasMore = false;
          } else {
            final Set<String> existingIds = _videos.map((v) => v.id).toSet();
            int newCount = 0;
            for (final item in fetched) {
              if (!existingIds.contains(item.id)) {
                _videos.add(item);
                existingIds.add(item.id);
                newCount++;
              }
            }
            if (fetched.length < 20 || newCount == 0) {
              _hasMore = false;
            }
          }
          _isLoadingMore = false;
        });
      }
    } catch (e) {
      debugPrint("HotPicUserVideos loadMore error: $e");
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  List<HotPicAlbumItem> get _filteredVideos {
    if (_filterQuery.isEmpty) return _videos;
    final q = _filterQuery.toLowerCase();
    return _videos.where((v) => v.title.toLowerCase().contains(q)).toList();
  }

  void _playVideo(HotPicAlbumItem video) {
    final user = context.read<AuthProvider>().userModel;
    final list = _filteredVideos;
    final playlist = list.map((v) {
      final sUrl = v.videoUrl.isNotEmpty ? v.videoUrl : v.url;
      return LinkModel(
        id: 'hotpic_user_${widget.username}_${v.id}',
        userId: user.uid,
        userName: widget.username,
        title: v.title.isNotEmpty ? v.title : 'HotPic Video',
        originalUrl: sUrl,
        extractedMp4Url: sUrl,
        thumbnailUrl: v.coverUrl,
        category: 'HotPic / ${widget.username}',
        createdAt: DateTime.now(),
        isImage: false,
      );
    }).toList();

    final currentIndex = list.indexWhere((v) => v.id == video.id);
    final link = currentIndex >= 0 && currentIndex < playlist.length
        ? playlist[currentIndex]
        : LinkModel(
            id: 'hotpic_user_${widget.username}_${video.id}',
            userId: user.uid,
            userName: widget.username,
            title: video.title.isNotEmpty ? video.title : 'HotPic Video',
            originalUrl: video.videoUrl.isNotEmpty ? video.videoUrl : video.url,
            extractedMp4Url: video.videoUrl.isNotEmpty ? video.videoUrl : video.url,
            thumbnailUrl: video.coverUrl,
            category: 'HotPic / ${widget.username}',
            createdAt: DateTime.now(),
            isImage: false,
          );

    Navigator.push(
      context,
      VideoPlayerScreen.route(
        link: link,
        playlist: playlist.isNotEmpty ? playlist : null,
        playlistIndex: currentIndex >= 0 ? currentIndex : 0,
        isTempPlayback: true,
      ),
    );
  }

  void _playAll() {
    final list = _filteredVideos;
    if (list.isEmpty) {
      InAppNotification.show(
        context,
        title: "No Videos",
        message: "No playable videos found in this folder.",
        type: NotificationType.info,
      );
      return;
    }
    _playVideo(list.first);
  }

  @override
  Widget build(BuildContext context) {
    final list = _filteredVideos;
    final screenWidth = MediaQuery.of(context).size.width;
    int crossAxisCount = 2;
    if (screenWidth >= 1200) {
      crossAxisCount = 5;
    } else if (screenWidth >= 800) {
      crossAxisCount = 4;
    } else if (screenWidth >= 600) {
      crossAxisCount = 3;
    }

    return AutoScrollBackScope(
      controller: _scrollController,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary, size: 22),
            onPressed: () => BackToTopHelper.pop(context, controller: _scrollController),
          ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.folder_shared_rounded, color: Color(0xFFFF2D55), size: 16),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    widget.username,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              "${_videos.length} videos${_hasMore ? '+' : ''} in this creator folder",
              style: TextStyle(color: AppColors.textMuted, fontSize: 11),
            ),
          ],
        ),
        actions: [
          if (_videos.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.play_circle_fill_rounded, color: Color(0xFFFF2D55), size: 26),
              tooltip: "Play All",
              onPressed: _playAll,
            ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white70, size: 22),
            tooltip: "Refresh",
            onPressed: () {
              setState(() => _isLoading = true);
              _fetchUserVideos(refresh: true);
            },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: AppColors.glassBorder, height: 1),
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: const Color(0xFFFF2D55),
          backgroundColor: AppColors.surface,
          onRefresh: () => _fetchUserVideos(refresh: true),
          child: CustomScrollView(
            controller: _scrollController,
            cacheExtent: 1000.0,
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            slivers: [
              // ── 1. Creator Hero Banner ──────────────────────────────────
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          const Color(0xFFFF2D55).withValues(alpha: 0.15),
                          AppColors.surface,
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0xFFFF2D55).withValues(alpha: 0.3),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        // Avatar Circle
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              colors: [Color(0xFFFF2D55), Color(0xFFFF8E53)],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFFF2D55).withValues(alpha: 0.35),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Center(
                            child: Text(
                              widget.username.isNotEmpty
                                  ? widget.username.substring(0, 1).toUpperCase()
                                  : 'U',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),

                        // Username & Details
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.username,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFF2D55).withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      "${_videos.length} Videos${_hasMore ? ' +' : ''}",
                                      style: const TextStyle(
                                        color: Color(0xFFFF5252),
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    "HotPic Creator",
                                    style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        // Play All Button
                        ElevatedButton.icon(
                          onPressed: _playAll,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFFF2D55),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(Icons.play_arrow_rounded, size: 18),
                          label: const Text("Play All", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // ── 2. Filter Search Bar ────────────────────────────────────
              if (_videos.length > 4)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (val) => setState(() => _filterQuery = val.trim()),
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: "Search in ${widget.username}'s videos...",
                        hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
                        prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFFFF2D55)),
                        suffixIcon: _filterQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded, size: 16, color: Colors.white54),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _filterQuery = '');
                                },
                              )
                            : null,
                        filled: true,
                        fillColor: AppColors.surface,
                        contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: AppColors.glassBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: AppColors.glassBorder),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFFFF2D55), width: 1.2),
                        ),
                      ),
                    ),
                  ),
                ),

              // ── 3. Content Grid or Loading / Empty States ───────────────
              if (_isLoading && _videos.isEmpty)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 12,
                      childAspectRatio: 0.70,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => Container(
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const ShimmerBox(width: double.infinity, height: double.infinity),
                      ),
                      childCount: crossAxisCount * 3,
                    ),
                  ),
                )
              else if (_errorMessage != null && _videos.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.error_outline_rounded, size: 48, color: Colors.redAccent),
                          const SizedBox(height: 12),
                          Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: () {
                              setState(() => _isLoading = true);
                              _fetchUserVideos();
                            },
                            child: const Text("Retry"),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else if (list.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.video_library_outlined, size: 48, color: Colors.white30),
                        const SizedBox(height: 10),
                        Text(
                          _filterQuery.isNotEmpty ? "No matching videos found" : "No videos in this folder",
                          style: const TextStyle(color: Colors.white70, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 12,
                      childAspectRatio: 0.70,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final video = list[index];
                        return RepaintBoundary(
                          child: _buildVideoCard(video),
                        );
                      },
                      childCount: list.length,
                      addAutomaticKeepAlives: false,
                      addRepaintBoundaries: true,
                    ),
                  ),
                ),

              // Loading more footer
              if (_isLoadingMore)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              color: Color(0xFFFF2D55),
                              strokeWidth: 2.2,
                            ),
                          ),
                          SizedBox(width: 10),
                          Text(
                            "Loading more creator videos...",
                            style: TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else if (!_hasMore && _videos.length > 20)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        "All ${_videos.length} creator videos loaded 🎬",
                        style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                      ),
                    ),
                  ),
                ),

              const SliverToBoxAdapter(child: SizedBox(height: 36)),
            ],
          ),
        ),
      ),
    ),
  );
  }

  Widget _buildVideoCard(HotPicAlbumItem video) {
    return GestureDetector(
      onTap: () => _playVideo(video),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.glassBorder),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Cover Image
            FastNetworkImage(
              imageUrl: video.coverUrl,
              videoUrl: video.videoUrl.isNotEmpty ? video.videoUrl : null,
              fit: BoxFit.cover,
              memCacheWidth: 360,
            ),

            // Gradient scrim
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.black.withValues(alpha: 0.9),
                    Colors.black.withValues(alpha: 0.35),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.45),
                  ],
                  stops: const [0.0, 0.45, 0.75, 1.0],
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                ),
              ),
            ),

            // Center Play Icon Indicator
            Center(
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black.withValues(alpha: 0.55),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.3), width: 1.2),
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 26,
                ),
              ),
            ),

            // Bottom info
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    video.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      height: 1.25,
                      shadows: [
                        Shadow(color: Colors.black, blurRadius: 4),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF2D55).withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: const Color(0xFFFF2D55).withValues(alpha: 0.5), width: 0.5),
                        ),
                        child: const Text(
                          "⚡ Instant Play",
                          style: TextStyle(
                            color: Color(0xFFFF5C7A),
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (video.views != '0')
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.visibility_rounded, size: 10, color: Colors.white54),
                            const SizedBox(width: 2),
                            Text(
                              video.views,
                              style: const TextStyle(color: Colors.white54, fontSize: 9.5),
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
