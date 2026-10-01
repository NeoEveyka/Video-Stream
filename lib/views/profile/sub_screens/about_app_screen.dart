import 'package:flutter/material.dart';
import '../../../utils/constants.dart';
import '../../../services/app_update_service.dart';
import '../../../widgets/app_update_dialog.dart';

class AboutAppScreen extends StatelessWidget {
  const AboutAppScreen({super.key});

  void _checkForUpdates(BuildContext context) async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            ),
            SizedBox(width: 12),
            Text("Checking for latest release on GitHub..."),
          ],
        ),
        duration: Duration(seconds: 2),
        backgroundColor: Color(0xFF17212B),
        behavior: SnackBarBehavior.floating,
      ),
    );

    try {
      final update = await AppUpdateService.instance.checkForUpdate(force: true);
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).hideCurrentSnackBar();

      if (update != null) {
        showAppUpdateDialog(context, update: update);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 20),
                const SizedBox(width: 10),
                Text(
                  "You have the latest version (v${AppConstants.appVersion})!",
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF17212B),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Error checking update: $e"),
          backgroundColor: const Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showPolicyDialog(BuildContext context, String title, String content) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF17212B),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFF232E3C), width: 0.8),
        ),
        title: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: const BoxDecoration(
                color: Color(0xFF2AABEE),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.gavel_rounded, color: Colors.white, size: 17),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Text(
              content,
              style: const TextStyle(
                color: Color(0xFF8E9BA7),
                fontSize: 12.5,
                height: 1.5,
              ),
            ),
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2AABEE),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text("I Understand"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E1621),
      appBar: AppBar(
        title: const Text(
          "About ${AppConstants.appName}",
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: const Color(0xFF17212B),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── HERO BRANDING CARD ──────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFF17212B),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF232E3C), width: 0.8),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF2AABEE).withValues(alpha: 0.3),
                            blurRadius: 16,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Image.asset(
                          'assets/images/image.png',
                          width: 72,
                          height: 72,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                              color: const Color(0xFF2AABEE),
                              child: const Icon(
                                Icons.play_circle_fill_rounded,
                                size: 40,
                                color: Colors.white,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      AppConstants.appName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2AABEE).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(0xFF2AABEE).withValues(alpha: 0.4),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            "v${AppConstants.appVersion} (Build 101)",
                            style: const TextStyle(
                              color: Color(0xFF2AABEE),
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(0xFF10B981).withValues(alpha: 0.4),
                              width: 0.8,
                            ),
                          ),
                          child: const Text(
                            "STABLE RELEASE",
                            style: TextStyle(
                              color: Color(0xFF10B981),
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      "Universal Media Link Saver, Ad-Free Auto MP4 Stream Extractor, & Live TV Station Hub",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFF8E9BA7),
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () => _checkForUpdates(context),
                      icon: const Icon(Icons.system_update_rounded, size: 16, color: Color(0xFF2AABEE)),
                      label: const Text(
                        "Check for Updates",
                        style: TextStyle(
                          color: Color(0xFF2AABEE),
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: const Color(0xFF2AABEE).withValues(alpha: 0.6), width: 1.2),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        backgroundColor: const Color(0xFF2AABEE).withValues(alpha: 0.08),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Section: Core Capabilities ──────────────────────────────────
            const Padding(
              padding: EdgeInsets.only(left: 16, right: 16, top: 20, bottom: 8),
              child: Text(
                "CORE CAPABILITIES",
                style: TextStyle(
                  color: Color(0xFF2AABEE),
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.3,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF17212B),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF232E3C), width: 0.8),
                ),
                child: Column(
                  children: [
                    _buildFeatureTile(
                      icon: Icons.bolt_rounded,
                      iconColor: const Color(0xFFF59E0B),
                      title: "MP4 Auto-Stream Extractor",
                      subtitle: "Parses web pages to extract direct HTML5 video source streams.",
                    ),
                    const Divider(color: Color(0xFF232E3C), height: 1, indent: 60),
                    _buildFeatureTile(
                      icon: Icons.live_tv_rounded,
                      iconColor: const Color(0xFFEF4444),
                      title: "Live TV & IPTV Station Hub",
                      subtitle: "Stream live HLS (.m3u8) feeds across News, Sports, Music & Entertainment.",
                    ),
                    const Divider(color: Color(0xFF232E3C), height: 1, indent: 60),
                    _buildFeatureTile(
                      icon: Icons.speed_rounded,
                      iconColor: const Color(0xFF2AABEE),
                      title: "Custom Player Controls",
                      subtitle: "Adjust playback speed (0.5x-2.0x), aspect ratio, & floating mini-player.",
                    ),
                    const Divider(color: Color(0xFF232E3C), height: 1, indent: 60),
                    _buildFeatureTile(
                      icon: Icons.folder_copy_rounded,
                      iconColor: const Color(0xFF10B981),
                      title: "Media Albums & Sharing",
                      subtitle: "Organize saved video links into custom albums with public/private permissions.",
                    ),
                    const Divider(color: Color(0xFF232E3C), height: 1, indent: 60),
                    _buildFeatureTile(
                      icon: Icons.security_rounded,
                      iconColor: const Color(0xFFEC4899),
                      title: "Privacy & 18+ Protection",
                      subtitle: "Original URL privacy protection and dual-mode 18+ content safety controls.",
                    ),
                  ],
                ),
              ),
            ),

            // ── Section: Tech Stack ──────────────────────────────────────────
            const Padding(
              padding: EdgeInsets.only(left: 16, right: 16, top: 20, bottom: 8),
              child: Text(
                "POWERED BY MODERN TECH STACK",
                style: TextStyle(
                  color: Color(0xFF2AABEE),
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.3,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF17212B),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF232E3C), width: 0.8),
                ),
                child: const Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _TechBadge(label: "Flutter 3.x", color: Color(0xFF2AABEE)),
                    _TechBadge(label: "Cloudflare D1 & Auth", color: Color(0xFFF59E0B)),
                    _TechBadge(label: "Go Realtime WebSocket", color: Color(0xFF10B981)),
                    _TechBadge(label: "Provider Architecture", color: Color(0xFF8B5CF6)),
                    _TechBadge(label: "HTML5 Regex Extractor", color: Color(0xFF10B981)),
                    _TechBadge(label: "Chewie & Video Player", color: Color(0xFFEC4899)),
                    _TechBadge(label: "Live TV HLS Engine", color: Color(0xFFEF4444)),
                    _TechBadge(label: "Cloudflare R2 Storage", color: Color(0xFF06B6D4)),
                  ],
                ),
              ),
            ),

            // ── Section: Legal & Compliance ─────────────────────────────────
            const Padding(
              padding: EdgeInsets.only(left: 16, right: 16, top: 20, bottom: 8),
              child: Text(
                "LEGAL & COMPLIANCE",
                style: TextStyle(
                  color: Color(0xFF2AABEE),
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.3,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF17212B),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF232E3C), width: 0.8),
                ),
                child: Column(
                  children: [
                    ListTile(
                      leading: Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          color: Color(0xFF2AABEE),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.description_outlined, color: Colors.white, size: 17),
                      ),
                      title: const Text("Terms of Service", style: TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w500)),
                      subtitle: const Text("User obligations & service conditions", style: TextStyle(color: Color(0xFF8E9BA7), fontSize: 12)),
                      trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF6C7883), size: 20),
                      onTap: () {
                        _showPolicyDialog(
                          context,
                          "Terms of Service",
                          "WELCOME TO EV\n\n"
                          "1. ACCEPTANCE OF TERMS\n"
                          "By using EV, you agree to these Terms of Service.\n\n"
                          "2. CONTENT OWNERSHIP\n"
                          "Users retain ownership of submitted URLs. EV does not host copyrighted media.\n\n"
                          "3. ACCEPTABLE USE\n"
                          "Users must comply with all local laws and respect copyright regulations.",
                        );
                      },
                    ),
                    const Divider(color: Color(0xFF232E3C), height: 1, indent: 60),
                    ListTile(
                      leading: Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          color: Color(0xFF10B981),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.privacy_tip_outlined, color: Colors.white, size: 17),
                      ),
                      title: const Text("Privacy Policy", style: TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w500)),
                      subtitle: const Text("Data collection, sync & protection", style: TextStyle(color: Color(0xFF8E9BA7), fontSize: 12)),
                      trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF6C7883), size: 20),
                      onTap: () {
                        _showPolicyDialog(
                          context,
                          "Privacy Policy",
                          "PRIVACY POLICY\n\n"
                          "1. DATA COLLECTION\n"
                          "We collect account info and saved bookmarks only to provide cross-device sync.\n\n"
                          "2. URL PRIVACY\n"
                          "Raw URLs are encrypted and protected from third-party exposure.",
                        );
                      },
                    ),
                    const Divider(color: Color(0xFF232E3C), height: 1, indent: 60),
                    ListTile(
                      leading: Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          color: Color(0xFFEF4444),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.copyright_rounded, color: Colors.white, size: 17),
                      ),
                      title: const Text("DMCA & Copyright Policy", style: TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w500)),
                      subtitle: const Text("Takedown notices & infringement reporting", style: TextStyle(color: Color(0xFF8E9BA7), fontSize: 12)),
                      trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF6C7883), size: 20),
                      onTap: () {
                        _showPolicyDialog(
                          context,
                          "DMCA & Copyright Policy",
                          "DMCA & COPYRIGHT POLICY\n\n"
                          "EV is a link management client tool and does not host videos.\n"
                          "To submit a takedown request, contact our team through the Feedback screen.",
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildFeatureTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
  }) {
    return ListTile(
      leading: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: iconColor,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: 17),
      ),
      title: Text(
        title,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 14.5,
          fontWeight: FontWeight.w500,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(
          color: Color(0xFF8E9BA7),
          fontSize: 12,
        ),
      ),
    );
  }
}

class _TechBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _TechBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 0.8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}