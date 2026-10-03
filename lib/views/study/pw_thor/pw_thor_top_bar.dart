import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/study_course_provider.dart';
import 'pw_thor_theme.dart';

class PWThorTopBar extends StatelessWidget implements PreferredSizeWidget {
  final VoidCallback? onBack;
  final VoidCallback? onMenuToggle;
  final bool showMenuButton;

  const PWThorTopBar({
    super.key,
    this.onBack,
    this.onMenuToggle,
    this.showMenuButton = false,
  });

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final studyProvider = context.watch<StudyCourseProvider>();
    final user = authProvider.userModel;

    final String displayName = user.displayName.isNotEmpty
        ? user.displayName
        : (user.email.isNotEmpty
            ? user.email.split('@').first
            : "PWThor User 82a3");

    final String avatarInitials = displayName.length >= 2
        ? displayName.substring(0, 2).toUpperCase()
        : "PW";

    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: PWThorColors.background,
        border: Border(
          bottom: BorderSide(color: PWThorColors.divider, width: 1),
        ),
      ),
      child: Row(
        children: [
          // Menu button on mobile if needed
          if (showMenuButton)
            IconButton(
              icon: const Icon(Icons.menu_rounded, color: PWThorColors.textPrimary, size: 22),
              onPressed: onMenuToggle,
            ),

          // Back Button
          InkWell(
            onTap: onBack ?? () => Navigator.maybePop(context),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: const [
                  Icon(Icons.chevron_left_rounded, color: PWThorColors.textPrimary, size: 22),
                  SizedBox(width: 4),
                  Text(
                    "Back",
                    style: TextStyle(
                      color: PWThorColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),

          const Spacer(),

          // XP Badge (⭐ 0 XP)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: PWThorColors.surfaceCard,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: PWThorColors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.star_rounded, color: PWThorColors.amberAccent, size: 16),
                const SizedBox(width: 5),
                Text(
                  "${studyProvider.userXp} XP",
                  style: const TextStyle(
                    color: PWThorColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 12),

          // Dark Theme Moon Icon
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: PWThorColors.surfaceCard,
              shape: BoxShape.circle,
              border: Border.all(color: PWThorColors.border),
            ),
            child: const Icon(
              Icons.dark_mode_outlined,
              color: PWThorColors.textSecondary,
              size: 16,
            ),
          ),

          const SizedBox(width: 12),

          // User Greeting & Avatar
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                "Hi, ${displayName.length > 15 ? '${displayName.substring(0, 15)}...' : displayName}",
                style: const TextStyle(
                  color: PWThorColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 10),
              CircleAvatar(
                radius: 16,
                backgroundColor: const Color(0xFF374151),
                child: Text(
                  avatarInitials,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
