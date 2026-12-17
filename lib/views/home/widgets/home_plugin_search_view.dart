import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../models/album_model.dart';
import '../../../models/link_model.dart';
import '../../../models/plugin_model.dart';
import '../../../providers/plugin_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/playback_settings_service.dart';
import '../../../services/plugin_service.dart';
import '../../../utils/app_router.dart';
import '../../../utils/constants.dart';
import '../../../utils/responsive_util.dart';
import '../../../widgets/album_card.dart';
import '../../../widgets/animated_pressable.dart';
import '../../../widgets/link_card.dart';
import '../../../widgets/plugin_feed_card.dart';
import '../../../widgets/skeleton_loader.dart';
import '../../hd_movies/hd_movies_screen.dart';
import '../../live_tv/live_tv_screen.dart';
import '../../plugins/desi49/desi49_explorer_screen.dart';
import '../../plugins/framextv/framextv_explorer_screen.dart';
import '../../plugins/gaiaflix/gaiaflix_explorer_screen.dart';
import '../../plugins/hotpic/hotpic_explorer_screen.dart';
import '../../plugins/kamababa/kamababa_explorer_screen.dart';
import '../../plugins/pimpbunny/pimpbunny_explorer_screen.dart';
import '../../plugins/plugin_catalog_screen.dart';
import '../../plugins/plugins_screen.dart';
import '../../plugins/pornhub/pornhub_explorer_screen.dart';
import '../../plugins/vegamovies/vegamovies_explorer_screen.dart';
import '../../plugins/wowmovie/wowmovie_explorer_screen.dart';
import '../../plugins/xhamster/xhamster_explorer_screen.dart';
import '../../profile/sub_screens/adult_content_settings_screen.dart';
import '../../study/study_home_screen.dart';

/// Systematic, Category-Wise Federated Multi-Plugin Search View
/// Queries all installed plugins in parallel and displays results
/// divided category-wise and plugin-wise with real-time smooth loading
/// and clear match / not found indicators.
class HomePluginSearchView extends StatefulWidget {
  final String searchQuery;
  final VoidCallback onClearSearch;
  final List<LinkModel> publicLinks;
  final List<AlbumModel> publicAlbums;
  final void Function(LinkModel)? onOpenLink;
  final double topPadding;
  final double bottomPadding;
  final ScrollController? scrollController;

  const HomePluginSearchView({
    super.key,
    required this.searchQuery,
    required this.onClearSearch,
    required this.publicLinks,
    required this.publicAlbums,
    this.onOpenLink,
    this.topPadding = 0.0,
    this.bottomPadding = 40.0,
    this.scrollController,
  });

  @override
  State<HomePluginSearchView> createState() => _HomePluginSearchViewState();
}

class _HomePluginSearchViewState extends State<HomePluginSearchView> {
  // Session tracking to avoid race conditions with quick typing
  int _searchSessionId = 0;
  Timer? _debounceTimer;

  // Search state across all installed plugins
  final Map<String, List<PluginMediaItem>> _pluginResults = {};
  final Map<String, bool> _pluginLoadingState = {};
  final Map<String, String?> _pluginErrors = {};

  // User Links & Albums matches
  List<LinkModel> _matchingUserLinks = [];
  List<AlbumModel> _matchingUserAlbums = [];

  // Active filter: 'all', category group (e.g., 'movies', 'user_media', 'adult', 'study', 'live_tv'),
  // or a specific plugin ID
  String _selectedFilter = 'all';

  @override
  void initState() {
    super.initState();
    _triggerFederatedSearch(widget.searchQuery);
  }

  @override
  void didUpdateWidget(covariant HomePluginSearchView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.searchQuery != widget.searchQuery) {
      _triggerFederatedSearch(widget.searchQuery);
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    super.dispose();
  }

  /// Initiates federated multi-plugin search with a short 250ms debounce
  void _triggerFederatedSearch(String rawQuery) {
    _debounceTimer?.cancel();
    final query = rawQuery.trim();

    if (query.isEmpty) {
      setState(() {
        _pluginResults.clear();
        _pluginLoadingState.clear();
        _pluginErrors.clear();
        _matchingUserLinks.clear();
        _matchingUserAlbums.clear();
      });
      return;
    }

    _debounceTimer = Timer(const Duration(milliseconds: 250), () {
      _executeSearch(query);
    });
  }

  /// Runs concurrent searches across local user media and all installed plugins
  Future<void> _executeSearch(String query) async {
    final currentSession = ++_searchSessionId;

    final pluginProv = context.read<PluginProvider>();
    final activePlugins = _getOrderedInstalledPlugins(pluginProv);

    // 1. Instant Synchronous Search for User Public Links and Albums
    final cleanQ = query.toLowerCase();
    final matchedLinks = widget.publicLinks.where((l) {
      final title = l.title.toLowerCase();
      final url = l.originalUrl.toLowerCase();
      final cat = l.category.toLowerCase();
      final desc = l.description.toLowerCase();
      return title.contains(cleanQ) ||
          url.contains(cleanQ) ||
          cat.contains(cleanQ) ||
          desc.contains(cleanQ);
    }).toList();

    final matchedAlbums = widget.publicAlbums.where((a) {
      final title = a.title.toLowerCase();
      final user = a.userName.toLowerCase();
      final desc = a.description.toLowerCase();
      return title.contains(cleanQ) ||
          user.contains(cleanQ) ||
          desc.contains(cleanQ);
    }).toList();

    if (!mounted || _searchSessionId != currentSession) return;

    setState(() {
      _matchingUserLinks = matchedLinks;
      _matchingUserAlbums = matchedAlbums;

      // Reset loading states for all plugins
      _pluginResults.clear();
      _pluginErrors.clear();
      for (final p in activePlugins) {
        _pluginLoadingState[p.id] = true;
      }
    });

    if (activePlugins.isEmpty) return;

    // 2. Fire concurrent search tasks for every installed active plugin
    for (final plugin in activePlugins) {
      PluginService.instance
          .searchContent(plugin, query, page: 1)
          .timeout(
            const Duration(seconds: 12),
            onTimeout: () => <PluginMediaItem>[],
          )
          .then((items) {
        if (!mounted || _searchSessionId != currentSession) return;

        setState(() {
          _pluginLoadingState[plugin.id] = false;
          _pluginResults[plugin.id] = items;
        });
      }).catchError((e) {
        if (!mounted || _searchSessionId != currentSession) return;

        setState(() {
          _pluginLoadingState[plugin.id] = false;
          _pluginResults[plugin.id] = [];
          _pluginErrors[plugin.id] = e.toString();
        });
      });
    }
  }

  /// Organizes installed plugins so FrameXTV and HDHub4u are first, excluding internal utility extractors
  List<PluginModel> _getOrderedInstalledPlugins(PluginProvider pluginProv) {
    final list = List<PluginModel>.from(
      pluginProv.installedPlugins.where(
        (p) =>
            p.isEnabled &&
            !p.isDailyMotion &&
            !p.isArchiveOrg &&
            !p.id.toLowerCase().contains('dailymotion') &&
            !p.id.toLowerCase().contains('archive') &&
            !p.name.toLowerCase().contains('dailymotion') &&
            !p.name.toLowerCase().contains('archive'),
      ),
    );

    // Ensure core plugins are included if enabled
    if (!list.any((p) => p.isHdhub)) {
      list.add(
        PluginService.hdhub4uOfficialPlugin.copyWith(
          isInstalled: true,
          isEnabled: true,
        ),
      );
    }
    if (!list.any((p) => p.isFrameXTV)) {
      list.add(
        PluginService.framextvOfficialPlugin.copyWith(
          isInstalled: true,
          isEnabled: true,
        ),
      );
    }

    // Sort: FrameXTV first, HDHub4u second, then systematically
    list.sort((a, b) {
      int score(PluginModel p) {
        if (p.isFrameXTV) return 0;
        if (p.isHdhub) return 1;
        if (p.isVegaMovies) return 2;
        if (p.isGaiaFlix) return 3;
        if (p.isWowMovie) return 4;
        if (p.isIptv) return 5;
        if (p.isPWStudy) return 6;
        if (p.isHotPic) return 7;
        return 10;
      }

      final sA = score(a);
      final sB = score(b);
      if (sA != sB) return sA.compareTo(sB);
      return a.cleanDisplayName.compareTo(b.cleanDisplayName);
    });

    return list;
  }

  // ── Calculation Helpers ──────────────────────────────────────────────────────

  int get _totalUserMediaCount =>
      _matchingUserLinks.length + _matchingUserAlbums.length;

  int get _totalPluginMatchesCount {
    int count = 0;
    for (final items in _pluginResults.values) {
      count += items.length;
    }
    return count;
  }

  int get _totalAllMatchesCount =>
      _totalUserMediaCount + _totalPluginMatchesCount;

  bool get _isAnyPluginStillLoading =>
      _pluginLoadingState.values.any((isLoading) => isLoading);

  int get _completedPluginsCount =>
      _pluginLoadingState.values.where((l) => !l).length;

  // ── Main UI Build ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Provider.of<ThemeProvider>(context);
    final isDesktop = ResponsiveUtil.isDesktop(context);
    final pluginProv = Provider.of<PluginProvider>(context);
    final activePlugins = _getOrderedInstalledPlugins(pluginProv);

    final matchingPlugins = activePlugins
        .where((p) => (_pluginResults[p.id]?.isNotEmpty ?? false))
        .toList();

    final noMatchPlugins = activePlugins
        .where(
          (p) =>
              !(_pluginLoadingState[p.id] ?? false) &&
              (_pluginResults[p.id]?.isEmpty ?? true),
        )
        .toList();

    return CustomScrollView(
      controller: widget.scrollController,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      scrollCacheExtent: const ScrollCacheExtent.pixels(600.0),
      slivers: [
        if (widget.topPadding > 0)
          SliverToBoxAdapter(
            child: SizedBox(height: widget.topPadding),
          ),

        // ── 1. Real-Time Status & Progress Header ──────────────────────────
        SliverToBoxAdapter(
          child: _buildSearchStatusBar(
            context,
            theme,
            activePlugins.length,
            matchingPlugins.length,
          ),
        ),

        const SliverToBoxAdapter(child: SizedBox(height: 12)),

        // ── 2. Category & Source Filter Tabs ───────────────────────────────
        SliverToBoxAdapter(
          child: _buildCategoryFilterTabs(
            context,
            theme,
            activePlugins,
          ),
        ),

        const SliverToBoxAdapter(child: SizedBox(height: 12)),

        // ── 3. Installed Plugins Match Tracker Pill List ───────────────────
        SliverToBoxAdapter(
          child: _buildPluginsMatchTracker(
            context,
            theme,
            activePlugins,
          ),
        ),

        const SliverToBoxAdapter(child: SizedBox(height: 16)),

        // ── 4. Main Results Body: Systematic Sliver Sections or Empty State ──
        if (!_isAnyPluginStillLoading && _totalAllMatchesCount == 0)
          SliverToBoxAdapter(
            child: _buildAllNotFoundView(context, theme, activePlugins),
          )
        else ...[
          ..._buildSystematicResultSlivers(
            context,
            theme,
            activePlugins,
            isDesktop,
          ),

          // Collapsible "Sources with 0 matches" summary
          if (noMatchPlugins.isNotEmpty && _selectedFilter == 'all')
            SliverToBoxAdapter(
              child: _buildNoMatchesSummaryCard(context, theme, noMatchPlugins),
            ),
        ],

        SliverToBoxAdapter(
          child: SizedBox(height: widget.bottomPadding),
        ),
      ],
    );
  }

  // ── 1. Search Status & Real-time Progress Bar ────────────────────────────────

  Widget _buildSearchStatusBar(
    BuildContext context,
    ThemeProvider theme,
    int totalPlugins,
    int matchingPluginsCount,
  ) {
    final isDark = !theme.isLightTheme;
    final isStillSearching = _isAnyPluginStillLoading;
    final totalMatches = _totalAllMatchesCount;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: theme.cardBgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isStillSearching
              ? AppColors.primary.withValues(alpha: 0.4)
              : totalMatches > 0
                  ? const Color(0xFF10B981).withValues(alpha: 0.35)
                  : theme.glassBorderColor.withValues(alpha: 0.7),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: isStillSearching
                ? AppColors.primary.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: isDark ? 0.18 : 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Status Icon
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isStillSearching
                        ? [const Color(0xFF6366F1), const Color(0xFF8B5CF6)]
                        : totalMatches > 0
                            ? [const Color(0xFF10B981), const Color(0xFF059669)]
                            : [const Color(0xFF64748B), const Color(0xFF475569)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Center(
                  child: isStillSearching
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.0,
                            valueColor: AlwaysStoppedAnimation(Colors.white),
                          ),
                        )
                      : Icon(
                          totalMatches > 0
                              ? Icons.check_rounded
                              : Icons.search_off_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                ),
              ),
              const SizedBox(width: 10),

              // Title and Subtitle
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            "Results for \"${widget.searchQuery}\"",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: theme.textPrimaryColor,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (isStillSearching)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5.5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 6,
                                  height: 6,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.3,
                                    valueColor: AlwaysStoppedAnimation(
                                      AppColors.primary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  "Scanning",
                                  style: TextStyle(
                                    color: AppColors.primary,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 1.5),
                    Text(
                      isStillSearching
                          ? "Scanning $_completedPluginsCount of $totalPlugins installed sources..."
                          : totalMatches > 0
                              ? "$totalMatches streams across $matchingPluginsCount sources"
                              : "No matches in $totalPlugins installed sources",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: theme.textSecondaryColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),

              // Clear button
              AnimatedPressable(
                scaleFactor: 0.90,
                onTap: widget.onClearSearch,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: theme.secondaryBackgroundColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: theme.glassBorderColor,
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.close_rounded,
                        size: 12,
                        color: theme.textMutedColor,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        "Clear",
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: theme.textSecondaryColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Smooth Progress Bar when searching
          if (isStillSearching) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: totalPlugins > 0
                    ? (_completedPluginsCount / totalPlugins).clamp(0.05, 1.0)
                    : null,
                minHeight: 2.5,
                backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                valueColor: AlwaysStoppedAnimation(AppColors.primary),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── 2. Category & Source Filter Tabs ─────────────────────────────────────────

  Widget _buildCategoryFilterTabs(
    BuildContext context,
    ThemeProvider theme,
    List<PluginModel> activePlugins,
  ) {
    // Count matches in high-level categories
    final moviesCount = activePlugins
        .where((p) => p.isMoviesScraper)
        .fold<int>(0, (sum, p) => sum + (_pluginResults[p.id]?.length ?? 0));

    final adultCount = activePlugins
        .where((p) => p.is18Plus)
        .fold<int>(0, (sum, p) => sum + (_pluginResults[p.id]?.length ?? 0));

    final studyCount = activePlugins
        .where((p) => p.isPWStudy)
        .fold<int>(0, (sum, p) => sum + (_pluginResults[p.id]?.length ?? 0));

    final liveTvCount = activePlugins
        .where((p) => p.isIptv)
        .fold<int>(0, (sum, p) => sum + (_pluginResults[p.id]?.length ?? 0));

    final userCount = _totalUserMediaCount;

    final categories = <_SearchCategoryTab>[
      _SearchCategoryTab(
        id: 'all',
        label: 'All Results',
        icon: Icons.dashboard_rounded,
        count: _totalAllMatchesCount,
        color: AppColors.primary,
      ),
      if (moviesCount > 0 || _isAnyPluginStillLoading)
        _SearchCategoryTab(
          id: 'movies',
          label: 'Movies & Series',
          icon: Icons.movie_filter_rounded,
          count: moviesCount,
          color: const Color(0xFF6366F1),
        ),
      if (userCount > 0)
        _SearchCategoryTab(
          id: 'user_media',
          label: 'Cloud Links & Albums',
          icon: Icons.cloud_done_rounded,
          count: userCount,
          color: const Color(0xFF0EA5E9),
        ),
      if (adultCount > 0)
        _SearchCategoryTab(
          id: 'adult',
          label: '18+ Adult',
          icon: Icons.explicit_rounded,
          count: adultCount,
          color: const Color(0xFFF43F5E),
        ),
      if (studyCount > 0)
        _SearchCategoryTab(
          id: 'study',
          label: 'Study Courses',
          icon: Icons.school_rounded,
          count: studyCount,
          color: const Color(0xFF10B981),
        ),
      if (liveTvCount > 0)
        _SearchCategoryTab(
          id: 'live_tv',
          label: 'Live Channels',
          icon: Icons.live_tv_rounded,
          count: liveTvCount,
          color: const Color(0xFFF59E0B),
        ),
    ];

    return SizedBox(
      height: 32,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final tab = categories[index];
          final isSelected = _selectedFilter == tab.id;

          return AnimatedPressable(
            scaleFactor: 0.94,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _selectedFilter = tab.id);
            },
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: isSelected
                    ? tab.color
                    : theme.cardBgColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isSelected
                      ? tab.color
                      : theme.glassBorderColor.withValues(alpha: 0.6),
                  width: 1.0,
                ),
                boxShadow: isSelected
                    ? [
                        BoxShadow(
                          color: tab.color.withValues(alpha: 0.35),
                          blurRadius: 6,
                          offset: const Offset(0, 1.5),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    tab.icon,
                    size: 13,
                    color: isSelected ? Colors.white : theme.textSecondaryColor,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    tab.label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight:
                          isSelected ? FontWeight.w800 : FontWeight.w600,
                      color: isSelected ? Colors.white : theme.textPrimaryColor,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? Colors.white.withValues(alpha: 0.25)
                          : tab.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      tab.count.toString(),
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: isSelected ? Colors.white : tab.color,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ── 3. Installed Plugins Match Tracker Pill List ─────────────────────────────

  Widget _buildPluginsMatchTracker(
    BuildContext context,
    ThemeProvider theme,
    List<PluginModel> activePlugins,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Icon(
                Icons.hub_rounded,
                size: 12,
                color: theme.textSecondaryColor,
              ),
              const SizedBox(width: 5),
              Text(
                "INSTALLED SOURCES SCANNER",
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                  color: theme.textMutedColor,
                ),
              ),
              const Spacer(),
              Text(
                "Tap to filter",
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                  color: theme.textMutedColor,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 30,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: activePlugins.length + 1, // +1 for User Links
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (context, index) {
              if (index == 0) {
                // User Links & Albums Pill
                final isSelected = _selectedFilter == 'user_media';
                final count = _totalUserMediaCount;
                return _buildSourcePill(
                  label: "My Cloud",
                  icon: Icons.cloud_done_rounded,
                  count: count,
                  isLoading: false,
                  isSelected: isSelected,
                  theme: theme,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _selectedFilter =
                          _selectedFilter == 'user_media' ? 'all' : 'user_media';
                    });
                  },
                );
              }

              final plugin = activePlugins[index - 1];
              final isLoading = _pluginLoadingState[plugin.id] ?? false;
              final count = _pluginResults[plugin.id]?.length ?? 0;
              final isSelected = _selectedFilter == plugin.id;

              return _buildSourcePill(
                label: plugin.cleanDisplayName,
                icon: _getPluginIcon(plugin),
                count: count,
                isLoading: isLoading,
                isSelected: isSelected,
                theme: theme,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _selectedFilter =
                        _selectedFilter == plugin.id ? 'all' : plugin.id;
                  });
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSourcePill({
    required String label,
    required IconData icon,
    required int count,
    required bool isLoading,
    required bool isSelected,
    required ThemeProvider theme,
    required VoidCallback onTap,
  }) {
    final hasMatches = count > 0;

    final badgeColor = isLoading
        ? const Color(0xFFD97706)
        : hasMatches
            ? const Color(0xFF059669)
            : theme.textMutedColor;

    return AnimatedPressable(
      scaleFactor: 0.94,
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected
              ? badgeColor.withValues(alpha: 0.16)
              : theme.cardBgColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected
                ? badgeColor
                : theme.glassBorderColor,
            width: isSelected ? 1.3 : 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 12,
              color: isSelected ? badgeColor : theme.textSecondaryColor,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected ? badgeColor : theme.textPrimaryColor,
              ),
            ),
            const SizedBox(width: 4),
            if (isLoading)
              const SizedBox(
                width: 9,
                height: 9,
                child: CircularProgressIndicator(
                  strokeWidth: 1.5,
                  valueColor: AlwaysStoppedAnimation(Color(0xFFF59E0B)),
                ),
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 0.5),
                decoration: BoxDecoration(
                  color: hasMatches
                      ? const Color(0xFF10B981).withValues(alpha: 0.16)
                      : const Color(0xFF64748B).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (hasMatches) ...[
                      const Icon(
                        Icons.check_rounded,
                        size: 8,
                        color: Color(0xFF10B981),
                      ),
                      const SizedBox(width: 1.5),
                    ],
                    Text(
                      hasMatches ? count.toString() : "0",
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: hasMatches
                            ? const Color(0xFF10B981)
                            : theme.textMutedColor,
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

  // ── 4. Systematic Results Sliver Sections ────────────────────────────────────

  List<Widget> _buildSystematicResultSlivers(
    BuildContext context,
    ThemeProvider theme,
    List<PluginModel> activePlugins,
    bool isDesktop,
  ) {
    final List<Widget> slivers = [];

    // Filter rules
    final showAll = _selectedFilter == 'all';
    final showUserMedia = showAll || _selectedFilter == 'user_media';

    // 1. User Cloud Media Section (if matches found)
    if (showUserMedia && _totalUserMediaCount > 0) {
      slivers.add(
        _buildSectionSliverGroup(
          context: context,
          theme: theme,
          title: "My Cloud Links & Albums",
          subtitle: "Personal and saved streams matching query",
          badgeLabel: "$_totalUserMediaCount matches",
          icon: Icons.cloud_done_rounded,
          color: const Color(0xFF0EA5E9),
          onAction: null,
          contentSlivers: _buildUserMediaSlivers(context, theme, isDesktop),
        ),
      );
    }

    // 2. Sections per matching active Plugin
    for (final plugin in activePlugins) {
      final isLoading = _pluginLoadingState[plugin.id] ?? false;
      final results = _pluginResults[plugin.id] ?? [];

      // Check if this plugin should be shown based on filter
      bool shouldShow = false;
      if (showAll) {
        shouldShow = results.isNotEmpty || isLoading;
      } else if (_selectedFilter == plugin.id) {
        shouldShow = true;
      } else if (_selectedFilter == 'movies' && plugin.isMoviesScraper) {
        shouldShow = results.isNotEmpty || isLoading;
      } else if (_selectedFilter == 'adult' && plugin.is18Plus) {
        shouldShow = results.isNotEmpty || isLoading;
      } else if (_selectedFilter == 'study' && plugin.isPWStudy) {
        shouldShow = results.isNotEmpty || isLoading;
      } else if (_selectedFilter == 'live_tv' && plugin.isIptv) {
        shouldShow = results.isNotEmpty || isLoading;
      }

      if (!shouldShow) continue;

      if (isLoading) {
        // Smooth loading skeleton for in-flight plugin
        slivers.add(
          _buildPluginLoadingSkeletonSliver(
            context,
            theme,
            plugin,
            isDesktop,
          ),
        );
      } else if (results.isNotEmpty) {
        // Plugin Results Section
        slivers.add(
          _buildSectionSliverGroup(
            context: context,
            theme: theme,
            title: plugin.cleanDisplayName,
            subtitle: "${plugin.categoryGroup} • v${plugin.version}",
            badgeLabel: "${results.length} found",
            icon: _getPluginIcon(plugin),
            color: _getPluginColor(plugin),
            actionLabel: "Explorer",
            onAction: () => _openPluginExplorer(context, plugin),
            contentSlivers: _buildPluginMediaSlivers(
              context,
              theme,
              plugin,
              results,
              isDesktop,
            ),
          ),
        );
      } else if (_selectedFilter == plugin.id) {
        // Specific isolated plugin selected, but 0 matches
        slivers.add(
          SliverToBoxAdapter(
            child: _buildSinglePluginNotFound(context, theme, plugin),
          ),
        );
      }
    }

    return slivers;
  }

  // ── Sliver Section Container with Header ────────────────────────────────────

  Widget _buildSectionSliverGroup({
    required BuildContext context,
    required ThemeProvider theme,
    required String title,
    required String subtitle,
    required String badgeLabel,
    required IconData icon,
    required Color color,
    required List<Widget> contentSlivers,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final isDark = !theme.isLightTheme;

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
      sliver: DecoratedSliver(
        decoration: BoxDecoration(
          color: theme.cardBgColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: theme.glassBorderColor,
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.20 : 0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        sliver: SliverMainAxisGroup(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 9),
                child: Row(
                  children: [
                    // Source Icon Container
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: color.withValues(alpha: 0.4),
                          width: 0.9,
                        ),
                      ),
                      child: Center(
                        child: Icon(icon, color: color, size: 15),
                      ),
                    ),
                    const SizedBox(width: 9),

                    // Source Title & Subtitle (Takes remaining available width without clipping)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: theme.textPrimaryColor,
                              letterSpacing: -0.1,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              color: theme.textSecondaryColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Right Side: Match Count Badge + Optional Explorer Action
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: color.withValues(alpha: 0.35),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            badgeLabel,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: color,
                            ),
                          ),
                        ),
                        if (actionLabel != null && onAction != null) ...[
                          const SizedBox(width: 6),
                          AnimatedPressable(
                            scaleFactor: 0.92,
                            onTap: onAction,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3.5,
                              ),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(
                                  color: color.withValues(alpha: 0.25),
                                  width: 0.8,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    actionLabel,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: color,
                                    ),
                                  ),
                                  const SizedBox(width: 1),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 12,
                                    color: color,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Divider(
                height: 1,
                thickness: 0.7,
                color: theme.glassBorderColor,
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.all(10),
              sliver: SliverMainAxisGroup(slivers: contentSlivers),
            ),
          ],
        ),
      ),
    );
  }

  // ── Sliver Grids for Plugin Media & User Links ───────────────────────────────

  List<Widget> _buildPluginMediaSlivers(
    BuildContext context,
    ThemeProvider theme,
    PluginModel plugin,
    List<PluginMediaItem> items,
    bool isDesktop,
  ) {
    final crossAxisCount = isDesktop ? 4 : 2;

    return [
      SliverGrid(
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final item = items[index];
            return PluginFeedCard(
              key: ValueKey('search_${plugin.id}_${item.id}_$index'),
              item: item,
              plugin: plugin,
              inGrid: true,
              showPluginBadge: false,
            );
          },
          childCount: items.length,
          addAutomaticKeepAlives: false,
        ),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: isDesktop ? 0.62 : 0.58,
        ),
      ),
    ];
  }

  List<Widget> _buildUserMediaSlivers(
    BuildContext context,
    ThemeProvider theme,
    bool isDesktop,
  ) {
    return [
      if (_matchingUserAlbums.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              "Matching Albums (${_matchingUserAlbums.length})",
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: theme.textSecondaryColor,
              ),
            ),
          ),
        ),
        SliverGrid(
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              final album = _matchingUserAlbums[index];
              return AlbumCard(
                key: ValueKey('search_album_${album.id}'),
                album: album,
              );
            },
            childCount: _matchingUserAlbums.length,
            addAutomaticKeepAlives: false,
          ),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: isDesktop ? 3 : 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.85,
          ),
        ),
        if (_matchingUserLinks.isNotEmpty)
          const SliverToBoxAdapter(child: SizedBox(height: 14)),
      ],
      if (_matchingUserLinks.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              "Matching Video Links (${_matchingUserLinks.length})",
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: theme.textSecondaryColor,
              ),
            ),
          ),
        ),
        SliverList.separated(
          itemCount: _matchingUserLinks.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final link = _matchingUserLinks[index];
            return LinkCard(
              key: ValueKey('search_link_${link.id}'),
              link: link,
            );
          },
        ),
      ],
    ];
  }

  // ── Smooth In-Flight Loading Skeleton ────────────────────────────────────────

  Widget _buildPluginLoadingSkeletonSliver(
    BuildContext context,
    ThemeProvider theme,
    PluginModel plugin,
    bool isDesktop,
  ) {
    final crossAxisCount = isDesktop ? 4 : 2;
    return _buildSectionSliverGroup(
      context: context,
      theme: theme,
      title: plugin.cleanDisplayName,
      subtitle: "Searching in real-time...",
      badgeLabel: "Scanning",
      icon: _getPluginIcon(plugin),
      color: const Color(0xFFF59E0B),
      contentSlivers: [
        SliverGrid(
          delegate: SliverChildBuilderDelegate(
            (context, index) => const SkeletonPluginFeedCard(),
            childCount: crossAxisCount,
            addAutomaticKeepAlives: false,
          ),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: isDesktop ? 0.62 : 0.58,
          ),
        ),
      ],
    );
  }

  // ── "Not Found" State for Single Isolated Plugin ─────────────────────────────

  Widget _buildSinglePluginNotFound(
    BuildContext context,
    ThemeProvider theme,
    PluginModel plugin,
  ) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: theme.cardBgColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: theme.glassBorderColor.withValues(alpha: 0.7),
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: const Color(0xFF64748B).withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: const Center(
              child: Icon(
                Icons.search_off_rounded,
                size: 26,
                color: Color(0xFF64748B),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            "No Matches in ${plugin.name}",
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: theme.textPrimaryColor,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "No video streams matching \"${widget.searchQuery}\" were found in this plugin source.",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: theme.textSecondaryColor,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: () => setState(() => _selectedFilter = 'all'),
                icon: const Icon(Icons.arrow_back_rounded, size: 14),
                label: const Text("View All Results"),
              ),
              ElevatedButton.icon(
                onPressed: () => _openPluginExplorer(context, plugin),
                icon: const Icon(Icons.explore_rounded, size: 14),
                label: const Text("Explore Plugin Catalog"),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── 5. Collapsible / Summary of Sources with 0 Matches ──────────────────────

  Widget _buildNoMatchesSummaryCard(
    BuildContext context,
    ThemeProvider theme,
    List<PluginModel> noMatchPlugins,
  ) {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: theme.surfaceColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.glassBorderColor,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 14,
                color: theme.textMutedColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  "SOURCES SCANNED WITH NO MATCHES (${noMatchPlugins.length})",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: theme.textMutedColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: noMatchPlugins.map((p) {
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3.5,
                ),
                decoration: BoxDecoration(
                  color: theme.secondaryBackgroundColor,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: theme.glassBorderColor.withValues(alpha: 0.6),
                    width: 0.7,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _getPluginIcon(p),
                      size: 11,
                      color: theme.textMutedColor,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      p.cleanDisplayName,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: theme.textSecondaryColor,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      "(0)",
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: theme.textMutedColor,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // ── 6. Complete "All Not Found" Empty State View ─────────────────────────────

  Widget _buildAllNotFoundView(
    BuildContext context,
    ThemeProvider theme,
    List<PluginModel> activePlugins,
  ) {
    final isDark = !theme.isLightTheme;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: theme.cardBgColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: theme.glassBorderColor.withValues(alpha: 0.8),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Glowing Illustration
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  AppColors.primary.withValues(alpha: 0.2),
                  const Color(0xFFF43F5E).withValues(alpha: 0.1),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.35),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.2),
                  blurRadius: 16,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Center(
              child: Icon(
                Icons.manage_search_rounded,
                size: 34,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(height: 18),

          Text(
            "No Results Found",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: theme.textPrimaryColor,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "We scanned through all ${activePlugins.length} installed plugins and your personal library, but couldn't find any stream matching \"${widget.searchQuery}\".",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: theme.textSecondaryColor,
              height: 1.45,
            ),
          ),

          const SizedBox(height: 20),

          // Audited Plugin Sources Chip Grid
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.secondaryBackgroundColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: theme.glassBorderColor,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "SCANNED SOURCES (0 MATCHES)",
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: theme.textMutedColor,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: activePlugins.map((p) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: theme.cardBgColor,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: theme.glassBorderColor,
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _getPluginIcon(p),
                            size: 11,
                            color: theme.textMutedColor,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            p.cleanDisplayName,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: theme.textSecondaryColor,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.close_rounded,
                            size: 10,
                            color: Color(0xFFEF4444),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Search Suggestions
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.2),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.lightbulb_outline_rounded,
                      size: 14,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      "Search Suggestions",
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                _buildTipBullet(theme, "Try broader keywords (e.g. 'Action' or 'Avatar')"),
                _buildTipBullet(theme, "Double check spelling of title or character name"),
                _buildTipBullet(theme, "Browse Plugins Store to install more content providers"),
              ],
            ),
          ),

          const SizedBox(height: 22),

          // Action Buttons
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: widget.onClearSearch,
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.textPrimaryColor,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.clear_all_rounded, size: 16),
                label: const Text(
                  "Clear Search",
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              ElevatedButton.icon(
                onPressed: () => AppRouter.push(
                  context,
                  const PluginsScreen(),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.extension_rounded, size: 16),
                label: const Text(
                  "Plugins Store",
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTipBullet(ThemeProvider theme, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "• ",
            style: TextStyle(fontSize: 11, color: theme.textSecondaryColor),
          ),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11,
                height: 1.35,
                color: theme.textSecondaryColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Open Plugin Explorer Screen ──────────────────────────────────────────────

  Future<void> _openPluginExplorer(
    BuildContext context,
    PluginModel plugin,
  ) async {
    HapticFeedback.lightImpact();

    // Adult Content Protection Check
    if (plugin.is18Plus && PlaybackSettingsService.hideAdultContent) {
      if (!context.mounted) return;
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: AppColors.glassBorder),
          ),
          title: const Row(
            children: [
              Icon(Icons.lock_rounded, color: Color(0xFFFF1744)),
              SizedBox(width: 8),
              Text(
                "Adult Content Hidden",
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: const Text(
            "Adult content is currently hidden in your app settings. Would you like to adjust Adult Content settings to view this source?",
            style: TextStyle(fontSize: 13),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF1744),
                foregroundColor: Colors.white,
              ),
              child: const Text("Settings"),
            ),
          ],
        ),
      );

      if (proceed == true && context.mounted) {
        AppRouter.push(context, const AdultContentSettingsScreen());
      }
      return;
    }

    Widget destination;
    if (plugin.isHdhub) {
      destination = const HdMoviesScreen();
    } else if (plugin.isFrameXTV) {
      destination = const FrameXTVExplorerScreen();
    } else if (plugin.isWowMovie) {
      destination = const WowMovieExplorerScreen();
    } else if (plugin.isVegaMovies) {
      destination = const VegaMoviesExplorerScreen();
    } else if (plugin.isGaiaFlix) {
      destination = const GaiaFlixExplorerScreen();
    } else if (plugin.isHotPic) {
      destination = const HotPicExplorerScreen();
    } else if (plugin.isKamaBaba) {
      destination = const KamaBabaExplorerScreen();
    } else if (plugin.isDesi49) {
      destination = const Desi49ExplorerScreen();
    } else if (plugin.isPornhub) {
      destination = const PornhubExplorerScreen();
    } else if (plugin.isXHamster) {
      destination = const XHamsterExplorerScreen();
    } else if (plugin.isPimpbunny) {
      destination = const PimpbunnyExplorerScreen();
    } else if (plugin.isPWStudy) {
      destination = const StudyHomeScreen();
    } else if (plugin.isIptv) {
      destination = const LiveTvScreen();
    } else {
      destination = PluginCatalogScreen(plugin: plugin);
    }

    if (context.mounted) {
      await AppRouter.push(context, destination);
    }
  }

  // ── Icon and Color Helpers ───────────────────────────────────────────────────

  IconData _getPluginIcon(PluginModel plugin) {
    if (plugin.isFrameXTV) return Icons.movie_filter_rounded;
    if (plugin.isHdhub) return Icons.hd_rounded;
    if (plugin.isVegaMovies) return Icons.local_movies_rounded;
    if (plugin.isGaiaFlix) return Icons.video_library_rounded;
    if (plugin.isWowMovie) return Icons.ondemand_video_rounded;
    if (plugin.isHotPic) return Icons.photo_library_rounded;
    if (plugin.isKamaBaba ||
        plugin.isDesi49 ||
        plugin.isPornhub ||
        plugin.isXHamster ||
        plugin.isPimpbunny) {
      return Icons.play_circle_fill_rounded;
    }
    if (plugin.isPWStudy) return Icons.school_rounded;
    if (plugin.isIptv) return Icons.live_tv_rounded;
    return Icons.extension_rounded;
  }

  Color _getPluginColor(PluginModel plugin) {
    if (plugin.isFrameXTV) return const Color(0xFF6366F1);
    if (plugin.isHdhub) return const Color(0xFF8B5CF6);
    if (plugin.isVegaMovies) return const Color(0xFF3B82F6);
    if (plugin.isGaiaFlix) return const Color(0xFF06B6D4);
    if (plugin.isWowMovie) return const Color(0xFF10B981);
    if (plugin.isHotPic) return const Color(0xFFEC4899);
    if (plugin.is18Plus) return const Color(0xFFF43F5E);
    if (plugin.isPWStudy) return const Color(0xFF10B981);
    if (plugin.isIptv) return const Color(0xFFF59E0B);
    return AppColors.primary;
  }
}

/// Helper model for category tab chips
class _SearchCategoryTab {
  final String id;
  final String label;
  final IconData icon;
  final int count;
  final Color color;

  const _SearchCategoryTab({
    required this.id,
    required this.label,
    required this.icon,
    required this.count,
    required this.color,
  });
}

/// Shimmer card placeholder for loading plugins with identical structured proportions
class SkeletonPluginFeedCard extends StatelessWidget {
  const SkeletonPluginFeedCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.glassBorder.withValues(alpha: 0.5)),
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
            padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: const [
                ShimmerBox(width: double.infinity, height: 12),
                SizedBox(height: 5),
                ShimmerBox(width: 90, height: 10),
                SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ShimmerBox(width: 45, height: 10),
                    Row(
                      children: [
                        ShimmerBox(width: 22, height: 22, borderRadius: 6),
                        SizedBox(width: 4),
                        ShimmerBox(width: 22, height: 22, borderRadius: 6),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
