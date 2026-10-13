import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../models/channel_model.dart';
import '../../models/link_model.dart';
import '../../models/album_model.dart';
import '../../providers/link_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/album_provider.dart';
import '../../providers/favourite_channels_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/direct_chat_provider.dart';
import '../../services/cloudflare_db_service.dart';
import '../../services/watch_history_service.dart';
import '../../utils/constants.dart';
import '../../utils/responsive_util.dart';
import '../../widgets/link_card.dart';
import '../../widgets/album_card.dart';
import '../../widgets/edit_link_dialog.dart';
import '../../widgets/skeleton_loader.dart';
import '../../widgets/fast_network_image.dart';
import '../../widgets/in_app_notification.dart';
import '../live_tv/live_tv_player_screen.dart';
import '../live_tv/live_tv_screen.dart';
import '../albums/albums_screen.dart';
import '../profile/sub_screens/extracted_links_screen.dart';
import '../player/video_player_screen.dart';
import '../watch_party/watch_party_lobby_screen.dart';
import '../chat/direct_chat_list_screen.dart';
import '../hd_movies/hd_movies_screen.dart';
import '../hd_movies/widgets/hd_episode_quality_sheet.dart';
import '../../models/hd_media_model.dart';
import '../../providers/plugin_provider.dart';
import '../../services/hd_movies_service.dart';
import '../study/study_home_screen.dart';
import '../plugins/plugins_screen.dart';
import '../plugins/hotpic/hotpic_explorer_screen.dart';
import '../plugins/kamababa/kamababa_explorer_screen.dart';
import '../plugins/vegamovies/vegamovies_explorer_screen.dart';
import '../plugins/vegamovies/vegamovies_detail_screen.dart';
import '../../services/vegamovies_service.dart';
import '../../models/vegamovies_model.dart';
import '../plugins/gaiaflix/gaiaflix_explorer_screen.dart';
import '../plugins/gaiaflix/gaiaflix_detail_screen.dart';
import '../../services/gaiaflix_service.dart';
import '../../models/gaiaflix_model.dart';
import 'history_screen.dart';

class HomeFeedScreen extends StatefulWidget {
  final void Function(int)? onSelectTab;
  const HomeFeedScreen({super.key, this.onSelectTab});

  @override
  State<HomeFeedScreen> createState() => _HomeFeedScreenState();
}

class _HomeFeedScreenState extends State<HomeFeedScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ValueNotifier<bool> _headerVisibleNotifier = ValueNotifier<bool>(true);
  double _lastScrollOffset = 0;
  Timer? _scrollStopTimer;

  // â”€â”€ Public Feed Pinning â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  final CloudflareDbService _dbService = CloudflareDbService.instance;
  List<String> _pinnedFeedIds = [];
  StreamSubscription<List<String>>? _pinnedSub;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    // Subscribe to pinned public feed IDs from database
    _pinnedSub = _dbService.getPinnedPublicFeedItemIdsStream().listen((ids) {
      if (mounted) setState(() => _pinnedFeedIds = ids);
    });
  }

  void _onScroll() {
    final offset = _scrollController.offset;
    final delta = offset - _lastScrollOffset;
    _lastScrollOffset = offset;

    _scrollStopTimer?.cancel();

    // Hide header + bottom bar when scrolling down, show when scrolling up
    if (delta > 4 && _headerVisibleNotifier.value && offset > 60) {
      _headerVisibleNotifier.value = false;
      scrollBarVisible.value = false;
    } else if (delta < -4 && !_headerVisibleNotifier.value) {
      _headerVisibleNotifier.value = true;
      scrollBarVisible.value = true;
    }

    // Smoothly reappear header & bottom bar when scroll pauses!
    _scrollStopTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted && !_headerVisibleNotifier.value) {
        _headerVisibleNotifier.value = true;
        scrollBarVisible.value = true;
      }
    });
  }

  void _triggerExtract(BuildContext context, link) async {
    final provider = context.read<LinkProvider>();
    InAppNotification.show(
      context,
      title: "Extracting Stream",
      message: "Extracting direct MP4 stream URL...",
      type: NotificationType.info,
    );
    final result = await provider.extractMp4ForLink(link);
    if (context.mounted) {
      InAppNotification.show(
        context,
        title: result.success ? "Extraction Complete" : "Extraction Failed",
        message: result.message,
        type: result.success ? NotificationType.success : NotificationType.error,
      );
    }
  }

  void _openPlayer(BuildContext context, LinkModel link) {
    Navigator.push(
      context,
      VideoPlayerScreen.route(link: link),
    );
  }

  void _openChannel(BuildContext context, ChannelModel channel) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LiveTvPlayerScreen(
          channel: channel,
          channelList: context
              .read<FavouriteChannelsProvider>()
              .favourites,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _scrollStopTimer?.cancel();
    _pinnedSub?.cancel();
    _searchController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _confirmDeleteLink(BuildContext context, LinkModel item) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          "Delete Uploaded Link?",
          style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
        ),
        content: Text(
          "Are you sure you want to delete '${item.title}'? This action cannot be undone.",
          style: TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            child: Text("Cancel", style: TextStyle(color: AppColors.textMuted)),
            onPressed: () => Navigator.pop(ctx),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text("Delete", style: TextStyle(color: Colors.white)),
            onPressed: () {
              Navigator.pop(ctx);
              context.read<LinkProvider>().deleteLink(item.id);
              context.read<AlbumProvider>().removeCachedLinkFromAlbums(item.id);
              InAppNotification.show(
                context,
                title: "Link Deleted",
                message: "Link has been deleted from public feed.",
                type: NotificationType.info,
              );
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final linkProvider = context.watch<LinkProvider>();
    final authUser = context.watch<AuthProvider>().userModel;
    final isAdmin = context.watch<AuthProvider>().isAdmin;
    final publicLinks = linkProvider.filteredPublicLinks;
    final history = linkProvider.watchHistoryLinks.take(10).toList();

    final favouriteChannels =
        context.watch<FavouriteChannelsProvider>().favourites;
    final albumProvider = context.watch<AlbumProvider>();
    final theme = context.watch<ThemeProvider>();
    final isDesktop = ResponsiveUtil.isDesktop(context);
    final bool isSearchActive = linkProvider.searchQuery.isNotEmpty ||
        (_isSearching && _searchController.text.trim().isNotEmpty);

    // Filter root public albums (excluding sub-albums) by search query if active and deduplicate by ID
    final Set<String> seenAlbumIds = {};
    final List<AlbumModel> filteredPublicAlbums = [];
    for (final album in albumProvider.getFilteredRootPublicAlbums(linkProvider.allRawLinks)) {
      if (!seenAlbumIds.contains(album.id)) {
        seenAlbumIds.add(album.id);
        if (linkProvider.searchQuery.isNotEmpty) {
          final query = linkProvider.searchQuery.toLowerCase();
          final matches = album.title.toLowerCase().contains(query) ||
              album.userName.toLowerCase().contains(query) ||
              album.description.toLowerCase().contains(query);
          if (matches) filteredPublicAlbums.add(album);
        } else {
          filteredPublicAlbums.add(album);
        }
      }
    }

    // Sort: Pinned items bubble to TOP
    final sortedLinks = [...publicLinks];
    sortedLinks.sort((a, b) {
      final aPinned = _pinnedFeedIds.contains(a.id);
      final bPinned = _pinnedFeedIds.contains(b.id);
      if (aPinned && !bPinned) return -1;
      if (!aPinned && bPinned) return 1;
      if (aPinned && bPinned) {
        return _pinnedFeedIds.indexOf(a.id).compareTo(_pinnedFeedIds.indexOf(b.id));
      }
      return 0;
    });

    final sortedAlbums = [...filteredPublicAlbums];
    sortedAlbums.sort((a, b) {
      final aPinned = _pinnedFeedIds.contains(a.id);
      final bPinned = _pinnedFeedIds.contains(b.id);
      if (aPinned && !bPinned) return -1;
      if (!aPinned && bPinned) return 1;
      if (aPinned && bPinned) {
        return _pinnedFeedIds.indexOf(a.id).compareTo(_pinnedFeedIds.indexOf(b.id));
      }
      return 0;
    });

    // Build interleaved feed items (videos + public albums)
    final List<_FeedEntry> feedEntries = [];
    int linkIdx = 0;
    int albumIdx = 0;
    while (linkIdx < sortedLinks.length || albumIdx < sortedAlbums.length) {
      for (int i = 0; i < 3 && linkIdx < sortedLinks.length; i++) {
        feedEntries.add(_FeedEntry(link: sortedLinks[linkIdx++]));
      }
      if (albumIdx < sortedAlbums.length) {
        feedEntries.add(_FeedEntry(album: sortedAlbums[albumIdx++]));
      }
      if (linkIdx >= sortedLinks.length && albumIdx < sortedAlbums.length) {
        feedEntries.add(_FeedEntry(album: sortedAlbums[albumIdx++]));
      }
    }

    final int columns = ResponsiveUtil.getFeedGridColumns(context);
    final double hPad = ResponsiveUtil.horizontalPadding(context);

    return PopScope(
      canPop: !_isSearching && linkProvider.searchQuery.isEmpty && _searchController.text.trim().isEmpty,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_isSearching || linkProvider.searchQuery.isNotEmpty || _searchController.text.trim().isNotEmpty) {
          FocusScope.of(context).unfocus();
          setState(() {
            _isSearching = false;
            _searchController.clear();
          });
          linkProvider.setSearchQuery("");
        }
      },
      child: Scaffold(
        backgroundColor: theme.backgroundColor,
        body: SafeArea(
          child: Stack(
          children: [
            // ── Scrollable Feed ──────────────────────────────────────────
            NotificationListener<ScrollNotification>(
              onNotification: (scrollNotification) {
                if (scrollNotification is ScrollEndNotification) {
                  _scrollStopTimer?.cancel();
                  _scrollStopTimer = Timer(const Duration(milliseconds: 150), () {
                    if (mounted && !_headerVisibleNotifier.value) {
                      _headerVisibleNotifier.value = true;
                      scrollBarVisible.value = true;
                    }
                  });
                }
                return false;
              },
              child: CustomScrollView(
                scrollCacheExtent: const ScrollCacheExtent.pixels(1000.0),
                controller: _scrollController,
                slivers: [
                // Spacer for normal top header on mobile, or compact top spacing on desktop
                SliverToBoxAdapter(child: SizedBox(height: isDesktop ? 16 : 70)),

                // ── Stationary Desktop Category Pills Bar ──────────────────
                if (isDesktop && !isSearchActive)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: AppConstants.categories.map((cat) {
                            final isSelected = linkProvider.selectedCategory == cat;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: GestureDetector(
                                  onTap: () => linkProvider.setCategory(cat),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? AppColors.primary
                                          : theme.cardBgColor,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: isSelected
                                            ? AppColors.secondary
                                            : theme.glassBorderColor,
                                        width: isSelected ? 1.4 : 1.0,
                                      ),
                                      boxShadow: isSelected ? AppColors.glowShadow : null,
                                    ),
                                    child: Text(
                                      cat,
                                      style: TextStyle(
                                        color: isSelected ? Colors.white : AppColors.textSecondary,
                                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ),

                // ── Instagram-Style Story Bar (YouTube & Live TV Channels) ──
                if (!isSearchActive)
                  const SliverToBoxAdapter(
                    child: _InstagramStoryBar(),
                  ),

                // ── Quick Feature Navigation Grid (Albums & My Recent Added) ──
                if (!isSearchActive) ...[
                  SliverToBoxAdapter(
                    child: _HomeNavigationGrid(onSelectTab: widget.onSelectTab),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 4)),
                ],


                // ── Favourite Channels Section ──────────────────────────────
                if (!isSearchActive && favouriteChannels.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: _SectionHeader(
                      icon: Icons.favorite_rounded,
                      title: "Favourite Channels",
                      subtitle: "${favouriteChannels.length} saved channels",
                      color: const Color(0xFFF43F5E),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 110,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.only(left: 14, right: 6),
                        itemCount: favouriteChannels.length,
                        itemBuilder: (context, index) {
                          final ch = favouriteChannels[index];
                          return _FavChannelCard(
                            channel: ch,
                            onTap: () => _openChannel(context, ch),
                          );
                        },
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 6)),
                ],

                // ── History Section ──────────────────────────────────────────
                if (!isSearchActive && history.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: _SectionHeader(
                      icon: Icons.history_rounded,
                      title: "Recently Viewed",
                      subtitle: "${history.length} recent streams",
                      color: const Color(0xFF818CF8),
                      actionLabel: "History",
                      actionIcon: Icons.history_rounded,
                      onViewAll: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const HistoryScreen(),
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 220,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.only(left: 14, right: 6),
                        itemCount: history.length,
                        itemBuilder: (context, index) => _HorizontalCard(
                          link: history[index],
                          badge: "RECENT",
                          badgeIcon: Icons.history_rounded,
                          badgeColor: const Color(0xFF818CF8),
                          onTap: () => _openPlayer(context, history[index]),
                        ),
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 6)),
                ],

                // ── All Links / Search Results Section Header ────────────────────────
                SliverToBoxAdapter(
                  child: _SectionHeader(
                    icon: isSearchActive ? Icons.search_rounded : Icons.public_rounded,
                    title: isSearchActive ? "Search Results" : "Public Feed",
                    subtitle: isSearchActive
                        ? "Showing ${publicLinks.length} items matching '${linkProvider.searchQuery}'"
                        : "${publicLinks.length} items • Fresh Stream Mix",
                    color: const Color(0xFF38BDF8),
                    actionLabel: isSearchActive ? null : "Shuffle",
                    actionIcon: isSearchActive ? null : Icons.shuffle_rounded,
                    onViewAll: isSearchActive
                        ? null
                        : () {
                            context.read<LinkProvider>().shufflePublicFeed();
                            InAppNotification.show(
                              context,
                              title: "Randomized Feed",
                              message: "Public Feed shuffled with fresh random links!",
                              type: NotificationType.info,
                            );
                          },
                  ),
                ),

                // ── Public Feed List (Video Links + Public Albums Interspersed) ──
                if (linkProvider.isLoading && publicLinks.isEmpty && filteredPublicAlbums.isEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate(
                        const [
                          SkeletonLinkCard(),
                          SkeletonAlbumCard(),
                          SkeletonLinkCard(),
                          SkeletonLinkCard(),
                        ],
                      ),
                    ),
                  )
                else if (feedEntries.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: isDesktop ? hPad : 16,
                        vertical: isDesktop ? 32 : 36,
                      ),
                      child: Center(
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 540),
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
                          decoration: BoxDecoration(
                            color: AppColors.cardBg,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: AppColors.glassBorder,
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.shadowColor,
                                blurRadius: 20,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    colors: [
                                      const Color(0xFF38BDF8).withValues(alpha: 0.2),
                                      const Color(0xFF0284C7).withValues(alpha: 0.08),
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  border: Border.all(
                                    color: const Color(0xFF38BDF8).withValues(alpha: 0.35),
                                    width: 1.2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF38BDF8).withValues(alpha: 0.2),
                                      blurRadius: 16,
                                      spreadRadius: 1,
                                    ),
                                  ],
                                ),
                                child: const Center(
                                  child: Icon(
                                    Icons.play_circle_outline_rounded,
                                    size: 32,
                                    color: Color(0xFF38BDF8),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                "No items available in '${linkProvider.selectedCategory}'",
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.2,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                "Explore HD Movies, stream Live TV channels, or extract your own video streams to get started.",
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 13,
                                  height: 1.45,
                                ),
                              ),
                              const SizedBox(height: 22),
                              Wrap(
                                spacing: 12,
                                runSpacing: 10,
                                alignment: WrapAlignment.center,
                                children: [
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFE50914),
                                      foregroundColor: Colors.white,
                                      elevation: 4,
                                      shadowColor: const Color(0xFFE50914).withValues(alpha: 0.4),
                                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                    ),
                                    icon: const Icon(Icons.movie_filter_rounded, size: 18),
                                    label: const Text(
                                      "HD Movies",
                                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                    ),
                                    onPressed: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(builder: (_) => const HdMoviesScreen()),
                                    ),
                                  ),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFFF8C00),
                                      foregroundColor: Colors.white,
                                      elevation: 4,
                                      shadowColor: const Color(0xFFFF8C00).withValues(alpha: 0.4),
                                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                    ),
                                    icon: const Icon(Icons.live_tv_rounded, size: 18),
                                    label: const Text(
                                      "Live TV",
                                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                    ),
                                    onPressed: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(builder: (_) => const LiveTvScreen()),
                                    ),
                                  ),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF6366F1),
                                      foregroundColor: Colors.white,
                                      elevation: 4,
                                      shadowColor: const Color(0xFF6366F1).withValues(alpha: 0.4),
                                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                    ),
                                    icon: const Icon(Icons.extension_rounded, size: 18),
                                    label: const Text(
                                      "Plugins",
                                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                    ),
                                    onPressed: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(builder: (_) => const PluginsScreen()),
                                    ),
                                  ),
                                  if (linkProvider.selectedCategory != "All")
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(0xFF38BDF8),
                                        side: const BorderSide(color: Color(0xFF38BDF8), width: 1.2),
                                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                      ),
                                      icon: const Icon(Icons.refresh_rounded, size: 17),
                                      label: const Text(
                                        "Show All",
                                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                      ),
                                      onPressed: () => linkProvider.setCategory("All"),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                else if (columns > 1)
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 8),
                    sliver: SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: 16,
                        mainAxisSpacing: 16,
                        mainAxisExtent: ResponsiveUtil.getFeedCardMainAxisExtent(context),
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final entry = feedEntries[index];
                          Widget child;
                          if (entry.link != null) {
                            final item = entry.link!;
                            final isPinned = _pinnedFeedIds.contains(item.id);
                            final isOwner = item.userId == authUser.uid;
                            child = LinkCard(
                              link: item,
                              inGrid: true,
                              isOwner: isOwner,
                              showManagementOptions: isOwner,
                              onExtractTap: () => _triggerExtract(context, item),
                              onEditTap: isOwner ? () => showEditLinkDialog(context, item) : null,
                              onDeleteTap: isOwner ? () => _confirmDeleteLink(context, item) : null,
                              showPublicPinOption: isAdmin,
                              isPublicPinned: isPinned,
                              onTogglePublicPin: isAdmin
                                  ? () => _togglePinFeedItem(context, item.id)
                                  : null,
                            );
                          } else {
                            final album = entry.album!;
                            final isPinned = _pinnedFeedIds.contains(album.id);
                            child = AlbumCard(
                              album: album,
                              isGrid: true,
                              showPublicPinOption: isAdmin,
                              isPublicPinned: isPinned,
                              onTogglePublicPin: isAdmin
                                  ? () => _togglePinFeedItem(context, album.id)
                                  : null,
                            );
                          }
                          return _FeedItemAnimator(
                            index: index,
                            child: child,
                          );
                        },
                        childCount: feedEntries.length,
                        addAutomaticKeepAlives: true,
                        addRepaintBoundaries: true,
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final entry = feedEntries[index];
                          Widget child;
                          if (entry.link != null) {
                            final item = entry.link!;
                            final isPinned = _pinnedFeedIds.contains(item.id);
                            final isOwner = item.userId == authUser.uid;
                            child = LinkCard(
                              link: item,
                              isOwner: isOwner,
                              showManagementOptions: isOwner,
                              onExtractTap: () => _triggerExtract(context, item),
                              onEditTap: isOwner ? () => showEditLinkDialog(context, item) : null,
                              onDeleteTap: isOwner ? () => _confirmDeleteLink(context, item) : null,
                              showPublicPinOption: isAdmin,
                              isPublicPinned: isPinned,
                              onTogglePublicPin: isAdmin
                                  ? () => _togglePinFeedItem(context, item.id)
                                  : null,
                            );
                          } else {
                            final album = entry.album!;
                            final isPinned = _pinnedFeedIds.contains(album.id);
                            child = Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: AlbumCard(
                                album: album,
                                showPublicPinOption: isAdmin,
                                isPublicPinned: isPinned,
                                onTogglePublicPin: isAdmin
                                    ? () => _togglePinFeedItem(context, album.id)
                                    : null,
                              ),
                            );
                          }
                          return _FeedItemAnimator(
                            index: index,
                            child: child,
                          );
                        },
                        childCount: feedEntries.length,
                        addAutomaticKeepAlives: true,
                        addRepaintBoundaries: true,
                      ),
                    ),
                  ),

                const SliverToBoxAdapter(child: SizedBox(height: 20)),
              ],
            ),
          ),

            // ── Standard Full-Width Top Header (Mobile Only) ────────
            if (!isDesktop)
              ValueListenableBuilder<bool>(
                valueListenable: _headerVisibleNotifier,
                builder: (context, isHeaderVisible, child) {
                  return AnimatedPositioned(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeInOut,
                    top: isHeaderVisible ? 0 : -75,
                    left: 0,
                    right: 0,
                    child: child!,
                  );
                },
                child: ClipRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                    child: Container(
                      height: 62,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      decoration: BoxDecoration(
                        color: theme.backgroundColor.withValues(alpha: 0.82),
                        border: Border(
                          bottom: BorderSide(
                            color: AppColors.glassBorderHighlight,
                            width: 1.0,
                          ),
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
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
                                    key: const ValueKey('search_active'),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 2),
                                      child: Row(
                                        children: [
                                          Padding(
                                            padding: const EdgeInsets.only(left: 2, right: 8),
                                            child: Icon(
                                              Icons.search_rounded,
                                              color: theme.primaryColor,
                                              size: 20,
                                            ),
                                          ),
                                          Expanded(
                                            child: TextField(
                                              controller: _searchController,
                                              autofocus: true,
                                              onChanged: (val) {
                                                setState(() {
                                                  linkProvider.setSearchQuery(val);
                                                });
                                                if (val.trim().isNotEmpty &&
                                                    _scrollController.hasClients &&
                                                    _scrollController.offset > 0) {
                                                  _scrollController.animateTo(
                                                    0,
                                                    duration: const Duration(milliseconds: 250),
                                                    curve: Curves.easeOut,
                                                  );
                                                }
                                              },
                                              style: TextStyle(
                                                color: AppColors.textPrimary,
                                                fontSize: 14,
                                                fontWeight: FontWeight.w500,
                                              ),
                                              decoration: InputDecoration(
                                                hintText: "Search videos, MP4 links, albums...",
                                                hintStyle: TextStyle(
                                                  color: AppColors.textMuted,
                                                  fontSize: 13,
                                                ),
                                                border: InputBorder.none,
                                                enabledBorder: InputBorder.none,
                                                focusedBorder: InputBorder.none,
                                                isDense: true,
                                                contentPadding: const EdgeInsets.symmetric(vertical: 6),
                                              ),
                                            ),
                                          ),
                                          if (_searchController.text.isNotEmpty)
                                            GestureDetector(
                                              onTap: () {
                                                _searchController.clear();
                                                linkProvider.setSearchQuery("");
                                                setState(() {});
                                              },
                                              child: Padding(
                                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                                child: Icon(
                                                  Icons.close_rounded,
                                                  color: AppColors.textMuted,
                                                  size: 18,
                                                ),
                                              ),
                                            ),
                                          const SizedBox(width: 4),
                                          GestureDetector(
                                            onTap: () {
                                              FocusScope.of(context).unfocus();
                                              setState(() {
                                                _isSearching = false;
                                                _searchController.clear();
                                              });
                                              linkProvider.setSearchQuery("");
                                            },
                                            child: Padding(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                              child: Text(
                                                "Cancel",
                                                style: TextStyle(
                                                  color: theme.primaryColor,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                : KeyedSubtree(
                                    key: const ValueKey('header_normal'),
                                    child: Row(
                                      children: [
                                        const _StylishHeyEVTitle(),
                                        const Spacer(),
                                        // Search Button
                                        GestureDetector(
                                          onTap: () => setState(() => _isSearching = true),
                                          child: Container(
                                            width: 38,
                                            height: 38,
                                            margin: const EdgeInsets.only(right: 8),
                                            decoration: BoxDecoration(
                                              color: theme.cardBgColor,
                                              borderRadius: BorderRadius.circular(12),
                                              border: Border.all(
                                                color: theme.glassBorderColor,
                                                width: 1.0,
                                              ),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: theme.primaryColor.withValues(alpha: 0.12),
                                                  blurRadius: 8,
                                                  offset: const Offset(0, 2),
                                                ),
                                              ],
                                            ),
                                            child: Center(
                                              child: Icon(
                                                Icons.search_rounded,
                                                color: theme.primaryColor,
                                                size: 20,
                                              ),
                                            ),
                                          ),
                                        ),
                                        // Direct Chat Button with Realtime Unread Count Badge
                                        Consumer<DirectChatProvider>(
                                          builder: (context, chatProv, _) {
                                            final unreadCount = chatProv.getTotalUnreadCount(authUser.uid);
                                            return GestureDetector(
                                              onTap: () {
                                                Navigator.of(context).push(
                                                  MaterialPageRoute(
                                                    builder: (_) => const DirectChatListScreen(),
                                                  ),
                                                );
                                              },
                                              child: Stack(
                                                clipBehavior: Clip.none,
                                                children: [
                                                  Container(
                                                    width: 38,
                                                    height: 38,
                                                    decoration: BoxDecoration(
                                                      color: theme.cardBgColor,
                                                      borderRadius: BorderRadius.circular(12),
                                                      border: Border.all(
                                                        color: theme.glassBorderColor,
                                                        width: 1.0,
                                                      ),
                                                      boxShadow: [
                                                        BoxShadow(
                                                          color: theme.primaryColor.withValues(alpha: 0.12),
                                                          blurRadius: 8,
                                                          offset: const Offset(0, 2),
                                                        ),
                                                      ],
                                                    ),
                                                    child: Center(
                                                      child: Icon(
                                                        Icons.chat_bubble_rounded,
                                                        color: theme.primaryColor,
                                                        size: 19,
                                                      ),
                                                    ),
                                                  ),
                                                  if (unreadCount > 0)
                                                    Positioned(
                                                      top: -2,
                                                      right: -2,
                                                      child: Container(
                                                        constraints: const BoxConstraints(
                                                          minWidth: 18,
                                                          minHeight: 18,
                                                        ),
                                                        padding: EdgeInsets.symmetric(
                                                          horizontal: unreadCount > 9 ? 5 : 2,
                                                          vertical: 1,
                                                        ),
                                                        decoration: BoxDecoration(
                                                          color: const Color(0xFFEF4444),
                                                          shape: unreadCount > 9 ? BoxShape.rectangle : BoxShape.circle,
                                                          borderRadius: unreadCount > 9 ? BorderRadius.circular(10) : null,
                                                          border: Border.all(
                                                            color: theme.backgroundColor,
                                                            width: 1.5,
                                                          ),
                                                          boxShadow: [
                                                            BoxShadow(
                                                              color: const Color(0xFFEF4444).withValues(alpha: 0.55),
                                                              blurRadius: 6,
                                                              offset: const Offset(0, 1),
                                                            ),
                                                          ],
                                                        ),
                                                        alignment: Alignment.center,
                                                        child: Text(
                                                          unreadCount > 99 ? "99+" : "$unreadCount",
                                                          textAlign: TextAlign.center,
                                                          style: const TextStyle(
                                                            color: Colors.white,
                                                            fontSize: 9.5,
                                                            fontWeight: FontWeight.w900,
                                                            height: 1.0,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            );
                                          },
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
              ),
            ],
          ),
      ),
    ),
  );
}

  void _togglePinFeedItem(BuildContext context, String itemId) async {
    try {
      await _dbService.togglePinPublicFeedItem(itemId);
      final isPinned = !_pinnedFeedIds.contains(itemId);
      if (context.mounted) {
        InAppNotification.show(
          context,
          title: isPinned ? "📌 Pinned to Top!" : "Unpinned",
          message: isPinned
              ? "This item will appear at the top of the Public Feed."
              : "Item removed from pinned top.",
          type: NotificationType.success,
        );
      }
    } catch (e) {
      if (context.mounted) {
        InAppNotification.show(
          context,
          title: "Error",
          message: "Failed to update pin: $e",
          type: NotificationType.error,
        );
      }
    }
  }
}

// â”€â”€ Feed Entry Data Class â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class _FeedEntry {
  final LinkModel? link;
  final AlbumModel? album;
  _FeedEntry({this.link, this.album}) : assert(link != null || album != null);
}

// â”€â”€ Staggered Fade+Slide Animation Wrapper â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class _FeedItemAnimator extends StatefulWidget {
  final int index;
  final Widget child;
  const _FeedItemAnimator({required this.index, required this.child});

  @override
  State<_FeedItemAnimator> createState() => _FeedItemAnimatorState();
}

class _FeedItemAnimatorState extends State<_FeedItemAnimator>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;
  Animation<double>? _opacity;
  Animation<Offset>? _slide;

  @override
  void initState() {
    super.initState();
    // Only animate the first 6 items on initial mount to ensure butter-smooth 60/120fps scrolling
    if (widget.index < 6) {
      final delay = Duration(milliseconds: widget.index * 35);
      _ctrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 240),
      );
      _opacity = CurvedAnimation(parent: _ctrl!, curve: Curves.easeOut);
      _slide = Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero)
          .animate(CurvedAnimation(parent: _ctrl!, curve: Curves.easeOutQuad));
      Future.delayed(delay, () {
        if (mounted && _ctrl != null) _ctrl!.forward();
      });
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_ctrl == null || _opacity == null || _slide == null) {
      return RepaintBoundary(child: widget.child);
    }
    return RepaintBoundary(
      child: FadeTransition(
        opacity: _opacity!,
        child: SlideTransition(
          position: _slide!,
          child: widget.child,
        ),
      ),
    );
  }
}

// ── Section Header Widget ──────────────────────────────────────────────
class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback? onViewAll;
  final String? actionLabel;
  final IconData? actionIcon;
  final bool isTrailingActionIcon;
  final EdgeInsetsGeometry? padding;

  const _SectionHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    this.onViewAll,
    this.actionLabel = "View All",
    this.actionIcon,
    this.isTrailingActionIcon = false,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding ?? const EdgeInsets.fromLTRB(16, 16, 16, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  color.withValues(alpha: 0.25),
                  color.withValues(alpha: 0.08),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: color.withValues(alpha: 0.35),
                width: 1,
              ),
            ),
            child: Center(
              child: Icon(icon, color: color, size: 16),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
                if (subtitle.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitle,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w400,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (onViewAll != null && ((actionLabel != null && actionLabel!.isNotEmpty) || actionIcon != null))
            GestureDetector(
              onTap: onViewAll,
              child: Container(
                padding: (actionLabel != null && actionLabel!.isNotEmpty)
                    ? const EdgeInsets.symmetric(horizontal: 12, vertical: 6)
                    : const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular((actionLabel != null && actionLabel!.isNotEmpty) ? 18 : 12),
                  border: Border.all(
                    color: color.withValues(alpha: 0.35),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.1),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (actionIcon != null && !isTrailingActionIcon) ...[
                      Icon(actionIcon, color: color, size: (actionLabel != null && actionLabel!.isNotEmpty) ? 13 : 18),
                      if (actionLabel != null && actionLabel!.isNotEmpty) const SizedBox(width: 5),
                    ],
                    if (actionLabel != null && actionLabel!.isNotEmpty)
                      Text(
                        actionLabel!,
                        style: TextStyle(
                          color: color,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    if (actionIcon != null && isTrailingActionIcon) ...[
                      if (actionLabel != null && actionLabel!.isNotEmpty) const SizedBox(width: 4),
                      Icon(actionIcon, color: color, size: (actionLabel != null && actionLabel!.isNotEmpty) ? 16 : 18),
                    ] else if (actionIcon == null && (actionLabel != null && actionLabel!.isNotEmpty)) ...[
                      const SizedBox(width: 4),
                      Icon(Icons.chevron_right_rounded, color: color, size: 15),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Portrait Scroll Card Widget (Recently Viewed History) ────────────
class _HorizontalCard extends StatefulWidget {
  final LinkModel link;
  final String badge;
  final IconData? badgeIcon;
  final Color badgeColor;
  final VoidCallback onTap;

  const _HorizontalCard({
    required this.link,
    required this.badge,
    this.badgeIcon,
    required this.badgeColor,
    required this.onTap,
  });

  @override
  State<_HorizontalCard> createState() => _HorizontalCardState();
}

class _HorizontalCardState extends State<_HorizontalCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final link = widget.link;
    final hasThumb = link.thumbnailUrl.isNotEmpty;

    // Retrieve cached watch progress from memory
    final entry = WatchHistoryService.getCachedEntry(
      link.id,
      originalUrl: link.originalUrl,
    );
    final progressPct = entry?.watchProgressPercentage ?? 0.0;
    final hasProgress = progressPct > 2.0 && progressPct < 96.0;

    // Formatted duration string
    String durationStr = '';
    if (entry != null && entry.totalDurationMs > 0) {
      final secs = (entry.totalDurationMs / 1000).round();
      final m = secs ~/ 60;
      final s = secs % 60;
      final h = m ~/ 60;
      final remM = m % 60;
      durationStr = h > 0
          ? '$h:${remM.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}'
          : '$m:${s.toString().padLeft(2, '0')}';
    } else if (link.duration != null && link.duration!.trim().isNotEmpty) {
      durationStr = link.duration!.trim();
    }

    final displayTitle = link.cleanTitle.isNotEmpty ? link.cleanTitle : link.title;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _isHovered ? 1.025 : 1.0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: Container(
            width: 136,
            height: 206,
            margin: const EdgeInsets.only(right: 12, bottom: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: AppColors.cardBg,
              border: Border.all(
                color: _isHovered
                    ? const Color(0xFF818CF8).withValues(alpha: 0.6)
                    : AppColors.glassBorder,
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: _isHovered
                      ? const Color(0xFF818CF8).withValues(alpha: 0.22)
                      : AppColors.shadowColor,
                  blurRadius: _isHovered ? 14 : 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // 1. Portrait Thumbnail / Cover
                  hasThumb
                      ? FastNetworkImage(
                          imageUrl: link.thumbnailUrl,
                          fit: BoxFit.cover,
                          memCacheWidth: 400,
                        )
                      : _PlaceholderThumb(
                          color: widget.badgeColor,
                          title: displayTitle,
                        ),

                  // 2. Multi-Stop Gradient Scrim (Cinematic Contrast)
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.45),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.65),
                            Colors.black.withValues(alpha: 0.95),
                          ],
                          stops: const [0.0, 0.32, 0.65, 1.0],
                        ),
                      ),
                    ),
                  ),

                  // 3. Top Badges
                  // Top-Left: Status / Resume / History Pill
                  Positioned(
                    top: 7,
                    left: 7,
                    child: hasProgress
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 3),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF818CF8), Color(0xFF6366F1)],
                              ),
                              borderRadius: BorderRadius.circular(6),
                              boxShadow: const [
                                BoxShadow(
                                    color: Colors.black45,
                                    blurRadius: 4,
                                    offset: Offset(0, 1)),
                              ],
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.play_arrow_rounded,
                                    color: Colors.white, size: 10),
                                SizedBox(width: 2),
                                Text(
                                  "RESUME",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 3),
                            decoration: BoxDecoration(
                              color: widget.badgeColor.withValues(alpha: 0.9),
                              borderRadius: BorderRadius.circular(6),
                              boxShadow: const [
                                BoxShadow(
                                    color: Colors.black45,
                                    blurRadius: 4,
                                    offset: Offset(0, 1)),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  widget.badgeIcon ?? Icons.history_rounded,
                                  color: Colors.white,
                                  size: 10,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  widget.badge,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),

                  // Top-Right: Duration / HD Tag
                  if (durationStr.isNotEmpty || link.isExtracted)
                    Positioned(
                      top: 7,
                      right: 7,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.2),
                            width: 0.6,
                          ),
                        ),
                        child: Text(
                          durationStr.isNotEmpty ? durationStr : "HD",
                          style: TextStyle(
                            color: durationStr.isNotEmpty
                                ? Colors.white
                                : const Color(0xFF38BDF8),
                            fontSize: 8.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),

                  // 4. Center Frosted Play Icon
                  Center(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: _isHovered ? 40 : 36,
                      height: _isHovered ? 40 : 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _isHovered
                            ? const Color(0xFF818CF8).withValues(alpha: 0.9)
                            : Colors.black.withValues(alpha: 0.5),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.4),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.4),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),

                  // 5. Bottom Metadata Block (Title + Watch Progress / Category)
                  Positioned(
                    bottom: 8,
                    left: 8,
                    right: 8,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          displayTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                            letterSpacing: 0.1,
                            shadows: [
                              Shadow(
                                  color: Colors.black,
                                  blurRadius: 4,
                                  offset: Offset(0, 1)),
                            ],
                          ),
                        ),
                        if (hasProgress) ...[
                          const SizedBox(height: 5),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: LinearProgressIndicator(
                              value: (progressPct / 100.0).clamp(0.0, 1.0),
                              minHeight: 3,
                              backgroundColor: Colors.white24,
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                  Color(0xFF818CF8)),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                "${progressPct.toInt()}% watched",
                                style: const TextStyle(
                                  color: Color(0xFF818CF8),
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (durationStr.isNotEmpty)
                                Text(
                                  durationStr,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.6),
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                            ],
                          ),
                        ] else ...[
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(
                                Icons.play_circle_outline_rounded,
                                size: 10,
                                color: Colors.white.withValues(alpha: 0.6),
                              ),
                              const SizedBox(width: 3),
                              Expanded(
                                child: Text(
                                  link.category.isNotEmpty &&
                                          link.category != 'Other'
                                      ? link.category
                                      : 'Stream',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.65),
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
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

// ── Placeholder Thumbnail ─────────────────────────────────────────────
class _PlaceholderThumb extends StatelessWidget {
  final Color color;
  final String? title;
  const _PlaceholderThumb({required this.color, this.title});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF1E1E2E),
            color.withValues(alpha: 0.25),
            const Color(0xFF0F0F1A),
          ],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                shape: BoxShape.circle,
                border: Border.all(
                  color: color.withValues(alpha: 0.3),
                  width: 1,
                ),
              ),
              child: Icon(
                Icons.movie_creation_outlined,
                color: color,
                size: 26,
              ),
            ),
            if (title != null && title!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  title!,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.7),
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Favourite Channel Card ────────────────────────────────────────────
class _FavChannelCard extends StatefulWidget {
  final ChannelModel channel;
  final VoidCallback onTap;

  const _FavChannelCard({required this.channel, required this.onTap});

  @override
  State<_FavChannelCard> createState() => _FavChannelCardState();
}

class _FavChannelCardState extends State<_FavChannelCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          transform: _isHovered
              ? Matrix4.translationValues(0.0, -3.0, 0.0)
              : Matrix4.identity(),
          width: 106,
          margin: const EdgeInsets.only(right: 12, bottom: 4),
          decoration: BoxDecoration(
            color: _isHovered ? AppColors.surfaceLight : AppColors.cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _isHovered
                  ? Colors.orangeAccent.withValues(alpha: 0.8)
                  : AppColors.glassBorder,
              width: _isHovered ? 1.4 : 0.8,
            ),
            boxShadow: [
              BoxShadow(
                color: _isHovered
                    ? Colors.orange.withValues(alpha: 0.25)
                    : AppColors.shadowColor,
                blurRadius: _isHovered ? 12 : 6,
                offset: _isHovered ? const Offset(0, 5) : const Offset(0, 3),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.glassBorder,
                            width: 0.8,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: FastNetworkImage(
                            imageUrl: widget.channel.logoUrl,
                            width: 46,
                            height: 46,
                            memCacheWidth: 100,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.channel.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _isHovered ? Colors.orangeAccent : AppColors.textPrimary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFF2A2A), Color(0xFFB70000)],
                      ),
                      borderRadius: BorderRadius.circular(5),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.redAccent.withValues(alpha: 0.4),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.circle, color: Colors.white, size: 3.5),
                        SizedBox(width: 2.5),
                        Text(
                          "LIVE",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 7.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.4,
                          ),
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
    );
  }
}

// ── Quick Feature Navigation Grid Widget ─────────────────────────────
class _HomeNavigationGrid extends StatefulWidget {
  final void Function(int)? onSelectTab;
  const _HomeNavigationGrid({this.onSelectTab});

  @override
  State<_HomeNavigationGrid> createState() => _HomeNavigationGridState();
}

class _HomeNavigationGridState extends State<_HomeNavigationGrid> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final albumProvider = context.watch<AlbumProvider>();
    final linkProvider = context.watch<LinkProvider>();
    final isDesktop = ResponsiveUtil.isDesktop(context);
    final double hPad = ResponsiveUtil.horizontalPadding(context);
    final width = MediaQuery.sizeOf(context).width;

    final allAlbumsSet = <String>{
      ...albumProvider.publicAlbums.map((a) => a.id),
      ...albumProvider.userAlbums.map((a) => a.id),
    };
    final userAlbumCount = allAlbumsSet.length;
    final extractedCount = linkProvider.uploadedLinks.isNotEmpty
        ? linkProvider.uploadedLinks.length
        : linkProvider.extractedVideos.length;

    final pluginProv = context.watch<PluginProvider>();
    final isPWStudyActive = pluginProv.isPluginActive('in.stream.pwstudy') ||
        pluginProv.activePlugins.any((p) => p.isPWStudy);

    // 1. Primary 2 Default Feature Cards (HD Movies & Direct Chats)
    final hdMoviesCard = _BigFeatureCard(
      title: "HD Movies",
      subtitle: "4K & 1080p Streams",
      icon: Icons.movie_filter_rounded,
      badgeText: "Direct CDN",
      gradientColors: const [Color(0xFFE50914)],
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const HdMoviesScreen(),
          ),
        );
      },
    );

    final directChatsCard = _BigFeatureCard(
      title: "Direct Chats",
      subtitle: "E2EE Encrypted",
      icon: Icons.chat_rounded,
      badgeText: "Chat & Call",
      gradientColors: const [Color(0xFF38BDF8)],
      onTap: () {
        if (widget.onSelectTab != null) {
          widget.onSelectTab!(1);
        } else {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const DirectChatListScreen(),
            ),
          );
        }
      },
    );

    // 2. Extra Feature Cards (Revealed on View More)
    final pwCoursesCard = _BigFeatureCard(
      title: "PW Courses",
      subtitle: "Live Batches & DPPs",
      icon: Icons.school_rounded,
      badgeText: "PW Live",
      gradientColors: const [Color(0xFF6366F1)],
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const StudyHomeScreen(),
          ),
        );
      },
    );

    final albumsCard = _BigFeatureCard(
      title: "Albums",
      subtitle: "$userAlbumCount Collections",
      icon: Icons.folder_special_rounded,
      badgeText: "Public & Private",
      gradientColors: const [Color(0xFF8B5CF6)],
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const AlbumsScreen(),
          ),
        );
      },
    );

    final recentAddedCard = _BigFeatureCard(
      title: "Recent Added",
      subtitle: "$extractedCount Extracted",
      icon: Icons.flash_on_rounded,
      badgeText: "Direct MP4s",
      gradientColors: const [Color(0xFF10B981)],
      onTap: () {
        if (widget.onSelectTab != null) {
          widget.onSelectTab!(8);
        } else {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const ExtractedLinksScreen(),
            ),
          );
        }
      },
    );

    final watchPartyCard = _BigFeatureCard(
      title: "Watch Party",
      subtitle: "Live Stream Sync",
      icon: Icons.groups_rounded,
      badgeText: "Party Room",
      gradientColors: const [Color(0xFFF97316)],
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const WatchPartyLobbyScreen(),
          ),
        );
      },
    );

    final liveTvCard = _BigFeatureCard(
      title: "Live TV Channels",
      subtitle: "300+ Live Channels",
      icon: Icons.live_tv_rounded,
      badgeText: "Live Stream",
      gradientColors: const [Color(0xFFFF8C00)],
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const LiveTvScreen(),
          ),
        );
      },
    );

    final pluginsCard = _BigFeatureCard(
      title: "Plugins & Extensions",
      subtitle: "Community Scrapers",
      icon: Icons.extension_rounded,
      badgeText: "Public Git",
      gradientColors: const [Color(0xFF6366F1)],
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const PluginsScreen(),
          ),
        );
      },
    );

    final allDesktopFeatures = [
      hdMoviesCard,
      directChatsCard,
      if (isPWStudyActive) pwCoursesCard,
      albumsCard,
      recentAddedCard,
      watchPartyCard,
      liveTvCard,
      pluginsCard,
    ];

    if (isDesktop) {
      final int cols = width >= 1500 ? 7 : (width >= 1050 ? 4 : 3);
      final displayedFeatures = _isExpanded
          ? allDesktopFeatures
          : [hdMoviesCard, directChatsCard];

      return Padding(
        padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionHeader(
              icon: Icons.dashboard_customize_rounded,
              title: "Quick Access & Features",
              subtitle: _isExpanded
                  ? "All 7 features & direct shortcuts"
                  : "Quick access features & shortcuts",
              color: const Color(0xFF38BDF8),
              actionLabel: null,
              actionIcon: _isExpanded
                  ? Icons.keyboard_arrow_up_rounded
                  : Icons.keyboard_arrow_down_rounded,
              isTrailingActionIcon: true,
              padding: const EdgeInsets.fromLTRB(0, 8, 0, 10),
              onViewAll: () => setState(() => _isExpanded = !_isExpanded),
            ),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: displayedFeatures.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: _isExpanded ? cols : 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                mainAxisExtent: 114,
              ),
              itemBuilder: (context, index) => displayedFeatures[index],
            ),
          ],
        ),
      );
    }

    // ── Mobile Responsive Layout (Default 2 Cards + View More Toggle) ──
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeader(
            icon: Icons.widgets_rounded,
            title: "Quick Library & Features",
            subtitle: "Access saved collections & shortcuts",
            color: const Color(0xFF38BDF8),
            actionLabel: null,
            actionIcon: _isExpanded
                ? Icons.keyboard_arrow_up_rounded
                : Icons.keyboard_arrow_down_rounded,
            isTrailingActionIcon: true,
            padding: const EdgeInsets.fromLTRB(2, 8, 2, 10),
            onViewAll: () {
              setState(() => _isExpanded = !_isExpanded);
            },
          ),

          // Default Row: 1. HD Movies + 2. Direct Chats
          Row(
            children: [
              Expanded(child: hdMoviesCard),
              const SizedBox(width: 10),
              Expanded(child: directChatsCard),
            ],
          ),

          // Expandable Remaining Features Section
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 260),
            crossFadeState: _isExpanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: const SizedBox.shrink(),
            secondChild: Column(
              children: [
                const SizedBox(height: 10),
                if (isPWStudyActive) ...[
                  Row(
                    children: [
                      Expanded(child: pwCoursesCard),
                      const SizedBox(width: 10),
                      Expanded(child: albumsCard),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: recentAddedCard),
                      const SizedBox(width: 10),
                      Expanded(child: watchPartyCard),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: liveTvCard),
                    ],
                  ),
                ] else ...[
                  Row(
                    children: [
                      Expanded(child: albumsCard),
                      const SizedBox(width: 10),
                      Expanded(child: recentAddedCard),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: watchPartyCard),
                      const SizedBox(width: 10),
                      Expanded(child: liveTvCard),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                // Collapse icon button at bottom when expanded
                Center(
                  child: GestureDetector(
                    onTap: () {
                      setState(() => _isExpanded = false);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceLight.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.glassBorder, width: 1),
                      ),
                      child: Icon(
                        Icons.keyboard_arrow_up_rounded,
                        color: AppColors.textSecondary,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _BigFeatureCard extends StatefulWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final String badgeText;
  final List<Color> gradientColors;
  final VoidCallback onTap;

  const _BigFeatureCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.badgeText,
    required this.gradientColors,
    required this.onTap,
  });

  @override
  State<_BigFeatureCard> createState() => _BigFeatureCardState();
}

class _BigFeatureCardState extends State<_BigFeatureCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final color = widget.gradientColors.first;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          transform: _isHovered
              ? Matrix4.translationValues(0.0, -3.0, 0.0)
              : Matrix4.identity(),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: AppColors.cardBg,
            border: Border.all(
              color: _isHovered
                  ? color.withValues(alpha: 0.8)
                  : AppColors.glassBorder,
              width: _isHovered ? 1.4 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: _isHovered
                    ? color.withValues(alpha: 0.25)
                    : AppColors.shadowColor,
                blurRadius: _isHovered ? 14 : 8,
                offset: _isHovered ? const Offset(0, 6) : const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: color.withValues(alpha: 0.4),
                        width: 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: color.withValues(alpha: 0.15),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: Center(
                      child: Icon(widget.icon, color: color, size: 18),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: color.withValues(alpha: 0.35),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      widget.badgeText,
                      style: TextStyle(
                        color: color,
                        fontSize: 9.0,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _isHovered ? color : AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      letterSpacing: 0.1,
                    ),
                  ),
                  const SizedBox(height: 1.5),
                  Text(
                    widget.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}


// ── Instagram-Style Story Bar Component ──────────────────────────────
class _InstagramStoryBar extends StatefulWidget {
  const _InstagramStoryBar();

  @override
  State<_InstagramStoryBar> createState() => _InstagramStoryBarState();
}

class _InstagramStoryBarState extends State<_InstagramStoryBar> {
  List<HdMediaItem> _featuredMovies = [];
  bool _isLoading = true;
  List<VegaMovieItem> _vegaFeaturedMovies = [];
  bool _isLoadingVega = false;
  bool _hasFetchedVega = false;
  List<GaiaFlixItem> _gaiaFeaturedMovies = [];
  bool _isLoadingGaia = false;
  bool _hasFetchedGaia = false;

  @override
  void initState() {
    super.initState();
    _loadFeaturedMovies();
  }

  @override
  void didUpdateWidget(covariant _InstagramStoryBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _loadFeaturedMovies();
  }

  String _cleanStoryTitle(String title) {
    var t = title.replaceAll(RegExp(r'^Download\s+', caseSensitive: false), '').trim();
    final match = RegExp(r'^(.*?\(\d{4}\))').firstMatch(t);
    if (match != null) {
      return match.group(1)!.trim();
    }
    return t;
  }

  Future<void> _loadFeaturedMovies() async {
    try {
      final movies = await HdMoviesService.instance.fetchCatalog(page: 1, category: 'All');
      if (mounted) {
        setState(() {
          _featuredMovies = movies.take(5).toList();
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadVegaMovies() async {
    if (_isLoadingVega) return;
    _isLoadingVega = true;
    try {
      final movies = await VegaMoviesService.instance.fetchMovies(page: 1);
      if (mounted) {
        setState(() {
          _vegaFeaturedMovies = movies.take(5).toList();
          _isLoadingVega = false;
          _hasFetchedVega = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingVega = false;
          _hasFetchedVega = true;
        });
      }
    }
  }

  Future<void> _loadGaiaMovies() async {
    if (_isLoadingGaia) return;
    _isLoadingGaia = true;
    try {
      final movies = await GaiaFlixService.instance.fetchTrending(page: 1);
      if (mounted) {
        setState(() {
          _gaiaFeaturedMovies = movies.take(5).toList();
          _isLoadingGaia = false;
          _hasFetchedGaia = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingGaia = false;
          _hasFetchedGaia = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pluginProv = context.watch<PluginProvider>();
    final isHotPicActive = pluginProv.isPluginActive('com.community.hotpic') ||
        pluginProv.activePlugins.any((p) => p.isHotPic);
    final isKamaBabaActive = pluginProv.isPluginActive('com.community.kamababa') ||
        pluginProv.activePlugins.any((p) => p.isKamaBaba);
    final isPWStudyActive = pluginProv.isPluginActive('in.stream.pwstudy') ||
        pluginProv.activePlugins.any((p) => p.isPWStudy);
    final isVegaMoviesActive = pluginProv.isPluginActive('in.stream.vegamovies') ||
        pluginProv.activePlugins.any((p) => p.isVegaMovies) ||
        pluginProv.installedPlugins.any((p) => p.isVegaMovies && p.isEnabled);
    final isGaiaFlixActive = pluginProv.isPluginActive('in.stream.gaiaflix') ||
        pluginProv.activePlugins.any((p) => p.isGaiaFlix) ||
        pluginProv.installedPlugins.any((p) => p.isGaiaFlix && p.isEnabled);

    if (isVegaMoviesActive && !_hasFetchedVega && !_isLoadingVega) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadVegaMovies();
      });
    }

    if (isGaiaFlixActive && !_hasFetchedGaia && !_isLoadingGaia) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadGaiaMovies();
      });
    }

    return Container(
      height: 114,
      margin: const EdgeInsets.only(top: 6, bottom: 8),
      child: ListView(
        clipBehavior: Clip.none,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
        children: [
          // 1. Watch Party Story Avatar (PARTY Badge)
          _StoryAvatar(
            title: "Party",
            icon: Icons.groups_rounded,
            badgeText: "PARTY",
            badgeGradientColors: const [Color(0xFF8B5CF6), Color(0xFFEC4899)],
            gradientColors: const [Color(0xFF8B5CF6), Color(0xFFEC4899)],
            isParty: true,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const WatchPartyLobbyScreen(),
                ),
              );
            },
          ),

          // 2. HD Movies Story Avatar (HD Badge)
          _StoryAvatar(
            title: "HD Movies",
            icon: Icons.movie_filter_rounded,
            badgeText: "HD",
            badgeGradientColors: const [Color(0xFFE50914), Color(0xFFFF5252)],
            gradientColors: const [Color(0xFFE50914), Color(0xFFFF5252)],
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const HdMoviesScreen(),
                ),
              );
            },
          ),

          // 3. VegaMovies Story Avatar (VEGA Badge) - Shown when VegaMovies is installed & active
          if (isVegaMoviesActive)
            _StoryAvatar(
              title: "VegaMovies",
              icon: Icons.movie_creation_rounded,
              badgeText: "VEGA",
              badgeGradientColors: const [Color(0xFFE50914), Color(0xFFFF3366)],
              gradientColors: const [
                Color(0xFFE50914),
                Color(0xFFFF3366),
                Color(0xFFFF8C00),
              ],
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const VegaMoviesExplorerScreen(),
                  ),
                );
              },
            ),

          // 3b. GaiaFlix Story Avatar (GAIA Badge) - Shown when GaiaFlix is installed & active
          if (isGaiaFlixActive)
            _StoryAvatar(
              title: "GaiaFlix",
              icon: Icons.movie_creation_rounded,
              badgeText: "GAIA",
              badgeGradientColors: const [Color(0xFF6366F1), Color(0xFFE50914)],
              gradientColors: const [
                Color(0xFF6366F1),
                Color(0xFF8B5CF6),
                Color(0xFFE50914),
              ],
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const GaiaFlixExplorerScreen(),
                  ),
                );
              },
            ),

          // 4. HotPic Story Avatar (18+ Badge)
          if (isHotPicActive)
            _StoryAvatar(
              title: "HotPic",
              icon: Icons.local_fire_department_rounded,
              badgeText: "18+",
              badgeGradientColors: const [Color(0xFFFF1744), Color(0xFFFF8C00)],
              gradientColors: const [
                Color(0xFFFF1744),
                Color(0xFFFF5252),
                Color(0xFFFF8C00),
              ],
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const HotPicExplorerScreen(),
                  ),
                );
              },
            ),

          // 5. KamaBaba Story Avatar (18+ Badge)
          if (isKamaBabaActive)
            _StoryAvatar(
              title: "KamaBaba",
              icon: Icons.whatshot_rounded,
              badgeText: "18+",
              badgeGradientColors: const [Color(0xFFFF6D00), Color(0xFFFF3D00)],
              gradientColors: const [
                Color(0xFFFF6D00),
                Color(0xFFFF9100),
                Color(0xFFFF3D00),
              ],
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const KamaBabaExplorerScreen(),
                  ),
                );
              },
            ),

          // 6. PW Study Story Avatar (STUDY Badge) - Only visible when PW Study plugin is installed & active
          if (isPWStudyActive)
            _StoryAvatar(
              title: "PW Study",
              icon: Icons.school_rounded,
              badgeText: "STUDY",
              badgeGradientColors: const [Color(0xFF6366F1), Color(0xFF8B5CF6)],
              gradientColors: const [Color(0xFF6366F1), Color(0xFF8B5CF6)],
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const StudyHomeScreen(),
                  ),
                );
              },
            ),

          // 7. Top VegaMovies Stories (VEGA Badge) - Shown when VegaMovies is installed & active
          if (isVegaMoviesActive && _vegaFeaturedMovies.isNotEmpty)
            ..._vegaFeaturedMovies.map((movie) {
              return _StoryAvatar(
                title: _cleanStoryTitle(movie.title),
                imageUrl: VegaMoviesService.getDisplayPosterUrl(movie.posterUrl),
                isMovie: true,
                badgeText: "VEGA",
                badgeGradientColors: const [
                  Color(0xFFE50914),
                  Color(0xFFFF3366),
                ],
                gradientColors: const [
                  Color(0xFFE50914),
                  Color(0xFFFF3366),
                  Color(0xFFFF8C00),
                ],
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => VegaMovieDetailScreen(movie: movie),
                    ),
                  );
                },
              );
            }),

          // 7b. Top GaiaFlix Stories (GAIA Badge) - Shown when GaiaFlix is installed & active
          if (isGaiaFlixActive && _gaiaFeaturedMovies.isNotEmpty)
            ..._gaiaFeaturedMovies.map((item) {
              return _StoryAvatar(
                title: item.displayTitle,
                imageUrl: item.posterUrl,
                isMovie: true,
                badgeText: "GAIA",
                badgeGradientColors: const [
                  Color(0xFF6366F1),
                  Color(0xFFE50914),
                ],
                gradientColors: const [
                  Color(0xFF6366F1),
                  Color(0xFF8B5CF6),
                  Color(0xFFE50914),
                ],
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => GaiaFlixDetailScreen(item: item),
                    ),
                  );
                },
              );
            }),

          // 8. Top 5 HD Movies (HD Badge)
          if (_isLoading && _featuredMovies.isEmpty)
            ...List.generate(
              5,
              (index) => const Padding(
                padding: EdgeInsets.only(right: 12),
                child: Column(
                  children: [
                    ShimmerBox(width: 58, height: 58, borderRadius: 29),
                    SizedBox(height: 6),
                    ShimmerBox(width: 48, height: 10, borderRadius: 5),
                  ],
                ),
              ),
            )
          else
            ..._featuredMovies.map((movie) {
              return _StoryAvatar(
                title: movie.title,
                imageUrl: movie.posterUrl,
                isMovie: true,
                badgeText: "HD",
                badgeGradientColors: const [
                  Color(0xFFE50914),
                  Color(0xFFFF5252),
                ],
                gradientColors: const [
                  Color(0xFFE50914),
                  Color(0xFFFF3366),
                  Color(0xFFFF8C00),
                ],
                onTap: () {
                  HdEpisodeQualitySheet.show(context, movie);
                },
              );
            }),
        ],
      ),
    );
  }
}

// ── Instagram Story Avatar Item Widget ───────────────────────────────
class _StoryAvatar extends StatefulWidget {
  final String title;
  final IconData? icon;
  final String? imageUrl;
  final List<Color> gradientColors;
  final List<Color>? badgeGradientColors;
  final bool isParty;
  final bool isMovie;
  final String? badgeText;
  final VoidCallback onTap;

  const _StoryAvatar({
    required this.title,
    this.icon,
    this.imageUrl,
    required this.gradientColors,
    this.badgeGradientColors,
    this.isParty = false,
    this.isMovie = false,
    this.badgeText,
    required this.onTap,
  });

  @override
  State<_StoryAvatar> createState() => _StoryAvatarState();
}

class _StoryAvatarState extends State<_StoryAvatar> with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.65, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasImage = widget.imageUrl != null && widget.imageUrl!.trim().isNotEmpty;
    final isLiveTvAll = widget.title == "Live TV";
    final isLiveBadge = widget.badgeText == "LIVE";
    final hasBadge = widget.badgeText != null && widget.badgeText!.trim().isNotEmpty;

    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) => setState(() => _isPressed = false),
      onTapCancel: () => setState(() => _isPressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _isPressed ? 0.92 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: Container(
          width: 74,
          margin: const EdgeInsets.only(right: 12),
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    padding: const EdgeInsets.all(2.5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: widget.gradientColors,
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: widget.gradientColors.first.withValues(alpha: 0.4),
                          blurRadius: 8,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(2.2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.background,
                      ),
                      child: CircleAvatar(
                        radius: 26,
                        backgroundColor: widget.isParty
                            ? const Color(0xFF1E1035)
                            : AppColors.surface,
                        child: widget.isParty
                            ? Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: const LinearGradient(
                                    colors: [Color(0xFF8B5CF6), Color(0xFFEC4899)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFFEC4899).withValues(alpha: 0.45),
                                      blurRadius: 8,
                                    ),
                                  ],
                                ),
                                child: const Center(
                                  child: Icon(
                                    Icons.groups_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                              )
                            : isLiveTvAll
                                ? ClipOval(
                                    child: Container(
                                      color: Colors.white.withValues(alpha: 0.12),
                                      child: Image.asset(
                                        'assets/images/Live_TV.png',
                                        width: 52,
                                        height: 52,
                                        fit: BoxFit.cover,
                                        errorBuilder: (context, error, stackTrace) {
                                          return Container(
                                            width: 38,
                                            height: 38,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              gradient: LinearGradient(
                                                colors: [
                                                  Colors.orange.withValues(alpha: 0.3),
                                                  Colors.deepOrange.withValues(alpha: 0.1),
                                                ],
                                              ),
                                            ),
                                            child: const Icon(
                                              Icons.live_tv_rounded,
                                              color: Colors.orangeAccent,
                                              size: 24,
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  )
                                : hasImage
                                    ? ClipOval(
                                        child: Container(
                                          color: Colors.white.withValues(alpha: 0.12),
                                          child: FastNetworkImage(
                                            imageUrl: widget.imageUrl!,
                                            width: 52,
                                            height: 52,
                                            memCacheWidth: 120,
                                            fit: BoxFit.cover,
                                          ),
                                        ),
                                      )
                                    : Icon(
                                        widget.icon ?? Icons.tv_rounded,
                                        color: Colors.orangeAccent,
                                        size: 24,
                                      ),
                      ),
                    ),
                  ),
                  if (hasBadge)
                    Positioned(
                      top: -1,
                      right: -3,
                      child: isLiveBadge
                          ? AnimatedBuilder(
                              animation: _pulseAnimation,
                              builder: (context, child) {
                                return Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        Colors.redAccent,
                                        Color.lerp(Colors.redAccent, Colors.red[900], _pulseAnimation.value)!,
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.redAccent.withValues(alpha: 0.4 * _pulseAnimation.value),
                                        blurRadius: 6 * _pulseAnimation.value,
                                        spreadRadius: 0.5,
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Opacity(
                                        opacity: _pulseAnimation.value,
                                        child: const Icon(Icons.circle, color: Colors.white, size: 4),
                                      ),
                                      const SizedBox(width: 2.5),
                                      const Text(
                                        "LIVE",
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 7.5,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            )
                          : Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: widget.badgeGradientColors ??
                                      widget.gradientColors,
                                ),
                                borderRadius: BorderRadius.circular(6),
                                boxShadow: [
                                  BoxShadow(
                                    color: (widget.badgeGradientColors?.first ??
                                            widget.gradientColors.first)
                                        .withValues(alpha: 0.5),
                                    blurRadius: 4,
                                    spreadRadius: 0.5,
                                  ),
                                ],
                              ),
                              child: Text(
                                widget.badgeText!,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 7.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Stylish "HeyEV" Title in Header
class _StylishHeyEVTitle extends StatelessWidget {
  const _StylishHeyEVTitle();

  @override
  Widget build(BuildContext context) {
    return Text(
      "HeyEV",
      style: GoogleFonts.originalSurfer(
        fontSize: 24,
        fontWeight: FontWeight.bold,
        letterSpacing: 0.5,
        color: AppColors.textPrimary,
      ),
    );
  }
}
