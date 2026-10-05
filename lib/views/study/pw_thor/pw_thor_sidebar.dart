import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'pw_thor_theme.dart';

enum PWThorTab {
  study,
  batches,
  myBatches,
  keyPass,
  telegram,
  donateBatch,
  testSeries,
  contactUs,
}

class PWThorSidebar extends StatelessWidget {
  final PWThorTab selectedTab;
  final ValueChanged<PWThorTab> onTabSelected;

  const PWThorSidebar({
    super.key,
    required this.selectedTab,
    required this.onTabSelected,
  });

  Future<void> _openTelegram(BuildContext context) async {
    final uri = Uri.parse("https://t.me/pw_thor");
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Telegram Link: @pw_thor")),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Join Telegram: @pw_thor")),
        );
      }
    }
  }

  void _showInfoDialog(BuildContext context, String title, String content, IconData icon) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: PWThorColors.surfaceCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: PWThorColors.border),
        ),
        title: Row(
          children: [
            Icon(icon, color: PWThorColors.greenLight, size: 24),
            const SizedBox(width: 10),
            Text(title, style: const TextStyle(color: PWThorColors.textPrimary, fontSize: 18)),
          ],
        ),
        content: Text(
          content,
          style: const TextStyle(color: PWThorColors.textSecondary, fontSize: 14, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Close", style: TextStyle(color: PWThorColors.greenLight)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 230,
      decoration: const BoxDecoration(
        color: PWThorColors.sidebarBackground,
        border: Border(
          right: BorderSide(color: PWThorColors.divider, width: 1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Logo & App Name Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
            child: Row(
              children: [
                // Circular White Logo with Red/Black Lightning
                Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.bolt_rounded,
                      color: Color(0xFFE53935),
                      size: 22,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  "PW THOR",
                  style: TextStyle(
                    color: PWThorColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.school_outlined,
                  color: PWThorColors.textPrimary,
                  size: 18,
                ),
              ],
            ),
          ),

          // Menu Items
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                _buildNavItem(
                  tab: PWThorTab.study,
                  icon: Icons.menu_book_outlined,
                  label: "Study",
                ),
                const SizedBox(height: 6),
                _buildNavItem(
                  tab: PWThorTab.batches,
                  icon: Icons.tv_rounded,
                  label: "Batches",
                ),
                const SizedBox(height: 6),
                _buildNavItem(
                  tab: PWThorTab.myBatches,
                  icon: Icons.school_outlined,
                  label: "My Batches",
                ),
                const SizedBox(height: 6),
                _buildNavItem(
                  tab: PWThorTab.keyPass,
                  icon: Icons.key_rounded,
                  label: "24h Pass Key",
                  badgeColor: const Color(0xFF10B981),
                ),
                const SizedBox(height: 6),
                _buildActionItem(
                  icon: Icons.send_rounded,
                  label: "Join Telegram",
                  onTap: () => _openTelegram(context),
                ),
                const SizedBox(height: 6),
                _buildActionItem(
                  icon: Icons.favorite_border_rounded,
                  label: "Donate Batch",
                  onTap: () => _showInfoDialog(
                    context,
                    "Donate Batch",
                    "Share courses and batches with the community by donating batch tokens or requesting new series on Telegram.",
                    Icons.favorite_border_rounded,
                  ),
                ),
                const SizedBox(height: 6),
                _buildActionItem(
                  icon: Icons.check_box_outlined,
                  label: "Test Series",
                  onTap: () => _showInfoDialog(
                    context,
                    "Test Series",
                    "All upcoming Test Series and DPP question papers are directly accessible inside each batch chapter.",
                    Icons.check_box_outlined,
                  ),
                ),
                const SizedBox(height: 6),
                _buildActionItem(
                  icon: Icons.badge_outlined,
                  label: "Contact Us",
                  onTap: () => _showInfoDialog(
                    context,
                    "Contact Us",
                    "Need assistance or have requests? Contact the PWThor community on Telegram @pw_thor.",
                    Icons.badge_outlined,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavItem({
    required PWThorTab tab,
    required IconData icon,
    required String label,
    Color? badgeColor,
  }) {
    final isSelected = selectedTab == tab;

    return Container(
      decoration: BoxDecoration(
        color: isSelected ? PWThorColors.sidebarSelected : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => onTabSelected(tab),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Icon(
                  icon,
                  color: isSelected
                      ? PWThorColors.sidebarSelectedText
                      : (badgeColor ?? PWThorColors.sidebarUnselectedText),
                  size: 20,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: isSelected
                          ? PWThorColors.sidebarSelectedText
                          : PWThorColors.sidebarUnselectedText,
                      fontSize: 14,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                if (badgeColor != null)
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: badgeColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: badgeColor.withValues(alpha: 0.6),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionItem({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(
                icon,
                color: PWThorColors.sidebarUnselectedText,
                size: 20,
              ),
              const SizedBox(width: 14),
              Text(
                label,
                style: const TextStyle(
                  color: PWThorColors.sidebarUnselectedText,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
