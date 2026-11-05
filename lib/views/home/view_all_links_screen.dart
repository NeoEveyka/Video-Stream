import 'package:flutter/material.dart';
import '../../models/link_model.dart';
import '../../utils/constants.dart';
import '../../widgets/fast_network_image.dart';
import '../player/video_player_screen.dart';

/// Generic full-screen "View All" list for any set of links (History / Extracted)
class ViewAllLinksScreen extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final List<LinkModel> links;

  const ViewAllLinksScreen({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.links,
  });

  void _openPlayer(BuildContext context, LinkModel link) {
    Navigator.push(
      context,
      VideoPlayerScreen.route(link: link),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded,
              color: AppColors.textPrimary, size: 18),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Center(child: Icon(icon, color: color, size: 16)),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(
            height: 1,
            thickness: 0.8,
            color: AppColors.glassBorder,
          ),
        ),
      ),
      body: links.isEmpty
          ? Center(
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
                      child: Icon(icon, size: 36, color: color),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    "No $title yet",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    "Play some videos to see them here",
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 20),
              itemCount: links.length,
              itemBuilder: (context, index) {
                final link = links[index];
                return _ViewAllCard(
                  link: link,
                  accentColor: color,
                  onTap: () => _openPlayer(context, link),
                );
              },
            ),
    );
  }
}

// ── List Item Card (Telegram Card Style) ──────────────────────────────────────
class _ViewAllCard extends StatelessWidget {
  final LinkModel link;
  final Color accentColor;
  final VoidCallback onTap;

  const _ViewAllCard({
    required this.link,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.glassBorder,
              width: 0.8,
            ),
            boxShadow: AppColors.glassShadow,
          ),
          child: Row(
            children: [
              // Thumbnail
              ClipRRect(
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                ),
                child: SizedBox(
                  width: 104,
                  height: 76,
                  child: FastNetworkImage(
                    imageUrl: link.thumbnailUrl,
                    fit: BoxFit.contain,
                    showFullWithBlur: true,
                    memCacheWidth: 300,
                  ),
                ),
              ),

              // Info
              Expanded(
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        link.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                        if (!link.isPublic) ...[
                          Icon(Icons.lock_rounded,
                              size: 11,
                              color: AppColors.textMuted),
                          const SizedBox(width: 3),
                          Text(
                            "Private",
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 10,
                            ),
                          ),
                        ] else ...[
                          Icon(Icons.public_rounded,
                              size: 11,
                              color: AppColors.textMuted),
                          const SizedBox(width: 3),
                          Text(
                            "Public",
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // Arrow
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.play_arrow_rounded,
                    color: accentColor, size: 20),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
}