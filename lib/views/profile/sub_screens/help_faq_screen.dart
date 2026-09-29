import 'package:flutter/material.dart';
import 'feedback_screen.dart';

class HelpFaqScreen extends StatefulWidget {
  const HelpFaqScreen({super.key});

  @override
  State<HelpFaqScreen> createState() => _HelpFaqScreenState();
}

class _HelpFaqScreenState extends State<HelpFaqScreen> {
  String _searchQuery = "";
  String _selectedCategory = "ALL";
  final Map<int, bool> _helpfulFeedback = {};

  final List<Map<String, dynamic>> _faqs = [
    // ── PLAYBACK & PLAYER ───────────────────────────────────────────────────
    {
      "category": "PLAYBACK & PLAYER",
      "icon": Icons.play_circle_fill_rounded,
      "color": const Color(0xFF2AABEE),
      "question": "How do Playback Speed, Aspect Ratio, & Custom Controls work?",
      "answer":
          "Inside the Video Player, tap the top AppBar actions to adjust your watching experience:\n"
          "• Speed Pill (0.5x - 2.0x): Slow down or fast-forward playback.\n"
          "• Aspect Ratio Toggle (Fit / Cover / Fill): Scale videos to eliminate black bars on modern displays.\n"
          "• Equalizer Badge: Indicates currently playing item in playlist view.",
    },
    {
      "category": "PLAYBACK & PLAYER",
      "icon": Icons.browser_updated_rounded,
      "color": const Color(0xFFF59E0B),
      "question": "Why does a video display 'Video Playback Failed - Open in Browser'?",
      "answer":
          "Some third-party websites restrict embedding via CORS security headers or DRM restrictions.\n"
          "When the in-app player fails to decode the stream, tap the 'Open in Browser' banner to launch the link directly in your system default web browser.",
    },
    {
      "category": "PLAYBACK & PLAYER",
      "icon": Icons.smart_display_rounded,
      "color": const Color(0xFFEF4444),
      "question": "Can I play YouTube links inside the app?",
      "answer":
          "Yes! Any pasted YouTube video or Shorts link automatically launches in our built-in YouTube player with resolution selectors, custom controls, and background playback.",
    },
    {
      "category": "PLAYBACK & PLAYER",
      "icon": Icons.picture_in_picture_alt_rounded,
      "color": const Color(0xFF10B981),
      "question": "How does the In-App Floating Mini-Player work?",
      "answer":
          "When you minimize a video player, it collapses into a floating glass mini-player bar at the bottom. You can continue browsing feeds, searching links, or managing albums while video continues playing uninterrupted.",
    },

    // ── STREAM EXTRACTION ───────────────────────────────────────────────────
    {
      "category": "STREAM EXTRACTION",
      "icon": Icons.bolt_rounded,
      "color": const Color(0xFFF59E0B),
      "question": "What is MP4 Auto-Stream Extraction?",
      "answer":
          "Our extraction engine parses raw web links containing HTML5 <video> tags, direct MP4 endpoints, or iframe sources.\n"
          "It extracts the direct .mp4 or .m3u8 stream link so you can stream ad-free directly inside our native player.",
    },
    {
      "category": "STREAM EXTRACTION",
      "icon": Icons.sync_problem_rounded,
      "color": const Color(0xFFEF4444),
      "question": "Why did stream extraction fail for my saved link?",
      "answer":
          "Extraction may fail if:\n"
          "1. The source website requires user login or paywall authentication.\n"
          "2. The video source uses complex obfuscated JavaScript players.\n"
          "3. The video stream was removed by the host server.\n"
          "In such cases, use the 'Open in Browser' button to view the link directly.",
    },
    {
      "category": "STREAM EXTRACTION",
      "icon": Icons.folder_zip_rounded,
      "color": const Color(0xFF8B5CF6),
      "question": "Where can I view all extracted stream MP4 URLs?",
      "answer":
          "Navigate to Profile > Content & Storage > My Recent Added (Extracted Links). There you will find a dedicated library of all extracted video streams.",
    },

    // ── LIVE TV & CHANNELS ──────────────────────────────────────────────────
    {
      "category": "LIVE TV & CHANNELS",
      "icon": Icons.live_tv_rounded,
      "color": const Color(0xFFEF4444),
      "question": "How do Live TV channels work?",
      "answer":
          "Live TV channels stream live HLS (.m3u8) feeds across News, Sports, Entertainment, Movies & Music categories.\n"
          "You can mark channels as Favourites by tapping the heart icon for quick 1-tap access on your Home Feed.",
    },
    {
      "category": "LIVE TV & CHANNELS",
      "icon": Icons.refresh_rounded,
      "color": const Color(0xFF2AABEE),
      "question": "What to do if a Live TV channel is stuck loading or buffering?",
      "answer":
          "Live stream feeds depend on broadcaster availability. If a channel buffers:\n"
          "1. Check your Wi-Fi or mobile data connectivity.\n"
          "2. Tap the Refresh button on the Live TV Player bar.\n"
          "3. Try switching to an alternative channel category.",
    },

    // ── ALBUMS & SAVING ─────────────────────────────────────────────────────
    {
      "category": "ALBUMS & SAVING",
      "icon": Icons.folder_copy_rounded,
      "color": const Color(0xFF10B981),
      "question": "How do I create Albums & add multiple links into them?",
      "answer":
          "Go to the Albums tab > Tap 'Create Album'. Give it a title, icon, and optional 18+ tag.\n"
          "You can then add saved video links or sub-albums into it to organize your personal link collection.",
    },
    {
      "category": "ALBUMS & SAVING",
      "icon": Icons.public_rounded,
      "color": const Color(0xFF2AABEE),
      "question": "Who can view my public links in the Public Feed?",
      "answer":
          "When saving a link, if you set visibility to 'Public', it appears on the global Public Feed for all app users.\n"
          "If you set visibility to 'Private', it stays securely locked in your personal library only.",
    },
    {
      "category": "ALBUMS & SAVING",
      "icon": Icons.download_rounded,
      "color": const Color(0xFFF59E0B),
      "question": "How do I export my saved link library?",
      "answer":
          "Go to Profile > Data & Storage > Export All Links (JSON). You can copy or download your entire database of saved links and metadata for offline backup.",
    },

    // ── 18+ PRIVACY & SAFETY ────────────────────────────────────────────────
    {
      "category": "18+ PRIVACY & SAFETY",
      "icon": Icons.security_rounded,
      "color": const Color(0xFFEC4899),
      "question": "Is original video link URL hidden from non-uploaders for privacy?",
      "answer":
          "YES! For privacy protection, raw original web URLs and copy-link options are strictly restricted to the user who uploaded the link.\n"
          "Other users viewing your public link cannot see or extract the original raw web URL.",
    },
    {
      "category": "18+ PRIVACY & SAFETY",
      "icon": Icons.eighteen_up_rating_rounded,
      "color": const Color(0xFFEF4444),
      "question": "How do 18+ Adult Content filter options work?",
      "answer":
          "Go to Profile > 18+ Adult Content Settings:\n"
          "• Hide from Public Feed: Hides adult links & albums from the public feed while keeping your private saved links accessible.\n"
          "• Hide from Everywhere: Strict filter that hides adult content completely across Feed, Saved Library & Watch History.",
    },

    // ── ACCOUNT & SECURITY ──────────────────────────────────────────────────
    {
      "category": "ACCOUNT & SECURITY",
      "icon": Icons.cloud_sync_rounded,
      "color": const Color(0xFF10B981),
      "question": "How does Guest Account work vs Google Login sync?",
      "answer":
          "Guest mode lets you test all app features instantly without signing in.\n"
          "Connecting your Account ensures your saved links, albums, and watch history are securely backed up to Cloudflare D1 Cloud for sync across devices.",
    },
    {
      "category": "ACCOUNT & SECURITY",
      "icon": Icons.pin_rounded,
      "color": const Color(0xFF2AABEE),
      "question": "How do I enable 4-Digit PIN App Lock?",
      "answer":
          "Go to Profile > Security > App Lock & Passcode. Set a secret 4-digit PIN lock. Once enabled, the app will request your PIN or fingerprint every time you open LinkStream Play.",
    },
  ];

  List<String> get _categories => [
        "ALL",
        "PLAYBACK & PLAYER",
        "STREAM EXTRACTION",
        "LIVE TV & CHANNELS",
        "ALBUMS & SAVING",
        "18+ PRIVACY & SAFETY",
        "ACCOUNT & SECURITY",
      ];

  @override
  Widget build(BuildContext context) {
    final filteredFaqs = _faqs.where((f) {
      final matchesCategory = _selectedCategory == "ALL" || f["category"] == _selectedCategory;
      final q = f["question"]!.toString().toLowerCase();
      final a = f["answer"]!.toString().toLowerCase();
      final query = _searchQuery.toLowerCase().trim();
      final matchesSearch = query.isEmpty || q.contains(query) || a.contains(query);
      return matchesCategory && matchesSearch;
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFF0E1621),
      appBar: AppBar(
        title: const Text(
          "Help & FAQ",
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
      body: CustomScrollView(
        slivers: [
          // ── Search & Filter Pill Header ─────────────────────────────────────
          SliverToBoxAdapter(
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              color: const Color(0xFF17212B),
              child: Column(
                children: [
                  // Search Box
                  Container(
                    height: 42,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0E1621),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF232E3C), width: 0.8),
                    ),
                    child: TextField(
                      onChanged: (val) => setState(() => _searchQuery = val),
                      style: const TextStyle(color: Colors.white, fontSize: 13.5),
                      decoration: InputDecoration(
                        hintText: "Search help topics, player, 18+...",
                        hintStyle: const TextStyle(color: Color(0xFF6C7883), fontSize: 13),
                        prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF2AABEE), size: 20),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded, color: Color(0xFF6C7883), size: 18),
                                onPressed: () => setState(() => _searchQuery = ""),
                              )
                            : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Category Filter Pills
                  SizedBox(
                    height: 32,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: _categories.length,
                      itemBuilder: (context, idx) {
                        final cat = _categories[idx];
                        final isSelected = _selectedCategory == cat;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: InkWell(
                            onTap: () => setState(() => _selectedCategory = cat),
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? const Color(0xFF2AABEE)
                                    : const Color(0xFF0E1621),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isSelected
                                      ? const Color(0xFF2AABEE)
                                      : const Color(0xFF232E3C),
                                  width: 0.8,
                                ),
                              ),
                              child: Text(
                                cat == "ALL" ? "All Topics (${_faqs.length})" : cat,
                                style: TextStyle(
                                  color: isSelected ? Colors.white : const Color(0xFF8E9BA7),
                                  fontSize: 11.5,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── FAQ List ────────────────────────────────────────────────────────
          if (filteredFaqs.isEmpty)
            SliverFillRemaining(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.find_in_page_outlined, size: 52, color: Color(0xFF6C7883)),
                    const SizedBox(height: 12),
                    Text(
                      "No matching questions found for '$_searchQuery'",
                      style: const TextStyle(color: Color(0xFF8E9BA7), fontSize: 13.5),
                    ),
                    const SizedBox(height: 10),
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _searchQuery = "";
                        _selectedCategory = "ALL";
                      }),
                      icon: const Icon(Icons.refresh_rounded, size: 16, color: Color(0xFF2AABEE)),
                      label: const Text("Reset Filters", style: TextStyle(color: Color(0xFF2AABEE))),
                    ),
                  ],
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final item = filteredFaqs[index];
                    final isHelpful = _helpfulFeedback[index];
                    final itemColor = item["color"] as Color;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF17212B),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFF232E3C), width: 0.8),
                      ),
                      child: Theme(
                        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                          leading: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: itemColor,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              item["icon"] as IconData,
                              color: Colors.white,
                              size: 17,
                            ),
                          ),
                          iconColor: const Color(0xFF2AABEE),
                          collapsedIconColor: const Color(0xFF6C7883),
                          title: Text(
                            item["question"] as String,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF0E1621),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: const Color(0xFF232E3C), width: 0.8),
                                    ),
                                    child: Text(
                                      item["answer"] as String,
                                      style: const TextStyle(
                                        color: Color(0xFF8E9BA7),
                                        fontSize: 12.5,
                                        height: 1.45,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),

                                  // Helpful Feedback Row
                                  Row(
                                    children: [
                                      const Text(
                                        "Was this helpful?",
                                        style: TextStyle(
                                          color: Color(0xFF6C7883),
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      const Spacer(),
                                      InkWell(
                                        onTap: () => setState(() => _helpfulFeedback[index] = true),
                                        borderRadius: BorderRadius.circular(12),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: isHelpful == true
                                                ? const Color(0xFF10B981).withValues(alpha: 0.2)
                                                : Colors.transparent,
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.thumb_up_rounded,
                                                size: 13,
                                                color: isHelpful == true
                                                    ? const Color(0xFF10B981)
                                                    : const Color(0xFF6C7883),
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                "Yes",
                                                style: TextStyle(
                                                  color: isHelpful == true
                                                      ? const Color(0xFF10B981)
                                                      : const Color(0xFF6C7883),
                                                  fontSize: 11.5,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      InkWell(
                                        onTap: () => setState(() => _helpfulFeedback[index] = false),
                                        borderRadius: BorderRadius.circular(12),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: isHelpful == false
                                                ? const Color(0xFFEF4444).withValues(alpha: 0.2)
                                                : Colors.transparent,
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.thumb_down_rounded,
                                                size: 13,
                                                color: isHelpful == false
                                                    ? const Color(0xFFEF4444)
                                                    : const Color(0xFF6C7883),
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                "No",
                                                style: TextStyle(
                                                  color: isHelpful == false
                                                      ? const Color(0xFFEF4444)
                                                      : const Color(0xFF6C7883),
                                                  fontSize: 11.5,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                  childCount: filteredFaqs.length,
                ),
              ),
            ),

          // ── Support Footer Card ─────────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF17212B),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF232E3C), width: 0.8),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        color: Color(0xFF2AABEE),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.support_agent_rounded, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Still have questions?",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            "Send feedback or contact support directly",
                            style: TextStyle(
                              color: Color(0xFF8E9BA7),
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const FeedbackScreen(),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2AABEE),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text("Support", style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}