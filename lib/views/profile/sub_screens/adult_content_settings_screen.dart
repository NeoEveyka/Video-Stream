import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../utils/constants.dart';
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
  late bool _hidePlugins18Plus;

  @override
  void initState() {
    super.initState();
    _filterPublicFeed = PlaybackSettingsService.filterPublicFeed18Plus;
    _hideAllApp = PlaybackSettingsService.hideAllApp18Plus;
    _hidePlugins18Plus = PlaybackSettingsService.hidePlugins18Plus;
  }

  void _notifyFeed() {
    if (!mounted) return;
    context.read<LinkProvider>().notifyFeedUpdate();
    context.read<AlbumProvider>().notifyFeedUpdate();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          "18+ Adult Content Filter",
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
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
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border, width: 0.8),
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
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Content Safety & Filters",
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            "Customize how mature 18+ links, videos, and NSFW albums are filtered across the app.",
                            style: TextStyle(
                              color: AppColors.textSecondary,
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
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 16, top: 20, bottom: 8),
              child: Text(
                "VISIBILITY & FILTER MODES",
                style: TextStyle(
                  color: AppColors.accent,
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
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border, width: 0.8),
                ),
                child: Column(
                  children: [
                    // Switch 1: Hide from Public Feed
                    SwitchListTile(
                      activeTrackColor: AppColors.accent,
                      secondary: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: _filterPublicFeed ? AppColors.accent : AppColors.textSecondary,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          _filterPublicFeed ? Icons.public_off_rounded : Icons.public_rounded,
                          color: Colors.white,
                          size: 17,
                        ),
                      ),
                      value: _filterPublicFeed,
                      title: Text(
                        "Hide from Public Feed",
                        style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500),
                      ),
                      subtitle: Text(
                        "Filter adult links & NSFW albums out of public community exploration",
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
                      onChanged: (val) async {
                        setState(() => _filterPublicFeed = val);
                        await PlaybackSettingsService.setFilterPublicFeed18Plus(val);
                        _notifyFeed();
                      },
                    ),
                    Divider(color: AppColors.border, height: 1, indent: 60),

                    // Switch 2: Hide from Everywhere
                    SwitchListTile(
                      activeTrackColor: const Color(0xFFEF4444),
                      secondary: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: _hideAllApp ? const Color(0xFFEF4444) : AppColors.textSecondary,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.block_rounded, color: Colors.white, size: 17),
                      ),
                      value: _hideAllApp,
                      title: Text(
                        "Hide from Everywhere",
                        style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500),
                      ),
                      subtitle: Text(
                        "Strict family mode: completely conceal all 18+ content app-wide",
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
                      onChanged: (val) async {
                        setState(() => _hideAllApp = val);
                        await PlaybackSettingsService.setHideAllApp18Plus(val);
                        _notifyFeed();
                      },
                    ),
                    Divider(color: AppColors.border, height: 1, indent: 60),

                    // Switch 3: Hide 18+ Plugins & Extensions
                    SwitchListTile(
                      activeTrackColor: const Color(0xFFEF4444),
                      secondary: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: _hidePlugins18Plus ? const Color(0xFFEF4444) : AppColors.textSecondary,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.extension_off_rounded, color: Colors.white, size: 17),
                      ),
                      value: _hidePlugins18Plus,
                      title: Text(
                        "Hide 18+ Plugins & Extensions",
                        style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500),
                      ),
                      subtitle: Text(
                        "Conceal adult plugins (KamaBaba, Desi49, AuntyMaza, HotPic) and 18+ category in Plugins & Extensions",
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
                      onChanged: (val) async {
                        setState(() => _hidePlugins18Plus = val);
                        await PlaybackSettingsService.setHidePlugins18Plus(val);
                        _notifyFeed();
                      },
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 16, top: 6),
              child: Text(
                "When adult filters are active, 18+ plugins (KamaBaba, Desi49, HotPic) and mature links are concealed across Plugins, Saved Links, History, Feed, and Search.",
                style: TextStyle(color: AppColors.textSecondary.withValues(alpha: 0.7), fontSize: 11.5),
              ),
            ),

            // ── Section 2: Detection Engine ──────────────────────────────────
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 16, top: 20, bottom: 8),
              child: Text(
                "SMART DETECTION ENGINE",
                style: TextStyle(
                  color: AppColors.accent,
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
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border, width: 0.8),
                ),
                child: Column(
                  children: [
                    _buildDetectionTile(
                      icon: Icons.category_rounded,
                      color: const Color(0xFFF59E0B),
                      title: "Category Auto-Tagging",
                      subtitle: "Links categorized as '18+ / Adult' are automatically tagged and filtered.",
                    ),
                    Divider(color: AppColors.border, height: 1, indent: 60),
                    _buildDetectionTile(
                      icon: Icons.language_rounded,
                      color: AppColors.accent,
                      title: "Adult Domain Recognition",
                      subtitle: "URLs from major adult media networks are detected and tagged instantly.",
                    ),
                    Divider(color: AppColors.border, height: 1, indent: 60),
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
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border, width: 0.8),
                ),
                child: Row(
                  children: [
                    Icon(Icons.bolt_rounded, color: AppColors.accent, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        "Changes take effect immediately across all feeds and search without requiring an app restart.",
                        style: TextStyle(
                          color: AppColors.textSecondary,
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
        style: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 14.5,
          fontWeight: FontWeight.w500,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          color: AppColors.textSecondary,
          fontSize: 12,
        ),
      ),
    );
  }
}