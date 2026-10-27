import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../models/hotpic_model.dart';
import '../../../models/link_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/hotpic_service.dart';
import '../../../utils/constants.dart';
import '../../../widgets/animated_pressable.dart';
import '../../../widgets/fast_network_image.dart';
import '../../../widgets/glass_widgets.dart';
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

  PreferredSizeWidget _buildScreenAppBar(bool isDark) {
    return PreferredSize(
      preferredSize: const Size.fromHeight(62),
      child: ClipRRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.surface.withValues(alpha: 0.78)
                  : Colors.white.withValues(alpha: 0.85),
              border: Border(
                bottom: BorderSide(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : AppColors.glassBorder.withValues(alpha: 0.6),
                  width: 1,
                ),
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  children: [
                    // Back button in frosted glass circle
                    AnimatedPressable(
                      scaleFactor: 0.92,
                      onTap: () {
                        if (Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                      },
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.black.withValues(alpha: 0.04),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.12)
                                : AppColors.glassBorder,
                            width: 1,
                          ),
                        ),
                        child: Icon(
                          Icons.arrow_back_rounded,
                          color: AppColors.textPrimary,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),

                    // HotPic Fire Brand Badge with Radiant Glow & Omnidirectional Side Shadow
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFF1744), Color(0xFFFF5252)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.35),
                          width: 1.2,
                        ),
                        boxShadow: [
                          // 1. Omnidirectional Radiant Side Glow (Visible around all sides)
                          BoxShadow(
                            color: const Color(0xFFFF1744).withValues(alpha: 0.55),
                            blurRadius: 14,
                            spreadRadius: 1.5,
                          ),
                          // 2. Wide Soft Ambient Aura
                          BoxShadow(
                            color: const Color(0xFFFF5252).withValues(alpha: 0.32),
                            blurRadius: 22,
                            spreadRadius: 0.5,
                          ),
                          // 3. Crisp Grounding Shadow
                          BoxShadow(
                            color: isDark
                                ? Colors.black.withValues(alpha: 0.40)
                                : const Color(0xFFFF1744).withValues(alpha: 0.22),
                            blurRadius: 8,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.local_fire_department_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),

                    // Title & Live Status
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            "HotPic Explorer",
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w800,
                              fontSize: 17,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 1.5),
                          Row(
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: const Color(0xFF10B981),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF10B981).withValues(alpha: 0.6),
                                      blurRadius: 4,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 5),
                              const Text(
                                "Live Catalog & Streams",
                                style: TextStyle(
                                  color: Color(0xFF10B981),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Search Button in frosted glass container
                    AnimatedPressable(
                      scaleFactor: 0.92,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _isSearchVisible = !_isSearchVisible);
                      },
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: _isSearchVisible
                              ? const Color(0xFFFF1744).withValues(alpha: 0.16)
                              : (isDark
                                  ? Colors.white.withValues(alpha: 0.06)
                                  : Colors.black.withValues(alpha: 0.04)),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: _isSearchVisible
                                ? const Color(0xFFFF1744).withValues(alpha: 0.5)
                                : (isDark
                                    ? Colors.white.withValues(alpha: 0.12)
                                    : AppColors.glassBorder),
                            width: 1,
                          ),
                        ),
                        child: Icon(
                          _isSearchVisible ? Icons.search_off_rounded : Icons.search_rounded,
                          size: 19,
                          color: _isSearchVisible
                              ? const Color(0xFFFF1744)
                              : AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Refresh Button in frosted glass container
                    AnimatedPressable(
                      scaleFactor: 0.92,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        _fetchAlbums(refresh: true);
                      },
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.black.withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.12)
                                : AppColors.glassBorder,
                            width: 1,
                          ),
                        ),
                        child: Icon(
                          Icons.refresh_rounded,
                          size: 19,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryBar(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.surface.withValues(alpha: 0.50)
            : Colors.white.withValues(alpha: 0.70),
        border: Border(
          bottom: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : AppColors.glassBorder.withValues(alpha: 0.5),
            width: 0.8,
          ),
        ),
      ),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: _categories.map((cat) {
            final isSelected = _selectedCategory == cat;
            return _buildCategoryPill(cat, isSelected, isDark);
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildCategoryPill(String cat, bool isSelected, bool isDark) {
    final IconData icon = _getCategoryIcon(cat);

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: AnimatedPressable(
        scaleFactor: 0.94,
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
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            gradient: isSelected
                ? const LinearGradient(
                    colors: [Color(0xFFFF1744), Color(0xFFFF5252)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            color: isSelected
                ? null
                : (isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.white.withValues(alpha: 0.75)),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFFFF5252)
                  : (isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : AppColors.glassBorder),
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
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.03),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: isSelected
                    ? Colors.white
                    : (isDark ? Colors.white70 : AppColors.textSecondary),
              ),
              const SizedBox(width: 5.5),
              Text(
                cat,
                style: TextStyle(
                  color: isSelected
                      ? Colors.white
                      : (isDark ? Colors.white : AppColors.textPrimary),
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                  fontSize: 12,
                  letterSpacing: -0.2,
                ),
              ),
            ],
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

  Widget _buildSummaryBar(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(4.5),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF1744).withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _getCategoryIcon(_selectedCategory),
                  size: 13,
                  color: const Color(0xFFFF1744),
                ),
              ),
              const SizedBox(width: 7),
              Text(
                _selectedCategory,
                style: TextStyle(
                  color: isDark ? Colors.white : AppColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(width: 8),

              // Item Count Glass Pill
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.12)
                        : AppColors.glassBorder,
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 5,
                      height: 5,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFFFF1744),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      "${_albums.length} items",
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          if (_selectedCategory == 'Videos Only')
            // Frosted Glass Segmented Control
            Container(
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : AppColors.glassBorder,
                  width: 0.8,
                ),
              ),
              padding: const EdgeInsets.all(2.5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _isVideoFolderMode = true);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                      decoration: BoxDecoration(
                        color: _isVideoFolderMode
                            ? const Color(0xFFFF1744)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                        boxShadow: _isVideoFolderMode
                            ? [
                                BoxShadow(
                                  color: const Color(0xFFFF1744).withValues(alpha: 0.35),
                                  blurRadius: 6,
                                ),
                              ]
                            : null,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.folder_shared_rounded,
                            size: 11,
                            color: _isVideoFolderMode ? Colors.white : AppColors.textMuted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            "User Folders",
                            style: TextStyle(
                              color: _isVideoFolderMode ? Colors.white : AppColors.textSecondary,
                              fontSize: 10.5,
                              fontWeight: _isVideoFolderMode ? FontWeight.bold : FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _isVideoFolderMode = false);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                      decoration: BoxDecoration(
                        color: !_isVideoFolderMode
                            ? const Color(0xFFFF1744)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                        boxShadow: !_isVideoFolderMode
                            ? [
                                BoxShadow(
                                  color: const Color(0xFFFF1744).withValues(alpha: 0.35),
                                  blurRadius: 6,
                                ),
                              ]
                            : null,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.play_circle_fill_rounded,
                            size: 11,
                            color: !_isVideoFolderMode ? Colors.white : AppColors.textMuted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            "All Feed",
                            style: TextStyle(
                              color: !_isVideoFolderMode ? Colors.white : AppColors.textSecondary,
                              fontSize: 10.5,
                              fontWeight: !_isVideoFolderMode ? FontWeight.bold : FontWeight.w600,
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
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFFF1744).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFFFF1744).withValues(alpha: 0.28),
                  width: 0.8,
                ),
              ),
              child: Text(
                "Page $_currentPage",
                style: const TextStyle(
                  color: Color(0xFFFF1744),
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSearchSummaryBar(bool isDark) {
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
                style: TextStyle(
                  color: isDark ? Colors.white : AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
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
            icon: const Icon(Icons.close_rounded, size: 13, color: Color(0xFFFF1744)),
            label: const Text(
              "Clear",
              style: TextStyle(
                color: Color(0xFFFF1744),
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    final themeProv = context.watch<ThemeProvider>();
    final isDark = themeProv.isDarkMode;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: _buildScreenAppBar(isDark),
      body: GlassBackground(
        showOrbs: true,
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            color: const Color(0xFFFF1744),
            backgroundColor: isDark ? AppColors.surface : Colors.white,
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
                          Container(
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.surface.withValues(alpha: 0.8)
                                  : Colors.white.withValues(alpha: 0.9),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.12)
                                    : AppColors.glassBorder,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: TextField(
                              controller: _searchController,
                              textInputAction: TextInputAction.search,
                              onSubmitted: _handleSearch,
                              style: TextStyle(
                                color: isDark ? Colors.white : AppColors.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                              decoration: InputDecoration(
                                hintText: "Search albums, models, topics (e.g. Desi, Bangla)...",
                                hintStyle: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 13,
                                ),
                                filled: false,
                                prefixIcon: const Icon(
                                  Icons.search_rounded,
                                  color: Color(0xFFFF1744),
                                ),
                                suffixIcon: _searchController.text.isNotEmpty
                                    ? IconButton(
                                        icon: Icon(
                                          Icons.clear_rounded,
                                          color: isDark ? Colors.white70 : Colors.black54,
                                        ),
                                        onPressed: _clearSearch,
                                      )
                                    : null,
                                border: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 13,
                                ),
                              ),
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
                                    labelStyle: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? Colors.white70 : AppColors.textPrimary,
                                    ),
                                    backgroundColor: isDark
                                        ? Colors.white.withValues(alpha: 0.06)
                                        : Colors.white.withValues(alpha: 0.7),
                                    side: BorderSide(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.12)
                                          : AppColors.glassBorder,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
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
                    child: _buildCategoryBar(isDark),
                  ),

                // ── 3. Content Summary / Active Status Bar ──────────────────
                SliverToBoxAdapter(
                  child: _lastSearchQuery.isNotEmpty
                      ? _buildSearchSummaryBar(isDark)
                      : _buildSummaryBar(isDark),
                ),

                // ── 4. Responsive Album Grid ────────────────────────────────
                if (_isLoading && _albums.isEmpty)
                  _buildSkeletonGrid(isDark)
                else if (_albums.isEmpty)
                  SliverFillRemaining(
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.06)
                                  : Colors.black.withValues(alpha: 0.04),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.12)
                                    : AppColors.glassBorder,
                              ),
                            ),
                            child: const Center(
                              child: Icon(
                                Icons.photo_library_outlined,
                                size: 36,
                                color: Color(0xFFFF1744),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            "No albums found",
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            "Try switching category or search for something else.",
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 16),
                          AnimatedPressable(
                            onTap: () => _fetchAlbums(refresh: true),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFFFF1744), Color(0xFFFF5252)],
                                ),
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFFFF1744).withValues(alpha: 0.35),
                                    blurRadius: 8,
                                  ),
                                ],
                              ),
                              child: const Text(
                                "Refresh",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (_selectedCategory == 'Videos Only' && _isVideoFolderMode)
                  _buildUserFolderGrid(
                    HotPicService.instance.groupVideosIntoUserFolders(_albums),
                    isDark,
                  )
                else
                  _buildAlbumGrid(isDark),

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
      ),
    );
  }

  Widget _buildAlbumGrid(bool isDark) {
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
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          crossAxisSpacing: 11,
          mainAxisSpacing: 13,
          childAspectRatio: 0.70, // Cinematic 3:4 portrait poster ratio
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final album = _albums[index];
            return RepaintBoundary(
              child: _buildAlbumCard(album, isDark),
            );
          },
          childCount: _albums.length,
          addAutomaticKeepAlives: false,
          addRepaintBoundaries: true,
        ),
      ),
    );
  }

  Widget _buildUserFolderGrid(List<HotPicUserFolder> folders, bool isDark) {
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
              Text(
                "No creator folders found",
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              AnimatedPressable(
                onTap: () => _fetchAlbums(refresh: true),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFF1744), Color(0xFFFF5252)],
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    "Refresh",
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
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
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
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
              child: _buildUserFolderCard(folder, isDark),
            );
          },
          childCount: folders.length,
          addAutomaticKeepAlives: false,
          addRepaintBoundaries: true,
        ),
      ),
    );
  }

  Widget _buildUserFolderCard(HotPicUserFolder folder, bool isDark) {
    return AnimatedPressable(
      scaleFactor: 0.95,
      borderRadius: BorderRadius.circular(18),
      onTap: () => _openUserFolder(
        folder.username,
        initialCoverUrl: folder.coverUrl,
        initialVideos: folder.videos,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? AppColors.surface : AppColors.cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: const Color(0xFFFF1744).withValues(alpha: 0.28),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.08),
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

            // Top Badges: Frosted glass creator indicator & video count badge
            Positioned(
              top: 8,
              left: 8,
              right: 8,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF1744).withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFFF1744).withValues(alpha: 0.4),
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
                    ),
                  ),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white24, width: 0.8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.play_circle_fill_rounded,
                              size: 11,
                              color: Color(0xFFFF5C7A),
                            ),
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
                    colors: [Color(0xFFFF1744), Color(0xFFFF7A00)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFFF1744).withValues(alpha: 0.4),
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
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.15),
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

  Widget _buildAlbumCard(HotPicAlbumItem album, bool isDark) {
    return AnimatedPressable(
      scaleFactor: 0.95,
      borderRadius: BorderRadius.circular(16),
      onTap: () => _openAlbum(album),
      onLongPress: () => _openAlbumDetail(album),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? AppColors.surface : AppColors.cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.12)
                : AppColors.glassBorder.withValues(alpha: 0.8),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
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
                    Colors.black.withValues(alpha: 0.92),
                    Colors.black.withValues(alpha: 0.50),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.45),
                  ],
                  stops: const [0.0, 0.42, 0.72, 1.0],
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                ),
              ),
            ),

            // Top Badges Row: Frosted Glass Badges (Likes & Media Counter)
            Positioned(
              top: 8,
              left: 8,
              right: 8,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Left Badge: Likes with frosted glass
                  if (album.likes != '0' && album.likes.isNotEmpty)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.50),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.18),
                              width: 0.7,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.favorite_rounded,
                                size: 10,
                                color: Color(0xFFFF2D55),
                              ),
                              const SizedBox(width: 3.5),
                              Text(
                                album.likes,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    const SizedBox.shrink(),

                  // Right Badge: Structured Frosted Glass Media Counter
                  _buildMediaCountBadge(album),
                ],
              ),
            ),

            // Center Play Icon if album has video
            if (album.hasVideo)
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black.withValues(alpha: 0.45),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.4),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFFF1744).withValues(alpha: 0.35),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            // Bottom Structured Info Panel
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
                      fontWeight: FontWeight.w700,
                      height: 1.22,
                      shadows: [
                        Shadow(color: Colors.black, blurRadius: 4),
                      ],
                    ),
                  ),
                  const SizedBox(height: 5),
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
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: BackdropFilter(
                                filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.50),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.2),
                                      width: 0.6,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.person_rounded,
                                        size: 9.5,
                                        color: Color(0xFFFF5C7A),
                                      ),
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
                            ),
                          ),
                        )
                      else
                        const SizedBox.shrink(),

                      if (album.views != '0')
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.visibility_rounded,
                              size: 10,
                              color: Colors.white70,
                            ),
                            const SizedBox(width: 2.5),
                            Text(
                              album.views,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                              ),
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

  /// Builds a compact, structured frosted glass badge indicating Image and Video counts
  Widget _buildMediaCountBadge(HotPicAlbumItem album) {
    final hasVid = album.hasVideo || album.videosCount > 0;
    final int vidCount = album.videosCount > 0 ? album.videosCount : (hasVid ? 1 : 0);
    final int photoCount = album.photosCount;

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.22),
              width: 0.8,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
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
                  size: 10.5,
                  color: Colors.white,
                ),
                const SizedBox(width: 3),
                Text(
                  photoCount > 0 ? "$photoCount" : "1",
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
              ],

              // Subtle divider between Photos and Videos
              if ((photoCount > 0 || !hasVid) && hasVid) ...[
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 5),
                  width: 1,
                  height: 10,
                  color: Colors.white38,
                ),
              ],

              // Videos indication
              if (hasVid) ...[
                const Icon(
                  Icons.play_arrow_rounded,
                  size: 13,
                  color: Color(0xFFFF2D55),
                ),
                const SizedBox(width: 1),
                Text(
                  vidCount > 0 ? "$vidCount" : "VID",
                  style: const TextStyle(
                    color: Color(0xFFFF5C7A),
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSkeletonGrid(bool isDark) {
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
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          crossAxisSpacing: 11,
          mainAxisSpacing: 13,
          childAspectRatio: 0.70,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) => Container(
            decoration: BoxDecoration(
              color: isDark ? AppColors.surface : AppColors.cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : AppColors.glassBorder,
              ),
            ),
            child: const ShimmerBox(width: double.infinity, height: double.infinity),
          ),
          childCount: crossAxisCount * 3,
        ),
      ),
    );
  }
}
