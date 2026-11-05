import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../../../models/wowmovie_model.dart';
import '../../../services/wowmovie_service.dart';
import '../../../utils/back_to_top_helper.dart';
import 'wowmovie_detail_screen.dart';

/// Categories supported in WowMovie Explorer
enum WowCategory {
  trending('🔥 Trending', 'trending'),
  top10('🏆 Top 10', 'top10'),
  indianMovies('🇮🇳 Indian Movies', 'indian_movies'),
  indianSeries('📺 Indian Series', 'indian_series'),
  bollywood('🎬 Bollywood', 'bollywood'),
  southIndian('🌴 South Indian', 'south_indian'),
  hollywood('🌟 Hollywood', 'hollywood'),
  anime('🗡️ Anime', 'anime'),
  topRated('⭐ Top Rated', 'top_rated');

  final String label;
  final String key;
  const WowCategory(this.label, this.key);
}

/// Systematic High-Performance UI for WowMovie Plugin
class WowMovieExplorerScreen extends StatefulWidget {
  final WowCategory initialCategory;

  const WowMovieExplorerScreen({
    super.key,
    this.initialCategory = WowCategory.trending,
  });

  @override
  State<WowMovieExplorerScreen> createState() => _WowMovieExplorerScreenState();
}

class _WowMovieExplorerScreenState extends State<WowMovieExplorerScreen> {
  late WowCategory _selectedCategory;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  List<WowMovieItem> _items = [];
  List<WowMovieItem> _heroItems = [];
  List<WowMovieItem> _searchResults = [];

  int _currentPage = 1;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  bool _isSearching = false;
  bool _isSearchFocused = false;
  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.initialCategory;
    _scrollController.addListener(_onScroll);
    _searchFocusNode.addListener(() {
      if (mounted) {
        setState(() => _isSearchFocused = _searchFocusNode.hasFocus);
      }
    });
    _loadCategoryData(refresh: true);
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_isSearching) return;
    if (_scrollController.hasClients &&
        _scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 400) {
      if (!_isLoading && !_isLoadingMore && _hasMore) {
        _loadMore();
      }
    }
  }

  Future<void> _loadCategoryData({bool refresh = false}) async {
    if (refresh) {
      setState(() {
        _isLoading = true;
        _currentPage = 1;
        _hasMore = true;
      });
    }

    try {
      List<WowMovieItem> fetched = [];
      switch (_selectedCategory) {
        case WowCategory.trending:
          fetched = await WowMovieService.instance.fetchTrending(page: _currentPage);
          break;
        case WowCategory.top10:
          fetched = await WowMovieService.instance.fetchTop10(page: _currentPage);
          break;
        case WowCategory.indianMovies:
          fetched = await WowMovieService.instance.fetchIndianMovies(page: _currentPage);
          break;
        case WowCategory.indianSeries:
          fetched = await WowMovieService.instance.fetchIndianWebseries(page: _currentPage);
          break;
        case WowCategory.bollywood:
          fetched = await WowMovieService.instance.fetchBollywood(page: _currentPage);
          break;
        case WowCategory.southIndian:
          fetched = await WowMovieService.instance.fetchSouthIndian(page: _currentPage);
          break;
        case WowCategory.hollywood:
          fetched = await WowMovieService.instance.fetchHollywood(page: _currentPage);
          break;
        case WowCategory.anime:
          fetched = await WowMovieService.instance.fetchAnime(page: _currentPage);
          break;
        case WowCategory.topRated:
          fetched = await WowMovieService.instance.fetchTopRated(page: _currentPage);
          break;
      }

      if (mounted) {
        setState(() {
          if (refresh) {
            _items = fetched;
            if (_selectedCategory == WowCategory.trending && fetched.length >= 5) {
              _heroItems = fetched.take(5).toList();
            } else if (_heroItems.isEmpty && fetched.isNotEmpty) {
              _heroItems = fetched.take(5).toList();
            }
          } else {
            _items.addAll(fetched);
          }
          _isLoading = false;
          _isLoadingMore = false;
          if (fetched.isEmpty) {
            _hasMore = false;
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || !_hasMore) return;
    setState(() {
      _isLoadingMore = true;
      _currentPage++;
    });
    await _loadCategoryData(refresh: false);
  }

  void _onSearchChanged(String query) {
    _debounceTimer?.cancel();
    final cleanQ = query.trim();
    if (cleanQ.isEmpty) {
      setState(() {
        _isSearching = false;
        _searchResults = [];
      });
      return;
    }

    _debounceTimer = Timer(const Duration(milliseconds: 350), () async {
      setState(() {
        _isSearching = true;
      });
      final results = await WowMovieService.instance.search(cleanQ);
      if (mounted && _searchController.text.trim() == cleanQ) {
        setState(() {
          _searchResults = results;
        });
      }
    });
  }

  void _clearSearch() {
    _searchController.clear();
    _searchFocusNode.unfocus();
    setState(() {
      _isSearching = false;
      _searchResults = [];
    });
  }

  void _openDetail(WowMovieItem item) {
    HapticFeedback.lightImpact();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => WowMovieDetailScreen(item: item),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _isSearching ? _searchResults : _items;
    final canPop = Navigator.canPop(context);

    return AutoScrollBackScope(
      controller: _scrollController,
      child: Scaffold(
        backgroundColor: const Color(0xFF070B14),
        body: SafeArea(
          child: RefreshIndicator(
            color: const Color(0xFFE50914),
            backgroundColor: const Color(0xFF131D31),
            onRefresh: () async {
              if (_isSearching) {
                _onSearchChanged(_searchController.text);
              } else {
                await _loadCategoryData(refresh: true);
              }
            },
            child: CustomScrollView(
              controller: _scrollController,
              physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
              slivers: [
                // ─── 1. Header with safe back navigation ─────────────────────
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                    child: Row(
                      children: [
                        if (canPop) ...[
                          IconButton(
                            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 19),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () => BackToTopHelper.pop(context, controller: _scrollController),
                          ),
                          const SizedBox(width: 12),
                        ],
                        // WOW Badge
                        Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFE50914), Color(0xFFFF3344)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFE50914).withValues(alpha: 0.45),
                              blurRadius: 10,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Text(
                          'WOW',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 9),
                      // MOVIE Title & OFFICIAL Badge
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'MOVIE',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 17,
                                  letterSpacing: 0.8,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1E293B),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: const Color(0xFF38BDF8).withValues(alpha: 0.35),
                                    width: 0.8,
                                  ),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.verified_rounded, color: Color(0xFF38BDF8), size: 12),
                                    SizedBox(width: 3),
                                    Text(
                                      'OFFICIAL',
                                      style: TextStyle(
                                        color: Color(0xFF38BDF8),
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const Text(
                            'TMDB • High Speed Streams',
                            style: TextStyle(
                              color: Colors.white54,
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      // Structured 360° Rotating Refresh Button
                      _RefreshActionButton(
                        isLoading: _isLoading && _items.isNotEmpty,
                        onPressed: () => _loadCategoryData(refresh: true),
                      ),
                    ],
                  ),
                ),
              ),

              // ─── 2. Systematic Structured Search Box ───────────────────────
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFF111728),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _isSearchFocused
                            ? const Color(0xFFE50914)
                            : Colors.white.withValues(alpha: 0.1),
                        width: _isSearchFocused ? 1.4 : 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: _isSearchFocused
                              ? const Color(0xFFE50914).withValues(alpha: 0.18)
                              : Colors.black.withValues(alpha: 0.06),
                          blurRadius: _isSearchFocused ? 10 : 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        const SizedBox(width: 12),
                        Icon(
                          Icons.search_rounded,
                          size: 20,
                          color: _isSearchFocused ? const Color(0xFFE50914) : Colors.white54,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            focusNode: _searchFocusNode,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                            ),
                            textInputAction: TextInputAction.search,
                            decoration: const InputDecoration(
                              hintText: 'Search Bollywood, Hollywood, Series & Anime...',
                              hintStyle: TextStyle(color: Colors.white38, fontSize: 13),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(vertical: 11),
                            ),
                            onChanged: _onSearchChanged,
                          ),
                        ),
                        if (_searchController.text.isNotEmpty) ...[
                          GestureDetector(
                            onTap: _clearSearch,
                            behavior: HitTestBehavior.opaque,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white.withValues(alpha: 0.12),
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  size: 14,
                                  color: Colors.white70,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                      ],
                    ),
                  ),
                ),
              ),

              // ─── 3. Active Search Query Banner ────────────────────────────
              if (_isSearching && _searchController.text.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE50914).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0xFFE50914).withValues(alpha: 0.35),
                          width: 1.0,
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.search_rounded, size: 16, color: Color(0xFFFF5252)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: RichText(
                              text: TextSpan(
                                style: const TextStyle(color: Colors.white70, fontSize: 13),
                                children: [
                                  const TextSpan(text: "Results for: "),
                                  TextSpan(
                                    text: '"${_searchController.text.trim()}"',
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                                  ),
                                  TextSpan(text: " (${_searchResults.length} items)"),
                                ],
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: _clearSearch,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.close_rounded, size: 12, color: Colors.white70),
                                  SizedBox(width: 4),
                                  Text(
                                    "Clear",
                                    style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // ─── 4. Auto-Swapping Loop Hero Carousel ───────────────────────
              if (!_isSearching && _heroItems.isNotEmpty)
                SliverToBoxAdapter(
                  child: _WowHeroSlider(
                    heroItems: _heroItems,
                    onTap: _openDetail,
                  ),
                ),

              // ─── 5. Structured Trending / Top 10 Category Bar & Pills ──────
              if (!_isSearching)
                SliverToBoxAdapter(
                  child: _CategoryBar(
                    categories: WowCategory.values,
                    selectedCategory: _selectedCategory,
                    onCategorySelected: (cat) {
                      if (cat != _selectedCategory) {
                        setState(() {
                          _selectedCategory = cat;
                        });
                        _loadCategoryData(refresh: true);
                      }
                    },
                  ),
                ),

              // ─── 6. Section Title Header ──────────────────────────────────
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 4,
                            height: 18,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFE50914), Color(0xFFFF5252)],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _isSearching
                                ? "Search Catalog"
                                : "${_selectedCategory.label} Titles",
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15.5,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                      if (_isLoading && _items.isNotEmpty)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.0,
                            valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFE50914)),
                          ),
                        )
                      else if (list.isNotEmpty)
                        Text(
                          "${list.length} Titles",
                          style: const TextStyle(
                            color: Colors.white38,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              // ─── 7. Movie Grid Content ────────────────────────────────────
              if (_isLoading && _items.isEmpty && !_isSearching)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      childAspectRatio: 0.58,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 14,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, idx) => _buildSkeletonCard(),
                      childCount: 9,
                    ),
                  ),
                )
              else if (list.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _isSearching ? Icons.search_off_rounded : Icons.movie_filter_outlined,
                            size: 56,
                            color: Colors.white24,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            _isSearching
                                ? 'No titles found for "${_searchController.text}"'
                                : 'No titles available in this category',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Try searching with a different keyword or feed',
                            style: TextStyle(color: Colors.white38, fontSize: 13),
                          ),
                          if (_isSearching) ...[
                            const SizedBox(height: 18),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFE50914),
                                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              icon: const Icon(Icons.clear_rounded, color: Colors.white, size: 16),
                              label: const Text(
                                "Clear Search",
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                              onPressed: _clearSearch,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                )
              else ...[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      childAspectRatio: 0.58,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 14,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, idx) {
                        final item = list[idx];
                        return _buildMovieCard(item);
                      },
                      childCount: list.length,
                    ),
                  ),
                ),

                // Infinite Scroll Loading Spinner
                if (_isLoadingMore && !_isSearching)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFE50914)),
                              ),
                            ),
                            SizedBox(width: 10),
                            Text(
                              "Loading more movies...",
                              style: TextStyle(color: Colors.white54, fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    ),
    );
  }

  Widget _buildSkeletonCard() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF111728),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.04)),
      ),
    );
  }

  Widget _buildMovieCard(WowMovieItem item) {
    return RepaintBoundary(
      child: _WowMovieGridCard(
        item: item,
        onTap: () => _openDetail(item),
      ),
    );
  }
}

// ── Structured Trending / Top 10 Category Bar & Pills ────────────────────────
class _CategoryBar extends StatelessWidget {
  final List<WowCategory> categories;
  final WowCategory selectedCategory;
  final ValueChanged<WowCategory> onCategorySelected;

  const _CategoryBar({
    required this.categories,
    required this.selectedCategory,
    required this.onCategorySelected,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Structured Pills Row
        Container(
          height: 44,
          margin: const EdgeInsets.only(top: 8, bottom: 4),
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: categories.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, idx) {
              final cat = categories[idx];
              final isSelected = cat == selectedCategory;

              return GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  onCategorySelected(cat);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: isSelected
                        ? const LinearGradient(
                            colors: [Color(0xFFE50914), Color(0xFFFF3344)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : null,
                    color: isSelected ? null : const Color(0xFF111728),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: isSelected
                          ? Colors.transparent
                          : Colors.white.withValues(alpha: 0.08),
                      width: 1.0,
                    ),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: const Color(0xFFE50914).withValues(alpha: 0.4),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    cat.label,
                    style: TextStyle(
                      color: isSelected ? Colors.white : Colors.white70,
                      fontSize: 13,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// ── Auto-Swapping Loop Hero Carousel ─────────────────────────────────────────
class _WowHeroSlider extends StatefulWidget {
  final List<WowMovieItem> heroItems;
  final ValueChanged<WowMovieItem> onTap;

  const _WowHeroSlider({
    required this.heroItems,
    required this.onTap,
  });

  @override
  State<_WowHeroSlider> createState() => _WowHeroSliderState();
}

class _WowHeroSliderState extends State<_WowHeroSlider> {
  late final PageController _heroController;
  Timer? _heroTimer;
  int _heroIndex = 0;
  bool _isInteracting = false;

  @override
  void initState() {
    super.initState();
    _heroController = PageController(initialPage: 0);
    _startAutoSwap();
  }

  void _startAutoSwap() {
    _heroTimer?.cancel();
    if (widget.heroItems.length <= 1) return;

    _heroTimer = Timer.periodic(const Duration(milliseconds: 3800), (_) {
      if (!mounted || !_heroController.hasClients || _isInteracting) return;
      final realCount = widget.heroItems.length;
      final current = _heroController.page?.round() ?? _heroIndex;
      final next = (current + 1) % realCount;

      _heroController.animateToPage(
        next,
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  @override
  void didUpdateWidget(covariant _WowHeroSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.heroItems.length != widget.heroItems.length) {
      _startAutoSwap();
    }
  }

  @override
  void dispose() {
    _heroTimer?.cancel();
    _heroController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final realCount = widget.heroItems.length;
    if (realCount == 0) return const SizedBox.shrink();

    return Container(
      height: 205,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (notification is ScrollStartNotification) {
                  _isInteracting = true;
                } else if (notification is ScrollEndNotification) {
                  _isInteracting = false;
                }
                return false;
              },
              child: PageView.builder(
                controller: _heroController,
                itemCount: realCount,
                onPageChanged: (idx) {
                  setState(() {
                    _heroIndex = idx;
                  });
                },
                itemBuilder: (context, idx) {
                  final hero = widget.heroItems[idx];
                  return GestureDetector(
                    onTap: () => widget.onTap(hero),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CachedNetworkImage(
                          imageUrl: hero.backdropUrl.isNotEmpty ? hero.backdropUrl : hero.posterUrl,
                          fit: BoxFit.cover,
                          placeholder: (_, _) => Container(color: const Color(0xFF131D31)),
                          errorWidget: (_, _, _) => Container(color: const Color(0xFF131D31)),
                        ),
                        // Rich Multi-stop Cinematic Gradient overlay
                        Container(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Colors.black26,
                                Colors.black87,
                                Color(0xF5070B14),
                              ],
                              stops: [0.2, 0.5, 0.8, 1.0],
                            ),
                          ),
                        ),
                        // Content info
                        Positioned(
                          bottom: 12,
                          left: 14,
                          right: 14,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [Color(0xFFE50914), Color(0xFFFF5252)],
                                      ),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: Text(
                                      hero.isTv ? 'SERIES' : 'FEATURED',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  if (hero.rating > 0) ...[
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.55),
                                        borderRadius: BorderRadius.circular(5),
                                        border: Border.all(
                                          color: const Color(0xFFEAB308).withValues(alpha: 0.4),
                                          width: 0.8,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.star_rounded, color: Color(0xFFEAB308), size: 13),
                                          const SizedBox(width: 2),
                                          Text(
                                            hero.displayRating,
                                            style: const TextStyle(
                                              color: Color(0xFFEAB308),
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                  if (hero.year.isNotEmpty) ...[
                                    const SizedBox(width: 6),
                                    Text(
                                      hero.year,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 5),
                              Text(
                                hero.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            // Hero page animated pill indicators
            Positioned(
              bottom: 10,
              right: 14,
              child: Row(
                children: List.generate(realCount, (i) {
                  final isSelected = i == _heroIndex;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 2.5),
                    width: isSelected ? 16 : 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: isSelected ? const Color(0xFFE50914) : Colors.white30,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  );
                }),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Movie Grid Card with Smooth Hover/Tap Feedback ───────────────────────────
class _WowMovieGridCard extends StatefulWidget {
  final WowMovieItem item;
  final VoidCallback onTap;

  const _WowMovieGridCard({
    required this.item,
    required this.onTap,
  });

  @override
  State<_WowMovieGridCard> createState() => _WowMovieGridCardState();
}

class _WowMovieGridCardState extends State<_WowMovieGridCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          transform: _isHovered ? Matrix4.translationValues(0.0, -3.0, 0.0) : Matrix4.identity(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Poster with Badges
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CachedNetworkImage(
                        imageUrl: item.posterUrl,
                        fit: BoxFit.cover,
                        placeholder: (_, _) => Container(
                          color: const Color(0xFF111728),
                          child: const Center(
                            child: Icon(Icons.movie_outlined, color: Colors.white24, size: 24),
                          ),
                        ),
                        errorWidget: (_, _, _) => Container(
                          color: const Color(0xFF111728),
                          child: const Center(
                            child: Icon(Icons.broken_image_rounded, color: Colors.white24),
                          ),
                        ),
                      ),

                      // Hover/Tap overlay on desktop
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 180),
                        opacity: _isHovered ? 1.0 : 0.0,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.65),
                              ],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Color(0xFFE50914),
                              ),
                              child: const Icon(
                                Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Rating Badge (Top Left)
                      if (item.rating > 0)
                        Positioned(
                          top: 6,
                          left: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.75),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: const Color(0xFFEAB308).withValues(alpha: 0.5)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.star_rounded, color: Color(0xFFEAB308), size: 11),
                                const SizedBox(width: 2),
                                Text(
                                  item.displayRating,
                                  style: const TextStyle(
                                    color: Color(0xFFEAB308),
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                      // Type Badge (Top Right)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE50914).withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            item.isTv ? 'TV' : 'HD',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              // Title
              Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _isHovered ? const Color(0xFFE50914) : Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              // Meta (Year)
              if (item.year.isNotEmpty)
                Text(
                  item.year,
                  style: const TextStyle(
                    color: Colors.white38,
                    fontSize: 11,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Refresh Action Button with Smooth 360 Spin ───────────────────────────────
class _RefreshActionButton extends StatefulWidget {
  final VoidCallback onPressed;
  final bool isLoading;

  const _RefreshActionButton({
    required this.onPressed,
    required this.isLoading,
  });

  @override
  State<_RefreshActionButton> createState() => _RefreshActionButtonState();
}

class _RefreshActionButtonState extends State<_RefreshActionButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _rotationController;
  bool _isHovered = false;

  @override
  void initState() {
    super.initState();
    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    if (widget.isLoading) {
      _rotationController.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _RefreshActionButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isLoading != oldWidget.isLoading) {
      if (widget.isLoading) {
        if (!_rotationController.isAnimating) {
          _rotationController.repeat();
        }
      } else {
        _rotationController.stop();
        _rotationController.reset();
      }
    }
  }

  @override
  void dispose() {
    _rotationController.dispose();
    super.dispose();
  }

  void _handleTap() {
    HapticFeedback.lightImpact();
    if (!_rotationController.isAnimating) {
      _rotationController.forward(from: 0.0);
    }
    widget.onPressed();
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: "Refresh WowMovie Feed",
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: GestureDetector(
          onTap: _handleTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: _isHovered ? const Color(0xFF1E2638) : const Color(0xFF111728),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _isHovered
                    ? const Color(0xFFE50914).withValues(alpha: 0.6)
                    : Colors.white.withValues(alpha: 0.1),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Center(
              child: RotationTransition(
                turns: _rotationController,
                child: const Icon(
                  Icons.refresh_rounded,
                  color: Colors.white70,
                  size: 20,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
