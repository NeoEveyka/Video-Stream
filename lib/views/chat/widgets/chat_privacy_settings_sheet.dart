import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../services/chat_privacy_service.dart';
import '../../../services/chat_theme_service.dart';

/// 🛡️ ChatPrivacySettingsSheet
/// Ultra-clean, systematic bottom sheet allowing users to hide:
/// 1. Live Online Status (Incognito)
/// 2. Last Seen Timestamp
class ChatPrivacySettingsSheet extends StatelessWidget {
  const ChatPrivacySettingsSheet({super.key});

  static void show(BuildContext context) {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const ChatPrivacySettingsSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = ChatThemeService.instance.currentTheme;
    final isLight = theme.isLight;
    final privacy = ChatPrivacyService.instance;

    final sheetBg = isLight ? const Color(0xFFFFFFFF) : const Color(0xFF131A26);
    final podBg = isLight ? const Color(0xFFF8FAFC) : const Color(0xFF1B2433);
    final borderColor = isLight ? const Color(0xFFE2E8F0) : const Color(0xFF283548);
    final textPrimary = isLight ? const Color(0xFF0F172A) : Colors.white;
    final textSecondary = isLight ? const Color(0xFF64748B) : const Color(0xFF94A3B8);

    return Container(
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(
          top: BorderSide(color: borderColor, width: 1.2),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isLight ? 0.08 : 0.4),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: AnimatedBuilder(
          animation: privacy,
          builder: (context, _) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Drag Handle
                  Center(
                    child: Container(
                      width: 42,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: textSecondary.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 2. Header with Shield Icon
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF38BDF8), Color(0xFF2563EB)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF2563EB).withValues(alpha: 0.35),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.security_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Chat Privacy & Status",
                              style: TextStyle(
                                color: textPrimary,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              "Manage your online presence & activity visibility",
                              style: TextStyle(
                                color: textSecondary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),

                  // 3. Setting Tile: Hide Online Status
                  _buildPrivacySwitchCard(
                    context: context,
                    icon: Icons.visibility_off_rounded,
                    iconColor: const Color(0xFF10B981),
                    iconBg: const Color(0xFF10B981).withValues(alpha: 0.12),
                    title: "Hide Live Online Status",
                    subtitle:
                        "If you don't share your online status, you won't be able to see other users' online status either.",
                    value: privacy.hideOnlineStatus,
                    onChanged: (val) {
                      HapticFeedback.selectionClick();
                      privacy.setHideOnlineStatus(val);
                    },
                    podBg: podBg,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                  ),
                  const SizedBox(height: 12),

                  // 4. Setting Tile: Hide Last Seen
                  _buildPrivacySwitchCard(
                    context: context,
                    icon: Icons.schedule_rounded,
                    iconColor: const Color(0xFF8B5CF6),
                    iconBg: const Color(0xFF8B5CF6).withValues(alpha: 0.12),
                    title: "Hide Last Seen",
                    subtitle:
                        "If you don't share your last seen, you won't be able to see other users' last seen timestamp either.",
                    value: privacy.hideLastSeen,
                    onChanged: (val) {
                      HapticFeedback.selectionClick();
                      privacy.setHideLastSeen(val);
                    },
                    podBg: podBg,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                  ),
                  const SizedBox(height: 12),

                  // 5. Setting Tile: Auto-Save Media to Gallery
                  _buildPrivacySwitchCard(
                    context: context,
                    icon: Icons.photo_library_rounded,
                    iconColor: const Color(0xFFF59E0B),
                    iconBg: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                    title: "Auto-Save Media to Gallery",
                    subtitle:
                        "Automatically export incoming photos and videos to phone gallery. When OFF, media is stored privately in app storage and won't clutter your gallery unless manually saved.",
                    value: privacy.autoSaveToGallery,
                    onChanged: (val) {
                      HapticFeedback.selectionClick();
                      privacy.setAutoSaveToGallery(val);
                    },
                    podBg: podBg,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                  ),
                  const SizedBox(height: 18),

                  // 5. WhatsApp-Style Privacy Information Card
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isLight
                          ? const Color(0xFFEFF6FF)
                          : const Color(0xFF1E293B).withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isLight
                            ? const Color(0xFFBFDBFE)
                            : const Color(0xFF334155),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.verified_user_outlined,
                          color: Color(0xFF38BDF8),
                          size: 19,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            "Reciprocal Privacy Protection: Just like WhatsApp, if you turn off your own Online Status or Last Seen, you will not see other users' Online Status or Last Seen either. Updates take effect immediately.",
                            style: TextStyle(
                              color: isLight
                                  ? const Color(0xFF1E3A8A)
                                  : const Color(0xFFCBD5E1),
                              fontSize: 12.0,
                              height: 1.45,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 6. Done / Close Button
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        Navigator.pop(context);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2563EB),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        "Done",
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.1,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildPrivacySwitchCard({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    required Color podBg,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: podBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: textSecondary,
                    fontSize: 11.5,
                    height: 1.35,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Switch.adaptive(
            value: value,
            activeThumbColor: const Color(0xFF2563EB),
            activeTrackColor: const Color(0xFF38BDF8).withValues(alpha: 0.4),
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
