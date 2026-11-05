import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/link_model.dart';
import '../../../utils/constants.dart';
import '../../add_link/add_link_screen.dart';
import 'library_empty_state.dart';
import 'library_video_tile.dart';

/// Recently added video links section for Library Screen
class LibraryRecentSection extends StatelessWidget {
  final List<LinkModel> links;
  final bool showViewAll;
  final VoidCallback? onViewAll;

  const LibraryRecentSection({
    super.key,
    required this.links,
    required this.showViewAll,
    this.onViewAll,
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
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Center(
                    child: Icon(
                      Icons.video_collection_rounded,
                      color: AppColors.primary,
                      size: 15,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Recently Added Videos",
                      style: GoogleFonts.outfit(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      "${links.length} Videos in your personal collection",
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (showViewAll && links.length > 3)
              TextButton(
                onPressed: onViewAll,
                style: TextButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  "View All",
                  style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),

        if (links.isEmpty) ...[
          LibraryEmptyState(
            icon: Icons.video_library_outlined,
            title: "No videos added yet",
            subtitle:
                "Use the 'Quick Add Video Link' box above to import your first video stream.",
            buttonText: "Add Link Now",
            onAction: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AddLinkScreen()),
            ),
          ),
        ] else ...[
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: links.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (ctx, idx) =>
                LibraryVideoTile(link: links[idx], isRecent: true),
          ),
        ],
      ],
    );
  }
}
