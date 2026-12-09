import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../utils/constants.dart';
import '../../../providers/album_provider.dart';
import '../../../providers/link_provider.dart';
import '../../../services/playback_settings_service.dart';

class PlaybackSettingsScreen extends StatefulWidget {
  const PlaybackSettingsScreen({super.key});

  @override
  State<PlaybackSettingsScreen> createState() => _PlaybackSettingsScreenState();
}

class _PlaybackSettingsScreenState extends State<PlaybackSettingsScreen> {
  bool _backgroundPlay = false;
  bool _showMiniPlayer = false;
  bool _autoScrapeMp4 = true;
  bool _hardwareAccel = true;
  bool _smooth4kMode = true;
  bool _autoPlayNext = true;
  bool _muteOnStart = false;
  bool _ambientMode = true;
  String _selectedQuality = "Ultra HD (2160p 4K / Max Quality)";
  String _bufferSize = "Maximum Data Buffer (30.0 sec - Max Speed)";
  String _selectedAudioLanguage = "Default / Auto";

  // Privacy & Auto-Save settings state
  bool _autoSavePlayedLinks = false;
  bool _autoSavePrivacyIsPublic = false;
  bool _defaultLinkIsPublic = false;
  bool _filterPublicFeed18Plus = true;
  bool _hideAllApp18Plus = true;
  bool _hidePlugins18Plus = false;

  final List<String> _qualityOptions = [
    "Ultra HD (2160p 4K / Max Quality)",
    "High (1080p Full HD - High Bandwidth)",
    "Auto (720p/1080p)",
    "Medium (720p)",
    "Data Saver (480p)",
  ];

  final List<String> _bufferOptions = [
    "Maximum Data Buffer (30.0 sec - Max Speed)",
    "Ultra Buffer (10.0 sec - Stutter-Free)",
    "High (5.0 sec - Smooth Streaming)",
    "Medium (3.0 sec - Standard)",
    "Low (1.5 sec - Faster start)",
  ];

  final List<String> _audioLanguageOptions = [
    "Default / Auto",
    "Hindi 🇮🇳",
    "English 🇬🇧",
    "Tamil 🇮🇳",
    "Telugu 🇮🇳",
    "Bengali 🇮🇳",
    "Malayalam 🇮🇳",
    "Kannada 🇮🇳",
    "Marathi 🇮🇳",
    "Gujarati 🇮🇳",
    "Spanish 🇪🇸",
    "French 🇫🇷",
    "German 🇩🇪",
    "Japanese 🇯🇵",
    "Korean 🇰🇷",
  ];

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    await PlaybackSettingsService.loadSettings();
    if (!mounted) return;
    setState(() {
      _backgroundPlay = PlaybackSettingsService.backgroundPlay;
      _showMiniPlayer = PlaybackSettingsService.showMiniPlayer;
      _autoScrapeMp4 = PlaybackSettingsService.autoScrapeMp4;
      _hardwareAccel = PlaybackSettingsService.hardwareAccel;
      _smooth4kMode = PlaybackSettingsService.smooth4kMode;
      _autoPlayNext = PlaybackSettingsService.autoPlayNext;
      _muteOnStart = PlaybackSettingsService.muteOnStart;
      _ambientMode = PlaybackSettingsService.ambientMode;
      _selectedQuality = PlaybackSettingsService.quality;
      _bufferSize = PlaybackSettingsService.bufferSize;
      _selectedAudioLanguage = PlaybackSettingsService.defaultAudioLanguage;
      _autoSavePlayedLinks = PlaybackSettingsService.autoSavePlayedLinks;
      _autoSavePrivacyIsPublic = PlaybackSettingsService.autoSavePrivacyIsPublic;
      _defaultLinkIsPublic = PlaybackSettingsService.defaultLinkIsPublic;
      _filterPublicFeed18Plus = PlaybackSettingsService.filterPublicFeed18Plus;
      _hideAllApp18Plus = PlaybackSettingsService.hideAllApp18Plus;
      _hidePlugins18Plus = PlaybackSettingsService.hidePlugins18Plus;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          "Playback & Engine",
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
          onPressed: () => Navigator.maybePop(context),
        ),
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Section 1: Background Playback & Mini-Player ────────────────
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 16, top: 20, bottom: 8),
              child: Text(
                "BACKGROUND PLAYBACK & MINI-PLAYER",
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
                    SwitchListTile(
                      activeTrackColor: AppColors.accent,
                      secondary: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.headphones_rounded, color: Colors.white, size: 17),
                      ),
                      value: _backgroundPlay,
                      onChanged: (val) async {
                        setState(() => _backgroundPlay = val);
                        await PlaybackSettingsService.setBackgroundPlay(val);
                      },
                      title: Text("Background Playback", style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500)),
                      subtitle: Text(
                        "Keep playing audio when app is minimized or navigating",
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
                    ),
                    Divider(color: AppColors.border, height: 1, indent: 60),
                    SwitchListTile(
                      activeTrackColor: const Color(0xFF10B981),
                      secondary: Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          color: Color(0xFF10B981),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.picture_in_picture_alt_rounded, color: Colors.white, size: 17),
                      ),
                      value: _showMiniPlayer,
                      onChanged: (val) async {
                        setState(() => _showMiniPlayer = val);
                        await PlaybackSettingsService.setShowMiniPlayer(val);
                      },
                      title: Text("Floating Mini-Player Overlay", style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500)),
                      subtitle: Text(
                        _showMiniPlayer
                            ? "Show floating mini-player bar when minimizing video"
                            : "Mini-player hidden; media controls appear in notification shade",
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Section 2: Extraction Engine ────────────────────────────────
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 16, top: 20, bottom: 8),
              child: Text(
                "EXTRACTION ENGINE",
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
                child: SwitchListTile(
                  activeTrackColor: const Color(0xFFF59E0B),
                  secondary: Container(
                    width: 32,
                    height: 32,
                    decoration: const BoxDecoration(
                      color: Color(0xFFF59E0B),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 17),
                  ),
                  value: _autoScrapeMp4,
                  onChanged: (val) async {
                    setState(() => _autoScrapeMp4 = val);
                    await PlaybackSettingsService.setAutoScrapeMp4(val);
                  },
                  title: Text("Auto-Scrape Direct MP4 Streams", style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500)),
                  subtitle: Text(
                    "Parse HTML5 video tags automatically when pasting web URLs",
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                  ),
                ),
              ),
            ),

            // ── Section 3: Hardware & Performance ───────────────────────────
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 16, top: 20, bottom: 8),
              child: Text(
                "HARDWARE & PERFORMANCE",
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
                    SwitchListTile(
                      activeTrackColor: AppColors.accent,
                      secondary: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.memory_rounded, color: Colors.white, size: 17),
                      ),
                      value: _hardwareAccel,
                      onChanged: (val) async {
                        setState(() => _hardwareAccel = val);
                        await PlaybackSettingsService.setHardwareAccel(val);
                      },
                      title: Text("Hardware Decoding Acceleration", style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500)),
                      subtitle: Text(
                        "GPU hardware acceleration for smooth 60fps video playback",
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
                    ),
                    Divider(color: AppColors.border, height: 1, indent: 60),
                    SwitchListTile(
                      activeTrackColor: const Color(0xFFF59E0B),
                      secondary: Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          color: Color(0xFFF59E0B),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.hd_rounded, color: Colors.white, size: 17),
                      ),
                      value: _smooth4kMode,
                      onChanged: (val) async {
                        setState(() => _smooth4kMode = val);
                        await PlaybackSettingsService.setSmooth4kMode(val);
                      },
                      title: Text("4K Smooth Optimization", style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500)),
                      subtitle: Text(
                        "Auto-tunes frame rendering lag on heavy 4K UHD streams",
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
                    ),
                    Divider(color: AppColors.border, height: 1, indent: 60),
                    SwitchListTile(
                      activeTrackColor: const Color(0xFF10B981),
                      secondary: Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          color: Color(0xFF10B981),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 17),
                      ),
                      value: _autoPlayNext,
                      onChanged: (val) async {
                        setState(() => _autoPlayNext = val);
                        await PlaybackSettingsService.setAutoPlayNext(val);
                      },
                      title: Text("Auto-Play on Open", style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500)),
                      subtitle: Text(
                        "Start video immediately when launching player screen",
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
                    ),
                    Divider(color: AppColors.border, height: 1, indent: 60),
                    SwitchListTile(
                      activeTrackColor: const Color(0xFFEC4899),
                      secondary: Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          color: Color(0xFFEC4899),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.volume_off_rounded, color: Colors.white, size: 17),
                      ),
                      value: _muteOnStart,
                      onChanged: (val) async {
                        setState(() => _muteOnStart = val);
                        await PlaybackSettingsService.setMuteOnStart(val);
                      },
                      title: Text("Start Muted", style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500)),
                      subtitle: Text(
                        "Mute video audio by default upon opening",
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
                    ),
                    Divider(color: AppColors.border, height: 1, indent: 60),
                    SwitchListTile(
                      activeTrackColor: const Color(0xFF38BDF8),
                      secondary: Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          color: Color(0xFF38BDF8),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.blur_on_rounded, color: Colors.white, size: 17),
                      ),
                      value: _ambientMode,
                      onChanged: (val) async {
                        setState(() => _ambientMode = val);
                        await PlaybackSettingsService.setAmbientMode(val);
                      },
                      title: Text("Ambient Light Mode", style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500)),
                      subtitle: Text(
                        "Show live video-reactive ambient glow around the player",
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Section 4: Resolution & Stream Quality ──────────────────────
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 16, top: 20, bottom: 8),
              child: Text(
                "RESOLUTION & LIVE STREAM QUALITY",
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
                    ListTile(
                      leading: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.high_quality_rounded, color: Colors.white, size: 17),
                      ),
                      title: Text("Default Playback Resolution", style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500)),
                      subtitle: Text(_selectedQuality, style: TextStyle(color: AppColors.accent, fontSize: 12)),
                      trailing: Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary, size: 20),
                      onTap: () {
                        _showOptionsSheet(
                          title: "Default Playback Resolution",
                          options: _qualityOptions,
                          selected: _selectedQuality,
                          onSelected: (val) async {
                            setState(() => _selectedQuality = val);
                            await PlaybackSettingsService.setQuality(val);
                          },
                        );
                      },
                    ),
                    Divider(color: AppColors.border, height: 1, indent: 60),
                    ListTile(
                      leading: Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          color: Color(0xFFEF4444),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.live_tv_rounded, color: Colors.white, size: 17),
                      ),
                      title: Text("Live TV Pre-Buffer Duration", style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500)),
                      subtitle: Text(_bufferSize, style: const TextStyle(color: Color(0xFFEF4444), fontSize: 12)),
                      trailing: Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary, size: 20),
                      onTap: () {
                        _showOptionsSheet(
                          title: "Live TV Pre-Buffer Duration",
                          options: _bufferOptions,
                          selected: _bufferSize,
                          onSelected: (val) async {
                            setState(() => _bufferSize = val);
                            await PlaybackSettingsService.setBufferSize(val);
                          },
                        );
                      },
                    ),
                    Divider(color: AppColors.border, height: 1, indent: 60),
                    ListTile(
                      leading: Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          color: Color(0xFF10B981),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.record_voice_over_rounded, color: Colors.white, size: 17),
                      ),
                      title: Text("Default Audio Language", style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500)),
                      subtitle: Text(_selectedAudioLanguage, style: const TextStyle(color: Color(0xFF10B981), fontSize: 12)),
                      trailing: Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary, size: 20),
                      onTap: () {
                        _showOptionsSheet(
                          title: "Default Audio Language",
                          options: _audioLanguageOptions,
                          selected: _selectedAudioLanguage,
                          onSelected: (val) async {
                            setState(() => _selectedAudioLanguage = val);
                            await PlaybackSettingsService.setDefaultAudioLanguage(val);
                          },
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),

            // ── Section 5: Play by URL & Privacy Preferences ────────────────
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 16, top: 20, bottom: 8),
              child: Text(
                "PLAY BY URL & PRIVACY",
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
                    SwitchListTile(
                      activeTrackColor: AppColors.accent,
                      secondary: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.history_rounded, color: Colors.white, size: 17),
                      ),
                      value: _autoSavePlayedLinks,
                      onChanged: (val) async {
                        setState(() => _autoSavePlayedLinks = val);
                        await PlaybackSettingsService.setAutoSavePlayedLinks(val);
                      },
                      title: Text("Auto-Save 'Play by URL' History", style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500)),
                      subtitle: Text(
                        "Automatically save played video links to your library",
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
                    ),

                    if (_autoSavePlayedLinks) ...[
                      Divider(color: AppColors.border, height: 1, indent: 60),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Auto-Save Privacy Mode",
                              style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 13.5),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _autoSavePrivacyIsPublic
                                    ? "🌐 Public: Auto-saved links appear in Public Feed"
                                  : "🔒 Private: Auto-saved links saved privately for you only",
                              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildPrivacyOption(
                                    label: "Private (Only Me)",
                                    icon: Icons.lock_rounded,
                                    isSelected: !_autoSavePrivacyIsPublic,
                                    activeColor: const Color(0xFFF59E0B),
                                    onTap: () async {
                                      setState(() => _autoSavePrivacyIsPublic = false);
                                      await PlaybackSettingsService.setAutoSavePrivacyIsPublic(false);
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _buildPrivacyOption(
                                    label: "Public (Feed)",
                                    icon: Icons.public_rounded,
                                    isSelected: _autoSavePrivacyIsPublic,
                                    activeColor: AppColors.accent,
                                    onTap: () async {
                                      setState(() => _autoSavePrivacyIsPublic = true);
                                      await PlaybackSettingsService.setAutoSavePrivacyIsPublic(true);
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],

                    Divider(color: AppColors.border, height: 1, indent: 60),

                    // Default Privacy for New Links
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Default Privacy for New Links",
                            style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 13.5),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _defaultLinkIsPublic
                                ? "🌐 Default Public: New links default to Public when saving"
                                : "🔒 Default Private: New links default to Private (Only Me) when saving",
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _buildPrivacyOption(
                                  label: "Default Private",
                                  icon: Icons.lock_rounded,
                                  isSelected: !_defaultLinkIsPublic,
                                  activeColor: const Color(0xFFF59E0B),
                                  onTap: () async {
                                    setState(() => _defaultLinkIsPublic = false);
                                    await PlaybackSettingsService.setDefaultLinkIsPublic(false);
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _buildPrivacyOption(
                                  label: "Default Public",
                                  icon: Icons.public_rounded,
                                  isSelected: _defaultLinkIsPublic,
                                  activeColor: AppColors.accent,
                                  onTap: () async {
                                    setState(() => _defaultLinkIsPublic = true);
                                    await PlaybackSettingsService.setDefaultLinkIsPublic(true);
                                  },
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
            ),

            // ── Section 6: 18+ Content Safety ───────────────────────────────
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 16, top: 20, bottom: 8),
              child: Text(
                "18+ CONTENT SAFETY",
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
                    SwitchListTile(
                      activeTrackColor: AppColors.accent,
                      secondary: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: _filterPublicFeed18Plus ? AppColors.accent : AppColors.textSecondary,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.public_off_rounded, color: Colors.white, size: 17),
                      ),
                      value: _filterPublicFeed18Plus,
                      onChanged: (val) async {
                        setState(() => _filterPublicFeed18Plus = val);
                        await PlaybackSettingsService.setFilterPublicFeed18Plus(val);
                        if (context.mounted) {
                          context.read<LinkProvider>().notifyFeedUpdate();
                          context.read<AlbumProvider>().notifyFeedUpdate();
                        }
                      },
                      title: Text("Hide from Public Feed", style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500)),
                      subtitle: Text(
                        "Hide 18+ links & adult albums from the Public Feed",
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
                    ),
                    Divider(color: AppColors.border, height: 1, indent: 60),
                    SwitchListTile(
                      activeTrackColor: const Color(0xFFEF4444),
                      secondary: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: _hideAllApp18Plus ? const Color(0xFFEF4444) : AppColors.textSecondary,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.block_rounded, color: Colors.white, size: 17),
                      ),
                      value: _hideAllApp18Plus,
                      onChanged: (val) async {
                        setState(() => _hideAllApp18Plus = val);
                        await PlaybackSettingsService.setHideAllApp18Plus(val);
                        if (context.mounted) {
                          context.read<LinkProvider>().notifyFeedUpdate();
                          context.read<AlbumProvider>().notifyFeedUpdate();
                        }
                      },
                      title: Text("Hide from Everywhere", style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500)),
                      subtitle: Text(
                        "Strict family filter: hides adult content completely app-wide",
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
                    ),
                    Divider(color: AppColors.border, height: 1, indent: 60),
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
                      onChanged: (val) async {
                        setState(() => _hidePlugins18Plus = val);
                        await PlaybackSettingsService.setHidePlugins18Plus(val);
                        if (context.mounted) {
                          context.read<LinkProvider>().notifyFeedUpdate();
                          context.read<AlbumProvider>().notifyFeedUpdate();
                        }
                      },
                      title: Text("Hide 18+ Plugins & Extensions", style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500)),
                      subtitle: Text(
                        "Conceal adult plugins (KamaBaba, Desi49, HotPic) and 18+ category in Plugins & Extensions",
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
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

  Widget _buildPrivacyOption({
    required String label,
    required IconData icon,
    required bool isSelected,
    required Color activeColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? activeColor.withValues(alpha: 0.15) : AppColors.cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? activeColor : AppColors.border,
            width: 0.8,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: isSelected ? activeColor : AppColors.textSecondary, size: 16),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? AppColors.textPrimary : AppColors.textSecondary,
                fontSize: 12.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showOptionsSheet({
    required String title,
    required List<String> options,
    required String selected,
    required Function(String) onSelected,
  }) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12),
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.textSecondary.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                title,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Divider(color: AppColors.border, height: 1),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: options.map((opt) {
                  final isOptSelected = opt == selected;
                  return ListTile(
                    title: Text(
                      opt,
                      style: TextStyle(
                        color: isOptSelected ? AppColors.accent : AppColors.textPrimary,
                        fontWeight: isOptSelected ? FontWeight.bold : FontWeight.w500,
                        fontSize: 13.5,
                      ),
                    ),
                    trailing: isOptSelected
                        ? Icon(Icons.check_circle_rounded, color: AppColors.accent, size: 20)
                        : null,
                    onTap: () {
                      onSelected(opt);
                      Navigator.pop(ctx);
                    },
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}