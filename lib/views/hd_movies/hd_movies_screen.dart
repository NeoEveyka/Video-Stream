import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/hd_media_model.dart';
import '../../providers/hd_movies_provider.dart';
import '../../utils/constants.dart';
import '../../widgets/fast_network_image.dart';
import 'widgets/hd_episode_quality_sheet.dart';

class HdMoviesScreen extends StatefulWidget {
  const HdMoviesScreen({super.key});

  @override
  State<HdMoviesScreen> createState() => _HdMoviesScreenState();
}

class _HdMoviesScreenState extends State<HdMoviesScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _isSearching = false;
  late final PageController _heroPageController;
  int _heroCurrentIndex = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _heroPageController = PageController(viewportFraction: 1.0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<HdMoviesProvider>();
      if (provider.catalog.isEmpty) {
        provider.loadCatalog();
      }
    });
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 350) {
      context.read<HdMoviesProvider>().loadMore();
    }
  }

  Timer? _searchDebounce;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    _heroPageController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    setState(() {});
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 500), () {
      if (mounted) {
        context.read<HdMoviesProvider>().search(query.trim());
      }
    });
  }

  void _onSearchSubmitted(String val) {
    _searchDebounce?.cancel();
    context.read<HdMoviesProvider>().search(val.trim());
  }

  void _onSearchCleared() {
    _searchDebounce?.cancel();
    _searchController.clear();
    context.read<HdMoviesProvider>().search('');
    setState(() {});
  }

  int _getCrossAxisCount(double width) {
    if (width >= 1700) return 7;
    if (width >= 1400) return 6;
    if (width >= 1100) return 5;
    if (width >= 800) return 4;
    if (width >= 550) return 3;
    return 2;
  }

  double _getHorizontalPadding(double width) {
    if (width >= 1200) return 28.0;
    if (width >= 800) return 20.0;
    return 14.0;
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<HdMoviesProvider>();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 800;
    final crossAxisCount = _getCrossAxisCount(screenWidth);
    final horizontalPad = _getHorizontalPadding(screenWidth);

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0B0E14) : Colors.grey.shade100,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF10131E) : Colors.white,
        elevation: 0,
        leadingWidth: isDesktop ? 200 : null,
        leading: isDesktop
            ? Row(
                children: [
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFE50914), Color(0xFFFF5252)],
                      ),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      "HD",
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 12,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    "MOVIES",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              )
            : IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                onPressed: () => Navigator.of(context).pop(),
              ),
        title: isDesktop
            ? Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Container(
                    height: 38,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isDark ? Colors.white12 : Colors.grey.shade300,
                        width: 1,
                      ),
                    ),
                    child: TextField(
                      controller: _searchController,
                      style: TextStyle(color: isDark ? Colors.white : Colors.black87, fontSize: 13.5),
                      decoration: InputDecoration(
                        hintText: "Search Movies & Web Series...",
                        hintStyle: TextStyle(color: isDark ? Colors.white54 : Colors.black45, fontSize: 13),
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded, size: 16),
                                onPressed: _onSearchCleared,
                              )
                            : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 9),
                      ),
                      onChanged: _onSearchChanged,
                      onSubmitted: _onSearchSubmitted,
                    ),
                  ),
                ),
              )
            : (_isSearching
                ? TextField(
                    controller: _searchController,
                    autofocus: true,
                    style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                    decoration: InputDecoration(
                      hintText: "Search Movies & Web Series...",
                      hintStyle: TextStyle(color: isDark ? Colors.white54 : Colors.black45),
                      border: InputBorder.none,
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: _onSearchCleared,
                            )
                          : null,
                    ),
                    onChanged: _onSearchChanged,
                    onSubmitted: _onSearchSubmitted,
                  )
                : Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFE50914), Color(0xFFFF5252)],
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          "HD",
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        "MOVIES",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  )),
        actions: [
          if (!isDesktop)
            IconButton(
              icon: Icon(_isSearching ? Icons.close_rounded : Icons.search_rounded),
              onPressed: () {
                setState(() {
                  if (_isSearching) {
                    _isSearching = false;
                    _searchController.clear();
                    provider.search('');
                  } else {
                    _isSearching = true;
                  }
                });
              },
            ),
          IconButton(
            tooltip: "Refresh Catalog",
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => provider.loadCatalog(refresh: true),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Stack(
        children: [
          CustomScrollView(
            controller: _scrollController,
            slivers: [
              // Hero Carousel (Only shown when not searching and catalog has items)
              if (!_isSearching && provider.trending.isNotEmpty) ...[
                const SliverToBoxAdapter(child: SizedBox(height: 12)),
                SliverToBoxAdapter(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: isDesktop ? 1080 : double.infinity),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              // Left Carousel Button (Only for PC / Desktop)
                              if (isDesktop && provider.trending.length > 1) ...[
                                Padding(
                                  padding: const EdgeInsets.only(left: 6.0),
                                  child: _HeroNavArrowButton(
                                    icon: Icons.arrow_back_ios_new_rounded,
                                    tooltip: "Previous",
                                    onTap: () {
                                      _heroPageController.previousPage(
                                        duration: const Duration(milliseconds: 350),
                                        curve: Curves.easeOutCubic,
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],

                              // Hero Card PageView
                              Expanded(
                                child: SizedBox(
                                  height: isDesktop ? 220 : 175,
                                  child: PageView.builder(
                                    controller: _heroPageController,
                                    itemCount: provider.trending.length,
                                    onPageChanged: (idx) {
                                      setState(() => _heroCurrentIndex = idx);
                                    },
                                    itemBuilder: (context, index) {
                                      final item = provider.trending[index];
                                      return _buildHeroCard(item, isDesktop);
                                    },
                                  ),
                                ),
                              ),

                              // Right Carousel Button (Only for PC / Desktop)
                              if (isDesktop && provider.trending.length > 1) ...[
                                const SizedBox(width: 8),
                                Padding(
                                  padding: const EdgeInsets.only(right: 6.0),
                                  child: _HeroNavArrowButton(
                                    icon: Icons.arrow_forward_ios_rounded,
                                    tooltip: "Next",
                                    onTap: () {
                                      _heroPageController.nextPage(
                                        duration: const Duration(milliseconds: 350),
                                        curve: Curves.easeOutCubic,
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ],
                          ),
                          _buildHeroIndicators(
                            provider.trending.length > 8 ? 8 : provider.trending.length,
                            _heroCurrentIndex % (provider.trending.length > 8 ? 8 : provider.trending.length),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],

              // Category Pills Row
              SliverToBoxAdapter(
                child: Container(
                  height: 48,
                  margin: const EdgeInsets.only(top: 14, bottom: 8),
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.symmetric(horizontal: horizontalPad),
                    itemCount: HdMoviesProvider.categories.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final cat = HdMoviesProvider.categories[index];
                      final isSelected = provider.selectedCategory == cat;
                      return ChoiceChip(
                        label: Text(cat),
                        selected: isSelected,
                        onSelected: (_) => provider.setCategory(cat),
                        labelStyle: TextStyle(
                          color: isSelected ? Colors.white : (isDark ? Colors.white70 : Colors.black87),
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                          fontSize: 13,
                        ),
                        selectedColor: AppColors.primary,
                        backgroundColor: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.grey.shade200,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: BorderSide(
                            color: isSelected ? AppColors.secondary : Colors.transparent,
                            width: 1.2,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),

              // Title Header
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(horizontalPad, 8, horizontalPad, 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 4,
                            height: 18,
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            provider.searchQuery.isNotEmpty
                                ? "Search Results (${provider.catalog.length})"
                                : "${provider.selectedCategory} Titles • Page ${provider.currentPage}",
                            style: TextStyle(
                              color: isDark ? Colors.white : Colors.black87,
                              fontSize: isDesktop ? 18 : 15,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                      if (provider.isLoading)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        ),
                    ],
                  ),
                ),
              ),

              // Grid Catalog
              if (provider.isLoading && provider.catalog.isEmpty)
                SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: horizontalPad),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      childAspectRatio: 0.65,
                      crossAxisSpacing: isDesktop ? 16 : 12,
                      mainAxisSpacing: isDesktop ? 18 : 14,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => _buildSkeletonCard(isDark),
                      childCount: crossAxisCount * 3,
                    ),
                  ),
                )
              else if (provider.catalog.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            provider.searchQuery.isNotEmpty ? Icons.search_off_rounded : Icons.movie_filter_outlined,
                            size: 64,
                            color: Colors.grey.withValues(alpha: 0.6),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            provider.searchQuery.isNotEmpty
                                ? "No movies found for '${provider.searchQuery}'"
                                : "No titles found",
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: isDark ? Colors.white : Colors.black87,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            provider.searchQuery.isNotEmpty
                                ? "Check spelling or try searching with another keyword"
                                : "Try switching category or refresh catalog",
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 13.5),
                          ),
                          if (provider.searchQuery.isNotEmpty) ...[
                            const SizedBox(height: 20),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              icon: const Icon(Icons.clear_rounded, color: Colors.white, size: 18),
                              label: const Text("Clear Search", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                              onPressed: _onSearchCleared,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                )
              else ...[
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(horizontalPad, 0, horizontalPad, 16),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      childAspectRatio: 0.65,
                      crossAxisSpacing: isDesktop ? 16 : 12,
                      mainAxisSpacing: isDesktop ? 18 : 14,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final item = provider.catalog[index];
                        return _HdMovieCard(
                          item: item,
                          isDark: isDark,
                          onTap: () => HdEpisodeQualitySheet.show(context, item),
                        );
                      },
                      childCount: provider.catalog.length,
                    ),
                  ),
                ),

                // Infinite Scroll Loading Indicator
                if (provider.isLoadingMore)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              "Loading more movies (Page ${provider.currentPage + 1})...",
                              style: TextStyle(
                                color: isDark ? Colors.white70 : Colors.black54,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // Interactive Pagination Bar
                SliverToBoxAdapter(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 600),
                      child: _buildPaginationBar(provider, isDark),
                    ),
                  ),
                ),
              ],
            ],
          ),

          // Resolving Overlay Spinner
          if (provider.isResolvingStream)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.75),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                  child: Center(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 32),
                      padding: const EdgeInsets.all(24),
                      constraints: const BoxConstraints(maxWidth: 420),
                      decoration: BoxDecoration(
                        color: const Color(0xFF141824),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.primary.withValues(alpha: 0.5)),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.3),
                            blurRadius: 24,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 44,
                            height: 44,
                            child: CircularProgressIndicator(
                              strokeWidth: 3.5,
                              valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            "Resolving ${provider.resolvingQuality ?? 'High Speed'} Stream...",
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            provider.resolvingTitle ?? "Connecting to HubCloud CDN",
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.flash_on_rounded, size: 14, color: Colors.amber),
                                SizedBox(width: 4),
                                Text(
                                  "Fast Cloudflare Bypass Active",
                                  style: TextStyle(color: Colors.amber, fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHeroIndicators(int count, int currentIndex) {
    if (count <= 1) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(count, (idx) {
          final isSelected = idx == currentIndex;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: isSelected ? 18 : 6,
            height: 5,
            decoration: BoxDecoration(
              color: isSelected
                  ? const Color(0xFFE50914)
                  : Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(3),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildHeroCard(HdMediaItem item, bool isDesktop) {
    return GestureDetector(
      onTap: () => HdEpisodeQualitySheet.show(context, item),
      child: Container(
        margin: EdgeInsets.symmetric(horizontal: isDesktop ? 16 : 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.12),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.4),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 1. Ambient Blurred Backdrop
              FastNetworkImage(
                imageUrl: item.posterUrl,
                fit: BoxFit.cover,
              ),
              BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 35, sigmaY: 35),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        const Color(0xFF0B0F19).withValues(alpha: 0.85),
                        const Color(0xFF0F172A).withValues(alpha: 0.95),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                ),
              ),

              // 2. Structured Layout with Authentic Portrait Poster on the Left
              Padding(
                padding: EdgeInsets.all(isDesktop ? 14 : 10),
                child: Row(
                  children: [
                    // High-Res Portrait Poster (2:3 aspect ratio)
                    AspectRatio(
                      aspectRatio: 2 / 3,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.2),
                            width: 1.0,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.55),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: FastNetworkImage(
                            imageUrl: item.posterUrl,
                            fit: BoxFit.contain,
                            showFullWithBlur: true,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),

                    // Right Info & Actions
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // Badges Row
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [Color(0xFFE50914), Color(0xFFFF5252)],
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.local_fire_department_rounded,
                                        color: Colors.white, size: 11),
                                    SizedBox(width: 3),
                                    Text(
                                      "SPOTLIGHT",
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF6366F1).withValues(alpha: 0.25),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: const Color(0xFF818CF8).withValues(alpha: 0.4),
                                    width: 0.8,
                                  ),
                                ),
                                child: Text(
                                  item.isSeries ? "SERIES" : "MOVIE",
                                  style: const TextStyle(
                                    color: Color(0xFFC7D2FE),
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              if (item.rating.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.5),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: Colors.amber.withValues(alpha: 0.5),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.star_rounded,
                                          size: 13, color: Colors.amber),
                                      const SizedBox(width: 3),
                                      Text(
                                        item.rating,
                                        style: const TextStyle(
                                          color: Colors.amber,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),

                          // Title
                          Text(
                            item.cleanTitle,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: isDesktop ? 16.5 : 13.5,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.2,
                              height: 1.25,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 6),

                          // Meta Info: Year & Audio Language
                          Text(
                            "${item.year}${item.audioLanguage.isNotEmpty ? ' • ${item.audioLanguage}' : ''}",
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: isDesktop ? 12 : 10.5,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 10),

                          // Watch Now Action Pill
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: isDesktop ? 16 : 12,
                              vertical: isDesktop ? 6.5 : 5,
                            ),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFE50914), Color(0xFFFF5252)],
                              ),
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFE50914).withValues(alpha: 0.4),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.play_arrow_rounded,
                                    color: Colors.white, size: 16),
                                const SizedBox(width: 4),
                                Text(
                                  item.isSeries ? "Watch Series" : "Watch Now",
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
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

  Widget _buildSkeletonCard(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141824) : Colors.grey.shade200,
        borderRadius: BorderRadius.circular(16),
      ),
    );
  }

  Widget _buildPaginationBar(HdMoviesProvider provider, bool isDark) {
    if (provider.catalog.isEmpty) return const SizedBox.shrink();
    final current = provider.currentPage;

    // Generate page numbers window (e.g. 1..5, or current-2..current+2)
    final startPage = (current - 2).clamp(1, 999999);
    final endPage = startPage + 4;
    final pages = <int>[];
    for (int p = startPage; p <= endPage; p++) {
      pages.add(p);
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 36),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141824) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.grey.shade300,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Prev Button
            IconButton(
              tooltip: "Previous Page",
              icon: Icon(
                Icons.chevron_left_rounded,
                color: current > 1
                    ? (isDark ? Colors.white : Colors.black87)
                    : (isDark ? Colors.white24 : Colors.black26),
              ),
              onPressed: current > 1 && !provider.isLoading
                  ? () {
                      provider.goToPage(current - 1);
                      _scrollController.animateTo(
                        0,
                        duration: const Duration(milliseconds: 400),
                        curve: Curves.easeOutCubic,
                      );
                    }
                  : null,
            ),
            if (startPage > 1) ...[
              _buildPageNumberButton(
                page: 1,
                isSelected: current == 1,
                isDark: isDark,
                onTap: () {
                  provider.goToPage(1);
                  _scrollController.animateTo(
                    0,
                    duration: const Duration(milliseconds: 400),
                    curve: Curves.easeOutCubic,
                  );
                },
              ),
              if (startPage > 2)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text("...", style: TextStyle(color: isDark ? Colors.white54 : Colors.black45)),
                ),
            ],
            // Number Buttons
            ...pages.map((p) {
              final isSelected = p == current;
              return _buildPageNumberButton(
                page: p,
                isSelected: isSelected,
                isDark: isDark,
                onTap: () {
                  if (!isSelected && !provider.isLoading) {
                    provider.goToPage(p);
                    _scrollController.animateTo(
                      0,
                      duration: const Duration(milliseconds: 400),
                      curve: Curves.easeOutCubic,
                    );
                  }
                },
              );
            }),
            // Next Button
            IconButton(
              tooltip: "Next Page",
              icon: Icon(
                Icons.chevron_right_rounded,
                color: isDark ? Colors.white : Colors.black87,
              ),
              onPressed: !provider.isLoading
                  ? () {
                      provider.goToPage(current + 1);
                      _scrollController.animateTo(
                        0,
                        duration: const Duration(milliseconds: 400),
                        curve: Curves.easeOutCubic,
                      );
                    }
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPageNumberButton({
    required int page,
    required bool isSelected,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.symmetric(horizontal: 3),
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          gradient: isSelected
              ? const LinearGradient(
                  colors: [Color(0xFFE50914), Color(0xFFFF5252)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: isSelected
              ? null
              : (isDark ? Colors.white.withValues(alpha: 0.06) : Colors.grey.shade100),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? Colors.transparent
                : (isDark ? Colors.white.withValues(alpha: 0.08) : Colors.grey.shade300),
            width: 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: const Color(0xFFE50914).withValues(alpha: 0.4),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Center(
          child: Text(
            "$page",
            style: TextStyle(
              color: isSelected ? Colors.white : (isDark ? Colors.white70 : Colors.black87),
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}

class _HdMovieCard extends StatefulWidget {
  final HdMediaItem item;
  final bool isDark;
  final VoidCallback onTap;

  const _HdMovieCard({
    required this.item,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_HdMovieCard> createState() => _HdMovieCardState();
}

class _HdMovieCardState extends State<_HdMovieCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final item = widget.item;

    return RepaintBoundary(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          transform: _isHovered
              ? Matrix4.translationValues(0.0, -4.0, 0.0)
              : Matrix4.identity(),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF141824) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _isHovered
                  ? AppColors.primary.withValues(alpha: 0.8)
                  : (isDark ? AppColors.glassBorder : Colors.grey.shade200),
              width: _isHovered ? 1.5 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: _isHovered
                    ? AppColors.primary.withValues(alpha: 0.25)
                    : Colors.black.withValues(alpha: 0.12),
                blurRadius: _isHovered ? 16 : 8,
                offset: _isHovered ? const Offset(0, 8) : const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Poster image
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      FastNetworkImage(
                        imageUrl: item.posterUrl,
                        fit: BoxFit.contain,
                        showFullWithBlur: true,
                      ),
                      // Hover Play overlay on PC
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: _isHovered ? 1.0 : 0.0,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.black.withValues(alpha: 0.2),
                                Colors.black.withValues(alpha: 0.65),
                              ],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.primary,
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.primary.withValues(alpha: 0.5),
                                    blurRadius: 12,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 26,
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Top Badges
                      Positioned(
                        top: 8,
                        left: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.75),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.white24, width: 0.6),
                          ),
                          child: Text(
                            item.isSeries ? "Series" : item.year,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      if (item.rating.isNotEmpty)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.75),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.star_rounded, size: 11, color: Colors.amber),
                                const SizedBox(width: 2),
                                Text(
                                  item.rating,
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
                    ],
                  ),
                ),
                // Title & details
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.cleanTitle,
                        style: TextStyle(
                          color: _isHovered
                              ? AppColors.primary
                              : (isDark ? Colors.white : Colors.black87),
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                          height: 1.2,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.audioLanguage.isNotEmpty ? item.audioLanguage : item.year,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
    );
  }
}

class _HeroNavArrowButton extends StatefulWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;

  const _HeroNavArrowButton({
    required this.icon,
    required this.onTap,
    required this.tooltip,
  });

  @override
  State<_HeroNavArrowButton> createState() => _HeroNavArrowButtonState();
}

class _HeroNavArrowButtonState extends State<_HeroNavArrowButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            transform: _isHovered
                ? Matrix4.translationValues(0.0, -2.0, 0.0)
                : Matrix4.identity(),
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _isHovered
                  ? const Color(0xFF1E293B)
                  : const Color(0xFF0F172A).withValues(alpha: 0.9),
              border: Border.all(
                color: _isHovered
                    ? AppColors.primary
                    : Colors.white.withValues(alpha: 0.18),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: _isHovered
                      ? AppColors.primary.withValues(alpha: 0.4)
                      : Colors.black.withValues(alpha: 0.4),
                  blurRadius: _isHovered ? 12 : 6,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Center(
              child: Icon(
                widget.icon,
                color: _isHovered ? Colors.white : Colors.white70,
                size: 20,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

