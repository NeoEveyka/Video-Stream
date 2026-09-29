import 'dart:ui';
import 'package:flutter/material.dart';
import '../models/album_model.dart';
import '../models/existing_video_match.dart';
import '../models/link_model.dart';
import '../utils/constants.dart';
import '../views/albums/album_detail_screen.dart';
import '../views/player/video_player_screen.dart';
import 'custom_button.dart';

class DuplicateVideoDialog extends StatelessWidget {
  final ExistingVideoMatch match;
  final String? inputUrl;
  final VoidCallback? onExtractAnyway;

  const DuplicateVideoDialog({
    super.key,
    required this.match,
    this.inputUrl,
    this.onExtractAnyway,
  });

  /// Shows the Duplicate Video Dialog Bottom Sheet.
  /// Returns `true` if user wants to proceed with extraction/adding anyway,
  /// or `false` / `null` if dismissed or navigated.
  static Future<bool> show(
    BuildContext context, {
    required ExistingVideoMatch match,
    String? inputUrl,
  }) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black87,
      builder: (ctx) => DuplicateVideoDialog(
        match: match,
        inputUrl: inputUrl,
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final link = match.link;
    final album = match.album;
    final isDirect = match.isDirectUpload;

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        decoration: BoxDecoration(
          color: const Color(0xFF13151F),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(
            color: AppColors.primary.withValues(alpha: 0.35),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.6),
              blurRadius: 30,
              offset: const Offset(0, -5),
            ),
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.12),
              blurRadius: 20,
              spreadRadius: 2,
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag Handle
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
                  width: 44,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),

              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header Alert Badge & Title
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.amber.shade700,
                                  Colors.orange.shade800,
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.orange.withValues(alpha: 0.35),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.history_rounded,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Text(
                                      "Video Already Exists!",
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 17,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.amber.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
                                      ),
                                      child: const Text(
                                        "DUPLICATE",
                                        style: TextStyle(
                                          color: Colors.amber,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  "This URL has already been uploaded / saved in the app.",
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.65),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.of(context).pop(false),
                            icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 22),
                            tooltip: "Close",
                          ),
                        ],
                      ),

                      const SizedBox(height: 18),

                      // Video Preview Card
                      Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF1B1E2E),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.08),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Thumbnail / Video Header
                            Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                                  child: Container(
                                    height: 140,
                                    width: double.infinity,
                                    color: const Color(0xFF0F111A),
                                    child: link.thumbnailUrl.isNotEmpty
                                        ? Image.network(
                                            link.thumbnailUrl,
                                            fit: BoxFit.cover,
                                            errorBuilder: (context, error, stackTrace) => _buildPlaceholderMedia(link),
                                          )
                                        : _buildPlaceholderMedia(link),
                                  ),
                                ),
                                // Gradient Overlay
                                Positioned.fill(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                                      gradient: LinearGradient(
                                        colors: [
                                          Colors.transparent,
                                          Colors.black.withValues(alpha: 0.7),
                                        ],
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                      ),
                                    ),
                                  ),
                                ),
                                // Category Pill
                                Positioned(
                                  top: 10,
                                  left: 10,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.7),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: AppColors.primary.withValues(alpha: 0.5),
                                        width: 1,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.movie_filter_rounded,
                                          color: AppColors.primaryLight,
                                          size: 13,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          link.category,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                // Stream Type Badge
                                Positioned(
                                  top: 10,
                                  right: 10,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: link.isExtracted
                                          ? AppColors.successGreen.withValues(alpha: 0.85)
                                          : Colors.blueAccent.withValues(alpha: 0.85),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          link.isExtracted ? Icons.bolt_rounded : Icons.link_rounded,
                                          color: Colors.white,
                                          size: 13,
                                        ),
                                        const SizedBox(width: 3),
                                        Text(
                                          link.isExtracted ? "Direct MP4" : "Web Stream",
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                // Duration / Views bottom bar
                                if (link.duration != null && link.duration!.isNotEmpty)
                                  Positioned(
                                    bottom: 10,
                                    right: 10,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.8),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        link.duration!,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),

                            // Video Info Content
                            Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    link.title.isNotEmpty ? link.title : 'Untitled Video',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.bold,
                                      height: 1.25,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    link.originalUrl,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.45),
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Location / Folder Hierarchy Section
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isDirect
                              ? AppColors.primary.withValues(alpha: 0.08)
                              : Colors.teal.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isDirect
                                ? AppColors.primary.withValues(alpha: 0.3)
                                : Colors.teal.withValues(alpha: 0.35),
                            width: 1.2,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  isDirect ? Icons.cloud_done_rounded : Icons.folder_special_rounded,
                                  color: isDirect ? AppColors.primaryLight : Colors.tealAccent,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  isDirect ? "Location: Main Library / Feed" : "Location: Folder / Subfolder",
                                  style: TextStyle(
                                    color: isDirect ? AppColors.primaryLight : Colors.tealAccent,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),

                            if (isDirect) ...[
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary.withValues(alpha: 0.15),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.public_rounded,
                                      color: AppColors.primaryLight,
                                      size: 14,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      link.isPublic ? "Uploaded as Public Link on Home Feed" : "Saved in your Private Library",
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ] else ...[
                              // Folder Hierarchy Breadcrumbs
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  for (int i = 0; i < match.folderBreadcrumbs.length; i++) ...[
                                    _buildBreadcrumbChip(
                                      context,
                                      album: match.folderBreadcrumbs[i],
                                      isLeaf: i == match.folderBreadcrumbs.length - 1,
                                    ),
                                    if (i < match.folderBreadcrumbs.length - 1)
                                      const Icon(
                                        Icons.chevron_right_rounded,
                                        color: Colors.white38,
                                        size: 16,
                                      ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                "Uploaded inside album: '${match.albumTitle}'\nYou can navigate inside this folder directly using the button below.",
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.7),
                                  fontSize: 11.5,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),

                      const SizedBox(height: 22),

                      // Action Buttons
                      Column(
                        children: [
                          // 1. Play Video Directly
                          PrimaryGradientButton(
                            text: "Play Video Directly",
                            icon: Icons.play_arrow_rounded,
                            onPressed: () {
                              Navigator.of(context).pop(false);
                              Navigator.push(
                                context,
                                VideoPlayerScreen.route(link: link),
                              );
                            },
                          ),

                          // 2. Go to Folder / Subfolder (if in album)
                          if (!isDirect && album != null) ...[
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              height: 48,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.teal.shade800.withValues(alpha: 0.7),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    side: BorderSide(
                                      color: Colors.tealAccent.withValues(alpha: 0.4),
                                      width: 1,
                                    ),
                                  ),
                                  elevation: 0,
                                ),
                                icon: const Icon(Icons.folder_open_rounded, size: 20, color: Colors.tealAccent),
                                label: Text(
                                  "Open Folder: ${album.title}",
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                onPressed: () {
                                  Navigator.of(context).pop(false);
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => AlbumDetailScreen(album: album),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],

                          const SizedBox(height: 10),

                          // 3. Re-Extract / Add Anyway & Cancel
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.white70,
                                    side: BorderSide(
                                      color: Colors.white.withValues(alpha: 0.15),
                                    ),
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  icon: const Icon(Icons.close_rounded, size: 16),
                                  label: const Text("Dismiss"),
                                  onPressed: () => Navigator.of(context).pop(false),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.primaryLight,
                                    side: BorderSide(
                                      color: AppColors.primary.withValues(alpha: 0.5),
                                    ),
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  icon: const Icon(Icons.refresh_rounded, size: 16),
                                  label: const Text("Extract Anyway"),
                                  onPressed: () {
                                    Navigator.of(context).pop(true);
                                    onExtractAnyway?.call();
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBreadcrumbChip(
    BuildContext context, {
    required AlbumModel album,
    required bool isLeaf,
  }) {
    return InkWell(
      onTap: () {
        Navigator.of(context).pop(false);
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => AlbumDetailScreen(album: album),
          ),
        );
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: isLeaf ? Colors.teal.withValues(alpha: 0.25) : const Color(0xFF22283A),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isLeaf ? Colors.tealAccent.withValues(alpha: 0.6) : Colors.white12,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isLeaf ? Icons.folder_rounded : Icons.folder_outlined,
              size: 14,
              color: isLeaf ? Colors.tealAccent : Colors.white70,
            ),
            const SizedBox(width: 5),
            Text(
              album.title,
              style: TextStyle(
                color: isLeaf ? Colors.tealAccent : Colors.white,
                fontSize: 12,
                fontWeight: isLeaf ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceholderMedia(LinkModel link) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            link.isImage ? Icons.image_rounded : Icons.play_circle_fill_rounded,
            size: 40,
            color: Colors.white24,
          ),
          const SizedBox(height: 4),
          Text(
            link.isImage ? "Photo" : "Video Stream",
            style: const TextStyle(
              color: Colors.white38,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}
