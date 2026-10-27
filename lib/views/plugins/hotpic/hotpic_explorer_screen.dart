import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../models/hotpic_model.dart';
import '../../../models/link_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../services/hotpic_service.dart';
import '../../../utils/constants.dart';
import '../../../widgets/fast_network_image.dart';
import '../../../widgets/skeleton_loader.dart';
import '../../player/video_player_screen.dart';
import 'hotpic_album_detail_screen.dart';
import 'hotpic_user_videos_screen.dart';

/// Systematic, responsive Explorer & Browser Screen for HotPic.cc
class HotPicExplorerScreen extends StatefulWidget {
  const HotPicExplorerScreen({super.key});

  @override
  State<HotPicExplorerScreen> createState() => _HotPicExplorerScreenState();
}

class _HotPicExplorerScreenState extends State<HotPicExplorerScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<HotPicAlbumItem> _albums = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  int _currentPage = 1;
  String _selectedCategory = 'All Albums';
  String _lastSearchQuery = '';
  bool _isSearchVisible = false;
  bool _isVideoFolderMode = true;

  final List<String> _categories = [
    'All Albums',
    'Trending',
    'Week Trending',
    'Most Viewed',
    'Videos Only',
    'Photos',
    'Cartoons',
    'Desi',
    'Indian',
    'Bhabhi',
  ];

  final List<String> _quickSuggestions = [
    'Desi',
    'Mallu',
    'Bangla',
    'Hot',
    'Cute',
    'Busty',
    'Wife',
    'Actress',
    'Instagram',
  ];

  @override
  void initState() {
    super.initState();
    _fetchAlbums();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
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

  Future<void> _fetchAlbums({bool refresh = false}) async {
    if (refresh) {
      _currentPage = 1;
    }

    setState(() => _isLoading = true);

    try {
      List<HotPicAlbumItem> results;
      if (_lastSearchQuery.isNotEmpty) {
        results = await HotPicService.instance.searchAlbums(
          _lastSearchQuery,
          page: _currentPage,
        );
      } else {
        results = await HotPicService.instance.fetchAlbums(
          page: _currentPage,
          category: _selectedCategory,
        );
      }

      if (mounted) {
        setState(() {
          _albums = results;
          _isLoading = false;
        });

        if (_selectedCategory == 'Videos Only' && _lastSearchQuery.isEmpty && _currentPage == 1) {
          HotPicService.instance.fetchAlbums(page: 2, category: 'Videos Only').then((more) {
            if (mounted && more.isNotEmpty && _selectedCategory == 'Videos Only' && _lastSearchQuery.isEmpty) {
              setState(() {
                final Set<String> ids = _albums.map((a) => a.id).toSet();
                for (final it in more) {
                  if (!ids.contains(it.id)) {
                    _albums.add(it);
                    ids.add(it.id);
                  }
                }
                _currentPage = 2;
              });
            }
          }).catchError((_) {});
        }
      }
    } catch (e) {
      debugPrint("HotPicExplorer fetch error: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore) return;
    setState(() => _isLoadingMore = true);
    _currentPage++;

    try {
      List<HotPicAlbumItem> nextItems;
      if (_lastSearchQuery.isNotEmpty) {
        nextItems = await HotPicService.instance.searchAlbums(
          _lastSearchQuery,
          page: _currentPage,
        );
      } else {
        nextItems = await HotPicService.instance.fetchAlbums(
          page: _currentPage,
          category: _selectedCategory,
        );
      }

      if (mounted) {
        setState(() {
          // Deduplicate by ID
          final existingIds = _albums.map((a) => a.id).toSet();
          for (final it in nextItems) {
            if (!existingIds.contains(it.id)) {
              _albums.add(it);
              existingIds.add(it.id);
            }
          }
          _isLoadingMore = false;
        });
      }
    } catch (e) {
      debugPrint("HotPicExplorer loadMore error: $e");
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _handleSearch(String query) {
    HapticFeedback.lightImpact();
    setState(() {
      _lastSearchQuery = query.trim();
      _currentPage = 1;
    });
    _fetchAlbums();
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {
      _lastSearchQuery = '';
      _currentPage = 1;
    });
    _fetchAlbums();
  }

  void _openAlbum(HotPicAlbumItem album) {
    // ⚡ Light-Speed Instant Playback for Videos Only or Single Video Posts
    if (album.hasVideo && (album.photosCount == 0 || _selectedCategory == 'Videos Only') && album.videoUrl.isNotEmpty) {
      final user = context.read<AuthProvider>().userModel;
      final videoAlbums = _albums.where((a) => a.hasVideo && a.videoUrl.isNotEmpty).toList();
      final playlist = videoAlbums.map((a) => LinkModel(
        id: 'hotpic_${a.id}',
        userId: user.uid,
        userName: a.uploader.isNotEmpty ? a.uploader : 'HotPic',
        title: a.title.isNotEmpty ? a.title : 'HotPic Video',
        originalUrl: a.videoUrl,
        extractedMp4Url: a.videoUrl,
        thumbnailUrl: a.coverUrl,
        category: 'HotPic / ${_selectedCategory.isNotEmpty ? _selectedCategory : "Videos"}',
        createdAt: DateTime.now(),
        isImage: false,
      )).toList();

      final currentIndex = videoAlbums.indexWhere((a) => a.id == album.id);
      final link = currentIndex >= 0 && currentIndex < playlist.length
          ? playlist[currentIndex]
          : LinkModel(
              id: 'hotpic_${album.id}',
              userId: user.uid,
              userName: album.uploader.isNotEmpty ? album.uploader : 'HotPic',
              title: album.title.isNotEmpty ? album.title : 'HotPic Video',
              originalUrl: album.videoUrl,
              extractedMp4Url: album.videoUrl,
              thumbnailUrl: album.coverUrl,
              category: 'HotPic / ${_selectedCategory.isNotEmpty ? _selectedCategory : "Videos"}',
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
      return;
    }

    _openAlbumDetail(album);
  }

  void _openAlbumDetail(HotPicAlbumItem album) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => HotPicAlbumDetailScreen(
          albumUrlOrId: album.url,
          initialTitle: album.title,
          initialCoverUrl: album.coverUrl,
          initialVideoUrl: album.videoUrl,
        ),
      ),
    );
  }

  void _openUserFolder(String username, {String? initialCoverUrl, List<HotPicAlbumItem>? initialVideos}) {
    final clean = username.trim();
    if (clean.isEmpty || clean == 'HotPic' || clean == 'HotPic Creator') return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => HotPicUserVideosScreen(
          username: clean,
          initialCoverUrl: initialCoverUrl,
          initialVideos: initialVideos,
        ),
      ),
    );
  }

  AppBar _buildScreenAppBar() {
    return AppBar(
      backgroundColor: AppColors.surface,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(color: AppColors.glassBorder, height: 1),
      ),
      centerTitle: false,
      titleSpacing: 8,
      automaticallyImplyLeading: false,
      leading: IconButton(
        icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary, size: 22),
        tooltip: "Back",
        onPressed: () {
          if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
        },
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFF1744), Color(0xFFFF5252)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFF1744).withValues(alpha: 0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Icon(Icons.local_fire_department_rounded, color: Colors.white, size: 18),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                "HotPic Explorer",
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  letterSpacing: -0.3,
                ),
              ),
              Row(
                children: [
                  const Icon(Icons.bolt_rounded, color: Color(0xFF10B981), size: 12),
                  const SizedBox(width: 2),
                  const Text(
                    "Live Catalog & Streams",
                    style: TextStyle(
                      color: Color(0xFF10B981),
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      actions: [
        IconButton(
          style: IconButton.styleFrom(
            backgroundColor: _isSearchVisible
                ? const Color(0xFFFF1744).withValues(alpha: 0.2)
                : AppColors.surfaceLight,
            foregroundColor:
                _isSearchVisible ? const Color(0xFFFF5252) : AppColors.textPrimary,
            padding: const EdgeInsets.all(8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(
                color: _isSearchVisible
                    ? const Color(0xFFFF1744).withValues(alpha: 0.5)
                    : AppColors.glassBorder,
              ),
            ),
          ),
          icon: Icon(
            _isSearchVisible ? Icons.search_off_rounded : Icons.search_rounded,
            size: 20,
          ),
          tooltip: _isSearchVisible ? "Close Search" : "Search Albums",
          onPressed: () {
            setState(() => _isSearchVisible = !_isSearchVisible);
          },
        ),
        const SizedBox(width: 6),
        IconButton(
          style: IconButton.styleFrom(
            backgroundColor: AppColors.surfaceLight,
            foregroundColor: AppColors.textPrimary,
            padding: const EdgeInsets.all(8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: AppColors.glassBorder),
            ),
          ),
          icon: const Icon(Icons.refresh_rounded, size: 20),
          tooltip: "Refresh Catalog",
          onPressed: () => _fetchAlbums(refresh: true),
        ),
        const SizedBox(width: 12),
      ],
    );
  }

  Widget _buildCategoryBar() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.4),
        border: Border(
          bottom: BorderSide(color: AppColors.glassBorder, width: 0.8),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: _categories.map((cat) {
            final isSelected = _selectedCategory == cat;
            return _buildCategoryPill(cat, isSelected);
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildCategoryPill(String cat, bool isSelected) {
    final IconData icon = _getCategoryIcon(cat);

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            if (_selectedCategory != cat) {
              HapticFeedback.selectionClick();
              setState(() {
                _selectedCategory = cat;
                _currentPage = 1;
              });
              _fetchAlbums();
            }
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7.5),
            decoration: BoxDecoration(
              gradient: isSelected
                  ? const LinearGradient(
                      colors: [Color(0xFFFF1744), Color(0xFFFF5252)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : null,
              color: isSelected ? null : AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isSelected
                    ? const Color(0xFFFF5252)
                    : AppColors.glassBorder,
                width: isSelected ? 1.2 : 0.8,
              ),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: const Color(0xFFFF1744).withValues(alpha: 0.35),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 14,
                  color: isSelected ? Colors.white : AppColors.textMuted,
                ),
                const SizedBox(width: 5.5),
                Text(
                  cat,
                  style: TextStyle(
                    color: isSelected ? Colors.white : AppColors.textSecondary,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                    fontSize: 12.5,
                    letterSpacing: -0.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  IconData _getCategoryIcon(String cat) {
    switch (cat.toLowerCase()) {
      case 'all albums':
        return Icons.grid_view_rounded;
      case 'trending':
        return Icons.local_fire_department_rounded;
      case 'week trending':
        return Icons.trending_up_rounded;
      case 'most viewed':
        return Icons.visibility_rounded;
      case 'videos only':
        return Icons.play_circle_fill_rounded;
      case 'photos':
        return Icons.photo_library_rounded;
      case 'cartoons':
        return Icons.animation_rounded;
      case 'desi':
        return Icons.explore_rounded;
      case 'indian':
        return Icons.favorite_rounded;
      case 'bhabhi':
        return Icons.person_rounded;
      default:
        return Icons.label_rounded;
    }
  }

  Widget _buildSummaryBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_getCategoryIcon(_selectedCategory), size: 14, color: const Color(0xFFFF5252)),
              const SizedBox(width: 6),
              Text(
                _selectedCategory,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.surfaceLight,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.glassBorder, width: 0.6),
                ),
                child: Text(
                  "${_albums.length} items",
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (_selectedCategory == 'Videos Only')
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.glassBorder, width: 0.8),
              ),
              padding: const EdgeInsets.all(2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () => setState(() => _isVideoFolderMode = true),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: _isVideoFolderMode ? const Color(0xFFFF2D55) : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.folder_shared_rounded, size: 11, color: _isVideoFolderMode ? Colors.white : Colors.white60),
                          const SizedBox(width: 4),
                          Text(
                            "User Folders",
                            style: TextStyle(
                              color: _isVideoFolderMode ? Colors.white : Colors.white70,
                              fontSize: 10.5,
                              fontWeight: _isVideoFolderMode ? FontWeight.bold : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => setState(() => _isVideoFolderMode = false),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: !_isVideoFolderMode ? const Color(0xFFFF2D55) : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.play_circle_fill_rounded, size: 11, color: !_isVideoFolderMode ? Colors.white : Colors.white60),
                          const SizedBox(width: 4),
                          Text(
                            "All Feed",
                            style: TextStyle(
                              color: !_isVideoFolderMode ? Colors.white : Colors.white70,
                              fontSize: 10.5,
                              fontWeight: !_isVideoFolderMode ? FontWeight.bold : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            )
          else if (_currentPage > 1)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFFF1744).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFF1744).withValues(alpha: 0.3), width: 0.6),
              ),
              child: Text(
                "Page $_currentPage",
                style: const TextStyle(
                  color: Color(0xFFFF5252),
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSearchSummaryBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Icon(Icons.search_rounded, size: 14, color: Color(0xFFFF1744)),
              const SizedBox(width: 6),
              Text(
                "Results for '$_lastSearchQuery' (${_albums.length})",
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          TextButton.icon(
            onPressed: _clearSearch,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(Icons.close_rounded, size: 13, color: Color(0xFFFF5252)),
            label: const Text(
              "Clear",
              style: TextStyle(color: Color(0xFFFF5252), fontSize: 11.5, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: _buildScreenAppBar(),
      body: SafeArea(
        child: RefreshIndicator(
          color: const Color(0xFFFF1744),
          backgroundColor: AppColors.surface,
          onRefresh: () => _fetchAlbums(refresh: true),
          child: CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            slivers: [
              // ── 1. Search Field (Expandable) ────────────────────────────
              if (_isSearchVisible)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextField(
                          controller: _searchController,
                          textInputAction: TextInputAction.search,
                          onSubmitted: _handleSearch,
                          style: const TextStyle(color: Colors.white, fontSize: 14),
                          decoration: InputDecoration(
                            hintText: "Search albums, models, topics (e.g. Desi, Bangla)...",
                            hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 13),
                            filled: true,
                            fillColor: AppColors.surface,
                            prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFFFF1744)),
                            suffixIcon: _searchController.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear_rounded, color: Colors.white70),
                                    onPressed: _clearSearch,
                                  )
                                : null,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(color: AppColors.glassBorder),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(color: AppColors.glassBorder),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(color: Color(0xFFFF1744), width: 1.4),
                            ),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          child: Row(
                            children: _quickSuggestions.map((tag) {
                              return Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ActionChip(
                                  label: Text("#$tag"),
                                  labelStyle: const TextStyle(fontSize: 11, color: Colors.white70),
                                  backgroundColor: AppColors.surfaceLight,
                                  side: BorderSide(color: AppColors.glassBorder),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                  onPressed: () {
                                    _searchController.text = tag;
                                    _handleSearch(tag);
                                  },
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // ── 2. Systematic Category Filter Bar ──────────────────────
              if (_lastSearchQuery.isEmpty)
                SliverToBoxAdapter(
                  child: _buildCategoryBar(),
                ),

              // ── 3. Content Summary / Active Status Bar ──────────────────
              SliverToBoxAdapter(
                child: _lastSearchQuery.isNotEmpty
                    ? _buildSearchSummaryBar()
                    : _buildSummaryBar(),
              ),

              // ── 4. Responsive Album Grid ────────────────────────────────
              if (_isLoading && _albums.isEmpty)
                _buildSkeletonGrid()
              else if (_albums.isEmpty)
                SliverFillRemaining(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.photo_library_outlined,
                          size: 52,
                          color: Colors.white38,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          "No albums found",
                          style: TextStyle(color: Colors.white70, fontSize: 16),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          "Try switching category or search for something else.",
                          style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: () => _fetchAlbums(refresh: true),
                          child: const Text("Refresh"),
                        ),
                      ],
                    ),
                  ),
                )
              else if (_selectedCategory == 'Videos Only' && _isVideoFolderMode)
                _buildUserFolderGrid(HotPicService.instance.groupVideosIntoUserFolders(_albums))
              else
                _buildAlbumGrid(),

              // Loading more footer
              if (_isLoadingMore)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFFFF1744),
                        strokeWidth: 2.5,
                      ),
                    ),
                  ),
                ),

              const SliverToBoxAdapter(child: SizedBox(height: 36)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAlbumGrid() {
    final screenWidth = MediaQuery.of(context).size.width;
    int crossAxisCount = 2;
    if (screenWidth >= 1200) {
      crossAxisCount = 6;
    } else if (screenWidth >= 900) {
      crossAxisCount = 4;
    } else if (screenWidth >= 600) {
      crossAxisCount = 3;
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          crossAxisSpacing: 10,
          mainAxisSpacing: 12,
          childAspectRatio: 0.70, // Fixed 3:4 portrait poster ratio
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final album = _albums[index];
            return RepaintBoundary(
              child: _buildAlbumCard(album),
            );
          },
          childCount: _albums.length,
          addAutomaticKeepAlives: false,
          addRepaintBoundaries: true,
        ),
      ),
    );
  }

  Widget _buildUserFolderGrid(List<HotPicUserFolder> folders) {
    if (folders.isEmpty) {
      return SliverFillRemaining(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.folder_open_rounded,
                size: 52,
                color: Colors.white38,
              ),
              const SizedBox(height: 12),
              const Text(
                "No creator folders found",
                style: TextStyle(color: Colors.white70, fontSize: 16),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => _fetchAlbums(refresh: true),
                child: const Text("Refresh"),
              ),
            ],
          ),
        ),
      );
    }

    final screenWidth = MediaQuery.of(context).size.width;
    int crossAxisCount = 2;
    if (screenWidth >= 1200) {
      crossAxisCount = 5;
    } else if (screenWidth >= 900) {
      crossAxisCount = 4;
    } else if (screenWidth >= 600) {
      crossAxisCount = 3;
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          crossAxisSpacing: 12,
          mainAxisSpacing: 14,
          childAspectRatio: 0.78,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final folder = folders[index];
            return RepaintBoundary(
              child: _buildUserFolderCard(folder),
            );
          },
          childCount: folders.length,
          addAutomaticKeepAlives: false,
          addRepaintBoundaries: true,
        ),
      ),
    );
  }

  Widget _buildUserFolderCard(HotPicUserFolder folder) {
    return GestureDetector(
      onTap: () => _openUserFolder(
        folder.username,
        initialCoverUrl: folder.coverUrl,
        initialVideos: folder.videos,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: const Color(0xFFFF2D55).withValues(alpha: 0.28),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.4),
              blurRadius: 12,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Background Cover Image with subtle blur/dim
            FastNetworkImage(
              imageUrl: folder.coverUrl,
              fit: BoxFit.cover,
              memCacheWidth: 480,
            ),

            // Sleek Gradient Scrim
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.black.withValues(alpha: 0.92),
                    Colors.black.withValues(alpha: 0.55),
                    Colors.black.withValues(alpha: 0.25),
                  ],
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  stops: const [0.0, 0.55, 1.0],
                ),
              ),
            ),

            // Top Badges: Folder indicator & video count badge
            Positioned(
              top: 8,
              left: 8,
              right: 8,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF2D55).withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFFF2D55).withValues(alpha: 0.4),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.folder_shared_rounded, size: 12, color: Colors.white),
                        SizedBox(width: 3.5),
                        Text(
                          "CREATOR",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white24, width: 0.8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.play_circle_fill_rounded, size: 11, color: Color(0xFFFF5C7A)),
                        const SizedBox(width: 3),
                        Text(
                          "${folder.videoCount}",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Center Creator Avatar Circle
            Center(
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFF2D55), Color(0xFFFF7A00)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFFF2D55).withValues(alpha: 0.4),
                      blurRadius: 10,
                    ),
                  ],
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: Center(
                  child: Text(
                    folder.username.isNotEmpty ? folder.username[0].toUpperCase() : 'U',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ),

            // Bottom Folder Info
            Positioned(
              bottom: 10,
              left: 10,
              right: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    folder.username,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      shadows: [
                        Shadow(color: Colors.black, blurRadius: 4),
                      ],
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    "${folder.videoCount} Videos Collection",
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.75),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white24, width: 0.6),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          "Open Folder",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(width: 3),
                        Icon(Icons.arrow_forward_ios_rounded, size: 9, color: Colors.white70),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlbumCard(HotPicAlbumItem album) {
    return GestureDetector(
      onTap: () => _openAlbum(album),
      onLongPress: () => _openAlbumDetail(album),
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
              imageUrl: album.coverUrl,
              videoUrl: album.hasVideo ? album.videoUrl : null,
              fit: BoxFit.cover,
              memCacheWidth: 480,
            ),

            // Gradient scrim from bottom to top
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.black.withValues(alpha: 0.9),
                    Colors.black.withValues(alpha: 0.4),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.5),
                  ],
                  stops: const [0.0, 0.45, 0.75, 1.0],
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                ),
              ),
            ),

            // Top Badges Row (Likes / Structured Media Counter)
            Positioned(
              top: 8,
              left: 8,
              right: 8,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Left Badge: Likes (if available)
                  if (album.likes != '0' && album.likes.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.12),
                          width: 0.6,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.favorite_rounded, size: 9.5, color: Color(0xFFFF2D55)),
                          const SizedBox(width: 3),
                          Text(
                            album.likes,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    const SizedBox.shrink(),

                  // Right Badge: Structured Image & Video Counter
                  _buildMediaCountBadge(album),
                ],
              ),
            ),

            // Center Play Icon if has video
            if (album.hasVideo)
              Center(
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.black.withValues(alpha: 0.4),
                    border: Border.all(color: Colors.white38),
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ),
              ),

            // Bottom Content Information
            Positioned(
              bottom: 8,
              left: 8,
              right: 8,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    album.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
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
                      if (album.uploader.isNotEmpty)
                        Flexible(
                          child: GestureDetector(
                            onTap: () => _openUserFolder(
                              album.uploader,
                              initialCoverUrl: album.coverUrl,
                              initialVideos: [album],
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  width: 0.6,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.person_rounded, size: 9, color: Color(0xFFFF5C7A)),
                                  const SizedBox(width: 3),
                                  Flexible(
                                    child: Text(
                                      album.uploader,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                      else
                        const SizedBox.shrink(),
                      if (album.views != '0')
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.visibility_rounded, size: 10, color: Colors.white54),
                            const SizedBox(width: 2),
                            Text(
                              album.views,
                              style: const TextStyle(color: Colors.white54, fontSize: 10),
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

  /// Builds a compact, structured badge indicating Image and Video counts
  Widget _buildMediaCountBadge(HotPicAlbumItem album) {
    final hasVid = album.hasVideo || album.videosCount > 0;
    final int vidCount = album.videosCount > 0 ? album.videosCount : (hasVid ? 1 : 0);
    final int photoCount = album.photosCount;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.18),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Photos indication
          if (photoCount > 0 || !hasVid) ...[
            const Icon(
              Icons.photo_library_outlined,
              size: 11,
              color: Colors.white70,
            ),
            const SizedBox(width: 3),
            Text(
              photoCount > 0 ? "$photoCount" : "1",
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          ],

          // Subtle divider between Photos and Videos
          if ((photoCount > 0 || !hasVid) && hasVid) ...[
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 5),
              width: 1,
              height: 9,
              color: Colors.white30,
            ),
          ],

          // Videos indication
          if (hasVid) ...[
            const Icon(
              Icons.play_arrow_rounded,
              size: 13,
              color: Color(0xFFFF2D55),
            ),
            const SizedBox(width: 1.5),
            Text(
              vidCount > 0 ? "$vidCount" : "VID",
              style: const TextStyle(
                color: Color(0xFFFF5C7A),
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSkeletonGrid() {
    final screenWidth = MediaQuery.of(context).size.width;
    int crossAxisCount = 2;
    if (screenWidth >= 1200) {
      crossAxisCount = 6;
    } else if (screenWidth >= 900) {
      crossAxisCount = 4;
    } else if (screenWidth >= 600) {
      crossAxisCount = 3;
    }

    return SliverPadding(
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
    );
  }
}
