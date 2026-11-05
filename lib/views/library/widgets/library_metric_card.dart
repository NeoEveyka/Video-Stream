import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../utils/constants.dart';
import '../../plugins/plugins_screen.dart';
import '../../profile/sub_screens/extracted_links_screen.dart';
import '../../watch_party/watch_party_lobby_screen.dart';
import '../../watch_party/watch_party_room_screen.dart';
import '../liked_videos_screen.dart';

/// Systematic, ultra-compact metric card for the Library dashboard
class LibraryMetricCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final String value;
  final VoidCallback onTap;
  final Color accentColor;
  final String? badgeText;
  final Color? badgeColor;
  final bool isStatus;
  final bool isLive;

  const LibraryMetricCard({
    super.key,
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.value,
    required this.onTap,
    required this.accentColor,
    this.badgeText,
    this.badgeColor,
    this.isStatus = false,
    this.isLive = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppColors.glassBorder,
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 5,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Top Row: Icon + Value/Badge
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: accentColor.withValues(alpha: 0.22),
                        width: 1,
                      ),
                    ),
                    child: Center(
                      child: Icon(icon, color: accentColor, size: 15),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: (badgeColor ?? accentColor).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: (badgeColor ?? accentColor).withValues(alpha: 0.22),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isLive) ...[
                          Container(
                            width: 5,
                            height: 5,
                            margin: const EdgeInsets.only(right: 3),
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.onlineGreen,
                            ),
                          ),
                        ],
                        Text(
                          badgeText ?? value,
                          style: TextStyle(
                            color: badgeColor ?? accentColor,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // Label
              Text(
                label,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 1),
              // Subtitle
              Text(
                subtitle,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 10,
                  fontWeight: FontWeight.w400,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact horizontal banner strip for Watch Party
class LibraryWatchPartyStrip extends StatelessWidget {
  final bool hasPartyRoom;
  final VoidCallback onTap;

  const LibraryWatchPartyStrip({
    super.key,
    required this.hasPartyRoom,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accentColor =
        hasPartyRoom ? AppColors.onlineGreen : const Color(0xFFF59E0B);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: hasPartyRoom
                  ? accentColor.withValues(alpha: 0.35)
                  : AppColors.glassBorder,
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 5,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.22),
                    width: 1,
                  ),
                ),
                child: Center(
                  child: Icon(
                    Icons.group_work_rounded,
                    color: accentColor,
                    size: 15,
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text(
                          "Watch Party",
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (hasPartyRoom) ...[
                          const SizedBox(width: 5),
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.onlineGreen,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      hasPartyRoom
                          ? "Active room in progress • Tap to join"
                          : "Synchronized playback & voice lobby",
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 10,
                        fontWeight: FontWeight.w400,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.22),
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      hasPartyRoom ? "LIVE" : "LOBBY",
                      style: TextStyle(
                        color: accentColor,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 13,
                      color: accentColor,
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

/// Systematic Metric Grid for Library Dashboard
class LibraryMetricsGrid extends StatelessWidget {
  final int savedCount;
  final int recentCount;
  final int likedCount;
  final int pluginsCount;
  final bool hasPartyRoom;

  const LibraryMetricsGrid({
    super.key,
    required this.savedCount,
    required this.recentCount,
    this.likedCount = 0,
    required this.pluginsCount,
    required this.hasPartyRoom,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
      child: Column(
        children: [
          // Row 1: Saved & Liked Videos
          Row(
            children: [
              Expanded(
                child: LibraryMetricCard(
                  icon: Icons.bookmark_rounded,
                  label: "Saved Videos",
                  subtitle: "Pinned bookmarks",
                  value: "$savedCount",
                  badgeText: "$savedCount",
                  accentColor: AppColors.primary,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            const ExtractedLinksScreen(mode: 'Saved'),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: LibraryMetricCard(
                  icon: Icons.thumb_up_alt_rounded,
                  label: "Liked Videos",
                  subtitle: "Your favorites",
                  value: "$likedCount",
                  badgeText: "$likedCount",
                  badgeColor: const Color(0xFFEF4444),
                  accentColor: const Color(0xFFEF4444),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const LikedVideosScreen(),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Row 2: Recent Videos & Plugins
          Row(
            children: [
              Expanded(
                child: LibraryMetricCard(
                  icon: Icons.video_collection_rounded,
                  label: "Recent Videos",
                  subtitle: "History collection",
                  value: "$recentCount",
                  badgeText: "$recentCount",
                  badgeColor: const Color(0xFF2AABEE),
                  accentColor: const Color(0xFF2AABEE),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            const ExtractedLinksScreen(mode: 'All'),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: LibraryMetricCard(
                  icon: Icons.extension_rounded,
                  label: "Plugins",
                  subtitle: "Sources & scrapers",
                  value: "$pluginsCount",
                  badgeText: "$pluginsCount Active",
                  badgeColor: const Color(0xFF8B5CF6),
                  accentColor: const Color(0xFF8B5CF6),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const PluginsScreen(),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Watch Party Compact Bar
          LibraryWatchPartyStrip(
            hasPartyRoom: hasPartyRoom,
            onTap: () {
              HapticFeedback.lightImpact();
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => hasPartyRoom
                      ? const WatchPartyRoomScreen()
                      : const WatchPartyLobbyScreen(),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
