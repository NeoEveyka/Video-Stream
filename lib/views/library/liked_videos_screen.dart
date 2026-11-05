import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../models/liked_video_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/liked_videos_provider.dart';
import '../../providers/theme_provider.dart';
import '../../utils/constants.dart';
import '../../widgets/fast_network_image.dart';
import '../player/video_player_screen.dart';

/// Screen displaying all videos liked by the user
class LikedVideosScreen extends StatefulWidget {
  const LikedVideosScreen({super.key});

  @override
  State<LikedVideosScreen> createState() => _LikedVideosScreenState();
}

class _LikedVideosScreenState extends State<LikedVideosScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _selectedCategory = 'All';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);

    if (diff.inMinutes < 1) return "Just now";
    if (diff.inHours < 1) return "${diff.inMinutes}m ago";
    if (diff.inDays < 1) return "${diff.inHours}h ago";
    if (diff.inDays == 1) return "Yesterday";
    if (diff.inDays < 7) return "${diff.inDays}d ago";
    return "${dt.day}/${dt.month}/${dt.year}";
  }

  void _showClearAllDialog(BuildContext context, String userId) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: AppColors.glassBorder),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.delete_sweep_rounded,
                color: Colors.redAccent,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              "Clear Liked Videos?",
              style: GoogleFonts.outfit(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ],
        ),
        content: Text(
          "Are you sure you want to remove all videos from your liked collection? This action cannot be undone.",
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              "Cancel",
              style: TextStyle(color: AppColors.textMuted),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              final messenger = ScaffoldMessenger.of(context);
              final likedProv = context.read<LikedVideosProvider>();
              await likedProv.clearAll(userId);
              if (mounted) {
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text("All liked videos cleared"),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: const Text("Clear All", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeProvider>();
    final authUser = context.watch<AuthProvider>().userModel;
    final likedProv = context.watch<LikedVideosProvider>();
    final allLiked = likedProv.likedVideos;

    final query = _searchController.text.trim().toLowerCase();

    // Collect available categories
    final Set<String> categories = {'All'};
    for (final v in allLiked) {
      if (v.category.isNotEmpty) categories.add(v.category);
    }

    final filteredVideos = allLiked.where((v) {
      final matchesQuery = query.isEmpty ||
          v.title.toLowerCase().contains(query) ||
          v.category.toLowerCase().contains(query) ||
          v.originalUrl.toLowerCase().contains(query);

      final matchesCat =
          _selectedCategory == 'All' || v.category == _selectedCategory;

      return matchesQuery && matchesCat;
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.cardBg,
        elevation: 0,
        centerTitle: false,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.textPrimary, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.thumb_up_alt_rounded,
                color: Color(0xFFEF4444),
                size: 19,
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Liked Videos",
                  style: GoogleFonts.outfit(
                    color: AppColors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  "${allLiked.length} ${allLiked.length == 1 ? 'Video' : 'Videos'}",
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          if (allLiked.isNotEmpty) ...[
            IconButton(
              icon: Icon(Icons.playlist_play_rounded, color: AppColors.primaryLight, size: 26),
              tooltip: "Play All",
              onPressed: () {
                HapticFeedback.lightImpact();
                final firstLink = allLiked.first.toLinkModel();
                Navigator.push(
                  context,
                  VideoPlayerScreen.route(link: firstLink),
                );
              },
            ),
            IconButton(
              icon: Icon(Icons.delete_sweep_outlined, color: AppColors.textMuted, size: 22),
              tooltip: "Clear All",
              onPressed: () => _showClearAllDialog(context, authUser.uid),
            ),
          ],
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Search Bar
            if (allLiked.isNotEmpty)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                decoration: BoxDecoration(
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.glassBorder),
                ),
                child: TextField(
                  controller: _searchController,
                  style: TextStyle(color: AppColors.textPrimary, fontSize: 13.5),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: "Search in liked videos...",
                    hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 13.5),
                    prefixIcon: Icon(Icons.search_rounded, color: AppColors.textMuted, size: 20),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: Icon(Icons.close_rounded, color: AppColors.textMuted, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  ),
                ),
              ),

            // Category Chips if multiple
            if (categories.length > 2)
              Container(
                height: 38,
                margin: const EdgeInsets.only(bottom: 8),
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  itemCount: categories.length,
                  separatorBuilder: (_, index) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final cat = categories.elementAt(index);
                    final isSel = _selectedCategory == cat;
                    return ChoiceChip(
                      showCheckmark: false,
                      label: Text(
                        cat,
                        style: TextStyle(
                          color: isSel ? Colors.white : AppColors.textSecondary,
                          fontSize: 12,
                          fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                        ),
                      ),
                      selected: isSel,
                      selectedColor: AppColors.primary,
                      backgroundColor: AppColors.cardBg,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: isSel ? AppColors.primary : AppColors.glassBorder,
                        ),
                      ),
                      onSelected: (val) {
                        if (val) setState(() => _selectedCategory = cat);
                      },
                    );
                  },
                ),
              ),

            // Main List View or Empty State
            Expanded(
              child: filteredVideos.isEmpty
                  ? _buildEmptyState(query.isNotEmpty || _selectedCategory != 'All')
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      physics: const BouncingScrollPhysics(),
                      itemCount: filteredVideos.length,
                      separatorBuilder: (_, index) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final item = filteredVideos[index];
                        return _buildLikedVideoCard(context, item, authUser.uid);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isFiltered) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: Icon(
                  Icons.thumb_up_alt_outlined,
                  size: 40,
                  color: Color(0xFFEF4444),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              isFiltered ? "No matching liked videos" : "No Liked Videos Yet",
              style: GoogleFonts.outfit(
                color: AppColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isFiltered
                  ? "Try searching with a different title or select 'All' categories."
                  : "Tap the Like button on any video while playing to add it to your personal liked collection.",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            if (isFiltered) ...[
              const SizedBox(height: 16),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () {
                  _searchController.clear();
                  setState(() => _selectedCategory = 'All');
                },
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text("Reset Filters"),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLikedVideoCard(
    BuildContext context,
    LikedVideoModel item,
    String userId,
  ) {
    return Dismissible(
      key: Key(item.id.isNotEmpty ? item.id : item.originalUrl),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: Colors.redAccent.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Icon(Icons.delete_outline_rounded, color: Colors.white, size: 24),
      ),
      onDismissed: (_) {
        context.read<LikedVideosProvider>().removeLike(
              userId,
              id: item.id,
              linkId: item.linkId,
              originalUrl: item.originalUrl,
            );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Removed '${item.cleanTitle}'"),
            action: SnackBarAction(
              label: "Undo",
              textColor: AppColors.primaryLight,
              onPressed: () {
                context.read<LikedVideosProvider>().toggleLike(
                      userId,
                      item.toLinkModel(),
                    );
              },
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      },
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            Navigator.push(
              context,
              VideoPlayerScreen.route(link: item.toLinkModel()),
            );
          },
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.glassBorder),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                // Thumbnail
                SizedBox(
                  width: 104,
                  height: 70,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          color: AppColors.surfaceLight,
                          child: item.thumbnailUrl.isNotEmpty
                              ? FastNetworkImage(
                                  imageUrl: item.thumbnailUrl,
                                  fit: BoxFit.cover,
                                )
                              : Center(
                                  child: Icon(
                                    Icons.movie_creation_outlined,
                                    color: AppColors.textMuted.withValues(alpha: 0.6),
                                    size: 26,
                                  ),
                                ),
                        ),
                      ),
                      // Play icon badge
                      Center(
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.8),
                              width: 1,
                            ),
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                      ),
                      // Duration badge if present
                      if (item.duration != null && item.duration!.isNotEmpty)
                        Positioned(
                          right: 4,
                          bottom: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.75),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              item.duration!,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                const SizedBox(width: 12),

                // Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.cleanTitle,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          if (item.category.isNotEmpty) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceLight,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: AppColors.glassBorder),
                              ),
                              child: Text(
                                item.category,
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Icon(
                            Icons.access_time_rounded,
                            size: 11,
                            color: AppColors.textMuted,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            _formatDate(item.likedAt),
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Unlike / Remove Button
                IconButton(
                  icon: const Icon(
                    Icons.thumb_up_alt_rounded,
                    color: Color(0xFFEF4444),
                    size: 19,
                  ),
                  tooltip: "Remove from Liked",
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    context.read<LikedVideosProvider>().removeLike(
                          userId,
                          id: item.id,
                          linkId: item.linkId,
                          originalUrl: item.originalUrl,
                        );
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text("Removed '${item.cleanTitle}'"),
                        action: SnackBarAction(
                          label: "Undo",
                          textColor: AppColors.primaryLight,
                          onPressed: () {
                            context.read<LikedVideosProvider>().toggleLike(
                                  userId,
                                  item.toLinkModel(),
                                );
                          },
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
