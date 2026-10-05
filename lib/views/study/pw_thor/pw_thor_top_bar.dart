import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/study_course_provider.dart';
import '../../../services/study_key_service.dart';
import 'pw_thor_theme.dart';
import 'views/pw_thor_key_screen.dart';

class PWThorTopBar extends StatelessWidget implements PreferredSizeWidget {
  final VoidCallback? onBack;
  final VoidCallback? onMenuToggle;
  final bool showMenuButton;
  final bool showKeyBadge;
  final String title;

  const PWThorTopBar({
    super.key,
    this.onBack,
    this.onMenuToggle,
    this.showMenuButton = false,
    this.showKeyBadge = true,
    this.title = 'PW Thor',
  });

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final studyProvider = context.watch<StudyCourseProvider>();
    final user = authProvider.userModel;

    final String displayName = user.displayName.isNotEmpty
        ? user.displayName
        : (user.email.isNotEmpty ? user.email.split('@').first : "Student");

    final String avatarInitials = displayName.length >= 2
        ? displayName.substring(0, 2).toUpperCase()
        : "PW";

    return SafeArea(
      bottom: false,
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: const BoxDecoration(
          color: PWThorColors.background,
          border: Border(
            bottom: BorderSide(color: PWThorColors.divider, width: 1),
          ),
        ),
        child: Row(
          children: [
            // Menu Button if enabled
            if (showMenuButton) ...[
              IconButton(
                icon: const Icon(Icons.menu_rounded, color: PWThorColors.textPrimary, size: 22),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                onPressed: onMenuToggle,
              ),
              const SizedBox(width: 2),
            ],

            // Back Button & Screen Title (Flexible so it NEVER overflows!)
            Expanded(
              child: InkWell(
                onTap: onBack ?? () => Navigator.maybePop(context),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: BoxDecoration(
                    color: PWThorColors.surfaceCard,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: PWThorColors.border.withValues(alpha: 0.5)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.arrow_back_ios_new_rounded, color: PWThorColors.textPrimary, size: 14),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          title,
                          style: const TextStyle(
                            color: PWThorColors.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.1,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // 24h Key Pass Status Button (optional)
            if (showKeyBadge) ...[
              const SizedBox(width: 8),
              ValueListenableBuilder<StudyKeyInfo?>(
                valueListenable: StudyKeyService.instance.keyInfoNotifier,
                builder: (context, keyInfo, _) {
                  final bool isActive = keyInfo?.isValid ?? false;
                  final int hours = (keyInfo?.remainingDuration.inHours ?? 0).clamp(0, 24);
                  final Color dotColor = isActive
                      ? (hours < 2 ? const Color(0xFFF59E0B) : const Color(0xFF10B981))
                      : const Color(0xFFEF4444);
                  final String text = isActive
                      ? (hours > 0 ? "${hours}h Pass" : "<1h Pass")
                      : "Pass Key";

                  return InkWell(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const PWThorKeyScreen()),
                      );
                    },
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E2433),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: dotColor.withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.key_rounded, color: dotColor, size: 14),
                          const SizedBox(width: 4),
                          Text(
                            text,
                            style: TextStyle(
                              color: dotColor,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: dotColor,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: dotColor.withValues(alpha: 0.8),
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],


            const SizedBox(width: 6),

            // XP Badge (⭐ 25 XP)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFF1E2433),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: PWThorColors.amberAccent.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.stars_rounded, color: PWThorColors.amberAccent, size: 15),
                  const SizedBox(width: 3),
                  Text(
                    "${studyProvider.userXp} XP",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 6),

            // User Avatar
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [Color(0xFF3B82F6), Color(0xFF1D4ED8)],
                ),
                border: Border.all(color: Colors.white24, width: 1.2),
              ),
              child: Center(
                child: Text(
                  avatarInitials,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
