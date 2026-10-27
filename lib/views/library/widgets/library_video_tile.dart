import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../models/link_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/link_provider.dart';
import '../../../utils/constants.dart';
import '../../../widgets/fast_network_image.dart';
import '../../player/video_player_screen.dart';

/// Reusable compact, systematic video item tile for Recent and Bookmarked sections
class LibraryVideoTile extends StatelessWidget {
  final LinkModel link;
  final bool isRecent;

  const LibraryVideoTile({
    super.key,
    required this.link,
    this.isRecent = false,
  });

  @override
  Widget build(BuildContext context) {
    final authUserId = context.read<AuthProvider>().userModel.uid;
    final isBookmarked = link.isSavedBy(authUserId);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          Navigator.push(context, VideoPlayerScreen.route(link: link));
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 84, // Uniform fixed height for systematic vertical pacing
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppColors.glassBorder,
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // 1. Fixed Aspect Ratio Video Thumbnail
              SizedBox(
                width: 104,
                height: 68,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        color: AppColors.surfaceLight,
                        child: link.thumbnailUrl.isNotEmpty
                            ? FastNetworkImage(
                                imageUrl: link.thumbnailUrl,
                                fit: BoxFit.cover,
                              )
                            : Center(
                                child: Icon(
                                  Icons.movie_creation_outlined,
                                  color: AppColors.textMuted.withValues(
                                    alpha: 0.6,
                                  ),
                                  size: 26,
                                ),
                              ),
                      ),
                    ),
                    // Micro Play Overlay Icon
                    Center(
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.58),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.35),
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
                    // Duration Pill Badge
                    if (link.duration != null &&
                        link.duration!.trim().isNotEmpty)
                      Positioned(
                        bottom: 4,
                        right: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4.5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            link.duration!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),

              // 2. Info Column (Title + Structured Metadata)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      link.title.trim().isNotEmpty
                          ? link.title
                          : "Untitled Stream",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.outfit(
                        color: AppColors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.1,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        // Category Tag
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(
                                color: AppColors.primary.withValues(alpha: 0.18),
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              link.category.trim().isNotEmpty
                                  ? link.category
                                  : "General",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.primary,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        // Privacy indicator badge
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceLight,
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: AppColors.glassBorder,
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                link.isPublic
                                    ? Icons.public_rounded
                                    : Icons.lock_outline_rounded,
                                size: 10,
                                color: link.isPublic
                                    ? AppColors.onlineGreen
                                    : AppColors.textMuted,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                link.isPublic ? "Public" : "Private",
                                style: TextStyle(
                                  color: link.isPublic
                                      ? AppColors.onlineGreen
                                      : AppColors.textMuted,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // 3. Bookmark Action Button (Non-overlapping)
              Container(
                margin: const EdgeInsets.only(left: 4),
                child: IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  icon: Icon(
                    isBookmarked
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    color: isBookmarked ? AppColors.primary : AppColors.textMuted,
                    size: 21,
                  ),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    context.read<LinkProvider>().toggleBookmarkLink(
                          authUserId,
                          link,
                        );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
