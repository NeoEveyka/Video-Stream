
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../models/hotpic_model.dart';
import '../../../models/link_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/hotpic_service.dart';
import '../../../utils/constants.dart';
import '../../../utils/back_to_top_helper.dart';
import '../../../widgets/animated_pressable.dart';
import '../../../widgets/fast_network_image.dart';

import '../../../widgets/skeleton_loader.dart';
import '../../player/video_player_screen.dart';
import 'hotpic_album_detail_screen.dart';
import 'hotpic_user_videos_screen.dart';

/// Systematic, responsive Explorer & Browser Screen for HotPic.cc
class HotPicExplorerScreen extends StatefulWidget {
  final String? initialSearchQuery;

  const HotPicExplorerScreen({super.key, this.initialSearchQuery});

  @override
  State<HotPicExplorerScreen> createState() => _HotPicExplorerScreenState();
}

class _HotPicExplorerScreenState extends State<HotPicExplorerScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<HotPicAlbumItem> _albums = [];
  List<HotPicUserFolder> _cachedUserFolders = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  int _currentPage = 1;
  String _selectedCategory = 'All Albums';
  String _albumTypeFilter = 'all'; // 'all', 'albums', 'videos'
  String _lastSearchQuery = '';
  bool _isSearching = false;
  bool _isSearchLoading = false;
  Timer? _debounceTimer;
  int _searchRequestId = 0;
  bool _isVideoFolderMode = true;
  double _refreshTurns = 0.0;

  final List<String> _categories = [
    'All Albums',
    'Trending',
    'Week Trending',
    'Most Viewed',
    'New PornPics',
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
    _scrollController.addListener(_onScroll);
    final initQuery = widget.initialSearchQuery?.trim() ?? '';
    if (initQuery.isNotEmpty) {
      _isSearching = true;
      _searchController.text = initQuery;
      _executeSearch(initQuery);
    } else {
      _fetchAlbums();
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 500 &&
        !_isLoading &&
        !_isLoadingMore &&
        !_isSearchLoading &&
        _hasMore) {
      _loadMore();
    }
  }

  /// If current results don't fill the viewport (e.g. tablet/desktop or filtered view),
  /// automatically fetch the next page so scrolling remains seamless.
  void _checkAndAutoLoadMoreIfViewportNotFull() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_scrollController.hasClients ||
          _isLoading ||
          _isLoadingMore ||
          _isSearchLoading ||
          !_hasMore) {
        return;
      }
      if (_scrollController.position.maxScrollExtent <= 120) {
        _loadMore();
      }
    });
  }

  List<HotPicAlbumItem> get _displayedAlbums {
    if (_albumTypeFilter == 'albums') {
      return _albums
          .where((a) => a.url.contains('/album/') || a.photosCount > 0)
          .toList();
    }
    if (_albumTypeFilter == 'videos') {
      return _albums
          .where(
            (a) =>
                a.hasVideo ||
                a.videosCount > 0 ||
                a.videoUrl.isNotEmpty ||
                a.url.contains('/video/'),
          )
          .toList();
    }
    return _albums;
  }

  Future<void> _fetchAlbums({bool refresh = false}) async {
    if (refresh) {
      _currentPage = 1;
      _hasMore = true;
    }

    final reqQuery = _lastSearchQuery;
    final reqCategory = _selectedCategory;
    final reqSearchId = _searchRequestId;

    setState(() {
      _isLoading = true;
      if (refresh) _hasMore = true;
    });

    try {
      List<HotPicAlbumItem> results;
      if (reqQuery.isNotEmpty) {
        results = await HotPicService.instance.searchAlbums(
          reqQuery,
          page: _currentPage,
        );
      } else {
        results = await HotPicService.instance.fetchAlbums(
          page: _currentPage,
          category: reqCategory,
        );
      }

      if (mounted &&
          reqSearchId == _searchRequestId &&
          reqQuery == _lastSearchQuery &&
          reqCategory == _selectedCategory) {
        setState(() {
          _albums = results;
          _hasMore = results.isNotEmpty;
          if (_selectedCategory == 'Videos Only') {
            _cachedUserFolders = HotPicService.instance.groupVideosIntoUserFolders(results);
          }
          _isLoading = false;
          _isSearchLoading = false;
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
                _cachedUserFolders = HotPicService.instance.groupVideosIntoUserFolders(_albums);
                _currentPage = 2;
              });
            }
          }).catchError((_) {});
        } else {
          _checkAndAutoLoadMoreIfViewportNotFull();
        }
      }
    } catch (e) {
      debugPrint("HotPicExplorer fetch error: $e");
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isSearchLoading = false;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || !_hasMore) return;

    final reqQuery = _lastSearchQuery;
    final reqCategory = _selectedCategory;
    final reqSearchId = _searchRequestId;
    final nextPage = _currentPage + 1;

    setState(() => _isLoadingMore = true);

    try {
      List<HotPicAlbumItem> nextItems;
      if (reqQuery.isNotEmpty) {
        nextItems = await HotPicService.instance.searchAlbums(
          reqQuery,
          page: nextPage,
        );
      } else {
        nextItems = await HotPicService.instance.fetchAlbums(
          page: nextPage,
          category: reqCategory,
        );
      }

      if (!mounted ||
          reqSearchId != _searchRequestId ||
          reqQuery != _lastSearchQuery ||
          reqCategory != _selectedCategory) {
        if (mounted) setState(() => _isLoadingMore = false);
        return;
      }

      setState(() {
        if (nextItems.isEmpty) {
          _hasMore = false;
        } else {
          final existingIds = _albums.map((a) => a.id).toSet();
          int addedCount = 0;
          for (final it in nextItems) {
            if (!existingIds.contains(it.id)) {
              _albums.add(it);
              existingIds.add(it.id);
              addedCount++;
            }
          }
          if (addedCount == 0) {
            _hasMore = false;
          } else {
            _currentPage = nextPage;
          }
          if (_selectedCategory == 'Videos Only') {
            _cachedUserFolders = HotPicService.instance.groupVideosIntoUserFolders(_albums);
          }
        }
        _isLoadingMore = false;
      });

      if (_hasMore && _displayedAlbums.length < _albums.length) {
        _checkAndAutoLoadMoreIfViewportNotFull();
      }
    } catch (e) {
      debugPrint("HotPicExplorer loadMore error: $e");
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _onSearchChanged(String query, {bool immediate = false}) {
    setState(() {}); // Reflects clear button & active tag instantly
    _debounceTimer?.cancel();

    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      if (_lastSearchQuery.isNotEmpty) {
        _debounceTimer = Timer(const Duration(milliseconds: 200), () {
          if (!mounted) return;
          setState(() {
            _lastSearchQuery = '';
            _currentPage = 1;
            _isSearchLoading = false;
          });
          _fetchAlbums(refresh: true);
        });
      }
      return;
    }

    final delay = immediate ? Duration.zero : const Duration(milliseconds: 380);
    _debounceTimer = Timer(delay, () {
      if (!mounted) return;
      _executeSearch(trimmed);
    });
  }

  Future<void> _executeSearch(String query) async {
    final searchId = ++_searchRequestId;
    setState(() {
      _lastSearchQuery = query;
      _currentPage = 1;
      _hasMore = true;
      _isLoadingMore = false;
      _isSearchLoading = true;
      _isLoading = true;
      _albums = [];
      _cachedUserFolders = [];
    });

    try {
      final results = await HotPicService.instance.searchAlbums(query, page: 1);
      if (!mounted || searchId != _searchRequestId) return;
      setState(() {
        _albums = results;
        _hasMore = results.isNotEmpty;
        if (_selectedCategory == 'Videos Only') {
          _cachedUserFolders = HotPicService.instance.groupVideosIntoUserFolders(results);
        }
        _isLoading = false;
        _isSearchLoading = false;
      });
      if (_scrollController.hasClients && _scrollController.offset > 0) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
      _checkAndAutoLoadMoreIfViewportNotFull();
    } catch (e) {
      debugPrint("HotPic search error: $e");
      if (mounted && searchId == _searchRequestId) {
        setState(() {
          _isLoading = false;
          _isSearchLoading = false;
        });
      }
    }
  }

  void _handleSearch(String query) {
    HapticFeedback.lightImpact();
    _debounceTimer?.cancel();
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      _clearSearch();
    } else {
      _executeSearch(trimmed);
    }
  }

  void _clearSearch() {
    _debounceTimer?.cancel();
    _searchController.clear();
    setState(() {
      _lastSearchQuery = '';
      _currentPage = 1;
      _hasMore = true;
      _isSearchLoading = false;
      _isLoading = true;
      _albums = [];
      _cachedUserFolders = [];
    });
    _fetchAlbums(refresh: true);
  }

  void _closeSearch() {
    FocusScope.of(context).unfocus();
    _debounceTimer?.cancel();
    final hadSearch = _lastSearchQuery.isNotEmpty;
    setState(() {
      _isSearching = false;
      _isSearchLoading = false;
      _searchController.clear();
      _lastSearchQuery = '';
      _currentPage = 1;
    });
    if (hadSearch) {
      _fetchAlbums(refresh: true);
    }
  }

  final Set<String> _savingAlbumIds = {};
  final Set<String> _savedAlbumIds = {};

  Future<void> _saveAlbumDirect(HotPicAlbumItem album) async {
    if (_savingAlbumIds.contains(album.id)) return;
    setState(() => _savingAlbumIds.add(album.id));
    final ok = await HotPicService.instance.saveAlbumDirectly(context, album);
    if (mounted) {
      setState(() {
        _savingAlbumIds.remove(album.id);
        if (ok) _savedAlbumIds.add(album.id);
      });
    }
  }

  void _openAlbum(HotPicAlbumItem album) {
    // An album (/album/...) should ALWAYS open the full Album Detail view
    final bool isAlbum = album.url.contains('/album/');
    final bool isPureVideoPost = !isAlbum &&
        (album.url.contains('/video/') ||
            album.url.contains('/videos/') ||
            _selectedCategory == 'Videos Only');

    if (isPureVideoPost) {
      final user = context.read<AuthProvider>().userModel;
      final videoAlbums = _albums.where((a) => a.hasVideo || a.videoUrl.isNotEmpty).toList();
      final playlist = videoAlbums.map((a) {
        final streamUrl = a.videoUrl.isNotEmpty ? a.videoUrl : a.url;
        return LinkModel(
          id: 'hotpic_${a.id}',
          userId: user.uid,
          userName: a.uploader.isNotEmpty ? a.uploader : 'HotPic',
          title: a.title.isNotEmpty ? a.title : 'HotPic Video',
          originalUrl: streamUrl,
          extractedMp4Url: a.videoUrl.isNotEmpty ? a.videoUrl : null,
          thumbnailUrl: a.coverUrl,
          category: 'HotPic / ${_selectedCategory.isNotEmpty ? _selectedCategory : "Videos"}',
          createdAt: DateTime.now(),
          isImage: false,
        );
      }).toList();

      final currentIndex = videoAlbums.indexWhere((a) => a.id == album.id);
      final streamUrl = album.videoUrl.isNotEmpty ? album.videoUrl : album.url;
      final link = currentIndex >= 0 && currentIndex < playlist.length
          ? playlist[currentIndex]
          : LinkModel(
              id: 'hotpic_${album.id}',
              userId: user.uid,
              userName: album.uploader.isNotEmpty ? album.uploader : 'HotPic',
              title: album.title.isNotEmpty ? album.title : 'HotPic Video',
              originalUrl: streamUrl,
              extractedMp4Url: album.videoUrl.isNotEmpty ? album.videoUrl : null,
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

    // Default: Open the full Album Detail view with all photos & videos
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
      preferredSize: const Size.fromHeight(50),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF141420) : Colors.white,
          border: Border(
            bottom: BorderSide(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : AppColors.glassBorder.withValues(alpha: 0.6),
              width: 0.9,
            ),
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              transitionBuilder: (Widget child, Animation<double> animation) {
                return FadeTransition(
                  opacity: animation,
                  child: SizeTransition(
                    sizeFactor: animation,
                    alignment: Alignment.center,
                    child: child,
                  ),
                );
              },
              child: _isSearching
                  ? KeyedSubtree(
                      key: const ValueKey('hotpic_search_active'),
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              height: 35,
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF1E293B)
                                    : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isDark
                                      ? const Color(0xFF334155)
                                      : const Color(0xFFE2E8F0),
                                  width: 1.0,
                                ),
                              ),
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.search_rounded,
                                    color: Color(0xFFFF1744),
                                    size: 17,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: _searchController,
                                      autofocus: true,
                                      onChanged: (val) => _onSearchChanged(val),
                                      onSubmitted: (val) => _handleSearch(val),
                                      style: TextStyle(
                                        color: isDark ? Colors.white : AppColors.textPrimary,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                      ),
                                      decoration: InputDecoration(
                                        hintText: "Search albums, models, topics...",
                                        hintStyle: TextStyle(
                                          color: isDark ? Colors.white38 : AppColors.textMuted,
                                          fontSize: 12.5,
                                        ),
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                        isDense: true,
                                        contentPadding: const EdgeInsets.symmetric(vertical: 6),
                                      ),
                                    ),
                                  ),
                                  if (_isSearchLoading)
                                    const Padding(
                                      padding: EdgeInsets.symmetric(horizontal: 4),
                                      child: SizedBox(
                                        width: 13,
                                        height: 13,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Color(0xFFFF1744),
                                        ),
                                      ),
                                    )
                                  else if (_searchController.text.isNotEmpty)
                                    GestureDetector(
                                      onTap: () {
                                        _searchController.clear();
                                        _onSearchChanged('');
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.all(4),
                                        child: Icon(
                                          Icons.close_rounded,
                                          color: isDark ? Colors.white60 : Colors.black45,
                                          size: 15,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: _closeSearch,
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                              child: Text(
                                "Cancel",
                                style: TextStyle(
                                  color: Color(0xFFFF1744),
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : KeyedSubtree(
                      key: const ValueKey('hotpic_header_normal'),
                      child: Row(
                        children: [
                          // Slim HotPic Fire Brand Badge
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFFF1744), Color(0xFFFF5252)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.30),
                                width: 1.0,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFFF1744).withValues(alpha: 0.35),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: const Center(
                              child: Icon(
                                Icons.local_fire_department_rounded,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),

                          // Compact Title & Live Pill
                          Expanded(
                            child: Row(
                              children: [
                                Text(
                                  "HotPic",
                                  style: TextStyle(
                                    color: isDark ? Colors.white : AppColors.textPrimary,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16.5,
                                    letterSpacing: -0.4,
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF10B981).withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: const Color(0xFF10B981).withValues(alpha: 0.35),
                                      width: 0.7,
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
                                          color: Color(0xFF10B981),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      const Text(
                                        "LIVE",
                                        style: TextStyle(
                                          color: Color(0xFF10B981),
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.4,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Slim Search Button
                          AnimatedPressable(
                            scaleFactor: 0.90,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _isSearching = true);
                            },
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF1E293B)
                                    : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isDark
                                      ? const Color(0xFF334155)
                                      : const Color(0xFFE2E8F0),
                                  width: 1.0,
                                ),
                              ),
                              child: Center(
                                child: Icon(
                                  Icons.search_rounded,
                                  size: 17,
                                  color: isDark ? Colors.white : AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 7),

                          // Slim Refresh Button
                          AnimatedPressable(
                            scaleFactor: 0.90,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() {
                                _refreshTurns += 1.0;
                                _isLoading = true;
                                _albums = [];
                                _cachedUserFolders = [];
                              });
                              _fetchAlbums(refresh: true);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: _isLoading
                                    ? const Color(0xFFFF1744).withValues(alpha: 0.12)
                                    : (isDark
                                        ? const Color(0xFF1E293B)
                                        : const Color(0xFFF1F5F9)),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: _isLoading
                                      ? const Color(0xFFFF1744).withValues(alpha: 0.45)
                                      : (isDark
                                          ? const Color(0xFF334155)
                                          : const Color(0xFFE2E8F0)),
                                  width: 1.0,
                                ),
                              ),
                              child: Center(
                                child: AnimatedRotation(
                                  turns: _refreshTurns,
                                  duration: const Duration(milliseconds: 650),
                                  curve: Curves.easeOutCubic,
                                  child: Icon(
                                    Icons.refresh_rounded,
                                    size: 17,
                                    color: _isLoading
                                        ? const Color(0xFFFF1744)
                                        : (isDark ? Colors.white : AppColors.textPrimary),
                                  ),
                                ),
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
              _hasMore = true;
              _isLoadingMore = false;
              _isLoading = true;
              _albums = [];
              _cachedUserFolders = [];
            });
            _fetchAlbums(refresh: true);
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
    final displayedCount = _displayedAlbums.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                if (_isSearchLoading)
                  const Padding(
                    padding: EdgeInsets.only(right: 7),
                    child: SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFFFF1744),
                      ),
                    ),
                  )
                else
                  const Icon(Icons.search_rounded, size: 14, color: Color(0xFFFF1744)),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    "Results for '$_lastSearchQuery'",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isDark ? Colors.white : AppColors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF1744).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    "$displayedCount found • P$_currentPage",
                    style: const TextStyle(
                      color: Color(0xFFFF1744),
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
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

  Widget _buildAlbumTypeFilterBar(bool isDark) {
    final albumCount = _albums
        .where((a) => a.url.contains('/album/') || a.photosCount > 0)
        .length;
    final videoCount = _albums
        .where(
          (a) =>
              a.hasVideo ||
              a.videosCount > 0 ||
              a.videoUrl.isNotEmpty ||
              a.url.contains('/video/'),
        )
        .length;

    Widget buildChip(String key, String label, IconData icon, int count) {
      final isSelected = _albumTypeFilter == key;
      return GestureDetector(
        onTap: () {
          if (_albumTypeFilter != key) {
            HapticFeedback.selectionClick();
            setState(() => _albumTypeFilter = key);
            _checkAndAutoLoadMoreIfViewportNotFull();
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFFFF1744)
                : (isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.04)),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFFFF5252)
                  : (isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : AppColors.glassBorder),
              width: 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 12,
                color: isSelected
                    ? Colors.white
                    : (isDark ? Colors.white70 : AppColors.textSecondary),
              ),
              const SizedBox(width: 4),
              Text(
                "$label ($count)",
                style: TextStyle(
                  color: isSelected
                      ? Colors.white
                      : (isDark ? Colors.white : AppColors.textPrimary),
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
            buildChip('all', 'All', Icons.apps_rounded, _albums.length),
            const SizedBox(width: 8),
            buildChip('albums', 'Albums', Icons.photo_library_rounded, albumCount),
            const SizedBox(width: 8),
            buildChip('videos', 'With Videos', Icons.play_circle_fill_rounded, videoCount),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickSuggestionsBar(bool isDark) {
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
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.bolt_rounded,
                    size: 14,
                    color: Color(0xFFFF1744),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    "Quick Tags:",
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white60 : AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            ..._quickSuggestions.map((tag) {
              final isSelected = _lastSearchQuery.toLowerCase() == tag.toLowerCase();
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: AnimatedPressable(
                  scaleFactor: 0.94,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    _searchController.text = tag;
                    _searchController.selection = TextSelection.fromPosition(
                      TextPosition(offset: tag.length),
                    );
                    _onSearchChanged(tag, immediate: true);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5.5),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFFFF1744)
                          : (isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.white.withValues(alpha: 0.8)),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isSelected
                            ? const Color(0xFFFF1744)
                            : (isDark
                                ? Colors.white.withValues(alpha: 0.12)
                                : AppColors.glassBorder),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      "#$tag",
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                        color: isSelected
                            ? Colors.white
                            : (isDark ? Colors.white70 : AppColors.textPrimary),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    final themeProv = context.watch<ThemeProvider>();
    final isDark = themeProv.isDarkMode;

    return PopScope(
      canPop: !_isSearching,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_isSearching) {
          _closeSearch();
        }
      },
      child: AutoScrollBackScope(
        controller: _scrollController,
        child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: _buildScreenAppBar(isDark),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: const Color(0xFFFF1744),
          backgroundColor: isDark ? AppColors.surface : Colors.white,
          onRefresh: () => _fetchAlbums(refresh: true),
          child: ShimmerScope(
            child: CustomScrollView(
              controller: _scrollController,
              cacheExtent: 1000.0,
              physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            slivers: [
                // ── 1. Systematic Category Bar or Quick Suggestions Bar ──
                if (_isSearching)
                  SliverToBoxAdapter(
                    child: _buildQuickSuggestionsBar(isDark),
                  )
                else
                  SliverToBoxAdapter(
                    child: _buildCategoryBar(isDark),
                  ),

                // ── 3. Content Summary / Active Status Bar ──────────────────
                SliverToBoxAdapter(
                  child: _lastSearchQuery.isNotEmpty
                      ? _buildSearchSummaryBar(isDark)
                      : _buildSummaryBar(isDark),
                ),

                // ── 3b. Systematic Album Type Filter Bar ──────────────────
                if (_albums.isNotEmpty &&
                    !(_selectedCategory == 'Videos Only' &&
                        _isVideoFolderMode &&
                        _lastSearchQuery.isEmpty))
                  SliverToBoxAdapter(
                    child: _buildAlbumTypeFilterBar(isDark),
                  ),

                // ── 4. Responsive Album Grid or Skeleton ──
                if ((_isLoading || _isSearchLoading) && _albums.isEmpty)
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
                            _lastSearchQuery.isNotEmpty ? "No matching albums found" : "No albums found",
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _lastSearchQuery.isNotEmpty
                                ? "Try searching for something else like #Desi, #Mallu, etc."
                                : "Try switching category or search for something else.",
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 16),
                          AnimatedPressable(
                            onTap: () {
                              if (_lastSearchQuery.isNotEmpty) {
                                _clearSearch();
                              } else {
                                _fetchAlbums(refresh: true);
                              }
                            },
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
                              child: Text(
                                _lastSearchQuery.isNotEmpty ? "Clear Search" : "Refresh",
                                style: const TextStyle(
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
                else if (_selectedCategory == 'Videos Only' && _isVideoFolderMode && _lastSearchQuery.isEmpty)
                  _buildUserFolderGrid(
                    _cachedUserFolders,
                    isDark,
                  )
                else
                  _buildAlbumGrid(isDark),

                // Loading more / End of results footer
                if (_isLoadingMore)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              color: Color(0xFFFF1744),
                              strokeWidth: 2.2,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            _lastSearchQuery.isNotEmpty
                                ? "Loading search page ${_currentPage + 1}..."
                                : "Loading page ${_currentPage + 1}...",
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (!_hasMore && _albums.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.05)
                                : Colors.black.withValues(alpha: 0.04),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.1)
                                  : AppColors.glassBorder,
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            "End of results • ${_albums.length} items loaded",
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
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
      ),
    ),
  );
}

  Widget _buildAlbumGrid(bool isDark) {
    final displayed = _displayedAlbums;
    if (displayed.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.filter_list_off_rounded,
                  size: 40,
                  color: AppColors.textMuted,
                ),
                const SizedBox(height: 10),
                Text(
                  "No items match this filter",
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: () => setState(() => _albumTypeFilter = 'all'),
                  child: const Text(
                    "Show All Items",
                    style: TextStyle(
                      color: Color(0xFFFF1744),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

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
            final album = displayed[index];
            return RepaintBoundary(
              child: _buildAlbumCard(album, isDark),
            );
          },
          childCount: displayed.length,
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
      scaleFactor: 0.96,
      borderRadius: BorderRadius.circular(16),
      onTap: () => _openUserFolder(
        folder.username,
        initialCoverUrl: folder.coverUrl,
        initialVideos: folder.videos,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? AppColors.surface : AppColors.cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: const Color(0xFFFF1744).withValues(alpha: 0.28),
            width: 1.2,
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
            // Background Cover Image
            FastNetworkImage(
              imageUrl: folder.coverUrl,
              fit: BoxFit.cover,
              memCacheWidth: 360,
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

            // Top Badges: Creator indicator & video count badge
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
                      color: const Color(0xFFFF1744).withValues(alpha: 0.90),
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
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.70),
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
                ],
              ),
            ),

            // Center Creator Avatar Circle
            Center(
              child: Container(
                width: 48,
                height: 48,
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
                      blurRadius: 8,
                    ),
                  ],
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: Center(
                  child: Text(
                    folder.username.isNotEmpty ? folder.username[0].toUpperCase() : 'U',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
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
                      fontSize: 13,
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
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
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

  Widget _buildAlbumCard(HotPicAlbumItem album, bool isDark) {
    final bool isAlbum = album.url.contains('/album/');
    final bool isPureVideoPost = !isAlbum &&
        (album.url.contains('/video/') ||
            album.url.contains('/videos/') ||
            _selectedCategory == 'Videos Only');

    return AnimatedPressable(
      scaleFactor: 0.96,
      borderRadius: BorderRadius.circular(14),
      onTap: () => _openAlbum(album),
      onLongPress: () => _openAlbumDetail(album),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isDark
                ? [const Color(0xFF1A1A2A).withValues(alpha: 0.94), const Color(0xFF12121E).withValues(alpha: 0.96)]
                : [Colors.white.withValues(alpha: 0.96), const Color(0xFFF8FAFC).withValues(alpha: 0.98)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.14)
                : AppColors.glassBorder.withValues(alpha: 0.85),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.06),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Top Media Poster Zone ──────────────────────────────────────
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  FastNetworkImage(
                    imageUrl: album.coverUrl,
                    videoUrl: (album.hasVideo && album.videoUrl.isNotEmpty) ? album.videoUrl : null,
                    fit: BoxFit.contain,
                    showFullWithBlur: true,
                    memCacheWidth: 360,
                  ),

                  // Subtle top/bottom vignette for badge readability
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.black.withValues(alpha: 0.45),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.25),
                        ],
                        stops: const [0.0, 0.35, 1.0],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),

                  // Top Badges Row: Likes & Media Counter
                  Positioned(
                    top: 7,
                    left: 7,
                    right: 7,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (album.likes != '0' && album.likes.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.68),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.16),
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
                                const SizedBox(width: 3),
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
                          )
                        else
                          const SizedBox.shrink(),

                        _buildMediaCountBadge(album),
                      ],
                    ),
                  ),

                  // Bottom-Right Quick Save Album Button
                  Positioned(
                    bottom: 7,
                    right: 7,
                    child: GestureDetector(
                      onTap: () => _saveAlbumDirect(album),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: _savedAlbumIds.contains(album.id)
                              ? const Color(0xFF10B981).withValues(alpha: 0.9)
                              : Colors.black.withValues(alpha: 0.72),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.25),
                            width: 0.8,
                          ),
                        ),
                        child: _savingAlbumIds.contains(album.id)
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.8,
                                  color: Colors.white,
                                ),
                              )
                            : Icon(
                                _savedAlbumIds.contains(album.id)
                                    ? Icons.bookmark_added_rounded
                                    : Icons.bookmark_add_outlined,
                                size: 14,
                                color: Colors.white,
                              ),
                      ),
                    ),
                  ),

                  // Center Play Icon ONLY for standalone video posts
                  if (isPureVideoPost)
                    Center(
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black.withValues(alpha: 0.68),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.45),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFFF1744).withValues(alpha: 0.4),
                              blurRadius: 8,
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // ── Bottom Structured Metadata Footer ──────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(9, 7, 9, 8),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF171724) : Colors.white,
                border: Border(
                  top: BorderSide(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : Colors.black.withValues(alpha: 0.06),
                    width: 0.8,
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    album.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isDark ? Colors.white : AppColors.textPrimary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      height: 1.22,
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
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 2),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.07)
                                    : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.person_rounded,
                                    size: 9.5,
                                    color: Color(0xFFFF1744),
                                  ),
                                  const SizedBox(width: 3),
                                  Flexible(
                                    child: Text(
                                      album.uploader,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: isDark ? Colors.white70 : AppColors.textSecondary,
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
                            Icon(
                              Icons.visibility_rounded,
                              size: 10,
                              color: isDark ? Colors.white54 : AppColors.textMuted,
                            ),
                            const SizedBox(width: 2.5),
                            Text(
                              album.views,
                              style: TextStyle(
                                color: isDark ? Colors.white54 : AppColors.textMuted,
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

  /// Builds a compact, structured badge indicating Image and Video counts without expensive blur filters
  Widget _buildMediaCountBadge(HotPicAlbumItem album) {
    final bool isAlbum = album.url.contains('/album/') || _selectedCategory != 'Videos Only';
    final hasVid = album.hasVideo || album.videosCount > 0;
    final int vidCount = album.videosCount > 0 ? album.videosCount : (hasVid ? 1 : 0);
    final int photoCount = album.photosCount;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.70),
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
          // Album / Photos indication
          if (isAlbum || photoCount > 0 || !hasVid) ...[
            const Icon(
              Icons.photo_library_outlined,
              size: 10.5,
              color: Colors.white,
            ),
            const SizedBox(width: 3.5),
            Text(
              photoCount > 0 ? "$photoCount" : (isAlbum ? "Album" : "1"),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
              ),
            ),
          ],

          // Subtle divider between Photos and Videos
          if ((isAlbum || photoCount > 0 || !hasVid) && hasVid) ...[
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
              color: isDark ? const Color(0xFF171724) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : AppColors.glassBorder,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Expanded(
                  child: ShimmerBox(
                    width: double.infinity,
                    height: double.infinity,
                    borderRadius: 0,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(9, 8, 9, 9),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const ShimmerBox(
                        width: double.infinity,
                        height: 11,
                        borderRadius: 5,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: const [
                          ShimmerBox(
                            width: 60,
                            height: 10,
                            borderRadius: 5,
                          ),
                          ShimmerBox(
                            width: 34,
                            height: 10,
                            borderRadius: 5,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          childCount: crossAxisCount * 3,
        ),
      ),
    );
  }
}
