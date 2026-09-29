import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../providers/link_provider.dart';
import '../../../providers/album_provider.dart';
import '../../../services/playback_settings_service.dart';

class AdultContentSettingsScreen extends StatefulWidget {
  const AdultContentSettingsScreen({super.key});

  @override
  State<AdultContentSettingsScreen> createState() => _AdultContentSettingsScreenState();
}

class _AdultContentSettingsScreenState extends State<AdultContentSettingsScreen> {
  late bool _filterPublicFeed;
  late bool _hideAllApp;

  @override
  void initState() {
    super.initState();
    _filterPublicFeed = PlaybackSettingsService.filterPublicFeed18Plus;
    _hideAllApp = PlaybackSettingsService.hideAllApp18Plus;
  }

  void _notifyFeed() {
    if (!mounted) return;
    context.read<LinkProvider>().notifyFeedUpdate();
    context.read<AlbumProvider>().notifyFeedUpdate();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E1621),
      appBar: AppBar(
        title: const Text(
          "18+ Adult Content Filter",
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
            // ── Header Status Card ───────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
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
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFFEC4899),
                      ),
                      child: const Icon(Icons.eighteen_up_rating_rounded, color: Colors.white, size: 24),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Content Safety & Filters",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            "Customize how mature 18+ links, videos, and NSFW albums are filtered across the app.",
                            style: TextStyle(
                              color: Color(0xFF8E9BA7),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Section 1: Visibility Filters ────────────────────────────────
            const Padding(
              padding: EdgeInsets.only(left: 16, right: 16, top: 20, bottom: 8),
              child: Text(
                "VISIBILITY & FILTER MODES",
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
                    // Switch 1: Hide from Public Feed
                    SwitchListTile(
                      activeTrackColor: const Color(0xFF2AABEE),
                      secondary: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: _filterPublicFeed ? const Color(0xFF2AABEE) : const Color(0xFF6C7883),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          _filterPublicFeed ? Icons.public_off_rounded : Icons.public_rounded,
                          color: Colors.white,
                          size: 17,
                        ),
                      ),
                      value: _filterPublicFeed,
                      title: const Text(
                        "Hide from Public Feed",
                        style: TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w500),
                      ),
                      subtitle: const Text(
                        "Filter adult links & NSFW albums out of public community exploration",
                        style: TextStyle(color: Color(0xFF8E9BA7), fontSize: 12),
                      ),
                      onChanged: (val) async {
                        setState(() => _filterPublicFeed = val);
                        await PlaybackSettingsService.setFilterPublicFeed18Plus(val);
                        _notifyFeed();
                      },
                    ),
                    const Divider(color: Color(0xFF232E3C), height: 1, indent: 60),

                    // Switch 2: Hide from Everywhere
                    SwitchListTile(
                      activeTrackColor: const Color(0xFFEF4444),
                      secondary: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: _hideAllApp ? const Color(0xFFEF4444) : const Color(0xFF6C7883),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.block_rounded, color: Colors.white, size: 17),
                      ),
                      value: _hideAllApp,
                      title: const Text(
                        "Hide from Everywhere",
                        style: TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w500),
                      ),
                      subtitle: const Text(
                        "Strict family mode: completely conceal all 18+ content app-wide",
                        style: TextStyle(color: Color(0xFF8E9BA7), fontSize: 12),
                      ),
                      onChanged: (val) async {
                        setState(() => _hideAllApp = val);
                        await PlaybackSettingsService.setHideAllApp18Plus(val);
                        _notifyFeed();
                      },
                    ),
                  ],
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(left: 16, right: 16, top: 6),
              child: Text(
                "When 'Hide from Everywhere' is ON, 18+ items are concealed across Saved Links, History, Feed, and Search results.",
                style: TextStyle(color: Color(0xFF6C7883), fontSize: 11.5),
              ),
            ),

            // ── Section 2: Detection Engine ──────────────────────────────────
            const Padding(
              padding: EdgeInsets.only(left: 16, right: 16, top: 20, bottom: 8),
              child: Text(
                "SMART DETECTION ENGINE",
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
                    _buildDetectionTile(
                      icon: Icons.category_rounded,
                      color: const Color(0xFFF59E0B),
                      title: "Category Auto-Tagging",
                      subtitle: "Links categorized as '18+ / Adult' are automatically tagged and filtered.",
                    ),
                    const Divider(color: Color(0xFF232E3C), height: 1, indent: 60),
                    _buildDetectionTile(
                      icon: Icons.language_rounded,
                      color: const Color(0xFF2AABEE),
                      title: "Adult Domain Recognition",
                      subtitle: "URLs from major adult media networks are detected and tagged instantly.",
                    ),
                    const Divider(color: Color(0xFF232E3C), height: 1, indent: 60),
                    _buildDetectionTile(
                      icon: Icons.text_fields_rounded,
                      color: const Color(0xFF10B981),
                      title: "Keyword & Tag Matcher",
                      subtitle: "Explicit titles and tags are analyzed in real-time to protect your feed.",
                    ),
                  ],
                ),
              ),
            ),

            // ── Section 3: Live Sync Notice ──────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF17212B),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFF232E3C), width: 0.8),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.bolt_rounded, color: Color(0xFF2AABEE), size: 18),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        "Changes take effect immediately across all feeds and search without requiring an app restart.",
                        style: TextStyle(
                          color: Color(0xFF8E9BA7),
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetectionTile({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
  }) {
    return ListTile(
      leading: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: color,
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