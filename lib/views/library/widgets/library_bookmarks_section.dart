import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/link_model.dart';
import '../../../utils/constants.dart';
import '../../my_links/my_links_screen.dart';
import 'library_empty_state.dart';
import 'library_video_tile.dart';

/// Bookmarked videos section for Library Screen
class LibraryBookmarksSection extends StatelessWidget {
  final List<LinkModel> bookmarks;
  final bool showViewAll;
  final void Function(int tabIndex)? onSelectTab;

  const LibraryBookmarksSection({
    super.key,
    required this.bookmarks,
    required this.showViewAll,
    this.onSelectTab,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.bookmark_rounded,
                    color: AppColors.primary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Bookmarked Videos",
                      style: GoogleFonts.outfit(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      "${bookmarks.length} Saved items",
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            TextButton.icon(
              onPressed: () {
                HapticFeedback.lightImpact();
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const MyLinksScreen(initialTab: 0),
                  ),
                );
              },
              icon: const Icon(Icons.open_in_new_rounded, size: 14),
              label: const Text("Manage Full", style: TextStyle(fontSize: 12)),
              style: TextButton.styleFrom(foregroundColor: AppColors.primary),
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (bookmarks.isEmpty) ...[
          LibraryEmptyState(
            icon: Icons.bookmark_border_rounded,
            title: "No bookmarked videos",
            subtitle:
                "Explore feeds and tap the bookmark ribbon to save your favorite videos here.",
            buttonText: "Browse Public Feed",
            onAction: () {
              if (onSelectTab != null) {
                onSelectTab!(0); // Switch to Home Feed
              }
            },
          ),
        ] else ...[
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: bookmarks.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (ctx, idx) =>
                LibraryVideoTile(link: bookmarks[idx], isRecent: false),
          ),
        ],
      ],
    );
  }
}
