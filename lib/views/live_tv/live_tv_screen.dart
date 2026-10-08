import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/channel_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/favourite_channels_provider.dart';
import '../../services/iptv_service.dart';
import '../../services/url_extractor_service.dart';
import '../../utils/constants.dart';
import '../../utils/responsive_util.dart';
import '../../widgets/skeleton_loader.dart';
import '../../widgets/fast_network_image.dart';
import 'live_tv_player_screen.dart';

enum ViewMode {
  squareGrid, // 1:1 Square Grid (2 Columns)
  listView, // Compact Horizontal List View
}

class LiveTvScreen extends StatefulWidget {
  const LiveTvScreen({super.key});

  @override
  State<LiveTvScreen> createState() => _LiveTvScreenState();
}

class _LiveTvScreenState extends State<LiveTvScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  Map<String, List<ChannelModel>> _groupedChannels = {};
  List<ChannelModel> _filteredChannels = [];

  bool _isLoading = false;
  String _searchQuery = '';
  String _selectedCategory = 'All';
  ViewMode _currentViewMode = ViewMode.squareGrid; // Default 1:1 Grid View
  final TextEditingController _searchController = TextEditingController();

  final List<String> _categories = [
    'All',
    'India 🇮🇳',
    'News',
    'Entertainment',
    'Movies',
    'Music',
    'Sports',
    'Religious',
    'Documentary',
    'Kids',
    'General',
  ];

  Set<String> _pinnedChannelNames = {};
  Set<String> _homePinnedChannelNames = {};
  Set<String> _customChannelNames = {};
  Map<String, String> _customChannelLogos = {};
  List<ChannelModel> _rawAllChannels = [];

  @override
  void initState() {
    super.initState();
    _loadAdminPreferences();
    _loadChannels(forceRefresh: false);
  }

  Future<void> _loadAdminPreferences() async {
    final userId = context.read<AuthProvider>().userModel.uid;
    try {
      final prefs = await SharedPreferences.getInstance();

      // Sync from Firestore if user is logged in
      if (userId.isNotEmpty) {
        final firestorePins = await IptvService.loadPinnedChannelsFromFirestore(userId);
        if (firestorePins.containsKey('pinnedTvChannels')) {
          await prefs.setStringList('iptv_pinned_channel_names', firestorePins['pinnedTvChannels']!);
        }
        if (firestorePins.containsKey('pinnedHomeChannels')) {
          await prefs.setStringList('iptv_home_pinned_channels', firestorePins['pinnedHomeChannels']!);
        }
      }

      final pinned = prefs.getStringList('iptv_pinned_channel_names') ?? [];
      final homePinned = prefs.getStringList('iptv_home_pinned_channels') ?? [];
      final logosJson = prefs.getString('iptv_custom_channel_logos');
      final customChannels = await IptvService.loadCustomChannels();

      Map<String, String> customLogos = {};
      if (logosJson != null && logosJson.isNotEmpty) {
        final decoded = jsonDecode(logosJson) as Map<String, dynamic>;
        customLogos = decoded.map((k, v) => MapEntry(k, v.toString()));
      }

      if (mounted) {
        setState(() {
          _pinnedChannelNames = pinned.toSet();
          _homePinnedChannelNames = homePinned.toSet();
          _customChannelNames = customChannels.map((c) => c.name).toSet();
          _customChannelLogos = customLogos;
        });
      }
    } catch (_) {}
  }

  Future<void> _togglePinChannel(ChannelModel channel) async {
    final userId = context.read<AuthProvider>().userModel.uid;
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('iptv_pinned_channel_names') ?? [];
    if (list.contains(channel.name)) {
      list.remove(channel.name);
    } else {
      list.add(channel.name);
    }
    await prefs.setStringList('iptv_pinned_channel_names', list);

    try {
      if (userId.isNotEmpty) {
        await IptvService.syncPinnedChannelsToFirestore(
          userId: userId,
          pinnedTvChannels: list,
        );
      }
    } catch (_) {}

    await _loadAdminPreferences();
    _rebuildFilteredList();
  }

  Future<void> _toggleHomePinChannel(ChannelModel channel) async {
    final userId = context.read<AuthProvider>().userModel.uid;
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('iptv_home_pinned_channels') ?? [];
    bool isPinned = false;
    if (list.contains(channel.name)) {
      list.remove(channel.name);
      isPinned = false;
    } else {
      list.insert(0, channel.name);
      isPinned = true;
    }
    await prefs.setStringList('iptv_home_pinned_channels', list);

    try {
      if (userId.isNotEmpty) {
        await IptvService.syncPinnedChannelsToFirestore(
          userId: userId,
          pinnedHomeChannels: list,
        );
      }
    } catch (_) {}

    await _loadAdminPreferences();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isPinned ? "📌 '${channel.name}' pinned to Home Screen!" : "Unpinned '${channel.name}' from Home Screen"),
          backgroundColor: isPinned ? Colors.orange : Colors.grey[800],
        ),
      );
    }
  }

  Future<void> _showCustomThumbnailDialog(BuildContext context, ChannelModel channel) async {
    final logoController = TextEditingController(text: channel.logoUrl);
    await showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text("Set Custom Thumbnail for '${channel.name}'", style: TextStyle(color: AppColors.textPrimary, fontSize: 16)),
          content: TextField(
            controller: logoController,
            style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
            decoration: const InputDecoration(
              hintText: "Paste thumbnail image URL",
              prefixIcon: Icon(Icons.image_rounded, color: Colors.cyanAccent, size: 18),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.cyan),
              onPressed: () async {
                final newUrl = logoController.text.trim();
                if (newUrl.isNotEmpty) {
                  final prefs = await SharedPreferences.getInstance();
                  final logosJson = prefs.getString('iptv_custom_channel_logos');
                  Map<String, String> logos = {};
                  if (logosJson != null && logosJson.isNotEmpty) {
                    final decoded = jsonDecode(logosJson) as Map<String, dynamic>;
                    logos = decoded.map((k, v) => MapEntry(k, v.toString()));
                  }
                  logos[channel.name] = newUrl;
                  await prefs.setString('iptv_custom_channel_logos', jsonEncode(logos));

                  if (context.mounted) {
                    Navigator.pop(dialogCtx);
                    await _loadAdminPreferences();
                    _loadChannels(forceRefresh: true);
                  }
                }
              },
              child: const Text("Save Thumbnail", style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ── Instant Memory Load ──────────────────────────────────────────────────
  Future<void> _loadChannels({bool forceRefresh = false}) async {
    // Only show full shimmer loader if channels are NOT yet loaded in memory
    if (mounted && (_rawAllChannels.isEmpty || forceRefresh)) {
      setState(() => _isLoading = true);
    }
    await _loadAdminPreferences();
    final cached = await IptvService.fetchChannels(forceRefresh: forceRefresh);
    final grouped = IptvService.groupByCountry(cached);

    if (!mounted) return;
    setState(() {
      _rawAllChannels = cached;
      _groupedChannels = grouped;
      _isLoading = false;
    });

    _rebuildFilteredList();
  }

  bool _isIndianChannel(ChannelModel c) {
    return IptvService.isIndianChannel(c);
  }

  void _rebuildFilteredList() {
    final favProvider = context.read<FavouriteChannelsProvider>();
    final favUrls = favProvider.favourites.map((f) => f.streamUrl).toSet();
    final favNames = favProvider.favourites.map((f) => f.name.toLowerCase()).toSet();

    final allChannels = _rawAllChannels.isNotEmpty
        ? _rawAllChannels
        : _groupedChannels.values.expand((e) => e).toList();

    final filtered = allChannels.where((ch) {
      if (IptvService.isDead(ch.streamUrl)) return false;

      final matchesQuery = _searchQuery.isEmpty ||
          ch.name.toLowerCase().contains(_searchQuery) ||
          ch.country.toLowerCase().contains(_searchQuery) ||
          ch.groupTitle.toLowerCase().contains(_searchQuery) ||
          ch.language.toLowerCase().contains(_searchQuery) ||
          ch.quality.toLowerCase().contains(_searchQuery) ||
          ch.genre.toLowerCase().contains(_searchQuery);

      final matchesCategory = _selectedCategory == 'All'
          ? true
          : _selectedCategory.contains('India')
              ? _isIndianChannel(ch)
              : (ch.genre.toLowerCase().contains(_selectedCategory.toLowerCase()) ||
                 ch.groupTitle.toLowerCase().contains(_selectedCategory.toLowerCase()));

      return matchesQuery && matchesCategory;
    }).toList();

    // Sort: 1. User's Favourited Channels FIRST at ABSOLUTE TOP #1!
    //       2. Manually added custom channels SECOND
    //       3. Pinned channels THIRD
    //       4. Indian channels FOURTH (Top of regular server channels)
    //       5. Other channels FIFTH
    //       6. Alphabetical tie-breaker for 100% position stability
    filtered.sort((a, b) {
      final isAFav = favUrls.contains(a.streamUrl) || favNames.contains(a.name.toLowerCase());
      final isBFav = favUrls.contains(b.streamUrl) || favNames.contains(b.name.toLowerCase());

      if (isAFav && !isBFav) return -1;
      if (!isAFav && isBFav) return 1;

      final isACustom = _customChannelNames.contains(a.name) || a.country == 'Custom';
      final isBCustom = _customChannelNames.contains(b.name) || b.country == 'Custom';

      if (isACustom && !isBCustom) return -1;
      if (!isACustom && isBCustom) return 1;

      final isAPinned = _pinnedChannelNames.contains(a.name);
      final isBPinned = _pinnedChannelNames.contains(b.name);

      if (isAPinned && !isBPinned) return -1;
      if (!isAPinned && isBPinned) return 1;

      final isAIndia = _isIndianChannel(a);
      final isBIndia = _isIndianChannel(b);

      if (isAIndia && !isBIndia) return -1;
      if (!isAIndia && isBIndia) return 1;

      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    // Ensure unique channels by streamUrl and normalized name
    final List<ChannelModel> dedupedFiltered = [];
    final Set<String> seenFilteredUrls = {};
    final Set<String> seenFilteredKeys = {};
    for (final ch in filtered) {
      final u = ch.streamUrl.trim().toLowerCase();
      final k = IptvService.normalizeChannelKey(ch.name);
      if (u.isNotEmpty && !seenFilteredUrls.contains(u)) {
        if (k.isEmpty || !seenFilteredKeys.contains(k)) {
          seenFilteredUrls.add(u);
          if (k.isNotEmpty) seenFilteredKeys.add(k);
          dedupedFiltered.add(ch);
        }
      }
    }

    if (mounted) {
      setState(() {
        _filteredChannels = dedupedFiltered;
      });
    }
  }

  void _onSearch(String query) {
    setState(() => _searchQuery = query.toLowerCase().trim());
    _rebuildFilteredList();
  }

  Future<void> _openChannel(BuildContext context, ChannelModel channel) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => LiveTvPlayerScreen(
          channel: channel,
          channelList: _filteredChannels,
        ),
      ),
    );

    _rebuildFilteredList();
  }

  void _showCustomUrlDialog(BuildContext context) {
    final nameController = TextEditingController(text: "Custom Stream");
    final urlController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              border: Border.all(
                color: AppColors.primaryLight.withValues(alpha: 0.2),
                width: 1,
              ),
            ),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 45,
                    height: 5,
                    decoration: BoxDecoration(
                      color: AppColors.textMuted.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.orange.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.add_link_rounded, color: Colors.orange, size: 18),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      "Play Custom TV Stream",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  "Channel Name",
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: nameController,
                  style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                  decoration: const InputDecoration(
                    hintText: "Enter channel name (e.g. My Channel)",
                    contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  "Stream URL (M3U8 / HLS / MP4)",
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: urlController,
                  style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: "Paste .m3u8, .mp4, or stream link here",
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    suffixIcon: IconButton(
                      icon: Icon(Icons.content_paste_rounded, color: AppColors.primaryLight, size: 18),
                      onPressed: () async {
                        final data = await Clipboard.getData(Clipboard.kTextPlain);
                        if (data != null && data.text != null) {
                          urlController.text = data.text!;
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text("Cancel"),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Colors.orange, Colors.deepOrange],
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ElevatedButton(
                          onPressed: () {
                            final name = nameController.text.trim();
                            final url = urlController.text.trim();

                            if (url.isEmpty || !url.startsWith('http')) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text("Please enter a valid HTTP/HTTPS stream URL"),
                                  backgroundColor: Colors.redAccent,
                                ),
                              );
                              return;
                            }

                            Navigator.pop(context);

                            final customChannel = ChannelModel(
                              name: name.isEmpty ? "Custom Stream" : name,
                              logoUrl: "",
                              streamUrl: url,
                              country: "Custom",
                              groupTitle: "Custom",
                              tvgId: "",
                              language: "Unknown",
                              quality: "Auto",
                              isYouTube: url.contains("youtube.com") || url.contains("youtu.be"),
                            );

                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => LiveTvPlayerScreen(
                                  channel: customChannel,
                                  channelList: const [],
                                ),
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            foregroundColor: Colors.white,
                          ),
                          child: const Text(
                            "Play Stream",
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showEditChannelDialog(BuildContext context, ChannelModel channel) async {
    final nameController = TextEditingController(text: channel.name);
    final streamUrlController = TextEditingController(text: channel.streamUrl);
    final logoUrlController = TextEditingController(text: channel.logoUrl);
    final groupController = TextEditingController(text: channel.groupTitle);
    final languageController = TextEditingController(text: channel.language.isNotEmpty ? channel.language : 'Hindi');
    final qualityController = TextEditingController(text: channel.quality.isNotEmpty ? channel.quality : '1080p FHD');
    final autoExtractUrlController = TextEditingController(text: channel.originalUrl ?? '');
    bool isExtracting = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bottomSheetContext) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              border: Border.all(
                color: Colors.cyanAccent.withValues(alpha: 0.3),
                width: 1,
              ),
            ),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 45,
                      height: 5,
                      decoration: BoxDecoration(
                        color: AppColors.textMuted.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.cyan.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.edit_rounded, color: Colors.cyanAccent, size: 18),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          "Edit '${channel.name}'",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // ⚡ AUTO EXTRACT CHANNEL INFO CARD
                  StatefulBuilder(
                    builder: (extractCtx, setExtractState) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 18),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.cyan.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.cyanAccent.withValues(alpha: 0.35)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.flash_on_rounded, color: Colors.cyanAccent, size: 18),
                                SizedBox(width: 6),
                                Text(
                                  "Auto Refresh / Extract Channel Details",
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              "Paste web link to re-extract stream URL, title & logo!",
                              style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: autoExtractUrlController,
                                    style: TextStyle(color: AppColors.textPrimary, fontSize: 12.5),
                                    decoration: InputDecoration(
                                      hintText: "https://www.yupptv.com/channels/republic-bharat/live",
                                      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 11),
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                      filled: true,
                                      fillColor: AppColors.background,
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                        borderSide: BorderSide(color: AppColors.glassBorder),
                                      ),
                                      suffixIcon: IconButton(
                                        icon: const Icon(Icons.content_paste_rounded, color: Colors.cyanAccent, size: 16),
                                        onPressed: () async {
                                          final data = await Clipboard.getData(Clipboard.kTextPlain);
                                          if (data != null && data.text != null) {
                                            autoExtractUrlController.text = data.text!;
                                          }
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.cyan[700],
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                  onPressed: isExtracting
                                      ? null
                                      : () async {
                                          final inputUrl = autoExtractUrlController.text.trim();
                                          if (inputUrl.isEmpty || !inputUrl.startsWith('http')) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              const SnackBar(
                                                content: Text("Please enter a valid channel web URL"),
                                                backgroundColor: AppColors.danger,
                                              ),
                                            );
                                            return;
                                          }
                                          setExtractState(() => isExtracting = true);
                                          final result = await UrlExtractorService.extractMediaUrl(inputUrl);
                                          setExtractState(() => isExtracting = false);

                                          if (!context.mounted) return;
                                          if (result.success || (result.extractedMp4Url != null && result.extractedMp4Url!.isNotEmpty)) {
                                            if (result.title != null && result.title!.isNotEmpty) {
                                              nameController.text = result.title!;
                                            }
                                            if (result.extractedMp4Url != null && result.extractedMp4Url!.isNotEmpty) {
                                              streamUrlController.text = result.extractedMp4Url!;
                                            }
                                            if (result.thumbnailUrl != null && result.thumbnailUrl!.isNotEmpty) {
                                              logoUrlController.text = result.thumbnailUrl!;
                                            }
                                            if (result.category != null && result.category!.isNotEmpty) {
                                              groupController.text = result.category!;
                                            }
                                            final inferredLang = ChannelModel.inferLanguage(nameController.text, groupController.text, 'IN');
                                            if (inferredLang.isNotEmpty) {
                                              languageController.text = inferredLang;
                                            }
                                            final inferredQual = ChannelModel.inferQuality(nameController.text, streamUrlController.text);
                                            qualityController.text = inferredQual;

                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text("⚡ Auto-extracted: ${nameController.text}"),
                                                backgroundColor: AppColors.success,
                                              ),
                                            );
                                          } else {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text("❌ Extraction failed: ${result.message}"),
                                                backgroundColor: AppColors.danger,
                                              ),
                                            );
                                          }
                                        },
                                  child: isExtracting
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                        )
                                      : const Text(
                                          "Auto Extract",
                                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                                        ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),

                  // 1. Channel Title Field
                  Text(
                    "Channel Title",
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: nameController,
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: "Enter channel title (e.g. Prag News Live)",
                      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                      prefixIcon: const Icon(Icons.tv_rounded, color: Colors.cyanAccent, size: 18),
                      filled: true,
                      fillColor: AppColors.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: AppColors.glassBorder),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 2. Playing Stream URL Field
                  Text(
                    "Playing Stream URL",
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: streamUrlController,
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: "Paste playing stream URL (.m3u8 / .mp4)",
                      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                      prefixIcon: const Icon(Icons.play_circle_fill_rounded, color: Colors.greenAccent, size: 18),
                      filled: true,
                      fillColor: AppColors.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: AppColors.glassBorder),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 3. Thumbnail / Logo URL Field
                  Text(
                    "Channel Logo URL",
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: logoUrlController,
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: "Logo image URL",
                      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                      prefixIcon: const Icon(Icons.image_rounded, color: Colors.cyanAccent, size: 18),
                      filled: true,
                      fillColor: AppColors.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: AppColors.glassBorder),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 4. Category Field
                  Text(
                    "Category",
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: groupController,
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: "Category (e.g. News, Movies, Music)",
                      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                      prefixIcon: const Icon(Icons.category_rounded, color: Colors.purpleAccent, size: 18),
                      filled: true,
                      fillColor: AppColors.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: AppColors.glassBorder),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 5. Language Field with Chips
                  Text(
                    "Language",
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: languageController,
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: "Channel Language (e.g. Hindi, English, Bengali)",
                      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                      prefixIcon: const Icon(Icons.language_rounded, color: Colors.blueAccent, size: 18),
                      filled: true,
                      fillColor: AppColors.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: AppColors.glassBorder),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: ["Hindi", "English", "Bengali", "Tamil", "Telugu", "Marathi", "Punjabi", "Gujarati", "Urdu"].map((lang) {
                      return GestureDetector(
                        onTap: () => languageController.text = lang,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.blue.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.blueAccent.withValues(alpha: 0.4), width: 0.8),
                          ),
                          child: Text(lang, style: const TextStyle(color: Colors.blueAccent, fontSize: 10.5, fontWeight: FontWeight.w600)),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),

                  // 6. Quality Field with Chips
                  Text(
                    "Video Quality",
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: qualityController,
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: "Quality (e.g. 1080p FHD, 4K Ultra, 720p HD)",
                      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                      prefixIcon: const Icon(Icons.high_quality_rounded, color: Colors.cyanAccent, size: 18),
                      filled: true,
                      fillColor: AppColors.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: AppColors.glassBorder),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: ["1080p FHD", "4K Ultra", "720p HD", "576p SD", "Auto"].map((q) {
                      return GestureDetector(
                        onTap: () => qualityController.text = q,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.cyan.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.cyanAccent.withValues(alpha: 0.4), width: 0.8),
                          ),
                          child: Text(q, style: const TextStyle(color: Colors.cyanAccent, fontSize: 10.5, fontWeight: FontWeight.w600)),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 22),

                  // Save Changes Button
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.cyan,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () async {
                      final newName = nameController.text.trim();
                      final newStream = streamUrlController.text.trim();
                      final newLogo = logoUrlController.text.trim();
                      final newGroup = groupController.text.trim();
                      final newLanguage = languageController.text.trim();
                      final newQuality = qualityController.text.trim();

                      if (newName.isEmpty || newStream.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text("Please fill Channel Title and Stream URL")),
                        );
                        return;
                      }

                      final webPageUrl = autoExtractUrlController.text.trim();
                      final String? originalUrl = webPageUrl.isNotEmpty
                          ? webPageUrl
                          : channel.originalUrl;

                      final updated = ChannelModel(
                        name: newName,
                        logoUrl: newLogo.isNotEmpty ? newLogo : ChannelModel.resolveLogoUrl(newName, ''),
                        streamUrl: newStream,
                        country: channel.country,
                        groupTitle: newGroup.isNotEmpty ? newGroup : channel.groupTitle,
                        tvgId: channel.tvgId,
                        language: newLanguage.isNotEmpty ? newLanguage : ChannelModel.inferLanguage(newName, newGroup, 'IN'),
                        quality: newQuality.isNotEmpty ? newQuality : ChannelModel.inferQuality(newName, newStream),
                        isYouTube: newStream.contains('youtube.com') || newStream.contains('youtu.be'),
                        originalUrl: originalUrl,
                      );

                      await IptvService.updateChannelGlobally(
                        originalName: channel.name,
                        updatedChannel: updated,
                      );

                      if (context.mounted) {
                        Navigator.pop(bottomSheetContext);
                        _loadChannels(forceRefresh: true);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text("✏️ Channel '$newName' updated globally!"),
                            backgroundColor: Colors.cyan,
                          ),
                        );
                      }
                    },
                    child: const Text(
                      "Save Changes Globally",
                      style: TextStyle(color: Colors.black87, fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 🗑️ DELETE CHANNEL BUTTON
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.danger,
                      side: BorderSide(color: AppColors.danger, width: 1.5),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () async {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (dlgCtx) => AlertDialog(
                          backgroundColor: AppColors.surface,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                          title: Row(
                            children: [
                              Icon(Icons.delete_forever_rounded, color: AppColors.danger, size: 24),
                              SizedBox(width: 8),
                              Text("Delete Channel?", style: TextStyle(color: AppColors.textPrimary, fontSize: 18, fontWeight: FontWeight.bold)),
                            ],
                          ),
                          content: Text(
                            "Are you sure you want to permanently delete '${channel.name}'?",
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 13.5),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(dlgCtx, false),
                              child: Text("Cancel", style: TextStyle(color: AppColors.textMuted)),
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.danger,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              onPressed: () => Navigator.pop(dlgCtx, true),
                              child: const Text("Delete Permanently", style: TextStyle(fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      );

                      if (confirm == true) {
                        await IptvService.deleteCustomChannel(channel);
                        if (context.mounted) {
                          Navigator.pop(bottomSheetContext);
                          _loadChannels(forceRefresh: true);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text("🗑️ Channel '${channel.name}' deleted successfully!"),
                              backgroundColor: AppColors.danger,
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                    label: const Text(
                      "Delete Channel",
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showAddChannelDialog(BuildContext context) async {
    final nameController = TextEditingController();
    final streamUrlController = TextEditingController();
    final logoUrlController = TextEditingController();
    final groupController = TextEditingController(text: 'News');
    final languageController = TextEditingController(text: 'Hindi');
    final qualityController = TextEditingController(text: '1080p FHD');
    final autoExtractUrlController = TextEditingController();
    bool isExtracting = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bottomSheetContext) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              border: Border.all(
                color: Colors.orange.withValues(alpha: 0.3),
                width: 1,
              ),
            ),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 45,
                      height: 5,
                      decoration: BoxDecoration(
                        color: AppColors.textMuted.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.orange.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.add_to_queue_rounded, color: Colors.orange, size: 18),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        "Manually Add Live Channel",
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // ⚡ AUTO EXTRACT CHANNEL INFO CARD
                  StatefulBuilder(
                    builder: (extractCtx, setExtractState) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 18),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.35)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.flash_on_rounded, color: Colors.amberAccent, size: 18),
                                SizedBox(width: 6),
                                Text(
                                  "Auto Extract Channel Details",
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              "Paste YuppTV or web link to auto-fill Title, Stream URL & Poster!",
                              style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: autoExtractUrlController,
                                    style: TextStyle(color: AppColors.textPrimary, fontSize: 12.5),
                                    decoration: InputDecoration(
                                      hintText: "https://www.yupptv.com/channels/republic-bharat/live",
                                      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 11),
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                      filled: true,
                                      fillColor: AppColors.background,
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                        borderSide: BorderSide(color: AppColors.glassBorder),
                                      ),
                                      suffixIcon: IconButton(
                                        icon: Icon(Icons.content_paste_rounded, color: AppColors.primaryLight, size: 16),
                                        onPressed: () async {
                                          final data = await Clipboard.getData(Clipboard.kTextPlain);
                                          if (data != null && data.text != null) {
                                            autoExtractUrlController.text = data.text!;
                                          }
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.amber[700],
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                  onPressed: isExtracting
                                      ? null
                                      : () async {
                                          final inputUrl = autoExtractUrlController.text.trim();
                                          if (inputUrl.isEmpty || !inputUrl.startsWith('http')) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              const SnackBar(
                                                content: Text("Please enter a valid channel web URL"),
                                                backgroundColor: AppColors.danger,
                                              ),
                                            );
                                            return;
                                          }
                                          setExtractState(() => isExtracting = true);
                                          final result = await UrlExtractorService.extractMediaUrl(inputUrl);
                                          setExtractState(() => isExtracting = false);

                                          if (!context.mounted) return;
                                          if (result.success || (result.extractedMp4Url != null && result.extractedMp4Url!.isNotEmpty)) {
                                            if (result.title != null && result.title!.isNotEmpty) {
                                              nameController.text = result.title!;
                                            }
                                            if (result.extractedMp4Url != null && result.extractedMp4Url!.isNotEmpty) {
                                              streamUrlController.text = result.extractedMp4Url!;
                                            }
                                            if (result.thumbnailUrl != null && result.thumbnailUrl!.isNotEmpty) {
                                              logoUrlController.text = result.thumbnailUrl!;
                                            }
                                            if (result.category != null && result.category!.isNotEmpty) {
                                              groupController.text = result.category!;
                                            }
                                            final inferredLang = ChannelModel.inferLanguage(nameController.text, groupController.text, 'IN');
                                            if (inferredLang.isNotEmpty) {
                                              languageController.text = inferredLang;
                                            }
                                            final inferredQual = ChannelModel.inferQuality(nameController.text, streamUrlController.text);
                                            qualityController.text = inferredQual;

                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text("⚡ Auto-extracted: ${nameController.text}"),
                                                backgroundColor: AppColors.success,
                                              ),
                                            );
                                          } else {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text("❌ Extraction failed: ${result.message}"),
                                                backgroundColor: AppColors.danger,
                                              ),
                                            );
                                          }
                                        },
                                  child: isExtracting
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                        )
                                      : const Text(
                                          "Auto Extract",
                                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                                        ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),

                  // 1. Channel Title Field
                  Text(
                    "Channel Title",
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: nameController,
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: "Enter channel title (e.g. Prag News Live)",
                      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                      prefixIcon: Icon(Icons.tv_rounded, color: AppColors.primaryLight, size: 18),
                      filled: true,
                      fillColor: AppColors.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: AppColors.glassBorder),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 2. Playing Stream URL Field
                  Text(
                    "Playing Stream URL",
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: streamUrlController,
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: "Paste playing stream URL (.m3u8 / .mp4)",
                      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                      prefixIcon: const Icon(Icons.play_circle_fill_rounded, color: Colors.greenAccent, size: 18),
                      filled: true,
                      fillColor: AppColors.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: AppColors.glassBorder),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 3. Channel Logo URL Field
                  Text(
                    "Channel Logo URL",
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: logoUrlController,
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: "Paste thumbnail image URL",
                      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                      prefixIcon: const Icon(Icons.image_rounded, color: Colors.cyanAccent, size: 18),
                      filled: true,
                      fillColor: AppColors.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: AppColors.glassBorder),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 4. Category Field
                  Text(
                    "Category",
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: groupController,
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: "Category (e.g. News, Movies, Music, Sports)",
                      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                      prefixIcon: const Icon(Icons.category_rounded, color: Colors.purpleAccent, size: 18),
                      filled: true,
                      fillColor: AppColors.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: AppColors.glassBorder),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 5. Language Field with Chips
                  Text(
                    "Language",
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: languageController,
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: "Channel Language (e.g. Hindi, English, Bengali)",
                      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                      prefixIcon: const Icon(Icons.language_rounded, color: Colors.blueAccent, size: 18),
                      filled: true,
                      fillColor: AppColors.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: AppColors.glassBorder),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: ["Hindi", "English", "Bengali", "Tamil", "Telugu", "Marathi", "Punjabi", "Gujarati", "Urdu"].map((lang) {
                      return GestureDetector(
                        onTap: () => languageController.text = lang,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.blue.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.blueAccent.withValues(alpha: 0.4), width: 0.8),
                          ),
                          child: Text(lang, style: const TextStyle(color: Colors.blueAccent, fontSize: 10.5, fontWeight: FontWeight.w600)),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),

                  // 6. Quality Field with Chips
                  Text(
                    "Video Quality",
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: qualityController,
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: "Quality (e.g. 1080p FHD, 4K Ultra, 720p HD)",
                      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                      prefixIcon: const Icon(Icons.high_quality_rounded, color: Colors.cyanAccent, size: 18),
                      filled: true,
                      fillColor: AppColors.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: AppColors.glassBorder),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: ["1080p FHD", "4K Ultra", "720p HD", "576p SD", "Auto"].map((q) {
                      return GestureDetector(
                        onTap: () => qualityController.text = q,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.cyan.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.cyanAccent.withValues(alpha: 0.4), width: 0.8),
                          ),
                          child: Text(q, style: const TextStyle(color: Colors.cyanAccent, fontSize: 10.5, fontWeight: FontWeight.w600)),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 22),

                  // Save & Publish Button
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.orange,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () async {
                      final name = nameController.text.trim();
                      final stream = streamUrlController.text.trim();
                      final logo = logoUrlController.text.trim();
                      final group = groupController.text.trim();
                      final language = languageController.text.trim();
                      final quality = qualityController.text.trim();

                      if (name.isEmpty || stream.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text("Please fill Channel Title and Playing Stream URL")),
                        );
                        return;
                      }

                      final webPageUrl = autoExtractUrlController.text.trim();
                      final String? originalUrl = webPageUrl.isNotEmpty
                          ? webPageUrl
                          : (stream.startsWith('http') && !stream.contains('.m3u8') ? stream : null);

                      final newChannel = ChannelModel(
                        name: name,
                        logoUrl: logo.isNotEmpty ? logo : ChannelModel.resolveLogoUrl(name, ''),
                        streamUrl: stream,
                        country: 'IN',
                        groupTitle: group.isNotEmpty ? group : 'General',
                        tvgId: name.toLowerCase().replaceAll(' ', '_'),
                        language: language.isNotEmpty ? language : ChannelModel.inferLanguage(name, group, 'IN'),
                        quality: quality.isNotEmpty ? quality : ChannelModel.inferQuality(name, stream),
                        isYouTube: stream.contains('youtube.com') || stream.contains('youtu.be'),
                        originalUrl: originalUrl,
                      );

                      await IptvService.saveCustomChannel(newChannel);

                      if (context.mounted) {
                        Navigator.pop(bottomSheetContext);
                        _loadChannels(forceRefresh: true);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text("📺 Channel '$name' added & published to top!"),
                            backgroundColor: Colors.orange,
                          ),
                        );
                      }
                    },
                    child: const Text(
                      "Save & Publish Channel",
                      style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final liveCount = _filteredChannels.length;
    final isAdmin = context.watch<AuthProvider>().isAdmin;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.live_tv_rounded, color: Colors.orange, size: 16),
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                "Live TV Channels",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
              ),
            ),
          ],
        ),
        backgroundColor: AppColors.surface,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.add_link_rounded, color: Colors.orange, size: 20),
            tooltip: "Play Custom Link",
            onPressed: () => _showCustomUrlDialog(context),
          ),
          const SizedBox(width: 4),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.successGreen.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.successGreen.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle, color: AppColors.successGreen, size: 5),
                  const SizedBox(width: 4),
                  Text(
                    "$liveCount Online",
                    style: TextStyle(
                      color: AppColors.successGreen,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => _loadChannels(forceRefresh: true),
          color: Colors.orange,
          backgroundColor: AppColors.surface,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            slivers: [
              // 1. Search Bar & Horizontal Category Filter List
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 4),
                  child: Column(
                    children: [
                      // Search Bar
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Container(
                          height: 42,
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.glassBorder),
                          ),
                          child: TextField(
                            controller: _searchController,
                            onChanged: _onSearch,
                            style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                            decoration: InputDecoration(
                              hintText: "Search live channel, country, genre...",
                              hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                              prefixIcon: Icon(Icons.search_rounded, color: AppColors.textMuted, size: 18),
                              suffixIcon: _searchQuery.isNotEmpty
                                  ? IconButton(
                                      icon: Icon(Icons.close_rounded, color: AppColors.textMuted, size: 16),
                                      onPressed: () {
                                        _searchController.clear();
                                        _onSearch('');
                                      },
                                    )
                                  : null,
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(vertical: 10),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Category Filter Horizontal Chips List
                      SizedBox(
                        height: 34,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          children: _categories.map((cat) {
                            final isSelected = _selectedCategory == cat;
                            return Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(cat),
                                selected: isSelected,
                                selectedColor: Colors.orange,
                                backgroundColor: AppColors.surface,
                                labelStyle: TextStyle(
                                  color: isSelected ? Colors.white : AppColors.textSecondary,
                                  fontSize: 11,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                ),
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  side: BorderSide(
                                    color: isSelected ? Colors.orange : AppColors.glassBorder,
                                  ),
                                ),
                                onSelected: (selected) {
                                  if (selected) {
                                    setState(() => _selectedCategory = cat);
                                    _rebuildFilteredList();
                                  }
                                },
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // 2. Dedicated Sub-Header Bar: Category Title & View Mode Selector Controls
              SliverToBoxAdapter(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    border: Border(bottom: BorderSide(color: AppColors.glassBorder, width: 0.5)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Channel Count Title
                      Row(
                        children: [
                          Container(
                            width: 4,
                            height: 16,
                            decoration: BoxDecoration(
                              color: Colors.orange,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _selectedCategory == 'All' ? "All Channels" : "$_selectedCategory Channels",
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            "($liveCount)",
                            style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                          ),
                        ],
                      ),

                      // Dedicated View Mode Layout Selector Buttons (1:1 Grid & List)
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.glassBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Grid Button
                            _buildViewModeIconButton(
                              mode: ViewMode.squareGrid,
                              icon: Icons.grid_view_rounded,
                              tooltip: "Grid View",
                              label: "Grid",
                            ),
                            const SizedBox(width: 2),
                            // List View Button
                            _buildViewModeIconButton(
                              mode: ViewMode.listView,
                              icon: Icons.view_list_rounded,
                              tooltip: "List View",
                              label: "List",
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // 3. Channel Content Display View
              _isLoading
                  ? (_currentViewMode == ViewMode.squareGrid
                      ? SliverPadding(
                          padding: const EdgeInsets.only(left: 14, right: 14, top: 14, bottom: 90),
                          sliver: SliverGrid(
                            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: ResponsiveUtil.getChannelGridColumns(context),
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                              childAspectRatio: 0.90,
                            ),
                            delegate: SliverChildBuilderDelegate(
                              (context, index) => const SkeletonChannelCard(),
                              childCount: 10,
                            ),
                          ),
                        )
                      : SliverPadding(
                          padding: const EdgeInsets.only(left: 14, right: 14, top: 14, bottom: 90),
                          sliver: SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, index) => Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.cardBg,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: AppColors.glassBorder),
                                ),
                                child: Row(
                                  children: [
                                    const ShimmerBox(width: 48, height: 48, borderRadius: 14),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: const [
                                          ShimmerBox(width: 140, height: 14, borderRadius: 6),
                                          SizedBox(height: 6),
                                          ShimmerBox(width: 80, height: 10, borderRadius: 4),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              childCount: 8,
                            ),
                          ),
                        ))
                  : _filteredChannels.isEmpty
                      ? SliverFillRemaining(
                          hasScrollBody: false,
                          child: Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.search_off_rounded,
                                  color: AppColors.textMuted,
                                  size: 48,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  "No live channels found.",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
                                ),
                              ],
                            ),
                          ),
                        )
                      : _currentViewMode == ViewMode.squareGrid
                          ? SliverPadding(
                              padding: EdgeInsets.symmetric(
                                horizontal: ResponsiveUtil.horizontalPadding(context),
                                vertical: 12,
                              ),
                              sliver: SliverGrid(
                                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: ResponsiveUtil.getChannelGridColumns(context),
                                  childAspectRatio: ResponsiveUtil.getChannelCardAspectRatio(context),
                                  crossAxisSpacing: 14,
                                  mainAxisSpacing: 14,
                                ),
                                delegate: SliverChildBuilderDelegate(
                                  (context, index) {
                                    final channel = _filteredChannels[index];
                                    final logoUrl = _customChannelLogos[channel.name] ?? channel.logoUrl;
                                    return _ModernChannelGridCard(
                                      channel: channel,
                                      logoUrl: logoUrl,
                                      isAdmin: isAdmin,
                                      isPinned: _pinnedChannelNames.contains(channel.name),
                                      isHomePinned: _homePinnedChannelNames.contains(channel.name),
                                      onTap: () => _openChannel(context, channel),
                                      onTogglePin: () => _togglePinChannel(channel),
                                      onToggleHomePin: () => _toggleHomePinChannel(channel),
                                      onEdit: () => _showEditChannelDialog(context, channel),
                                      onCustomLogo: () => _showCustomThumbnailDialog(context, channel),
                                    );
                                  },
                                  childCount: _filteredChannels.length,
                                ),
                              ),
                            )
                          : SliverPadding(
                              padding: EdgeInsets.symmetric(
                                horizontal: ResponsiveUtil.horizontalPadding(context),
                                vertical: 10,
                              ),
                              sliver: SliverList(
                                delegate: SliverChildBuilderDelegate(
                                  (context, index) {
                                    final channel = _filteredChannels[index];
                                    final logoUrl = _customChannelLogos[channel.name] ?? channel.logoUrl;
                                    return _ModernChannelListCard(
                                      channel: channel,
                                      logoUrl: logoUrl,
                                      isAdmin: isAdmin,
                                      isPinned: _pinnedChannelNames.contains(channel.name),
                                      isHomePinned: _homePinnedChannelNames.contains(channel.name),
                                      onTap: () => _openChannel(context, channel),
                                      onTogglePin: () => _togglePinChannel(channel),
                                      onToggleHomePin: () => _toggleHomePinChannel(channel),
                                      onEdit: () => _showEditChannelDialog(context, channel),
                                      onCustomLogo: () => _showCustomThumbnailDialog(context, channel),
                                    );
                                  },
                                  childCount: _filteredChannels.length,
                                ),
                              ),
                            ),
            ],
          ),
        ),
      ),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              onPressed: () => _showAddChannelDialog(context),
              backgroundColor: Colors.orange,
              elevation: 6,
              icon: const Icon(Icons.add_rounded, color: Colors.white, size: 22),
              label: const Text(
                "Add Channel",
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildViewModeIconButton({
    required ViewMode mode,
    required IconData icon,
    required String tooltip,
    required String label,
  }) {
    final isSelected = _currentViewMode == mode;
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: () => setState(() => _currentViewMode = mode),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isSelected ? Colors.orange : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: isSelected ? Colors.white : AppColors.textSecondary,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  color: isSelected ? Colors.white : AppColors.textSecondary,
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// MODERN LIVE TV GRID CARD (DESKTOP HOVER & MOBILE POLISHED)
// ═══════════════════════════════════════════════════════════════════════════
class _ModernChannelGridCard extends StatefulWidget {
  final ChannelModel channel;
  final String logoUrl;
  final bool isAdmin;
  final bool isPinned;
  final bool isHomePinned;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;
  final VoidCallback onToggleHomePin;
  final VoidCallback onEdit;
  final VoidCallback onCustomLogo;

  const _ModernChannelGridCard({
    required this.channel,
    required this.logoUrl,
    required this.isAdmin,
    required this.isPinned,
    required this.isHomePinned,
    required this.onTap,
    required this.onTogglePin,
    required this.onToggleHomePin,
    required this.onEdit,
    required this.onCustomLogo,
  });

  @override
  State<_ModernChannelGridCard> createState() => _ModernChannelGridCardState();
}

class _ModernChannelGridCardState extends State<_ModernChannelGridCard>
    with SingleTickerProviderStateMixin {
  bool _isHovered = false;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.6, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasLogo = widget.logoUrl.isNotEmpty;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          transform: _isHovered
              ? Matrix4.translationValues(0.0, -4.0, 0.0)
              : Matrix4.identity(),
          decoration: BoxDecoration(
            color: const Color(0xFF131926),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: _isHovered
                  ? Colors.orangeAccent.withValues(alpha: 0.8)
                  : Colors.white.withValues(alpha: 0.1),
              width: _isHovered ? 1.6 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: _isHovered
                    ? Colors.orange.withValues(alpha: 0.28)
                    : Colors.black.withValues(alpha: 0.4),
                blurRadius: _isHovered ? 18 : 8,
                offset: _isHovered ? const Offset(0, 8) : const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(17),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // 1. Ambient Blurred Backdrop
                if (hasLogo)
                  Positioned.fill(
                    child: Opacity(
                      opacity: 0.22,
                      child: FastNetworkImage(
                        imageUrl: widget.logoUrl,
                        fit: BoxFit.cover,
                        memCacheWidth: 100,
                      ),
                    ),
                  ),

                // 2. Subtle Radial Glow in Center
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: Alignment.center,
                        radius: 0.85,
                        colors: [
                          const Color(0xFF1E293B).withValues(alpha: 0.6),
                          const Color(0xFF0F172A).withValues(alpha: 0.95),
                        ],
                      ),
                    ),
                  ),
                ),

                // 3. Center Elevated Channel Logo Container
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 20, 14, 48),
                    child: Center(
                      child: Container(
                        constraints: const BoxConstraints(maxHeight: 76, maxWidth: 110),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0A0F1D).withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.08),
                            width: 0.8,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.3),
                              blurRadius: 8,
                            ),
                          ],
                        ),
                        child: hasLogo
                            ? FastNetworkImage(
                                imageUrl: widget.logoUrl,
                                fit: BoxFit.contain,
                                memCacheWidth: 240,
                              )
                            : const Icon(
                                Icons.live_tv_rounded,
                                size: 36,
                                color: Colors.orangeAccent,
                              ),
                      ),
                    ),
                  ),
                ),

                // 4. Quick Play Button Overlay on Desktop PC Hover
                if (_isHovered)
                  Positioned.fill(
                    child: Container(
                      color: Colors.black.withValues(alpha: 0.35),
                      child: Center(
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              colors: [Colors.orange, Colors.deepOrange],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.orange.withValues(alpha: 0.6),
                                blurRadius: 12,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                      ),
                    ),
                  ),

                // 5. Top-Left: Frosted Glass Favourite Heart Toggle
                Positioned(
                  top: 8,
                  left: 8,
                  child: Consumer2<FavouriteChannelsProvider, AuthProvider>(
                    builder: (ctx, favProvider, authProvider, _) {
                      final isFav = favProvider.isFavourite(widget.channel);
                      return GestureDetector(
                        onTap: () => favProvider.toggle(
                          authProvider.userModel.uid,
                          widget.channel,
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.15),
                              width: 0.8,
                            ),
                          ),
                          child: Icon(
                            isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                            color: isFav ? Colors.redAccent : Colors.white70,
                            size: 14,
                          ),
                        ),
                      );
                    },
                  ),
                ),

                // 6. Top-Right: Pulsing LIVE Badge & Admin Action Menu
                Positioned(
                  top: 8,
                  right: 8,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Pulsing LIVE Tag
                      AnimatedBuilder(
                        animation: _pulseAnimation,
                        builder: (context, child) {
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  const Color(0xFFFF2A2A),
                                  Color.lerp(const Color(0xFFFF2A2A), const Color(0xFF990000), _pulseAnimation.value)!,
                                ],
                              ),
                              borderRadius: BorderRadius.circular(6),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.redAccent.withValues(alpha: 0.5 * _pulseAnimation.value),
                                  blurRadius: 6 * _pulseAnimation.value,
                                  spreadRadius: 0.5,
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Opacity(
                                  opacity: _pulseAnimation.value,
                                  child: const Icon(Icons.circle, color: Colors.white, size: 4),
                                ),
                                const SizedBox(width: 3),
                                const Text(
                                  "LIVE",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      if (widget.isAdmin) ...[
                        const SizedBox(width: 4),
                        PopupMenuButton<String>(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          icon: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.6),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.15),
                                width: 0.8,
                              ),
                            ),
                            child: const Icon(Icons.more_vert_rounded, color: Colors.white, size: 12),
                          ),
                          color: const Color(0xFF1E2430),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          onSelected: (val) {
                            if (val == 'pin') {
                              widget.onTogglePin();
                            } else if (val == 'home_pin') {
                              widget.onToggleHomePin();
                            } else if (val == 'edit') {
                              widget.onEdit();
                            } else if (val == 'thumbnail') {
                              widget.onCustomLogo();
                            }
                          },
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              value: 'edit',
                              child: Row(
                                children: [
                                  const Icon(Icons.edit_rounded, color: Colors.cyanAccent, size: 16),
                                  const SizedBox(width: 8),
                                  Text(
                                    "Edit Channel",
                                    style: TextStyle(color: AppColors.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'pin',
                              child: Row(
                                children: [
                                  Icon(
                                    widget.isPinned ? Icons.push_pin_outlined : Icons.push_pin_rounded,
                                    color: Colors.amber,
                                    size: 16,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    widget.isPinned ? "Unpin Channel" : "Pin Channel",
                                    style: TextStyle(color: AppColors.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'home_pin',
                              child: Row(
                                children: [
                                  Icon(
                                    widget.isHomePinned ? Icons.home_outlined : Icons.home_rounded,
                                    color: Colors.orangeAccent,
                                    size: 16,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    widget.isHomePinned ? "Unpin from Home" : "Pin to Home Screen",
                                    style: TextStyle(color: AppColors.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'thumbnail',
                              child: Row(
                                children: [
                                  const Icon(Icons.image_rounded, color: Colors.cyanAccent, size: 16),
                                  const SizedBox(width: 8),
                                  Text(
                                    "Set Custom Logo",
                                    style: TextStyle(color: AppColors.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),

                // 7. Bottom Details Overlay
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.0),
                          Colors.black.withValues(alpha: 0.85),
                          Colors.black.withValues(alpha: 0.98),
                        ],
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.channel.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: _isHovered ? Colors.orangeAccent : Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            // Language Pill
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: Colors.white24, width: 0.6),
                                ),
                                child: Text(
                                  widget.channel.language.isNotEmpty ? widget.channel.language : "Live",
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),

                            // Quality Pill
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: Colors.cyan.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: Colors.cyanAccent.withValues(alpha: 0.35), width: 0.6),
                              ),
                              child: Text(
                                widget.channel.quality.isNotEmpty ? widget.channel.quality : "1080p FHD",
                                style: const TextStyle(
                                  color: Colors.cyanAccent,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),

                            // Stream Type Pill (YT / HLS)
                            if (widget.channel.isYouTube || widget.channel.genre.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: widget.channel.isYouTube
                                      ? Colors.red.withValues(alpha: 0.25)
                                      : Colors.orange.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  widget.channel.isYouTube ? "YT" : widget.channel.genre,
                                  style: TextStyle(
                                    color: widget.channel.isYouTube ? Colors.redAccent : Colors.orangeAccent,
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// MODERN LIVE TV LIST CARD
// ═══════════════════════════════════════════════════════════════════════════
class _ModernChannelListCard extends StatefulWidget {
  final ChannelModel channel;
  final String logoUrl;
  final bool isAdmin;
  final bool isPinned;
  final bool isHomePinned;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;
  final VoidCallback onToggleHomePin;
  final VoidCallback onEdit;
  final VoidCallback onCustomLogo;

  const _ModernChannelListCard({
    required this.channel,
    required this.logoUrl,
    required this.isAdmin,
    required this.isPinned,
    required this.isHomePinned,
    required this.onTap,
    required this.onTogglePin,
    required this.onToggleHomePin,
    required this.onEdit,
    required this.onCustomLogo,
  });

  @override
  State<_ModernChannelListCard> createState() => _ModernChannelListCardState();
}

class _ModernChannelListCardState extends State<_ModernChannelListCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _isHovered ? const Color(0xFF1E2838) : const Color(0xFF131926),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _isHovered
                  ? Colors.orangeAccent.withValues(alpha: 0.6)
                  : Colors.white.withValues(alpha: 0.08),
              width: _isHovered ? 1.4 : 0.8,
            ),
            boxShadow: [
              BoxShadow(
                color: _isHovered
                    ? Colors.orange.withValues(alpha: 0.15)
                    : Colors.black.withValues(alpha: 0.2),
                blurRadius: _isHovered ? 12 : 4,
                offset: _isHovered ? const Offset(0, 4) : const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              // Logo
              Container(
                width: 52,
                height: 52,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFF0A0F1D),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                ),
                child: widget.logoUrl.isNotEmpty
                    ? FastNetworkImage(
                        imageUrl: widget.logoUrl,
                        fit: BoxFit.contain,
                        memCacheWidth: 120,
                      )
                    : const Icon(Icons.live_tv_rounded, color: Colors.orangeAccent, size: 24),
              ),
              const SizedBox(width: 14),

              // Title & Tags
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.channel.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _isHovered ? Colors.orangeAccent : Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14.5,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: widget.channel.isYouTube
                                ? Colors.red.withValues(alpha: 0.2)
                                : AppColors.successGreen.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            widget.channel.isYouTube ? "YOUTUBE" : "HLS LIVE",
                            style: TextStyle(
                              color: widget.channel.isYouTube ? Colors.redAccent : AppColors.successGreen,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.indigo.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            widget.channel.language.isNotEmpty ? widget.channel.language : "Hindi",
                            style: const TextStyle(
                              color: Colors.indigoAccent,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.cyan.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            widget.channel.quality.isNotEmpty ? widget.channel.quality : "1080p FHD",
                            style: const TextStyle(
                              color: Colors.cyanAccent,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Right Actions: Live Tag + Play Button + Admin Menu
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.red.withValues(alpha: 0.4)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.circle, color: Colors.redAccent, size: 6),
                        SizedBox(width: 4),
                        Text(
                          "LIVE",
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: _isHovered ? 0.9 : 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Icon(
                        Icons.play_arrow_rounded,
                        color: _isHovered ? Colors.white : Colors.orangeAccent,
                        size: 20,
                      ),
                    ),
                  ),
                  if (widget.isAdmin) ...[
                    const SizedBox(width: 4),
                    PopupMenuButton<String>(
                      icon: Icon(Icons.more_vert_rounded, color: AppColors.textMuted, size: 18),
                      color: const Color(0xFF1E2430),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      onSelected: (val) {
                        if (val == 'pin') {
                          widget.onTogglePin();
                        } else if (val == 'home_pin') {
                          widget.onToggleHomePin();
                        } else if (val == 'edit') {
                          widget.onEdit();
                        } else if (val == 'thumbnail') {
                          widget.onCustomLogo();
                        }
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'edit',
                          child: Row(
                            children: [
                              const Icon(Icons.edit_rounded, color: Colors.cyanAccent, size: 16),
                              const SizedBox(width: 8),
                              Text(
                                "Edit Channel",
                                style: TextStyle(color: AppColors.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'pin',
                          child: Row(
                            children: [
                              Icon(
                                widget.isPinned ? Icons.push_pin_outlined : Icons.push_pin_rounded,
                                color: Colors.amber,
                                size: 16,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                widget.isPinned ? "Unpin Channel" : "Pin Channel",
                                style: TextStyle(color: AppColors.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'home_pin',
                          child: Row(
                            children: [
                              Icon(
                                widget.isHomePinned ? Icons.home_outlined : Icons.home_rounded,
                                color: Colors.orangeAccent,
                                size: 16,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                widget.isHomePinned ? "Unpin from Home" : "Pin to Home Screen",
                                style: TextStyle(color: AppColors.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'thumbnail',
                          child: Row(
                            children: [
                              const Icon(Icons.image_rounded, color: Colors.cyanAccent, size: 16),
                              const SizedBox(width: 8),
                              Text(
                                "Set Custom Logo",
                                style: TextStyle(color: AppColors.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}