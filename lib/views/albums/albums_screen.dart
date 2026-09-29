import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/album_model.dart';
import '../../providers/album_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/link_provider.dart';
import '../../services/cloudflare_db_service.dart';
import '../../utils/constants.dart';
import '../../utils/responsive_util.dart';
import '../../utils/content_filter_util.dart';
import '../../widgets/album_card.dart';
import '../../widgets/create_album_dialog.dart';
import '../../widgets/in_app_notification.dart';
import '../../widgets/skeleton_loader.dart';

class AlbumsScreen extends StatefulWidget {
  const AlbumsScreen({super.key});

  @override
  State<AlbumsScreen> createState() => _AlbumsScreenState();
}

class _AlbumsScreenState extends State<AlbumsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _selectedFilter = 'All'; // 'All', 'Bookmarked', 'Paid Premium', 'Free', 'My Albums'
  String _searchQuery = '';
  String _currentSortMode = 'random'; // 'random', 'admin', 'date_desc', 'date_asc', 'name_asc', 'name_desc', 'items_desc'
  int _randomSeed = DateTime.now().millisecondsSinceEpoch;
  final CloudflareDbService _dbService = CloudflareDbService.instance;
  List<String> _pinnedFeedIds = [];
  StreamSubscription<List<String>>? _pinnedSub;

  @override
  void initState() {
    super.initState();
    _pinnedSub = _dbService.getPinnedPublicFeedItemIdsStream().listen((ids) {
      if (mounted) setState(() => _pinnedFeedIds = ids);
    });
  }

  @override
  void dispose() {
    _pinnedSub?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _showSortFilterBottomSheet() {
    final sortOptions = [
      {
        'id': 'random',
        'title': 'Random / Shuffle (Default)',
        'subtitle': 'Mixed & randomized album sequence',
        'icon': Icons.shuffle_rounded,
        'color': Colors.deepOrangeAccent,
      },
      {
        'id': 'admin',
        'title': 'Admin / Featured Sequence',
        'subtitle': 'Curated order set by administrators',
        'icon': Icons.star_rounded,
        'color': Colors.amber,
      },
      {
        'id': 'date_desc',
        'title': 'Date (Newest First)',
        'subtitle': 'Latest created albums at top',
        'icon': Icons.calendar_month_rounded,
        'color': Colors.cyanAccent,
      },
      {
        'id': 'date_asc',
        'title': 'Date (Oldest First)',
        'subtitle': 'First created albums at top',
        'icon': Icons.history_rounded,
        'color': Colors.amberAccent,
      },
      {
        'id': 'name_asc',
        'title': 'Name (A to Z)',
        'subtitle': 'Alphabetical title order',
        'icon': Icons.sort_by_alpha_rounded,
        'color': Colors.lightGreenAccent,
      },
      {
        'id': 'name_desc',
        'title': 'Name (Z to A)',
        'subtitle': 'Reverse alphabetical title order',
        'icon': Icons.sort_by_alpha_rounded,
        'color': Colors.orangeAccent,
      },
      {
        'id': 'items_desc',
        'title': 'Most Items',
        'subtitle': 'Albums with most videos/images at top',
        'icon': Icons.video_collection_rounded,
        'color': Colors.purpleAccent,
      },
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctxState, setModalState) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.textMuted.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.swap_vert_rounded, color: Colors.amber, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Sort Collections & Albums",
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            "Select how albums are organized on this screen",
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * 0.38,
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: sortOptions.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final opt = sortOptions[index];
                      final isSelected = _currentSortMode == opt['id'];
                      final color = opt['color'] as Color;
                      return Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            setState(() {
                              _currentSortMode = opt['id'] as String;
                              if (opt['id'] == 'random') {
                                _randomSeed = DateTime.now().millisecondsSinceEpoch;
                              }
                            });
                            setModalState(() {});
                            Navigator.pop(ctx);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: isSelected ? Colors.amber.withValues(alpha: 0.15) : AppColors.cardBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected ? Colors.amber : AppColors.glassBorder,
                                width: isSelected ? 1.5 : 1.0,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(7),
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.15),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(opt['icon'] as IconData, color: color, size: 18),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        opt['title'] as String,
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                          color: isSelected ? Colors.white : AppColors.textPrimary,
                                        ),
                                      ),
                                      Text(
                                        opt['subtitle'] as String,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (isSelected)
                                  Icon(Icons.check_circle_rounded, color: color, size: 20),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final albumProvider = context.watch<AlbumProvider>();
    final linkProvider = context.watch<LinkProvider>();
    final currentUserId = context.watch<AuthProvider>().userModel.uid;

    // Combine root user albums, public albums, and purchased albums safely (excluding sub-albums)
    final Set<String> seenIds = {};
    final List<AlbumModel> allAlbums = [];
    for (final a in albumProvider.rootAlbums) {
      if (!seenIds.contains(a.id)) {
        seenIds.add(a.id);
        allAlbums.add(a);
      }
    }

    // Apply sort mode
    if (_currentSortMode == 'random') {
      allAlbums.shuffle(Random(_randomSeed));
    } else if (_currentSortMode == 'date_desc') {
      allAlbums.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } else if (_currentSortMode == 'date_asc') {
      allAlbums.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    } else if (_currentSortMode == 'name_asc') {
      allAlbums.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    } else if (_currentSortMode == 'name_desc') {
      allAlbums.sort((a, b) => b.title.toLowerCase().compareTo(a.title.toLowerCase()));
    } else if (_currentSortMode == 'items_desc') {
      allAlbums.sort((a, b) => b.linkIds.length.compareTo(a.linkIds.length));
    } else {
      // Sort by Admin custom sequence (sortOrder ascending, then createdAt descending)
      allAlbums.sort((a, b) {
        final orderCompare = a.sortOrder.compareTo(b.sortOrder);
        if (orderCompare != 0) return orderCompare;
        return b.createdAt.compareTo(a.createdAt);
      });
    }

    // Stat counts
    final int totalCount = allAlbums.length;
    final int freeCount = allAlbums.where((a) => a.isPublic && !a.isPaid).length;
    final int premiumCount = allAlbums.where((a) => (a.isPublic && a.isPaid) || a.isPurchasedBy(currentUserId)).length;
    final int myAlbumsCount = allAlbums.where((a) => a.userId == currentUserId).length;
    final int bookmarkedCount = allAlbums.where((a) => a.isSavedBy(currentUserId)).length;

    // Filter albums by category chip + search query + 18+ content setting
    final filteredAlbums = allAlbums.where((album) {
      // 0. 18+ Content Filter (Hides albums containing 18+ content when 18+ hide everywhere is ON)
      final bool isOwner = currentUserId.isNotEmpty && album.userId == currentUserId;
      if (!ContentFilterUtil.isAlbumVisible(album, linkProvider.allRawLinks, isPublicContext: album.isPublic && !isOwner, currentUserId: currentUserId, allAlbums: allAlbums)) {
        return false;
      }

      // 1. Search Query Filter
      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        final matchesTitle = album.title.toLowerCase().contains(query);
        final matchesUser = album.userName.toLowerCase().contains(query);
        final matchesDesc = album.description.toLowerCase().contains(query);
        if (!matchesTitle && !matchesUser && !matchesDesc) return false;
      }

      // 2. Category Tab Filter
      if (_selectedFilter == 'Paid Premium') {
        return (album.isPublic && album.isPaid) || album.isPurchasedBy(currentUserId);
      } else if (_selectedFilter == 'Free') {
        return album.isPublic && !album.isPaid;
      } else if (_selectedFilter == 'My Albums') {
        return album.userId == currentUserId;
      } else if (_selectedFilter == 'Bookmarked') {
        return album.isSavedBy(currentUserId);
      }
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFF0E1621),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0E1621),
        elevation: 0,
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: const Color(0xFF8B5CF6).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: Icon(
                  Icons.collections_bookmark_rounded,
                  color: Color(0xFF8B5CF6),
                  size: 18,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    "Collections & Albums",
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    "$totalCount Collections Available",
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: const TextStyle(
                      color: Color(0xFF2AABEE),
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          // ── Create Album Quick Action ──────────────────────────────
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: IconButton(
              icon: const Icon(
                Icons.add_circle_outline_rounded,
                color: Color(0xFF2AABEE),
                size: 24,
              ),
              tooltip: "Create New Album",
              onPressed: () => showCreateAlbumDialog(context),
            ),
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 0.8, color: Color(0xFF232E3C)),
        ),
      ),

      body: SafeArea(
        child: Column(
          children: [
            // ── 1. Search Bar & Sort Button (Telegram Style) ──────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF17212B),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFF232E3C), width: 0.8),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.25),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.search_rounded,
                            color: Color(0xFF2AABEE),
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                              ),
                              onChanged: (val) {
                                setState(() => _searchQuery = val.trim());
                              },
                              decoration: const InputDecoration(
                                hintText: "Search albums by title or creator...",
                                hintStyle: TextStyle(
                                  color: Color(0xFF8E9BAE),
                                  fontSize: 13,
                                ),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(vertical: 12),
                              ),
                            ),
                          ),
                          if (_searchQuery.isNotEmpty)
                            GestureDetector(
                              onTap: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                              child: const Padding(
                                padding: EdgeInsets.all(4),
                                child: Icon(
                                  Icons.close_rounded,
                                  color: Color(0xFF8E9BAE),
                                  size: 16,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: _showSortFilterBottomSheet,
                    child: Container(
                      height: 46,
                      width: 46,
                      decoration: BoxDecoration(
                        color: (_currentSortMode != 'random' || _selectedFilter != 'All')
                            ? const Color(0xFF2AABEE).withValues(alpha: 0.15)
                            : const Color(0xFF17212B),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: (_currentSortMode != 'random' || _selectedFilter != 'All')
                              ? const Color(0xFF2AABEE)
                              : const Color(0xFF232E3C),
                          width: 0.8,
                        ),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Icon(
                            Icons.tune_rounded,
                            color: (_currentSortMode != 'random' || _selectedFilter != 'All')
                                ? const Color(0xFF2AABEE)
                                : const Color(0xFF8E9BAE),
                            size: 18,
                          ),
                          if (_currentSortMode != 'random' || _selectedFilter != 'All')
                            Positioned(
                              top: 8,
                              right: 8,
                              child: Container(
                                width: 6,
                                height: 6,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF2AABEE),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── 2. Category Filter Chips (Horizontal Telegram Pills) ──────
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                children: [
                  _buildFilterChip('All', Icons.grid_view_rounded, totalCount),
                  _buildFilterChip('Bookmarked', Icons.bookmark_rounded, bookmarkedCount),
                  _buildFilterChip('Paid Premium', Icons.workspace_premium_rounded, premiumCount),
                  _buildFilterChip('Free', Icons.local_offer_rounded, freeCount),
                  _buildFilterChip('My Albums', Icons.person_rounded, myAlbumsCount),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // ── 3. Album Items Grid / List View ─────────────────────────────
            Expanded(
              child: albumProvider.isLoading
                  ? ListView.builder(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 90),
                      itemCount: 4,
                      itemBuilder: (context, index) => const SkeletonAlbumCard(),
                    )
                  : filteredAlbums.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(18),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF17212B),
                                    shape: BoxShape.circle,
                                    border: Border.all(color: const Color(0xFF232E3C), width: 0.8),
                                  ),
                                  child: Icon(
                                    _selectedFilter == 'Bookmarked'
                                        ? Icons.bookmark_outline_rounded
                                        : (_selectedFilter == 'My Albums'
                                            ? Icons.folder_open_rounded
                                            : Icons.collections_bookmark_rounded),
                                    size: 40,
                                    color: const Color(0xFF8B5CF6),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  _selectedFilter == 'Bookmarked'
                                      ? "No Bookmarked Albums"
                                      : (_selectedFilter == 'My Albums'
                                          ? "No Albums Created Yet"
                                          : "No Albums Found"),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _selectedFilter == 'Bookmarked'
                                      ? "Bookmark public or premium collections to access them quickly here."
                                      : (_selectedFilter == 'My Albums'
                                          ? "Create your first album collection to group and share your saved links."
                                          : "Try searching with another keyword or change your category filter."),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Color(0xFF8E9BAE),
                                    fontSize: 12.5,
                                    height: 1.4,
                                  ),
                                ),
                                if (_selectedFilter == 'My Albums') ...[
                                  const SizedBox(height: 20),
                                  ElevatedButton.icon(
                                    onPressed: () => showCreateAlbumDialog(context),
                                    icon: const Icon(Icons.add_rounded, size: 18),
                                    label: const Text("Create Album Now"),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF2AABEE),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 20, vertical: 12),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      elevation: 0,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        )
                      : Builder(
                          builder: (context) {
                            final albumColumns = ResponsiveUtil.getAlbumGridColumns(context);
                            final hPad = ResponsiveUtil.horizontalPadding(context);
                            final isAdmin = context.watch<AuthProvider>().isAdmin;

                            if (albumColumns > 1) {
                              return GridView.builder(
                                key: const PageStorageKey('albums_grid_view'),
                                padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 12),
                                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: albumColumns,
                                  crossAxisSpacing: 16,
                                  mainAxisSpacing: 16,
                                  mainAxisExtent: 275,
                                ),
                                itemCount: filteredAlbums.length,
                                itemBuilder: (context, index) {
                                  final album = filteredAlbums[index];
                                  final isPinned = _pinnedFeedIds.contains(album.id);
                                  return AlbumCard(
                                    album: album,
                                    isGrid: true,
                                    showPublicPinOption: isAdmin && album.isPublic,
                                    isPublicPinned: isPinned,
                                    onTogglePublicPin: (isAdmin && album.isPublic)
                                        ? () async {
                                            try {
                                              await _dbService.togglePinPublicFeedItem(album.id);
                                              final isNowPinned = !_pinnedFeedIds.contains(album.id);
                                              if (context.mounted) {
                                                InAppNotification.show(
                                                  context,
                                                  title: isNowPinned ? "📌 Album Pinned!" : "Album Unpinned",
                                                  message: isNowPinned
                                                      ? "'${album.title}' will appear at the top of the Public Feed."
                                                      : "Album removed from pinned top.",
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
                                        : null,
                                  );
                                },
                              );
                            }

                            return ListView.builder(
                              key: const PageStorageKey('albums_list_view'),
                              padding: const EdgeInsets.fromLTRB(14, 4, 14, 90),
                              itemCount: filteredAlbums.length,
                              itemBuilder: (context, index) {
                                final album = filteredAlbums[index];
                                final isPinned = _pinnedFeedIds.contains(album.id);
                                return AlbumCard(
                                  album: album,
                                  isGrid: false,
                                  showPublicPinOption: isAdmin && album.isPublic,
                                  isPublicPinned: isPinned,
                                  onTogglePublicPin: (isAdmin && album.isPublic)
                                      ? () async {
                                          try {
                                            await _dbService.togglePinPublicFeedItem(album.id);
                                            final isNowPinned = !_pinnedFeedIds.contains(album.id);
                                            if (context.mounted) {
                                              InAppNotification.show(
                                                context,
                                                title: isNowPinned ? "📌 Album Pinned!" : "Album Unpinned",
                                                message: isNowPinned
                                                    ? "'${album.title}' will appear at the top of the Public Feed."
                                                    : "Album removed from pinned top.",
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
                                      : null,
                                );
                              },
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(String label, IconData icon, int count) {
    final isSelected = _selectedFilter == label;

    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: GestureDetector(
        onTap: () {
          setState(() => _selectedFilter = label);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFF2AABEE)
                : const Color(0xFF17212B),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFF2AABEE)
                  : const Color(0xFF232E3C),
              width: 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 13,
                color: isSelected ? Colors.white : const Color(0xFF8E9BAE),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: isSelected ? Colors.white : const Color(0xFF8E9BAE),
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  fontSize: 12,
                ),
              ),
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: isSelected
                      ? Colors.white.withValues(alpha: 0.25)
                      : const Color(0xFF0E1621),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  "$count",
                  style: TextStyle(
                    color: isSelected ? Colors.white : const Color(0xFF2AABEE),
                    fontSize: 10,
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
}