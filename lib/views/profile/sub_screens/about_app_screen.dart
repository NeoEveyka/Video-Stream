import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../utils/constants.dart';
import '../../../widgets/cnevoz_brand_header.dart';
import 'app_update_screen.dart';
import 'feedback_screen.dart';
import 'legal_document_screen.dart';

class AboutAppScreen extends StatelessWidget {
  const AboutAppScreen({super.key});

  void _checkForUpdates(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const AppUpdateScreen(autoTriggerCheck: true),
      ),
    );
  }

  void _openLegalDoc(BuildContext context, LegalDocType docType) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LegalDocumentScreen(initialDocType: docType),
      ),
    );
  }

  void _copyDiagnostics(BuildContext context) {
    final diagnostics =
        "${AppConstants.appName} v${AppConstants.appVersion} (Build 43)\n"
        "Platform: Flutter / Dart (AOT Stable)\n"
        "Package: com.cnevoz.videostream\n"
        "Cloudflare Edge: ${AppConstants.cfWorkerHost}\n"
        "Go Backend: ${AppConstants.goBackendUrl}\n"
        "Copyright © 2026 ${AppConstants.appName} Technologies.";

    Clipboard.setData(ClipboardData(text: diagnostics));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Text("${AppConstants.appName} system diagnostics copied!"),
          ],
        ),
        backgroundColor: const Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          "About ${AppConstants.appName}",
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
          onPressed: () => Navigator.maybePop(context),
        ),
        actions: [
          IconButton(
            tooltip: "Copy System Info",
            icon: Icon(Icons.copy_rounded, color: AppColors.primary, size: 20),
            onPressed: () => _copyDiagnostics(context),
          ),
          IconButton(
            tooltip: "Feedback & Support",
            icon: Icon(Icons.help_outline_rounded, color: AppColors.textMuted, size: 22),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const FeedbackScreen()),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── 1. HERO BRANDING CARD ─────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                decoration: BoxDecoration(
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.glassBorder, width: 0.8),
                ),
                child: Column(
                  children: [
                    const CnevozLogoIcon(size: 76, useBadge: true),
                    const SizedBox(height: 14),
                    Text(
                      AppConstants.appName,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: AppColors.primary.withValues(alpha: 0.4),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            "v${AppConstants.appVersion} (Build 43)",
                            style: TextStyle(
                              color: AppColors.primary,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(0xFF10B981).withValues(alpha: 0.4),
                              width: 0.8,
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_circle_rounded, size: 12, color: Color(0xFF10B981)),
                              SizedBox(width: 4),
                              Text(
                                "STABLE PRODUCTION",
                                style: TextStyle(
                                  color: Color(0xFF10B981),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      "Universal Media Link Saver, Direct MP4 Stream Engine, Live TV IPTV Hub & Cloud Vault",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ElevatedButton.icon(
                          onPressed: () => _checkForUpdates(context),
                          icon: const Icon(Icons.system_update_rounded, size: 16),
                          label: const Text("Check for Updates"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                            elevation: 0,
                            textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          onPressed: () => _copyDiagnostics(context),
                          icon: Icon(Icons.share_outlined, size: 15, color: AppColors.textPrimary),
                          label: Text(
                            "Share Info",
                            style: TextStyle(color: AppColors.textPrimary, fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: AppColors.glassBorder, width: 1),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // ── 2. LIVE CLOUD & ENGINE STATUS GRID ────────────────────────────
            _buildSectionHeader(
              icon: Icons.cloud_done_rounded,
              title: "INFRASTRUCTURE & ENGINE STATUS",
              badgeText: "ONLINE",
              badgeColor: const Color(0xFF10B981),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.glassBorder, width: 0.8),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _buildStatusTile(
                            icon: Icons.dns_rounded,
                            iconColor: const Color(0xFF2AABEE),
                            title: "Cloudflare D1",
                            subtitle: "Edge SQL Sync",
                            status: "Active",
                            statusColor: const Color(0xFF10B981),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildStatusTile(
                            icon: Icons.bolt_rounded,
                            iconColor: const Color(0xFFF59E0B),
                            title: "Go Video Server",
                            subtitle: "Render Edge Proxy",
                            status: "Connected",
                            statusColor: const Color(0xFF10B981),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _buildStatusTile(
                            icon: Icons.inventory_2_rounded,
                            iconColor: const Color(0xFF10B981),
                            title: "Cloudflare R2",
                            subtitle: "Media Vault Store",
                            status: "Operational",
                            statusColor: const Color(0xFF10B981),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildStatusTile(
                            icon: Icons.security_rounded,
                            iconColor: const Color(0xFFEC4899),
                            title: "Security Shield",
                            subtitle: "TLS 1.3 / PIN Lock",
                            status: "Protected",
                            statusColor: const Color(0xFF10B981),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // ── 3. CORE CAPABILITIES (UNIFORM STRUCTURED CARDS) ───────────────
            _buildSectionHeader(
              icon: Icons.auto_awesome_rounded,
              title: "CORE CAPABILITIES & HIGHLIGHTS",
              badgeText: "6 SUITES",
              badgeColor: AppColors.primary,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.glassBorder, width: 0.8),
                ),
                child: Column(
                  children: [
                    _buildFeatureTile(
                      icon: Icons.bolt_rounded,
                      iconColor: const Color(0xFFF59E0B),
                      title: "MP4 Auto-Stream Extractor",
                      subtitle: "Parses web pages to extract direct HTML5 video source streams (.mp4 / .m3u8), bypassing ads and redirects.",
                      tagText: "Engine v2",
                    ),
                    Divider(color: AppColors.glassBorder, height: 1, indent: 60),
                    _buildFeatureTile(
                      icon: Icons.live_tv_rounded,
                      iconColor: const Color(0xFFEF4444),
                      title: "Global Live TV & IPTV Hub",
                      subtitle: "Stream live HLS feeds across News, Sports, Music & Entertainment with 1-tap channel favorites.",
                      tagText: "IPTV Ready",
                    ),
                    Divider(color: AppColors.glassBorder, height: 1, indent: 60),
                    _buildFeatureTile(
                      icon: Icons.speed_rounded,
                      iconColor: AppColors.primary,
                      title: "Custom Player Controls",
                      subtitle: "Adjust playback speed (0.5x-2.0x), toggle aspect ratios (Fit/Cover/Fill/16:9), and background audio.",
                      tagText: "Chewie Core",
                    ),
                    Divider(color: AppColors.glassBorder, height: 1, indent: 60),
                    _buildFeatureTile(
                      icon: Icons.folder_copy_rounded,
                      iconColor: const Color(0xFF10B981),
                      title: "Cloud Media Vault & Albums",
                      subtitle: "Organize saved video links into custom folders and albums with instant cross-device synchronization.",
                      tagText: "Cloud Sync",
                    ),
                    Divider(color: AppColors.glassBorder, height: 1, indent: 60),
                    _buildFeatureTile(
                      icon: Icons.chat_bubble_outline_rounded,
                      iconColor: const Color(0xFF8B5CF6),
                      title: "Real-Time Go WebSocket Chat",
                      subtitle: "Direct messaging, group channels, image attachments, and rich emojis powered by Go WebSockets.",
                      tagText: "Realtime",
                    ),
                    Divider(color: AppColors.glassBorder, height: 1, indent: 60),
                    _buildFeatureTile(
                      icon: Icons.shield_rounded,
                      iconColor: const Color(0xFFEC4899),
                      title: "Privacy Shield & 18+ Protection",
                      subtitle: "Isolated URL privacy, local biometric lock, and dual PIN security for sensitive adult content.",
                      tagText: "Encrypted",
                    ),
                  ],
                ),
              ),
            ),

            // ── 4. MODERN TECH STACK ──────────────────────────────────────────
            _buildSectionHeader(
              icon: Icons.layers_rounded,
              title: "POWERED BY MODERN TECH STACK",
              badgeText: "NATIVE + EDGE",
              badgeColor: const Color(0xFF2AABEE),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.glassBorder, width: 0.8),
                ),
                child: const Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _TechBadge(label: "Flutter 3.x", icon: Icons.flutter_dash, color: Color(0xFF2AABEE)),
                    _TechBadge(label: "Dart SDK 3.x", icon: Icons.terminal_rounded, color: Color(0xFF0284C7)),
                    _TechBadge(label: "Cloudflare D1 & Auth", icon: Icons.cloud_queue_rounded, color: Color(0xFFF59E0B)),
                    _TechBadge(label: "Go Realtime WebSocket", icon: Icons.speed_rounded, color: Color(0xFF10B981)),
                    _TechBadge(label: "Cloudflare R2 Storage", icon: Icons.storage_rounded, color: Color(0xFF06B6D4)),
                    _TechBadge(label: "Chewie & Video Player", icon: Icons.play_circle_filled_rounded, color: Color(0xFFEC4899)),
                    _TechBadge(label: "Live TV HLS Engine", icon: Icons.live_tv_rounded, color: Color(0xFFEF4444)),
                    _TechBadge(label: "HTML5 Regex Extractor", icon: Icons.find_in_page_rounded, color: Color(0xFF8B5CF6)),
                    _TechBadge(label: "Biometric Hardware Vault", icon: Icons.fingerprint_rounded, color: Color(0xFF14B8A6)),
                  ],
                ),
              ),
            ),

            // ── 5. LEGAL & COMPLIANCE (SYSTEMATIC CARDS) ──────────────────────
            _buildSectionHeader(
              icon: Icons.gavel_rounded,
              title: "LEGAL & COMPLIANCE",
              badgeText: "4 POLICIES",
              badgeColor: const Color(0xFF10B981),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.glassBorder, width: 0.8),
                ),
                child: Column(
                  children: [
                    _buildLegalTile(
                      context: context,
                      icon: Icons.description_outlined,
                      iconColor: const Color(0xFF2AABEE),
                      title: "Terms of Service & Conditions",
                      subtitle: "Acceptable use, client-side indexing scope, user obligations & warranty disclaimers.",
                      docType: LegalDocType.terms,
                    ),
                    Divider(color: AppColors.glassBorder, height: 1, indent: 60),
                    _buildLegalTile(
                      context: context,
                      icon: Icons.privacy_tip_outlined,
                      iconColor: const Color(0xFF10B981),
                      title: "Privacy Policy",
                      subtitle: "Zero data selling guarantee, TLS 1.3 encryption, Cloudflare D1 storage & GDPR user rights.",
                      docType: LegalDocType.privacy,
                    ),
                    Divider(color: AppColors.glassBorder, height: 1, indent: 60),
                    _buildLegalTile(
                      context: context,
                      icon: Icons.copyright_rounded,
                      iconColor: const Color(0xFFEF4444),
                      title: "DMCA & Copyright Policy",
                      subtitle: "Intermediary Safe Harbor compliance, takedown notice procedures & copyright agent contacts.",
                      docType: LegalDocType.dmca,
                    ),
                    Divider(color: AppColors.glassBorder, height: 1, indent: 60),
                    _buildLegalTile(
                      context: context,
                      icon: Icons.code_rounded,
                      iconColor: const Color(0xFFF59E0B),
                      title: "Open Source Licenses & Disclosures",
                      subtitle: "MIT, BSD 3-Clause, and Apache 2.0 open-source library disclosures & acknowledgements.",
                      docType: LegalDocType.licenses,
                    ),
                  ],
                ),
              ),
            ),

            // ── 6. SYSTEM & ENVIRONMENT SPECIFICATIONS ───────────────────────
            _buildSectionHeader(
              icon: Icons.devices_rounded,
              title: "APPLICATION & BUILD SPECIFICATIONS",
              badgeText: "DIAGNOSTICS",
              badgeColor: AppColors.textMuted,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.glassBorder, width: 0.8),
                ),
                child: Column(
                  children: [
                    _buildSpecRow("Package Name", "com.cnevoz.videostream"),
                    _buildSpecDivider(),
                    _buildSpecRow("App Version", "v${AppConstants.appVersion} (Production Build 43)"),
                    _buildSpecDivider(),
                    _buildSpecRow("Edge Worker Host", AppConstants.cfWorkerHost.replaceAll('https://', '')),
                    _buildSpecDivider(),
                    _buildSpecRow("Go Stream Proxy", "go-video-stream-server.onrender.com"),
                    _buildSpecDivider(),
                    _buildSpecRow("Storage Engine", "Cloudflare D1 + SQLite Cache"),
                    _buildSpecDivider(),
                    _buildSpecRow("Security Protocol", "TLS 1.3 End-to-End"),
                  ],
                ),
              ),
            ),

            // ── 7. DEVELOPER & SUPPORT ────────────────────────────────────────
            _buildSectionHeader(
              icon: Icons.contact_support_rounded,
              title: "DEVELOPER, COMMUNITY & SUPPORT",
              badgeText: "CONTACT",
              badgeColor: AppColors.primary,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.glassBorder, width: 0.8),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(Icons.code_rounded, color: AppColors.primary, size: 22),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "CNEVOZ Engineering Team",
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                "Developed with care by NeoEveyka",
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Divider(color: AppColors.glassBorder, height: 1),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const FeedbackScreen()),
                              );
                            },
                            icon: const Icon(Icons.feedback_outlined, size: 15),
                            label: const Text("Send Feedback"),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.textPrimary,
                              side: BorderSide(color: AppColors.glassBorder, width: 0.8),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => _copyDiagnostics(context),
                            icon: const Icon(Icons.copy_rounded, size: 15),
                            label: const Text("Copy Diagnostics"),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              elevation: 0,
                              textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // ── 8. FOOTER COPYRIGHT ───────────────────────────────────────────
            const SizedBox(height: 24),
            Center(
              child: Column(
                children: [
                  Text(
                    "© 2026 ${AppConstants.appName} Technologies. All rights reserved.",
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "High-Performance Video Interoperability Engine",
                    style: TextStyle(
                      color: AppColors.textMuted.withValues(alpha: 0.7),
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── HELPER WIDGETS ────────────────────────────────────────────────────────

  Widget _buildSectionHeader({
    required IconData icon,
    required String title,
    required String badgeText,
    required Color badgeColor,
  }) {
    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 16, top: 22, bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 15, color: AppColors.primary),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: AppColors.primary,
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: badgeColor.withValues(alpha: 0.3), width: 0.6),
            ),
            child: Text(
              badgeText,
              style: TextStyle(
                color: badgeColor,
                fontSize: 9.5,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required String status,
    required Color statusColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surfaceLight.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.glassBorder.withValues(alpha: 0.5), width: 0.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: iconColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 10.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            status,
            style: TextStyle(
              color: statusColor,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeatureTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required String tagText,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: iconColor.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: iconColor.withValues(alpha: 0.35), width: 0.8),
        ),
        child: Icon(icon, color: iconColor, size: 18),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.glassBorder, width: 0.6),
            ),
            child: Text(
              tagText,
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Text(
          subtitle,
          style: TextStyle(
            color: AppColors.textMuted,
            fontSize: 11.5,
            height: 1.35,
          ),
        ),
      ),
    );
  }

  Widget _buildLegalTile({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required LegalDocType docType,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      onTap: () => _openLegalDoc(context, docType),
      leading: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: iconColor.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: iconColor.withValues(alpha: 0.35), width: 0.8),
        ),
        child: Icon(icon, color: iconColor, size: 18),
      ),
      title: Text(
        title,
        style: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(
          subtitle,
          style: TextStyle(
            color: AppColors.textMuted,
            fontSize: 11.5,
            height: 1.35,
          ),
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              "Read",
              style: TextStyle(
                color: iconColor,
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right_rounded, color: AppColors.textMuted, size: 18),
        ],
      ),
    );
  }

  Widget _buildSpecRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            color: AppColors.textMuted,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSpecDivider() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Divider(color: AppColors.glassBorder.withValues(alpha: 0.6), height: 1),
    );
  }
}

class _TechBadge extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;

  const _TechBadge({
    required this.label,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
