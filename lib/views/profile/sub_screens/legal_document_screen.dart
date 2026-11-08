import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../utils/constants.dart';
import 'feedback_screen.dart';

enum LegalDocType {
  terms,
  privacy,
  dmca,
  licenses,
}

class LegalDocumentScreen extends StatefulWidget {
  final LegalDocType initialDocType;

  const LegalDocumentScreen({
    super.key,
    this.initialDocType = LegalDocType.terms,
  });

  @override
  State<LegalDocumentScreen> createState() => _LegalDocumentScreenState();
}

class _LegalDocumentScreenState extends State<LegalDocumentScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = "";

  @override
  void initState() {
    super.initState();
    final initialIndex = switch (widget.initialDocType) {
      LegalDocType.terms => 0,
      LegalDocType.privacy => 1,
      LegalDocType.dmca => 2,
      LegalDocType.licenses => 3,
    };
    _tabController = TabController(
      length: 4,
      vsync: this,
      initialIndex: initialIndex,
    );
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _copyCurrentDocument() {
    final docTitle = switch (_tabController.index) {
      0 => "Terms of Service",
      1 => "Privacy Policy",
      2 => "DMCA & Copyright Policy",
      _ => "Open Source Licenses",
    };
    final docContent = switch (_tabController.index) {
      0 => _getTermsText(),
      1 => _getPrivacyText(),
      2 => _getDmcaText(),
      _ => _getLicensesText(),
    };

    Clipboard.setData(ClipboardData(text: "$docTitle - ${AppConstants.appName}\n\n$docContent"));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("$docTitle copied to clipboard"),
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
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: Text(
          "Legal & Compliance",
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            tooltip: "Copy Document",
            icon: Icon(Icons.copy_rounded, color: AppColors.primary, size: 20),
            onPressed: _copyCurrentDocument,
          ),
          IconButton(
            tooltip: "Contact Support",
            icon: Icon(Icons.help_outline_rounded, color: AppColors.textMuted, size: 22),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const FeedbackScreen()),
              );
            },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            color: AppColors.surface,
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: AppColors.primary,
              unselectedLabelColor: AppColors.textMuted,
              indicatorColor: AppColors.primary,
              indicatorWeight: 2.5,
              labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
              tabs: const [
                Tab(text: "Terms of Service"),
                Tab(text: "Privacy Policy"),
                Tab(text: "DMCA Policy"),
                Tab(text: "Open Source"),
              ],
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          // ── Search & Filter Bar ─────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Container(
              height: 42,
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.glassBorder, width: 0.8),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
                style: TextStyle(color: AppColors.textPrimary, fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: "Search clauses, rights, storage, pins...",
                  hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 13),
                  prefixIcon: Icon(Icons.search_rounded, size: 18, color: AppColors.textMuted),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: Icon(Icons.clear_rounded, size: 16, color: AppColors.textMuted),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = "");
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ),

          // ── Tab Contents ────────────────────────────────────────────────
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildDocView(_getTermsSections(), "Terms of Service", Icons.gavel_rounded, const Color(0xFF2AABEE)),
                _buildDocView(_getPrivacySections(), "Privacy Policy", Icons.shield_rounded, const Color(0xFF10B981)),
                _buildDocView(_getDmcaSections(), "DMCA & Copyright", Icons.copyright_rounded, const Color(0xFFEF4444)),
                _buildDocView(_getLicenseSections(), "Open Source Licenses", Icons.code_rounded, const Color(0xFFF59E0B)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDocView(
    List<_LegalSection> sections,
    String docTitle,
    IconData heroIcon,
    Color accentColor,
  ) {
    final filtered = _searchQuery.isEmpty
        ? sections
        : sections.where((s) {
            return s.title.toLowerCase().contains(_searchQuery) ||
                s.body.toLowerCase().contains(_searchQuery) ||
                (s.highlight != null && s.highlight!.toLowerCase().contains(_searchQuery));
          }).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Hero Summary Banner ──────────────────────────────────────────
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.glassBorder, width: 0.8),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: accentColor.withValues(alpha: 0.35), width: 0.8),
                  ),
                  child: Icon(heroIcon, color: accentColor, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        docTitle,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        "Last Updated: November 2026 • Official v${AppConstants.appVersion}",
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
                  ),
                  child: const Text(
                    "BINDING",
                    style: TextStyle(
                      color: Color(0xFF10B981),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (filtered.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.glassBorder, width: 0.8),
              ),
              child: Column(
                children: [
                  Icon(Icons.search_off_rounded, size: 40, color: AppColors.textMuted),
                  const SizedBox(height: 12),
                  Text(
                    "No matching clauses found",
                    style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "Try searching with broader terms like 'stream', 'data', or 'rules'",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                  ),
                ],
              ),
            )
          else
            ...filtered.map((section) => _buildSectionCard(section, accentColor)),
        ],
      ),
    );
  }

  Widget _buildSectionCard(_LegalSection section, Color accentColor) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.glassBorder, width: 0.8),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: true,
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          leading: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                section.number,
                style: TextStyle(
                  color: accentColor,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          title: Text(
            section.title,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          children: [
            if (section.highlight != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: accentColor.withValues(alpha: 0.25), width: 0.6),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline_rounded, size: 15, color: accentColor),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        section.highlight!,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Text(
              section.body,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
                height: 1.55,
              ),
            ),
            if (section.bullets != null && section.bullets!.isNotEmpty) ...[
              const SizedBox(height: 8),
              ...section.bullets!.map(
                (b) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 4, right: 8),
                        child: Icon(Icons.check_circle_outline_rounded, size: 14, color: accentColor),
                      ),
                      Expanded(
                        child: Text(
                          b,
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── DATA SOURCES: TERMS ───────────────────────────────────────────────────

  List<_LegalSection> _getTermsSections() {
    return [
      _LegalSection(
        number: "1",
        title: "1.0 Acceptance of Terms & Eligibility",
        highlight: "By accessing or installing CNEVOZ, you agree to comply with and be legally bound by these Terms.",
        body:
            "These Terms of Service constitute a legally binding agreement between you and CNEVOZ Technologies. "
            "You must be at least 13 years of age to use this Application (or 18+ in regions where adult-oriented or sensitive content features are unlocked). "
            "If you do not agree to these terms in their entirety, you must cease using the app immediately.",
      ),
      _LegalSection(
        number: "2",
        title: "2.0 Service Architecture & Client-Side Processing",
        highlight: "CNEVOZ does NOT host, upload, or own any video streams. We operate strictly as a link manager and web parser.",
        body:
            "CNEVOZ provides users with an intelligent link-saving organizer, direct MP4/HLS stream extraction tools, and a high-performance native media player. "
            "All video streams played in the Application originate from external third-party servers. CNEVOZ does not host media content on its servers and functions strictly as a client-side indexing and presentation utility.",
        bullets: [
          "Zero Media Hosting: No video files or copyright-protected broadcasts are stored on CNEVOZ servers.",
          "Client-Side Parser: Extraction operates directly on public web markup via automated HTML5 regex engines.",
          "Stateless Relays: Cloudflare worker proxies operate statelessly without caching media payloads.",
        ],
      ),
      _LegalSection(
        number: "3",
        title: "3.0 User Obligations & Lawful Use",
        body:
            "You represent and warrant that you hold legitimate rights or permissions to view and bookmark any external URL you input into CNEVOZ. "
            "You agree to use CNEVOZ solely for personal, non-commercial media management and in full compliance with all applicable local, national, and international laws.",
        bullets: [
          "Do not use CNEVOZ to circumvent DRM protection systems (Widevine, PlayReady, FairPlay).",
          "Do not share or distribute unlawful, defamatory, or infringing streaming links.",
          "Do not attempt to abuse backend APIs, conduct DoS attacks, or disrupt WebSocket relay operations.",
        ],
      ),
      _LegalSection(
        number: "4",
        title: "4.0 Live TV & IPTV Channel Directory",
        highlight: "Public Live TV streams are community-aggregated index references to publicly available broadcasts.",
        body:
            "Live TV channels indexed in CNEVOZ are sourced from publicly available internet feeds. "
            "CNEVOZ does not broadcast, endorse, or verify the continuous uptime, video quality, or scheduling of third-party channels. Channels may be removed at any time upon broadcaster request or broadcast termination.",
      ),
      _LegalSection(
        number: "5",
        title: "5.0 Intellectual Property & Trademarks",
        body:
            "The CNEVOZ name, monogram logo, application software, UI components, and brand assets are the exclusive intellectual property of CNEVOZ Technologies. "
            "All third-party brand names, logos, channel identities, and external content names displayed or parsed remain the property of their respective trademark holders.",
      ),
      _LegalSection(
        number: "6",
        title: "6.0 Account Credentials & Vault Security",
        body:
            "Users are strictly responsible for maintaining the confidentiality of their account credentials, app lock PINs, and biometric authentications. "
            "CNEVOZ incorporates dual-layer PIN protection for private albums and 18+ content settings. You agree to immediately report any unauthorized account access.",
      ),
      _LegalSection(
        number: "7",
        title: "7.0 Disclaimers & Limitation of Liability",
        highlight: "THE SERVICE IS PROVIDED 'AS IS' WITHOUT EXPRESS OR IMPLIED WARRANTIES OF ANY KIND.",
        body:
            "To the maximum extent permitted by applicable law, CNEVOZ Technologies and its developers shall not be liable for any direct, indirect, incidental, special, consequential, or punitive damages resulting from your access to or inability to use the Application, or any content obtained from external links.",
      ),
      _LegalSection(
        number: "8",
        title: "8.0 Termination & Policy Revisions",
        body:
            "We reserve the right to suspend or terminate accounts that breach these Terms. "
            "We may update these Terms periodically to reflect feature expansions or regulatory adjustments. Continued use of the Application signifies acceptance of revised terms.",
      ),
    ];
  }

  // ── DATA SOURCES: PRIVACY POLICY ─────────────────────────────────────────

  List<_LegalSection> _getPrivacySections() {
    return [
      _LegalSection(
        number: "1",
        title: "1.0 Privacy Principles & Zero-Sale Guarantee",
        highlight: "We NEVER sell, trade, or rent your personal information or media bookmarks to third-party ad brokers.",
        body:
            "CNEVOZ is architected with strict privacy-by-design standards. We believe your media habits, saved links, and personal playlists belong exclusively to you. "
            "We do not employ third-party behavioral advertising trackers or sell profiling data.",
      ),
      _LegalSection(
        number: "2",
        title: "2.0 Information We Collect",
        body:
            "To provide cross-device synchronization and high-speed streaming capabilities, we collect only the minimum necessary information:",
        bullets: [
          "Account Identity: Email address, username, and cryptographically salted password hashes (managed via Cloudflare Auth).",
          "Saved Bookmarks: Video URLs, titles, album groupings, and playback preferences saved by your explicit direction.",
          "Direct Chat Messages: Ephemeral message payloads and connection tokens strictly required for real-time WebSocket delivery.",
          "Crash Diagnostics: Anonymized system version and crash reports utilized strictly to resolve technical faults.",
        ],
      ),
      _LegalSection(
        number: "3",
        title: "3.0 What We Explicitly DO NOT Collect",
        highlight: "We do not track your browsing history outside saved links, nor do we inspect local device storage.",
        body:
            "CNEVOZ does not track your general web browsing, monitor other installed applications, or snoop into private photos or media files stored locally on your device. We never inspect the unencrypted payloads of private links without explicit user interaction.",
      ),
      _LegalSection(
        number: "4",
        title: "4.0 Cloud Infrastructure & Encryption Standards",
        body:
            "Your data is safeguarded utilizing enterprise-grade cloud infrastructure and modern cryptography:",
        bullets: [
          "TLS 1.3 Encryption: All communications with cloud workers and Go stream servers are strictly encrypted in transit.",
          "Cloudflare D1 Edge SQL: Account credentials and bookmark records are stored on distributed Cloudflare edge databases.",
          "Cloudflare R2 Object Storage: Avatars and album cover banners are secured in private R2 buckets with signed access.",
          "Hardware Keystore: Local biometric and PIN locks are validated strictly on your device's native hardware keystore.",
        ],
      ),
      _LegalSection(
        number: "5",
        title: "5.0 User Rights & Data Erasure (GDPR / CCPA)",
        highlight: "You have the full right to export, rectify, or permanently delete your account and all stored data.",
        body:
            "In accordance with global privacy frameworks (including GDPR and CCPA), you hold complete ownership of your data:",
        bullets: [
          "Right to Inspect: View all your saved links and albums at any time directly within your personal library.",
          "Right to Rectify: Edit and update bookmark metadata, privacy settings, and album names freely.",
          "Right to Permanent Deletion: Instantly purge your account and all associated cloud data via Profile > Account Details > Delete Account.",
        ],
      ),
      _LegalSection(
        number: "6",
        title: "6.0 Adult Content & 18+ Privacy Controls",
        body:
            "CNEVOZ incorporates dual-layer 18+ privacy protection. Adult content is locked and hidden by default. "
            "Enabling adult content requires explicit PIN verification, ensuring sensitive material remains segregated and protected on shared devices.",
      ),
      _LegalSection(
        number: "7",
        title: "7.0 Contacting Our Privacy Officer",
        body:
            "For inquiries regarding your personal data, data export, or privacy compliance, please contact our team via the in-app Feedback module or at privacy@cnevoz.app. We respond to all formal data inquiries within 48 business hours.",
      ),
    ];
  }

  // ── DATA SOURCES: DMCA ───────────────────────────────────────────────────

  List<_LegalSection> _getDmcaSections() {
    return [
      _LegalSection(
        number: "1",
        title: "1.0 DMCA Safe Harbor & Intermediary Status",
        highlight: "CNEVOZ adheres to Title II of the Digital Millennium Copyright Act (17 U.S.C. § 512).",
        body:
            "CNEVOZ operates as an interactive computer service and client-side indexing tool. "
            "We do not host, store, replicate, or broadcast copyrighted audiovisual content. We provide automated software tools that allow individual users to bookmark and stream media originating from independent third-party web servers.",
      ),
      _LegalSection(
        number: "2",
        title: "2.0 Notice & Takedown Requirements",
        body:
            "If you believe that material indexed within our public Live TV directory or discovery feed infringes upon your copyright, please submit a written notification including:",
        bullets: [
          "Identification of the copyrighted work claimed to have been infringed.",
          "The specific URL, channel name, or index entry within CNEVOZ to be delisted.",
          "Your direct contact information (legal name, physical address, telephone number, and email address).",
          "A statement of good faith belief that the disputed use is not authorized by the copyright owner, its agent, or the law.",
          "A statement under penalty of perjury that the information provided is accurate and that you are authorized to act on behalf of the owner.",
          "A physical or authorized electronic signature of the copyright owner or legal representative.",
        ],
      ),
      _LegalSection(
        number: "3",
        title: "3.0 Expedited Removal Timeframe",
        highlight: "Valid and compliant takedown notices are processed within 24 to 48 business hours.",
        body:
            "Upon receipt of a valid and complete DMCA notification, CNEVOZ will take swift action to delist or disable access to the disputed channel or link entry across all app distribution channels.",
      ),
      _LegalSection(
        number: "4",
        title: "4.0 Counter-Notification & Repeat Infringer Policy",
        body:
            "If an index link was erroneously removed due to misidentification or fair use, affected parties may submit a counter-notification complying with 17 U.S.C. § 512(g). "
            "CNEVOZ enforces a strict repeat infringer policy and reserves the right to terminate accounts that repeatedly attempt to share unauthorized links.",
      ),
      _LegalSection(
        number: "5",
        title: "5.0 Designated Copyright Agent Contact",
        body:
            "Send formal DMCA notices directly to:\n"
            "• Email: dmca@cnevoz.app\n"
            "• Subject Line: 'DMCA Takedown Notice - CNEVOZ'\n"
            "• In-App Portal: Profile > Feedback & Bug Report > Category: Bug Report / Content",
      ),
    ];
  }

  // ── DATA SOURCES: OPEN SOURCE LICENSES ───────────────────────────────────

  List<_LegalSection> _getLicenseSections() {
    return [
      _LegalSection(
        number: "1",
        title: "1.0 Flutter SDK & Core Framework",
        highlight: "Flutter is an open-source UI software development kit created by Google (BSD 3-Clause License).",
        body:
            "Copyright (c) 2014 The Flutter Authors. All rights reserved.\n"
            "Redistribution and use in source and binary forms, with or without modification, are permitted provided that the copyright notice and this disclaimer are retained.",
      ),
      _LegalSection(
        number: "2",
        title: "2.0 Media Playback & Extraction Engines",
        body:
            "• Video Player (video_player) - BSD 3-Clause License\n"
            "• Chewie Custom Player Controls - MIT License (Copyright (c) 2017 Brian Egan)\n"
            "• YouTube Player Flutter & Explode - MIT License\n"
            "• HTML Parser & Regex Suite - BSD 3-Clause License",
      ),
      _LegalSection(
        number: "3",
        title: "3.0 Architecture, State & Networking",
        body:
            "• Provider Architecture - MIT License (Copyright (c) 2019 Remi Rousselet)\n"
            "• HTTP & WebSocket Channel - BSD 3-Clause License\n"
            "• Cloudflare D1 & Auth Drivers - MIT License\n"
            "• Local Auth & Crypto - BSD 3-Clause License",
      ),
      _LegalSection(
        number: "4",
        title: "4.0 Fonts & Typography",
        body:
            "• Google Fonts (Inter, Roboto, Outfit) - SIL Open Font License 1.1 & Apache License 2.0\n"
            "Typography is licensed for unrestricted distribution and embedding.",
      ),
    ];
  }

  String _getTermsText() {
    return _getTermsSections().map((s) => "${s.title}\n${s.body}\n${s.bullets?.join('\n') ?? ''}").join("\n\n");
  }

  String _getPrivacyText() {
    return _getPrivacySections().map((s) => "${s.title}\n${s.body}\n${s.bullets?.join('\n') ?? ''}").join("\n\n");
  }

  String _getDmcaText() {
    return _getDmcaSections().map((s) => "${s.title}\n${s.body}\n${s.bullets?.join('\n') ?? ''}").join("\n\n");
  }

  String _getLicensesText() {
    return _getLicenseSections().map((s) => "${s.title}\n${s.body}").join("\n\n");
  }
}

class _LegalSection {
  final String number;
  final String title;
  final String? highlight;
  final String body;
  final List<String>? bullets;

  const _LegalSection({
    required this.number,
    required this.title,
    this.highlight,
    required this.body,
    this.bullets,
  });
}
