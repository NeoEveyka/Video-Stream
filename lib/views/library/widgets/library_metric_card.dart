import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../utils/constants.dart';
import '../../plugins/plugins_screen.dart';
import '../../profile/sub_screens/extracted_links_screen.dart';
import '../../watch_party/watch_party_lobby_screen.dart';

/// Reusable individual metric tile with icon, title, subtitle, count, and status badge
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
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.glassBorder,
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Icon & Badge Header Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: accentColor.withValues(alpha: 0.25),
                        width: 1,
                      ),
                    ),
                    child: Center(
                      child: Icon(icon, color: accentColor, size: 19),
                    ),
                  ),
                  if (badgeText != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: (badgeColor ?? accentColor).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: (badgeColor ?? accentColor).withValues(alpha: 0.25),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isLive) ...[
                            Container(
                              width: 6,
                              height: 6,
                              margin: const EdgeInsets.only(right: 4),
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.onlineGreen,
                              ),
                            ),
                          ],
                          Text(
                            badgeText!,
                            style: TextStyle(
                              color: badgeColor ?? accentColor,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),

              // Value & Forward Arrow
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    value,
                    style: GoogleFonts.outfit(
                      color: isStatus && isLive
                          ? AppColors.onlineGreen
                          : AppColors.textPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 11,
                    color: AppColors.textMuted.withValues(alpha: 0.6),
                  ),
                ],
              ),
              const SizedBox(height: 2),

              // Main Label
              Text(
                label,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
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
                  fontSize: 10.5,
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

/// Systematic 2:2 Grid of metrics for Library Dashboard
class LibraryMetricsGrid extends StatelessWidget {
  final int savedCount;
  final int recentCount;
  final int pluginsCount;
  final bool hasPartyRoom;

  const LibraryMetricsGrid({
    super.key,
    required this.savedCount,
    required this.recentCount,
    required this.pluginsCount,
    required this.hasPartyRoom,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: LibraryMetricCard(
                  icon: Icons.bookmark_rounded,
                  label: "Saved Videos",
                  subtitle: "Pinned & bookmarked",
                  value: "$savedCount",
                  badgeText: savedCount > 0 ? "Saved" : null,
                  badgeColor: AppColors.primary,
                  accentColor: AppColors.primary,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ExtractedLinksScreen(mode: 'Saved'),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: LibraryMetricCard(
                  icon: Icons.video_collection_rounded,
                  label: "Recent Videos",
                  subtitle: "Extracted collection",
                  value: "$recentCount",
                  badgeText: recentCount > 0 ? "Videos" : null,
                  badgeColor: const Color(0xFF2AABEE),
                  accentColor: const Color(0xFF2AABEE),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ExtractedLinksScreen(mode: 'All'),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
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
              const SizedBox(width: 10),
              Expanded(
                child: LibraryMetricCard(
                  icon: Icons.group_work_rounded,
                  label: "Watch Party",
                  subtitle: hasPartyRoom ? "Room in progress" : "Sync play lobby",
                  value: hasPartyRoom ? "Live" : "Ready",
                  isStatus: true,
                  isLive: hasPartyRoom,
                  badgeText: hasPartyRoom ? "LIVE" : "LOBBY",
                  badgeColor: hasPartyRoom ? AppColors.onlineGreen : const Color(0xFFF59E0B),
                  accentColor: hasPartyRoom ? AppColors.onlineGreen : const Color(0xFFF59E0B),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const WatchPartyLobbyScreen(),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
