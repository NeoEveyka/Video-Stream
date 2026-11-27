import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/album_model.dart';
import '../../providers/album_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/liked_videos_provider.dart';
import '../../providers/link_provider.dart';
import '../../providers/theme_provider.dart';
import '../../utils/constants.dart';
import '../../widgets/album_card.dart';
import '../../widgets/create_album_dialog.dart';
import '../albums/albums_screen.dart';
import '../home/history_screen.dart';
import 'widgets/library_bookmarks_section.dart';
import 'widgets/library_category_chips.dart';
import 'widgets/library_header.dart';
import 'widgets/library_liked_section.dart';
import 'widgets/library_recent_section.dart';
import 'widgets/library_search_bar.dart';

/// Focused Personal Media Library: Albums (Created + Saved), Saved Videos, Uploads, Liked, and Watch History.
class LibraryScreen extends StatefulWidget {
  final void Function(int tabIndex)? onSelectTab;
  const LibraryScreen({super.key, this.onSelectTab});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  // Active view category: 'hub', 'albums', 'bookmarks', 'recent', 'liked'
  String _activeCategory = 'hub';
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Widget _buildQuickActionsRow(
    BuildContext context, {
    required int albumsCount,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: _LibraryActionTile(
              icon: Icons.create_new_folder_rounded,
              accentColor: const Color(0xFF2AABEE),
              title: "Create Album",
              subtitle: "$albumsCount collections",
              onTap: () => showCreateAlbumDialog(context),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _LibraryActionTile(
              icon: Icons.history_rounded,
              accentColor: AppColors.accent,
              title: "Watch History",
              subtitle: "Resume watched",
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const HistoryScreen()),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlbumsSection(
    BuildContext context, {
    required List<AlbumModel> albums,
    required bool isGrid,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.collections_bookmark_rounded,
                color: Colors.amber,
                size: 16,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                "My & Saved Albums (${albums.length})",
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () => showCreateAlbumDialog(context),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text("Create", style: TextStyle(fontSize: 12)),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF2AABEE),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                visualDensity: VisualDensity.compact,
              ),
            ),
            TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AlbumsScreen()),
              ),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primaryLight,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                visualDensity: VisualDensity.compact,
              ),
              child: const Text("View All", style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (albums.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.glassBorder, width: 0.8),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.folder_special_rounded,
                  size: 32,
                  color: AppColors.textMuted,
                ),
                const SizedBox(height: 8),
                Text(
                  "No Albums Yet",
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "Create an album or bookmark public albums to organize your videos.",
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: () => showCreateAlbumDialog(context),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text("Create Album"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2AABEE),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          )
        else if (isGrid)
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: albums.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) => AlbumCard(
              album: albums[index],
              isHorizontal: false,
            ),
          )
        else
          SizedBox(
            height: 224,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: albums.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) => AlbumCard(
                album: albums[index],
                isHorizontal: true,
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    context.watch<ThemeProvider>();
    final linkProv = context.watch<LinkProvider>();
    final albumProv = context.watch<AlbumProvider>();
    final likedProv = context.watch<LikedVideosProvider>();
    final authUser = context.watch<AuthProvider>().userModel;

    final userUploaded = linkProv.uploadedLinks;
    final bookmarkedVideos = linkProv.savedLinks;
    final likedVideos = likedProv.likedVideos;

    // Combine user's created albums + bookmarked/saved albums (deduplicated)
    final seenAlbumIds = <String>{};
    final allLibraryAlbums = <AlbumModel>[];
    for (final a in [
      ...albumProv.rootUserAlbums,
      ...albumProv.getBookmarkedAlbums(authUser.uid),
    ]) {
      if (seenAlbumIds.add(a.id)) {
        allLibraryAlbums.add(a);
      }
    }

    final query = _searchController.text.trim().toLowerCase();

    final filteredAlbums = query.isEmpty
        ? allLibraryAlbums
        : allLibraryAlbums
            .where(
              (a) =>
                  a.title.toLowerCase().contains(query) ||
                  a.description.toLowerCase().contains(query),
            )
            .toList();

    final filteredRecent = query.isEmpty
        ? userUploaded
        : userUploaded
            .where(
              (l) =>
                  l.title.toLowerCase().contains(query) ||
                  l.category.toLowerCase().contains(query) ||
                  l.originalUrl.toLowerCase().contains(query),
            )
            .toList();

    final filteredBookmarks = query.isEmpty
        ? bookmarkedVideos
        : bookmarkedVideos
            .where(
              (l) =>
                  l.title.toLowerCase().contains(query) ||
                  l.category.toLowerCase().contains(query) ||
                  l.originalUrl.toLowerCase().contains(query),
            )
            .toList();

    final filteredLiked = query.isEmpty
        ? likedVideos
        : likedVideos
            .where(
              (l) =>
                  l.title.toLowerCase().contains(query) ||
                  l.category.toLowerCase().contains(query) ||
                  l.originalUrl.toLowerCase().contains(query),
            )
            .toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.primary,
          backgroundColor: AppColors.cardBg,
          onRefresh: () async {
            HapticFeedback.lightImpact();
            linkProv.listenToStreams(authUser.uid);
            albumProv.listenToAlbumStreams(authUser.uid);
            await likedProv.load(authUser.uid);
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              // 1. Top Brand Header
              const SliverToBoxAdapter(
                child: LibraryHeader(),
              ),

              // 2. Quick Actions: Create Album & Watch History
              SliverToBoxAdapter(
                child: _buildQuickActionsRow(
                  context,
                  albumsCount: allLibraryAlbums.length,
                ),
              ),

              // 3. Focused Library Category Chips
              SliverToBoxAdapter(
                child: LibraryCategoryChips(
                  activeCategory: _activeCategory,
                  albumCount: allLibraryAlbums.length,
                  recentCount: userUploaded.length,
                  bookmarkCount: bookmarkedVideos.length,
                  likedCount: likedVideos.length,
                  onCategorySelected: (cat) =>
                      setState(() => _activeCategory = cat),
                ),
              ),

              // 4. Search Bar
              SliverToBoxAdapter(
                child: LibrarySearchBar(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  onClear: () {
                    _searchController.clear();
                    setState(() {});
                  },
                ),
              ),

              // 5. Dynamic Content Section based on _activeCategory
              if (_activeCategory == 'hub') ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // A. My & Saved Albums
                        _buildAlbumsSection(
                          context,
                          albums: filteredAlbums,
                          isGrid: false,
                        ),
                        const SizedBox(height: 16),

                        // B. Saved / Bookmarked Videos
                        LibraryBookmarksSection(
                          bookmarks: filteredBookmarks.take(6).toList(),
                          showViewAll: true,
                          onSelectTab: widget.onSelectTab,
                        ),
                        const SizedBox(height: 14),

                        // C. My Uploaded / Added Videos
                        LibraryRecentSection(
                          links: filteredRecent.take(6).toList(),
                          showViewAll: true,
                          onViewAll: () =>
                              setState(() => _activeCategory = 'recent'),
                        ),
                        const SizedBox(height: 14),

                        // D. Liked Videos
                        LibraryLikedSection(
                          likedVideos: filteredLiked.take(6).toList(),
                          showViewAll: true,
                          onViewAll: () =>
                              setState(() => _activeCategory = 'liked'),
                        ),
                        const SizedBox(height: 80),
                      ],
                    ),
                  ),
                ),
              ] else if (_activeCategory == 'albums') ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildAlbumsSection(
                          context,
                          albums: filteredAlbums,
                          isGrid: true,
                        ),
                        const SizedBox(height: 80),
                      ],
                    ),
                  ),
                ),
              ] else if (_activeCategory == 'bookmarks') ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LibraryBookmarksSection(
                          bookmarks: filteredBookmarks,
                          showViewAll: false,
                          onSelectTab: widget.onSelectTab,
                        ),
                        const SizedBox(height: 80),
                      ],
                    ),
                  ),
                ),
              ] else if (_activeCategory == 'recent') ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LibraryRecentSection(
                          links: filteredRecent,
                          showViewAll: false,
                        ),
                        const SizedBox(height: 80),
                      ],
                    ),
                  ),
                ),
              ] else if (_activeCategory == 'liked') ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LibraryLikedSection(
                          likedVideos: filteredLiked,
                          showViewAll: false,
                        ),
                        const SizedBox(height: 80),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LibraryActionTile extends StatelessWidget {
  final IconData icon;
  final Color accentColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _LibraryActionTile({
    required this.icon,
    required this.accentColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: accentColor.withValues(alpha: 0.35),
              width: 0.9,
            ),
            boxShadow: AppColors.glassShadow,
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: accentColor, size: 18),
              ),
              const SizedBox(width: 10),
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
                        color: AppColors.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textMuted,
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
    );
  }
}
