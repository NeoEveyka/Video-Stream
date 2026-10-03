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
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/cloudflare_db_service.dart';
import '../../services/iptv_service.dart';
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
import '../study/study_home_screen.dart';
import '../study/batch_detail_screen.dart';
import '../../providers/study_course_provider.dart';
import '../../models/study_models.dart';
import 'history_screen.dart';

class HomeFeedScreen extends StatefulWidget {
  final void Function(int)? onSelectTab;
  const HomeFeedScreen({super.key, this.onSelectTab});

  @override
  State<HomeFeedScreen> createState() => _HomeFeedScreenState();
}

class _HomeFeedScreenState extends State<HomeFeedScreen> {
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
                SliverToBoxAdapter(child: SizedBox(height: isDesktop ? 16 : 60)),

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

                // ── Featured PW Study Courses & Batches ─────────────────────
                if (!isSearchActive) ...[
                  const SliverToBoxAdapter(
                    child: _FeaturedPwBatchesSection(),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 6)),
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
                      height: 168,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.only(left: 14, right: 6),
                        itemCount: history.length,
                        itemBuilder: (context, index) => _HorizontalCard(
                          link: history[index],
                          badge: "WATCH",
                          badgeIcon: Icons.play_arrow_rounded,
                          badgeColor: const Color(0xFF38BDF8),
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
                    filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: Container(
                      height: 58,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: theme.backgroundColor.withValues(alpha: 0.94),
                        border: Border(
                          bottom: BorderSide(
                            color: theme.glassBorderColor.withValues(alpha: 0.5),
                            width: 1.0,
                          ),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.shadowColor,
                            blurRadius: 14,
                            offset: const Offset(0, 3),
                          ),
                        ],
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
                                                      top: -3,
                                                      right: -3,
                                                      child: Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                                        decoration: BoxDecoration(
                                                          color: const Color(0xFFEF4444),
                                                          borderRadius: BorderRadius.circular(10),
                                                          border: Border.all(color: theme.cardBgColor, width: 1.5),
                                                          boxShadow: [
                                                            BoxShadow(
                                                              color: Colors.redAccent.withValues(alpha: 0.5),
                                                              blurRadius: 6,
                                                            ),
                                                          ],
                                                        ),
                                                        child: Text(
                                                          unreadCount > 99 ? "99+" : "$unreadCount",
                                                          style: const TextStyle(
                                                            color: Colors.white,
                                                            fontSize: 9,
                                                            fontWeight: FontWeight.w900,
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

  const _SectionHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    this.onViewAll,
    this.actionLabel = "View All",
    this.actionIcon,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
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
          if (onViewAll != null && actionLabel != null)
            GestureDetector(
              onTap: onViewAll,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular(18),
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
                    if (actionIcon != null) ...[
                      Icon(actionIcon, color: color, size: 13),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      actionLabel!,
                      style: TextStyle(
                        color: color,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (actionIcon == null) ...[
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

// ── Horizontal Scroll Card Widget (History) ──────────────────────────
class _HorizontalCard extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final hasThumb = link.thumbnailUrl.isNotEmpty;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 156,
        margin: const EdgeInsets.only(right: 12, bottom: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: AppColors.cardBg,
          border: Border.all(
            color: AppColors.glassBorder,
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.shadowColor,
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    hasThumb
                        ? FastNetworkImage(
                            imageUrl: link.thumbnailUrl,
                            fit: BoxFit.cover,
                            memCacheWidth: 400,
                          )
                        : _PlaceholderThumb(color: badgeColor),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.75),
                            ],
                            stops: const [0.45, 1.0],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (badgeIcon != null) ...[
                              Icon(badgeIcon, color: Colors.white, size: 10),
                              const SizedBox(width: 3),
                            ],
                            Text(
                              badge,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 8.5,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white.withValues(alpha: 0.3), width: 1),
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                child: Text(
                  link.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Placeholder Thumbnail ─────────────────────────────────────────────
class _PlaceholderThumb extends StatelessWidget {
  final Color color;
  const _PlaceholderThumb({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceLight,
      ),
      child: Center(
        child: Icon(
          Icons.video_library_rounded,
          color: color.withValues(alpha: 0.4),
          size: 30,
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
class _HomeNavigationGrid extends StatelessWidget {
  final void Function(int)? onSelectTab;
  const _HomeNavigationGrid({this.onSelectTab});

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

    if (isDesktop) {
      final int cols = width >= 1500 ? 7 : (width >= 1050 ? 4 : 3);
      final features = [
        _BigFeatureCard(
          title: "PW Study Courses",
          subtitle: "Batches, Lectures & DPPs",
          icon: Icons.school_rounded,
          badgeText: "PW Live",
          gradientColors: const [Color(0xFF6366F1)],
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const StudyHomeScreen()),
          ),
        ),
        _BigFeatureCard(
          title: "HD Movies & Shows",
          subtitle: "1080p & 4K Direct Streams",
          icon: Icons.movie_filter_rounded,
          badgeText: "Direct CDN",
          gradientColors: const [Color(0xFFE50914)],
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const HdMoviesScreen()),
          ),
        ),
        _BigFeatureCard(
          title: "Live TV Channels",
          subtitle: "300+ Indian & Global Channels",
          icon: Icons.live_tv_rounded,
          badgeText: "Live Stream",
          gradientColors: const [Color(0xFFFF8C00)],
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const LiveTvScreen()),
          ),
        ),
        _BigFeatureCard(
          title: "Watch Party",
          subtitle: "Synchronized Video Lobby",
          icon: Icons.groups_rounded,
          badgeText: "Party Room",
          gradientColors: const [Color(0xFF8B5CF6)],
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const WatchPartyLobbyScreen()),
          ),
        ),
        _BigFeatureCard(
          title: "Albums & Folders",
          subtitle: "$userAlbumCount Collections",
          icon: Icons.folder_special_rounded,
          badgeText: "Public & Private",
          gradientColors: const [Color(0xFF06B6D4)],
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AlbumsScreen()),
          ),
        ),
        _BigFeatureCard(
          title: "Recent Added",
          subtitle: "$extractedCount Extracted MP4s",
          icon: Icons.flash_on_rounded,
          badgeText: "Direct MP4s",
          gradientColors: const [Color(0xFF10B981)],
          onTap: () {
            if (onSelectTab != null) {
              onSelectTab!(8);
            } else {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ExtractedLinksScreen()),
              );
            }
          },
        ),
        _BigFeatureCard(
          title: "Direct Chats",
          subtitle: "E2EE Encrypted Messaging",
          icon: Icons.chat_rounded,
          badgeText: "Chat & Call",
          gradientColors: const [Color(0xFF38BDF8)],
          onTap: () {
            if (onSelectTab != null) {
              onSelectTab!(1);
            } else {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const DirectChatListScreen()),
              );
            }
          },
        ),
      ];

      return Padding(
        padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SectionHeader(
              icon: Icons.dashboard_customize_rounded,
              title: "Quick Access & Features",
              subtitle: "Explore features & libraries",
              color: Color(0xFF38BDF8),
            ),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: features.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                mainAxisExtent: 114,
              ),
              itemBuilder: (context, index) => features[index],
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionHeader(
            icon: Icons.widgets_rounded,
            title: "Quick Library & Features",
            subtitle: "Access saved collections & shortcuts",
            color: Color(0xFF38BDF8),
          ),
          Row(
            children: [
              // 0. PW Study Courses Card
              Expanded(
                child: _BigFeatureCard(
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
                ),
              ),
              const SizedBox(width: 10),
              // 1. Albums Card
              Expanded(
                child: _BigFeatureCard(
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
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              // 2. My Recent Added Card
              Expanded(
                child: _BigFeatureCard(
                  title: "Recent Added",
                  subtitle: "$extractedCount Extracted",
                  icon: Icons.flash_on_rounded,
                  badgeText: "Direct MP4s",
                  gradientColors: const [Color(0xFF10B981)],
                  onTap: () {
                    if (onSelectTab != null) {
                      onSelectTab!(8);
                    } else {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ExtractedLinksScreen(),
                        ),
                      );
                    }
                  },
                ),
              ),
              const SizedBox(width: 10),
              // 3. Direct Chats & Calling Card
              Expanded(
                child: _BigFeatureCard(
                  title: "Direct Chats",
                  subtitle: "E2EE Encrypted",
                  icon: Icons.chat_rounded,
                  badgeText: "Chat & Call",
                  gradientColors: const [Color(0xFF38BDF8)],
                  onTap: () {
                    if (onSelectTab != null) {
                      onSelectTab!(1);
                    } else {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const DirectChatListScreen(),
                        ),
                      );
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              // 4. Watch Party Card
              Expanded(
                child: _BigFeatureCard(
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
                ),
              ),
              const SizedBox(width: 10),
              // 5. HD Movies Card
              Expanded(
                child: _BigFeatureCard(
                  title: "HD Movies",
                  subtitle: "4K & 1080p Shows",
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
                ),
              ),
            ],
          ),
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

// ── Featured PW Study Courses Section ────────────────────────────────
class _FeaturedPwBatchesSection extends StatelessWidget {
  const _FeaturedPwBatchesSection();

  @override
  Widget build(BuildContext context) {
    final studyProvider = context.watch<StudyCourseProvider>();
    final batches = studyProvider.batches;

    if (batches.isEmpty && !studyProvider.isLoading) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          icon: Icons.school_rounded,
          title: "PW Study Courses & Batches",
          subtitle: "Live NEET, JEE, Dropper & Class Batches",
          color: const Color(0xFF6366F1),
          actionLabel: "View All",
          actionIcon: Icons.arrow_forward_rounded,
          onViewAll: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const StudyHomeScreen()),
          ),
        ),
        SizedBox(
          height: 180,
          child: studyProvider.isLoading && batches.isEmpty
              ? ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(left: 14, right: 6),
                  itemCount: 4,
                  itemBuilder: (_, __) => Container(
                    width: 220,
                    margin: const EdgeInsets.only(right: 12, bottom: 6),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.glassBorder),
                    ),
                    child: const Center(
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF6366F1),
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(left: 14, right: 6),
                  itemCount: batches.take(12).length,
                  itemBuilder: (context, index) {
                    final batch = batches[index];
                    return _PwBatchCard(
                      batch: batch,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => BatchDetailScreen(batch: batch),
                        ),
                      ),
                    );
                  },
                ),
        ),
        const SizedBox(height: 6),
      ],
    );
  }
}

class _PwBatchCard extends StatefulWidget {
  final StudyBatch batch;
  final VoidCallback onTap;

  const _PwBatchCard({required this.batch, required this.onTap});

  @override
  State<_PwBatchCard> createState() => _PwBatchCardState();
}

class _PwBatchCardState extends State<_PwBatchCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final batch = widget.batch;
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
              ? Matrix4.translationValues(0.0, -4.0, 0.0)
              : Matrix4.identity(),
          width: 220,
          margin: const EdgeInsets.only(right: 12, bottom: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: AppColors.cardBg,
            border: Border.all(
              color: _isHovered
                  ? const Color(0xFF6366F1).withValues(alpha: 0.8)
                  : AppColors.glassBorder,
              width: _isHovered ? 1.4 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: _isHovered
                    ? const Color(0xFF6366F1).withValues(alpha: 0.25)
                    : AppColors.shadowColor,
                blurRadius: _isHovered ? 12 : 8,
                offset: _isHovered ? const Offset(0, 6) : const Offset(0, 3),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      FastNetworkImage(
                        imageUrl: batch.thumbnail,
                        fit: BoxFit.cover,
                        memCacheWidth: 400,
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.75),
                            ],
                            stops: const [0.4, 1.0],
                          ),
                        ),
                      ),
                      Positioned(
                        top: 8,
                        left: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF6366F1),
                            borderRadius: BorderRadius.circular(8),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.4),
                                blurRadius: 4,
                              ),
                            ],
                          ),
                          child: Text(
                            batch.category,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 6,
                        left: 8,
                        right: 8,
                        child: Row(
                          children: [
                            const Icon(Icons.language_rounded, color: Colors.white70, size: 12),
                            const SizedBox(width: 4),
                            Text(
                              batch.language,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        batch.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _isHovered ? const Color(0xFF818CF8) : AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        batch.instructor.isNotEmpty ? batch.instructor : "PW Star Faculty",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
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

// ── Instagram-Style Story Bar Component ──────────────────────────────
class _InstagramStoryBar extends StatefulWidget {
  const _InstagramStoryBar();

  @override
  State<_InstagramStoryBar> createState() => _InstagramStoryBarState();
}

class _InstagramStoryBarState extends State<_InstagramStoryBar> {
  List<ChannelModel> _storyChannels = [];
  Set<String> _homePinnedChannelNames = {};
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadStoryChannels();
  }

  @override
  void didUpdateWidget(covariant _InstagramStoryBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _loadStoryChannels();
  }

  bool _isIndianChannel(ChannelModel c) {
    final country = c.country.toUpperCase();
    final group = c.groupTitle.toLowerCase();
    if (country == 'IN' || country == 'INDIA' || group == 'india' || group.contains('india')) {
      return true;
    }
    final lang = c.language.toLowerCase();
    return lang == 'hindi' ||
        lang == 'bengali' ||
        lang == 'bangla' ||
        lang == 'tamil' ||
        lang == 'telugu' ||
        lang == 'kannada' ||
        lang == 'malayalam' ||
        lang == 'marathi' ||
        lang == 'gujarati' ||
        lang == 'punjabi' ||
        lang == 'urdu';
  }

  Future<void> _loadStoryChannels() async {
    if (!mounted) return;
    final userId = context.read<AuthProvider>().userModel.uid;
    setState(() => _isLoading = true);
    try {
      final prefs = await SharedPreferences.getInstance();

      if (userId.isNotEmpty) {
        final firestorePins = await IptvService.loadPinnedChannelsFromFirestore(userId);
        if (firestorePins.containsKey('pinnedHomeChannels')) {
          await prefs.setStringList('iptv_home_pinned_channels', firestorePins['pinnedHomeChannels']!);
        }
      }

      final homePinnedList = prefs.getStringList('iptv_home_pinned_channels') ?? [];
      final customAdminChannels = await IptvService.loadCustomChannels();

      final channels = await IptvService.fetchChannels();

      final channelMap = <String, ChannelModel>{};
      for (final c in channels) {
        channelMap[c.name.toLowerCase()] = c;
      }
      for (final c in customAdminChannels) {
        channelMap[c.name.toLowerCase()] = c;
      }

      if (!mounted) return;
      final favProvider = context.read<FavouriteChannelsProvider>();
      final favList = favProvider.favourites;

      final List<ChannelModel> finalStoryList = [];
      final Set<String> addedKeys = {};

      // 0. User's Favourite Channels FIRST
      for (final favCh in favList) {
        final key = favCh.name.toLowerCase();
        if (!addedKeys.contains(key)) {
          addedKeys.add(key);
          finalStoryList.add(favCh);
        }
      }

      // 1. Pinned Channels SECOND
      for (final pinnedName in homePinnedList) {
        final key = pinnedName.toLowerCase();
        if (!addedKeys.contains(key) && channelMap.containsKey(key)) {
          addedKeys.add(key);
          finalStoryList.add(channelMap[key]!);
        }
      }

      // 2. Admin Custom Channels THIRD
      for (final adminCh in customAdminChannels) {
        final key = adminCh.name.toLowerCase();
        if (!addedKeys.contains(key)) {
          addedKeys.add(key);
          finalStoryList.add(adminCh);
        }
      }

      // 3. Remaining Server Channels
      final indianChannels = channels.where((c) => _isIndianChannel(c)).toList();
      final otherChannels = channels.where((c) => !_isIndianChannel(c)).toList();

      for (final ch in [...indianChannels, ...otherChannels]) {
        final key = ch.name.toLowerCase();
        if (!addedKeys.contains(key)) {
          addedKeys.add(key);
          finalStoryList.add(ch);
        }
      }

      if (mounted) {
        setState(() {
          _homePinnedChannelNames = homePinnedList.toSet();
          _storyChannels = finalStoryList.take(25).toList();
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<FavouriteChannelsProvider>();
    final isDesktop = ResponsiveUtil.isDesktop(context);
    final double hPad = ResponsiveUtil.horizontalPadding(context);

    if (isDesktop) {
      if (_storyChannels.isEmpty && !_isLoading) {
        return const SizedBox.shrink();
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeader(
            icon: Icons.live_tv_rounded,
            title: "Featured Live TV Channels",
            subtitle: "${_storyChannels.length} Channels • Instant Live Stream",
            color: const Color(0xFFFF8C00),
            onViewAll: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LiveTvScreen()),
              );
              _loadStoryChannels();
            },
          ),
          SizedBox(
            height: 110,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: hPad),
              itemCount: _isLoading ? 6 : _storyChannels.length,
              itemBuilder: (context, index) {
                if (_isLoading) {
                  return Container(
                    width: 96,
                    margin: const EdgeInsets.only(right: 10, bottom: 4),
                    decoration: BoxDecoration(
                      color: AppColors.cardBg,
                      borderRadius: BorderRadius.circular(16),
                    ),
                  );
                }
                final ch = _storyChannels[index];
                return _FavChannelCard(
                  channel: ch,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => LiveTvPlayerScreen(
                          channel: ch,
                          channelList: _storyChannels,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 10),
        ],
      );
    }

    return Container(
      height: 106,
      margin: const EdgeInsets.only(top: 4, bottom: 8),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        children: [
          // 1. Watch Party Story Avatar
          _StoryAvatar(
            title: "Party",
            icon: Icons.groups_rounded,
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

          // 2. Live TV Story Avatar
          _StoryAvatar(
            title: "Live TV",
            icon: Icons.live_tv_rounded,
            gradientColors: const [Color(0xFFFF8C00), Color(0xFFFFA500)],
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const LiveTvScreen(),
                ),
              );
              _loadStoryChannels();
            },
          ),

          // 3. HD Movies Story Avatar
          _StoryAvatar(
            title: "HD Movies",
            icon: Icons.movie_filter_rounded,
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

          // 4. PW Study Story Avatar
          _StoryAvatar(
            title: "PW Study",
            icon: Icons.school_rounded,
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

          // 4..N Channels Story Avatars
          if (_isLoading)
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
            ..._storyChannels.map((ch) {
              final isPinned = _homePinnedChannelNames.contains(ch.name);
              return _StoryAvatar(
                title: ch.name,
                imageUrl: ch.logoUrl,
                isPinnedToHome: isPinned,
                gradientColors: isPinned
                    ? const [Color(0xFFFFD700), Color(0xFFFF8C00)]
                    : const [
                        Color(0xFFE1306C),
                        Color(0xFFF77737),
                        Color(0xFFFCAF45),
                      ],
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => LiveTvPlayerScreen(
                        channel: ch,
                        channelList: _storyChannels,
                      ),
                    ),
                  );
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
  final bool isParty;
  final bool isPinnedToHome;
  final VoidCallback onTap;

  const _StoryAvatar({
    required this.title,
    this.icon,
    this.imageUrl,
    required this.gradientColors,
    this.isParty = false,
    this.isPinnedToHome = false,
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
    final isChannel = !widget.isParty && !isLiveTvAll;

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
                  if (isChannel)
                    Positioned(
                      top: -1,
                      right: -3,
                      child: AnimatedBuilder(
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
                  color: widget.isPinnedToHome
                      ? Colors.amberAccent
                      : AppColors.textPrimary,
                  fontSize: 11,
                  fontWeight: widget.isPinnedToHome ? FontWeight.bold : FontWeight.w600,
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
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          "Hey",
          style: GoogleFonts.syne(
            fontSize: 22.5,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
            color: AppColors.textPrimary,
          ),
        ),
        ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => const LinearGradient(
            colors: [
              Color(0xFF38BDF8),
              Color(0xFF818CF8),
              Color(0xFFC084FC),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ).createShader(bounds),
          child: Text(
            "EV",
            style: GoogleFonts.syne(
              fontSize: 24,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.8,
            ),
          ),
        ),
        Container(
          margin: const EdgeInsets.only(left: 3.5, bottom: 8),
          width: 5,
          height: 5,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              colors: [Color(0xFF38BDF8), Color(0xFFC084FC)],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF38BDF8).withValues(alpha: 0.8),
                blurRadius: 6,
                spreadRadius: 1,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
