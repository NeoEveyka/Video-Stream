import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../models/vegamovies_model.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/vegamovies_service.dart';
import '../../../utils/constants.dart';
import '../../../utils/back_to_top_helper.dart';
import 'vegamovies_detail_screen.dart';

class VegaMoviesExplorerScreen extends StatefulWidget {
  const VegaMoviesExplorerScreen({super.key});

  @override
  State<VegaMoviesExplorerScreen> createState() =>
      _VegaMoviesExplorerScreenState();
}

class _VegaMoviesExplorerScreenState extends State<VegaMoviesExplorerScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<String> _categories = [
    'All',
    'Bollywood',
    'Dual Audio',
    'Hollywood',
    'Web Series',
    'South Hindi',
    '1080p FHD',
    '720p HD',
    'Telugu',
    'Tamil',
    'Action',
    'Comedy',
    'Horror',
    'Thriller',
    'Drama',
    'Animation',
    '300MB Movies',
  ];

  List<VegaMovieItem> _movies = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  int _currentPage = 1;
  String _selectedCategory = 'All';
  String _activeSearchQuery = '';

  @override
  void initState() {
    super.initState();
    _fetchMovies();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchController.dispose();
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

  Future<void> _fetchMovies({bool refresh = false}) async {
    if (refresh) {
      _currentPage = 1;
    }
    setState(() => _isLoading = true);

    try {
      List<VegaMovieItem> results;
      if (_activeSearchQuery.isNotEmpty) {
        results = await VegaMoviesService.instance.searchMovies(
          _activeSearchQuery,
          page: _currentPage,
        );
      } else {
        results = await VegaMoviesService.instance.fetchMovies(
          page: _currentPage,
          category: _selectedCategory,
        );
      }

      if (mounted) {
        setState(() {
          _movies = results;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error fetching VegaMovies: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_activeSearchQuery.isNotEmpty) return; // Search pagination
    setState(() => _isLoadingMore = true);
    _currentPage++;

    try {
      final results = await VegaMoviesService.instance.fetchMovies(
        page: _currentPage,
        category: _selectedCategory,
      );

      if (mounted) {
        final existingUrls = _movies.map((m) => m.url).toSet();
        final uniqueNew = results.where((m) => !existingUrls.contains(m.url)).toList();
        setState(() {
          _movies.addAll(uniqueNew);
          _isLoadingMore = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading more VegaMovies: $e");
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _onSearchSubmitted(String query) {
    HapticFeedback.selectionClick();
    _activeSearchQuery = query.trim();
    _currentPage = 1;
    _fetchMovies();
  }

  void _onCategorySelected(String cat) {
    if (_selectedCategory == cat && _activeSearchQuery.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selectedCategory = cat;
      _activeSearchQuery = '';
      _searchController.clear();
      _currentPage = 1;
    });
    _fetchMovies();
  }

  void _openMovieDetail(VegaMovieItem movie) {
    HapticFeedback.lightImpact();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VegaMovieDetailScreen(movie: movie),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final canPop = Navigator.canPop(context);

    return AutoScrollBackScope(
      controller: _scrollController,
      child: Scaffold(
        backgroundColor: theme.backgroundColor,
        appBar: AppBar(
          backgroundColor: theme.cardBgColor,
          elevation: 0,
          leading: canPop
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
                  onPressed: () => BackToTopHelper.pop(context, controller: _scrollController),
                )
              : null,
          titleSpacing: canPop ? 0 : 16,
          title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFE50914), Color(0xFFB81D24)],
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.movie_filter_rounded, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "VegaMovies HD & 4K",
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  "Bollywood, Dual Audio & Series",
                  style: TextStyle(
                    color: const Color(0xFFE50914),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            color: AppColors.textSecondary,
            tooltip: "Refresh Movies",
            onPressed: () => _fetchMovies(refresh: true),
          ),
          IconButton(
            icon: const Icon(Icons.open_in_browser_rounded),
            color: AppColors.textSecondary,
            tooltip: "Open vegamoviess.actor in Browser",
            onPressed: () => VegaMoviesService.instance.openExternalUrl('https://vegamoviess.actor'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _fetchMovies(refresh: true),
        color: AppColors.primaryLight,
        child: Column(
          children: [
            // ── Search & Filter Box ─────────────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              color: theme.cardBgColor.withValues(alpha: 0.6),
              child: Column(
                children: [
                  // Search TextField
                  Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceLight,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.glassBorder),
                    ),
                    child: TextField(
                      controller: _searchController,
                      style: TextStyle(color: AppColors.textPrimary, fontSize: 13.5),
                      textInputAction: TextInputAction.search,
                      onSubmitted: _onSearchSubmitted,
                      decoration: InputDecoration(
                        hintText: "Search Bollywood, Hollywood, Spider-Man...",
                        hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
                        prefixIcon: Icon(Icons.search_rounded, color: AppColors.textMuted, size: 20),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded, size: 18),
                                color: AppColors.textMuted,
                                onPressed: () {
                                  _searchController.clear();
                                  _onSearchSubmitted('');
                                },
                              )
                            : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Category Filter Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _categories.map((cat) {
                        final isSelected = _selectedCategory == cat && _activeSearchQuery.isEmpty;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: GestureDetector(
                            onTap: () => _onCategorySelected(cat),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? const Color(0xFFE50914)
                                    : AppColors.surfaceLight,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isSelected
                                      ? const Color(0xFFFF5252)
                                      : AppColors.glassBorder,
                                ),
                              ),
                              child: Text(
                                cat,
                                style: TextStyle(
                                  color: isSelected ? Colors.white : AppColors.textSecondary,
                                  fontSize: 12,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),

            // ── Movie Cards Grid ────────────────────────────────────────────
            Expanded(
              child: _isLoading
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const CircularProgressIndicator(color: Color(0xFFE50914)),
                          const SizedBox(height: 16),
                          Text(
                            "Loading VegaMovies library...",
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                          ),
                        ],
                      ),
                    )
                  : _movies.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.movie_outlined, size: 64, color: AppColors.textMuted.withValues(alpha: 0.5)),
                              const SizedBox(height: 14),
                              Text(
                                "No Movies Found",
                                style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                "Try searching for a different keyword or category.",
                                style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
                              ),
                              const SizedBox(height: 14),
                              ElevatedButton(
                                onPressed: () {
                                  _searchController.clear();
                                  _onCategorySelected('All');
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFE50914),
                                  foregroundColor: Colors.white,
                                ),
                                child: const Text("Reset Filters"),
                              ),
                            ],
                          ),
                        )
                      : GridView.builder(
                          controller: _scrollController,
                          cacheExtent: 750,
                          padding: const EdgeInsets.all(14),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: MediaQuery.sizeOf(context).width >= 1650
                                ? 6
                                : (MediaQuery.sizeOf(context).width >= 1250
                                    ? 5
                                    : (MediaQuery.sizeOf(context).width >= 850
                                        ? 4
                                        : (MediaQuery.sizeOf(context).width >= 600 ? 3 : 2))),
                            childAspectRatio: 0.65,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 14,
                          ),
                          itemCount: _movies.length + (_isLoadingMore ? 2 : 0),
                          itemBuilder: (ctx, i) {
                            if (i >= _movies.length) {
                              return Container(
                                decoration: BoxDecoration(
                                  color: theme.cardBgColor,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: const Center(
                                  child: CircularProgressIndicator(color: Color(0xFFE50914)),
                                ),
                              );
                            }

                            final movie = _movies[i];
                            return _buildMovieCard(movie, theme);
                          },
                        ),
            ),
          ],
        ),
      ),
    ),
    );
  }

  Widget _buildMovieCard(VegaMovieItem movie, ThemeProvider theme) {
    return RepaintBoundary(
      child: GestureDetector(
        onTap: () => _openMovieDetail(movie),
      child: Container(
        decoration: BoxDecoration(
          color: theme.cardBgColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.glassBorder),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Poster Image
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CachedNetworkImage(
                    imageUrl: VegaMoviesService.getDisplayPosterUrl(movie.posterUrl),
                    fit: BoxFit.cover,
                    memCacheWidth: 360,
                    maxWidthDiskCache: 600,
                    fadeInDuration: const Duration(milliseconds: 140),
                    placeholder: (_, _) => Container(color: AppColors.surfaceLight),
                    errorWidget: (_, _, _) => Container(
                      color: AppColors.surfaceLight,
                      child: const Center(
                        child: Icon(Icons.movie_rounded, color: Colors.white30, size: 36),
                      ),
                    ),
                  ),
                  // Dark bottom gradient on poster
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.7),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Quality / Dual Audio Tag
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE50914).withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: const Text(
                        "HD / 4K",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  // Date tag if present
                  if (movie.date.isNotEmpty)
                    Positioned(
                      bottom: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          movie.date,
                          style: const TextStyle(color: Colors.white70, fontSize: 9.5),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Title & Info
            Padding(
              padding: const EdgeInsets.all(9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    movie.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        movie.category,
                        style: TextStyle(
                          color: AppColors.primaryLight,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Icon(Icons.arrow_forward_ios_rounded, size: 10, color: AppColors.textMuted),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
