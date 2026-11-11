import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/link_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/link_provider.dart';
import '../../providers/album_provider.dart';
import '../../utils/constants.dart';
import '../../utils/responsive_util.dart';
import '../../widgets/link_card.dart';
import '../../widgets/album_card.dart';
import '../../widgets/edit_link_dialog.dart';

class MyLinksScreen extends StatefulWidget {
  final int initialTab;
  const MyLinksScreen({super.key, this.initialTab = 0});

  @override
  State<MyLinksScreen> createState() => _MyLinksScreenState();
}

class _MyLinksScreenState extends State<MyLinksScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  int _selectedSubTab = 0; // 0: Bookmarked Videos, 1: Bookmarked Albums

  @override
  void initState() {
    super.initState();
    if (widget.initialTab >= 0 && widget.initialTab <= 1) {
      _selectedSubTab = widget.initialTab;
    }
  }

  void _triggerExtract(BuildContext context, LinkModel link) async {
    final provider = context.read<LinkProvider>();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Extracting direct MP4 stream..."),
        duration: Duration(seconds: 2),
      ),
    );
    final result = await provider.extractMp4ForLink(link);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor:
              result.success ? AppColors.primary : AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _confirmDelete(BuildContext context, String id) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text("Delete Saved Link?"),
        content: Text(
          "Are you sure you want to remove this video link from your saved collection?",
          style: TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            child: const Text("Cancel"),
            onPressed: () => Navigator.pop(ctx),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
            ),
            child: const Text("Delete"),
            onPressed: () {
              context.read<LinkProvider>().deleteLink(id);
              Navigator.pop(ctx);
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
    final albumProvider = context.watch<AlbumProvider>();
    final currentUserId = context.watch<AuthProvider>().userModel.uid;

    final savedLinks = linkProvider.filteredSavedLinks;
    final bookmarkedAlbums = albumProvider.getBookmarkedAlbums(currentUserId);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: (_selectedSubTab == 0 ? AppColors.primary : const Color(0xFF8B5CF6)).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Icon(
                  _selectedSubTab == 0
                      ? Icons.bookmark_rounded
                      : Icons.collections_bookmark_rounded,
                  color: _selectedSubTab == 0 ? AppColors.primary : const Color(0xFF8B5CF6),
                  size: 18,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              _selectedSubTab == 0 ? "Bookmarked Videos" : "Bookmarked Albums",
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 0.8, color: AppColors.glassBorder),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 12),

            // ── Sub-Tab Selector (Saved Videos vs Saved Albums) ──
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.glassBorder, width: 0.8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _buildSubTabTile(
                      index: 0,
                      label: "Videos",
                      count: savedLinks.length,
                      icon: Icons.bookmark_rounded,
                      activeColor: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _buildSubTabTile(
                      index: 1,
                      label: "Albums",
                      count: bookmarkedAlbums.length,
                      icon: Icons.collections_bookmark_rounded,
                      activeColor: const Color(0xFF8B5CF6),
                    ),
                  ),
                ],
              ),
            ),

            // ── Header Info Summary Bar ─────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              margin: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.glassBorder, width: 0.8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        _selectedSubTab == 0
                            ? Icons.bookmark_border_rounded
                            : Icons.collections_bookmark_rounded,
                        color: _selectedSubTab == 0
                            ? AppColors.primary
                            : const Color(0xFF8B5CF6),
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _selectedSubTab == 0
                            ? "${savedLinks.length} Bookmarked Videos"
                            : "${bookmarkedAlbums.length} Bookmarked Albums",
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    _selectedSubTab == 0 ? "Saved Videos" : "Saved Albums",
                    style: TextStyle(
                      color: _selectedSubTab == 0
                          ? AppColors.primary
                          : const Color(0xFF8B5CF6),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),

            // ── Content List ───────────────────────────────────────────
            Expanded(
              child: Builder(
                builder: (context) {
                  final int columns = ResponsiveUtil.getFeedGridColumns(context);
                  final int albumColumns = ResponsiveUtil.getAlbumGridColumns(context);
                  final double hPad = ResponsiveUtil.horizontalPadding(context);

                  if (_selectedSubTab == 0) {
                    if (savedLinks.isEmpty) {
                      return _buildEmptyState(
                        title: "No Bookmarked Videos",
                        subtitle:
                            "Tap the bookmark icon on any video card in Home tab to save it to your bookmarks.",
                        icon: Icons.bookmark_outline_rounded,
                        color: const Color(0xFF2AABEE),
                      );
                    }

                    if (columns > 1) {
                      return GridView.builder(
                        padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 12),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          crossAxisSpacing: 16,
                          mainAxisSpacing: 16,
                          mainAxisExtent: ResponsiveUtil.getFeedCardMainAxisExtent(context),
                        ),
                        itemCount: savedLinks.length,
                        itemBuilder: (context, index) {
                          final item = savedLinks[index];
                          return LinkCard(
                            link: item,
                            inGrid: true,
                            isOwner: true,
                            showManagementOptions: true,
                            onExtractTap: () => _triggerExtract(context, item),
                            onEditTap: () => showEditLinkDialog(context, item),
                            onDeleteTap: () => _confirmDelete(context, item.id),
                          );
                        },
                      );
                    }

                    return ListView.builder(
                      padding: const EdgeInsets.only(
                          left: 16, right: 16, bottom: 90),
                      itemCount: savedLinks.length,
                      itemBuilder: (context, index) {
                        final item = savedLinks[index];
                        return LinkCard(
                          link: item,
                          isOwner: true,
                          showManagementOptions: true,
                          onExtractTap: () => _triggerExtract(context, item),
                          onEditTap: () => showEditLinkDialog(context, item),
                          onDeleteTap: () => _confirmDelete(context, item.id),
                        );
                      },
                    );
                  } else {
                    if (bookmarkedAlbums.isEmpty) {
                      return _buildEmptyState(
                        title: "No Bookmarked Albums",
                        subtitle:
                            "Tap the bookmark icon on any album card in the Albums tab to save it to your bookmarks.",
                        icon: Icons.collections_bookmark_rounded,
                        color: const Color(0xFF8B5CF6),
                      );
                    }

                    if (albumColumns > 1) {
                      return GridView.builder(
                        padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 12),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: albumColumns,
                          crossAxisSpacing: 16,
                          mainAxisSpacing: 16,
                          mainAxisExtent: 270,
                        ),
                        itemCount: bookmarkedAlbums.length,
                        itemBuilder: (context, index) {
                          final alb = bookmarkedAlbums[index];
                          return AlbumCard(album: alb, isGrid: true);
                        },
                      );
                    }

                    return ListView.builder(
                      padding: const EdgeInsets.only(
                          left: 16, right: 16, bottom: 90),
                      itemCount: bookmarkedAlbums.length,
                      itemBuilder: (context, index) {
                        final alb = bookmarkedAlbums[index];
                        return AlbumCard(album: alb, isHorizontal: false);
                      },
                    );
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubTabTile({
    required int index,
    required String label,
    required int count,
    required IconData icon,
    required Color activeColor,
  }) {
    final isSelected = _selectedSubTab == index;

    return GestureDetector(
      onTap: () => setState(() => _selectedSubTab = index),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? activeColor
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? Colors.white : AppColors.textMuted,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : AppColors.textMuted,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                fontSize: 12.5,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: isSelected ? Colors.white.withValues(alpha: 0.25) : AppColors.background,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                "$count",
                style: TextStyle(
                  color: isSelected ? Colors.white : AppColors.primaryLight,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.glassBorder, width: 0.8),
              ),
              child: Center(
                child: Icon(
                  icon,
                  size: 36,
                  color: color,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
