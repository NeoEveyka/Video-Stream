import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/link_model.dart';
import '../../models/plugin_model.dart';
import '../../models/watch_party_room_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/link_provider.dart';
import '../../providers/plugin_provider.dart';
import '../../providers/watch_party_provider.dart';
import '../../providers/theme_provider.dart';
import '../../services/url_extractor_service.dart';
import '../../utils/constants.dart';
import '../../widgets/fast_network_image.dart';
import '../player/video_player_screen.dart';
import '../add_link/add_link_screen.dart';
import '../my_links/my_links_screen.dart';
import '../profile/sub_screens/extracted_links_screen.dart';
import '../../widgets/cnevoz_brand_header.dart';
import '../plugins/plugins_screen.dart';
import '../plugins/hotpic/hotpic_explorer_screen.dart';
import '../plugins/vegamovies/vegamovies_explorer_screen.dart';
import '../plugins/gaiaflix/gaiaflix_explorer_screen.dart';
import '../plugins/framextv/framextv_explorer_screen.dart';
import '../plugins/kamababa/kamababa_explorer_screen.dart';
import '../study/study_home_screen.dart';
import '../watch_party/watch_party_lobby_screen.dart';
import '../watch_party/create_watch_party_screen.dart';
import '../watch_party/watch_party_room_screen.dart';
import '../watch_party/widgets/watch_party_password_dialog.dart';

class LibraryScreen extends StatefulWidget {
  final void Function(int tabIndex)? onSelectTab;
  const LibraryScreen({super.key, this.onSelectTab});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  // Active view category: 'hub', 'recent', 'bookmarks', 'plugins', 'party'
  String _activeCategory = 'hub';
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _quickUrlController = TextEditingController();
  bool _isQuickSaving = false;
  bool _isJoiningParty = false;

  @override
  void dispose() {
    _searchController.dispose();
    _quickUrlController.dispose();
    super.dispose();
  }

  // ── Quick Add / Save Link ──────────────────────────────────────────────────
  Future<void> _handleQuickPlay() async {
    final rawUrl = _quickUrlController.text.trim();
    if (rawUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please enter or paste a valid video URL"),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final user = context.read<AuthProvider>().userModel;
    final tempLink = LinkModel(
      id: 'quick_${DateTime.now().millisecondsSinceEpoch}',
      userId: user.uid,
      userName: user.displayName,
      userAvatar: user.photoUrl,
      title: "Stream Playback",
      originalUrl: rawUrl,
      isPublic: false,
      createdAt: DateTime.now(),
    );

    Navigator.push(
      context,
      VideoPlayerScreen.route(link: tempLink, isTempPlayback: true),
    );
  }

  Future<void> _handleQuickSave() async {
    final rawUrl = _quickUrlController.text.trim();
    if (rawUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please enter or paste a valid video URL"),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final linkProv = context.read<LinkProvider>();
    final authProv = context.read<AuthProvider>();

    if (linkProv.isUrlAlreadySaved(rawUrl)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Link is already saved in your library!"),
          backgroundColor: AppColors.warningYellow,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isQuickSaving = true);
    FocusScope.of(context).unfocus();

    try {
      final extractRes = await UrlExtractorService.extractMediaUrl(rawUrl);
      final finalTitle =
          (extractRes.title != null && extractRes.title!.isNotEmpty)
          ? extractRes.title!
          : "Saved Video Link";
      final thumb = extractRes.thumbnailUrl ?? "";
      final directStream =
          (extractRes.extractedMp4Url != null &&
              UrlExtractorService.shouldSaveExtractedUrl(
                extractRes.extractedMp4Url!,
              ))
          ? extractRes.extractedMp4Url
          : null;

      final newLink = LinkModel(
        id: 'lib_${DateTime.now().millisecondsSinceEpoch}',
        userId: authProv.userModel.uid,
        userName: authProv.userModel.displayName,
        userAvatar: authProv.userModel.photoUrl,
        title: finalTitle,
        description: "Saved via Media Library Quick Import",
        originalUrl: rawUrl,
        extractedMp4Url: directStream,
        thumbnailUrl: thumb,
        category: "General",
        isPublic: false,
        createdAt: DateTime.now(),
      );

      final success = await linkProv.addLink(newLink);
      if (mounted) {
        setState(() => _isQuickSaving = false);
        if (success) {
          _quickUrlController.clear();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("Saved '$finalTitle' to your Library!"),
              backgroundColor: AppColors.success,
              behavior: SnackBarBehavior.floating,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Failed to save link. Please try again."),
              backgroundColor: AppColors.danger,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isQuickSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error saving link: $e"),
            backgroundColor: AppColors.danger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data != null && data.text != null && data.text!.trim().isNotEmpty) {
      _quickUrlController.text = data.text!.trim();
      HapticFeedback.lightImpact();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("URL pasted from clipboard!"),
          duration: Duration(seconds: 1),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  // ── Watch Party Quick Join with Code ─────────────────────────────────────────
  void _showJoinPartyDialog() {
    final codeCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: AppColors.glassBorder),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.group_work_rounded,
                color: AppColors.primary,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              "Join Watch Party",
              style: GoogleFonts.outfit(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Enter the 6-digit room code shared by your friend:",
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: codeCtrl,
              maxLength: 6,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 24,
                fontWeight: FontWeight.bold,
                letterSpacing: 6,
              ),
              decoration: InputDecoration(
                hintText: "000000",
                hintStyle: TextStyle(
                  color: AppColors.textMuted,
                  letterSpacing: 6,
                ),
                filled: true,
                fillColor: AppColors.surfaceLight,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: AppColors.glassBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: AppColors.glassBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: AppColors.primary, width: 1.5),
                ),
                counterText: "",
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text("Cancel", style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton(
            onPressed: () async {
              final code = codeCtrl.text.trim();
              if (code.length != 6) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text("Please enter a valid 6-digit code"),
                    backgroundColor: AppColors.warningYellow,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
                return;
              }
              Navigator.pop(ctx);
              _joinRoomWithCode(code);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            ),
            child: const Text("Join Room"),
          ),
        ],
      ),
    );
  }

  Future<void> _joinRoomWithCode(String code, [String? password]) async {
    final auth = context.read<AuthProvider>();
    final partyProv = context.read<WatchPartyProvider>();

    setState(() => _isJoiningParty = true);

    final success = await partyProv.joinRoom(
      guestUser: auth.userModel,
      roomCode: code,
      providedPassword: password,
    );

    if (!mounted) return;
    setState(() => _isJoiningParty = false);

    if (success) {
      Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const WatchPartyRoomScreen()));
    } else {
      final err = partyProv.joinErrorMessage ?? '';
      if (err == 'PASSWORD_REQUIRED' || err == 'INCORRECT_PASSWORD') {
        final pass = await showWatchPartyPasswordDialog(
          context,
          partyTitle: 'Party #$code',
        );
        if (pass != null && pass.isNotEmpty && mounted) {
          _joinRoomWithCode(code, pass);
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(err.isNotEmpty ? err : "Room not found or expired."),
            backgroundColor: AppColors.danger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  // ── Launching Plugins ───────────────────────────────────────────────────────
  void _launchPlugin(PluginModel plugin) {
    HapticFeedback.selectionClick();
    final prov = context.read<PluginProvider>();
    if (!plugin.isEnabled) {
      prov.togglePlugin(plugin.id, true);
    }

    if (plugin.isHotPic) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const HotPicExplorerScreen()),
      );
    } else if (plugin.isVegaMovies) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const VegaMoviesExplorerScreen()),
      );
    } else if (plugin.isGaiaFlix) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const GaiaFlixExplorerScreen()),
      );
    } else if (plugin.isFrameXTV) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const FrameXTVExplorerScreen()),
      );
    } else if (plugin.isKamaBaba) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const KamaBabaExplorerScreen()),
      );
    } else if (plugin.isPWStudy) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const StudyHomeScreen()),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const PluginsScreen()),
      );
    }
  }

  // ── Build Screen ────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    super.build(context);
    context.watch<ThemeProvider>();
    final linkProv = context.watch<LinkProvider>();
    final pluginProv = context.watch<PluginProvider>();
    final partyProv = context.watch<WatchPartyProvider>();
    final authUser = context.watch<AuthProvider>().userModel;

    final userUploaded = linkProv.uploadedLinks;
    final bookmarkedVideos = linkProv.savedLinks;
    final installedPlugins = pluginProv.installedPlugins;
    final activePluginsCount = pluginProv.activeCount;
    final currentPartyRoom = partyProv.currentRoom;

    final query = _searchController.text.trim().toLowerCase();
    final filteredRecent = query.isEmpty
        ? userUploaded
        : userUploaded
              .where(
                (l) =>
                    l.title.toLowerCase().contains(query) ||
                    l.category.toLowerCase().contains(query) ||
                    l.originalUrl.toLowerCase().contains(query),
              )
              .toList();

    final filteredBookmarks = query.isEmpty
        ? bookmarkedVideos
        : bookmarkedVideos
              .where(
                (l) =>
                    l.title.toLowerCase().contains(query) ||
                    l.category.toLowerCase().contains(query) ||
                    l.originalUrl.toLowerCase().contains(query),
              )
              .toList();

    final filteredPlugins = query.isEmpty
        ? installedPlugins
        : installedPlugins
              .where(
                (p) =>
                    p.name.toLowerCase().contains(query) ||
                    p.description.toLowerCase().contains(query) ||
                    p.type.displayName.toLowerCase().contains(query),
              )
              .toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.primary,
          backgroundColor: AppColors.cardBg,
          onRefresh: () async {
            HapticFeedback.lightImpact();
            linkProv.listenToStreams(authUser.uid);
            await pluginProv.refresh();
            await partyProv.refreshParties();
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              // 1. App Bar Header
              SliverToBoxAdapter(
                child: _buildHeader(
                  savedCount: bookmarkedVideos.length,
                  recentCount: userUploaded.length,
                  pluginsCount: activePluginsCount,
                  hasPartyRoom: currentPartyRoom != null,
                ),
              ),

              // 2. Category / Filter Selector Bar
              SliverToBoxAdapter(
                child: _buildCategorySelectorBar(
                  recentCount: userUploaded.length,
                  bookmarkCount: bookmarkedVideos.length,
                  pluginCount: activePluginsCount,
                ),
              ),

              // 3. Search Bar
              SliverToBoxAdapter(child: _buildSearchBar()),

              // 4. Main Dynamic Content based on _activeCategory
              if (_activeCategory == 'hub') ...[
                // HUB VIEW: Systematic All-in-One Dashboard
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // A. Add Video Link Card
                        _buildAddLinkCard(),
                        const SizedBox(height: 18),

                        // B. Watch Party Card
                        _buildPartyModeCard(currentPartyRoom),
                        const SizedBox(height: 18),

                        // C. Plugins Section
                        _buildPluginsSection(
                          pluginProv,
                          installedPlugins.take(4).toList(),
                          showViewAll: true,
                        ),
                        const SizedBox(height: 20),

                        // D. Recent Added Videos Section
                        _buildRecentVideosSection(
                          filteredRecent.take(6).toList(),
                          showViewAll: true,
                        ),
                        const SizedBox(height: 20),

                        // E. Bookmarked Videos Section
                        _buildBookmarksSection(
                          filteredBookmarks.take(6).toList(),
                          showViewAll: true,
                        ),
                        const SizedBox(height: 36),
                      ],
                    ),
                  ),
                ),
              ] else if (_activeCategory == 'recent') ...[
                // RECENT ADDED VIDEOS FOCUSED VIEW
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildAddLinkCard(),
                        const SizedBox(height: 18),
                        _buildRecentVideosSection(
                          filteredRecent,
                          showViewAll: false,
                        ),
                        const SizedBox(height: 36),
                      ],
                    ),
                  ),
                ),
              ] else if (_activeCategory == 'bookmarks') ...[
                // BOOKMARKS FOCUSED VIEW
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildBookmarksSection(
                          filteredBookmarks,
                          showViewAll: false,
                        ),
                        const SizedBox(height: 36),
                      ],
                    ),
                  ),
                ),
              ] else if (_activeCategory == 'plugins') ...[
                // PLUGINS MANAGEMENT FOCUSED VIEW
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildPluginsSection(
                          pluginProv,
                          filteredPlugins,
                          showViewAll: false,
                        ),
                        const SizedBox(height: 36),
                      ],
                    ),
                  ),
                ),
              ] else if (_activeCategory == 'party') ...[
                // PARTY MODE FOCUSED VIEW
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildPartyModeCard(
                          currentPartyRoom,
                          expandedView: true,
                        ),
                        const SizedBox(height: 18),
                        _buildPartyQuickRoomsView(partyProv),
                        const SizedBox(height: 36),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ── Header Bar ──────────────────────────────────────────────────────────────
  Widget _buildHeader({
    required int savedCount,
    required int recentCount,
    required int pluginsCount,
    required bool hasPartyRoom,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CnevozLogoIcon(
                size: 42,
                useBadge: true,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          "Library",
                          style: GoogleFonts.outfit(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: AppColors.primary.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Text(
                            "HUB",
                            style: TextStyle(
                              color: AppColors.primary,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      "Saved videos, plugins & watch party",
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () {
                  HapticFeedback.lightImpact();
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AddLinkScreen()),
                  );
                },
                tooltip: "Add New Video Link",
                icon: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Icon(
                    Icons.add_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Structured 2:2 Grid Metric Cards with Direct Page Navigation
          Row(
            children: [
              Expanded(
                child: _buildMetricTile(
                  icon: Icons.bookmark_rounded,
                  label: "Saved Videos",
                  subtitle: "Pinned & bookmarked",
                  value: "$savedCount",
                  badgeText: savedCount > 0 ? "Saved" : null,
                  badgeColor: AppColors.primary,
                  accentColor: AppColors.primary,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ExtractedLinksScreen(mode: 'Saved'),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildMetricTile(
                  icon: Icons.video_collection_rounded,
                  label: "Recent Videos",
                  subtitle: "Extracted collection",
                  value: "$recentCount",
                  badgeText: recentCount > 0 ? "Videos" : null,
                  badgeColor: const Color(0xFF2AABEE),
                  accentColor: const Color(0xFF2AABEE),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ExtractedLinksScreen(mode: 'All'),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildMetricTile(
                  icon: Icons.extension_rounded,
                  label: "Plugins",
                  subtitle: "Sources & scrapers",
                  value: "$pluginsCount",
                  badgeText: "$pluginsCount Active",
                  badgeColor: const Color(0xFF8B5CF6),
                  accentColor: const Color(0xFF8B5CF6),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const PluginsScreen(),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildMetricTile(
                  icon: Icons.group_work_rounded,
                  label: "Watch Party",
                  subtitle: hasPartyRoom ? "Room in progress" : "Sync play lobby",
                  value: hasPartyRoom ? "Live" : "Ready",
                  isStatus: true,
                  isLive: hasPartyRoom,
                  badgeText: hasPartyRoom ? "LIVE" : "LOBBY",
                  badgeColor: hasPartyRoom ? AppColors.onlineGreen : const Color(0xFFF59E0B),
                  accentColor: hasPartyRoom ? AppColors.onlineGreen : const Color(0xFFF59E0B),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const WatchPartyLobbyScreen(),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricTile({
    required IconData icon,
    required String label,
    required String subtitle,
    required String value,
    required VoidCallback onTap,
    required Color accentColor,
    String? badgeText,
    Color? badgeColor,
    bool isStatus = false,
    bool isLive = false,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.glassBorder,
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: accentColor.withValues(alpha: 0.25),
                        width: 1,
                      ),
                    ),
                    child: Center(
                      child: Icon(icon, color: accentColor, size: 19),
                    ),
                  ),
                  if (badgeText != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: (badgeColor ?? accentColor).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: (badgeColor ?? accentColor).withValues(alpha: 0.25),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isLive) ...[
                            Container(
                              width: 6,
                              height: 6,
                              margin: const EdgeInsets.only(right: 4),
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.onlineGreen,
                              ),
                            ),
                          ],
                          Text(
                            badgeText,
                            style: TextStyle(
                              color: badgeColor ?? accentColor,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    value,
                    style: GoogleFonts.outfit(
                      color: isStatus && isLive
                          ? AppColors.onlineGreen
                          : AppColors.textPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 11,
                    color: AppColors.textMuted.withValues(alpha: 0.6),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 1),
              Text(
                subtitle,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w400,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Category Selector Bar ───────────────────────────────────────────────────
  Widget _buildCategorySelectorBar({
    required int recentCount,
    required int bookmarkCount,
    required int pluginCount,
  }) {
    final categories = [
      {
        'id': 'hub',
        'label': 'Overview',
        'icon': Icons.dashboard_rounded,
        'count': null,
      },
      {
        'id': 'recent',
        'label': 'Recent',
        'icon': Icons.video_collection_rounded,
        'count': recentCount,
      },
      {
        'id': 'bookmarks',
        'label': 'Bookmarks',
        'icon': Icons.bookmark_rounded,
        'count': bookmarkCount,
      },
      {
        'id': 'plugins',
        'label': 'Plugins',
        'icon': Icons.extension_rounded,
        'count': pluginCount,
      },
      {
        'id': 'party',
        'label': 'Watch Party',
        'icon': Icons.celebration_rounded,
        'count': null,
      },
    ];

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: categories.map((cat) {
            final isSelected = _activeCategory == cat['id'];
            final count = cat['count'] as int?;

            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                showCheckmark: false,
                avatar: Icon(
                  cat['icon'] as IconData,
                  size: 15,
                  color: isSelected ? Colors.white : AppColors.textSecondary,
                ),
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      cat['label'] as String,
                      style: TextStyle(
                        color: isSelected
                            ? Colors.white
                            : AppColors.textPrimary,
                        fontSize: 12.5,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.w500,
                      ),
                    ),
                    if (count != null) ...[
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? Colors.white.withValues(alpha: 0.25)
                              : AppColors.surfaceLight,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          "$count",
                          style: TextStyle(
                            color: isSelected
                                ? Colors.white
                                : AppColors.textSecondary,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                selected: isSelected,
                selectedColor: AppColors.primary,
                backgroundColor: AppColors.cardBg,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: isSelected
                        ? AppColors.primary
                        : AppColors.glassBorder,
                  ),
                ),
                onSelected: (val) {
                  if (val) {
                    HapticFeedback.selectionClick();
                    setState(() => _activeCategory = cat['id'] as String);
                  }
                },
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  // ── Search Bar ──────────────────────────────────────────────────────────────
  Widget _buildSearchBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: TextField(
        controller: _searchController,
        onChanged: (_) => setState(() {}),
        style: TextStyle(color: AppColors.textPrimary, fontSize: 13.5),
        decoration: InputDecoration(
          hintText: "Search in library (videos, bookmarks, plugins)...",
          hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 13),
          prefixIcon: Icon(
            Icons.search_rounded,
            color: AppColors.primary,
            size: 20,
          ),
          suffixIcon: _searchController.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear_rounded, size: 18),
                  color: AppColors.textMuted,
                  onPressed: () {
                    _searchController.clear();
                    setState(() {});
                  },
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
        ),
      ),
    );
  }

  // ── SECTION 1: Add Link Card ───────────────────────────────────────────────
  Widget _buildAddLinkCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.add_link_rounded,
                  color: AppColors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Quick Add Video Link",
                      style: GoogleFonts.outfit(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      "Stream or save MP4, HLS, YouTube or Web URLs",
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  HapticFeedback.lightImpact();
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AddLinkScreen()),
                  );
                },
                icon: const Icon(Icons.tune_rounded, size: 14),
                label: const Text(
                  "Full Form",
                  style: TextStyle(fontSize: 11.5),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: BorderSide(
                    color: AppColors.primary.withValues(alpha: 0.5),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // URL Input Field with Paste Button
          Container(
            decoration: BoxDecoration(
              color: AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _quickUrlController,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                    ),
                    decoration: InputDecoration(
                      hintText: "https://example.com/stream.m3u8 or mp4...",
                      hintStyle: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: "Paste from Clipboard",
                  icon: Icon(
                    Icons.content_paste_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
                  onPressed: _pasteFromClipboard,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Action Buttons: Instant Play and Save to Library
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _handleQuickPlay,
                  icon: Icon(
                    Icons.play_arrow_rounded,
                    color: AppColors.primary,
                    size: 18,
                  ),
                  label: Text(
                    "Instant Play",
                    style: TextStyle(color: AppColors.primary),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: AppColors.glassBorder),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _isQuickSaving ? null : _handleQuickSave,
                  icon: _isQuickSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.bookmark_add_rounded, size: 18),
                  label: Text(_isQuickSaving ? "Saving..." : "Save to Library"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── SECTION 2: Watch Party Card ────────────────────────────────────────────
  Widget _buildPartyModeCard(
    WatchPartyRoomModel? currentRoom, {
    bool expandedView = false,
  }) {
    final hasActiveRoom = currentRoom != null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.group_work_rounded,
                  color: AppColors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          "Watch Party Mode",
                          style: GoogleFonts.outfit(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: hasActiveRoom
                                ? AppColors.onlineGreen.withValues(alpha: 0.15)
                                : AppColors.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            hasActiveRoom ? "LIVE ROOM" : "READY",
                            style: TextStyle(
                              color: hasActiveRoom
                                  ? AppColors.onlineGreen
                                  : AppColors.primary,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      hasActiveRoom
                          ? "In party: ${currentRoom.videoTitle} (${currentRoom.participantCount} users)"
                          : "Synchronized playback & voice chat with friends",
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (!hasActiveRoom)
                TextButton(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const WatchPartyLobbyScreen(),
                      ),
                    );
                  },
                  child: Text(
                    "Lobby",
                    style: TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),

          if (hasActiveRoom) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surfaceLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.radio_button_checked_rounded,
                    color: AppColors.onlineGreen,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "Room Code: #${currentRoom.roomCode} • Host: ${currentRoom.hostName}",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const WatchPartyRoomScreen(),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      elevation: 0,
                    ),
                    child: const Text(
                      "Rejoin Room",
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const CreateWatchPartyScreen(),
                        ),
                      );
                    },
                    icon: const Icon(
                      Icons.add_circle_outline_rounded,
                      size: 18,
                    ),
                    label: const Text("Create Room"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isJoiningParty ? null : _showJoinPartyDialog,
                    icon: _isJoiningParty
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.primary,
                            ),
                          )
                        : Icon(
                            Icons.dialpad_rounded,
                            color: AppColors.primary,
                            size: 18,
                          ),
                    label: Text(
                      _isJoiningParty ? "Joining..." : "Join with Code",
                      style: TextStyle(color: AppColors.textPrimary),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: AppColors.glassBorder),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPartyQuickRoomsView(WatchPartyProvider partyProv) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Public Watch Party Rooms",
                style: GoogleFonts.outfit(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded, size: 18),
                color: AppColors.textMuted,
                onPressed: () => partyProv.refreshParties(),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            "Explore public rooms hosted by the community to watch together in sync.",
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const WatchPartyLobbyScreen(),
                ),
              );
            },
            icon: const Icon(Icons.explore_rounded, size: 18),
            label: const Text("Open Watch Party Lobby"),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(42),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 0,
            ),
          ),
        ],
      ),
    );
  }

  // ── SECTION 3: Plugins Section ─────────────────────────────────────────────
  Widget _buildPluginsSection(
    PluginProvider pluginProv,
    List<PluginModel> plugins, {
    required bool showViewAll,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.extension_rounded,
                      color: AppColors.primary,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Installed Plugins",
                        style: GoogleFonts.outfit(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        "${pluginProv.activeCount} of ${pluginProv.installedPlugins.length} Enabled",
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (showViewAll)
                TextButton.icon(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const PluginsScreen()),
                    );
                  },
                  icon: const Icon(Icons.storefront_rounded, size: 14),
                  label: const Text(
                    "Plugin Store",
                    style: TextStyle(fontSize: 12),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),

          if (plugins.isEmpty) ...[
            Container(
              padding: const EdgeInsets.all(16),
              alignment: Alignment.center,
              child: Text(
                "No plugins found.",
                style: TextStyle(color: AppColors.textMuted, fontSize: 13),
              ),
            ),
          ] else ...[
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: plugins.length,
              separatorBuilder: (_, _) =>
                  Divider(height: 16, color: AppColors.glassBorder),
              itemBuilder: (ctx, idx) {
                final plugin = plugins[idx];
                final isEnabled = plugin.isEnabled;

                return Row(
                  children: [
                    // Plugin Icon Container
                    _buildPluginAvatar(plugin),
                    const SizedBox(width: 12),

                    // Plugin Name & Type
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  plugin.cleanDisplayName.isNotEmpty
                                      ? plugin.cleanDisplayName
                                      : plugin.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: isEnabled
                                        ? AppColors.textPrimary
                                        : AppColors.textMuted,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: isEnabled
                                      ? AppColors.onlineGreen.withValues(
                                          alpha: 0.12,
                                        )
                                      : AppColors.textMuted.withValues(
                                          alpha: 0.12,
                                        ),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  isEnabled ? "ON" : "OFF",
                                  style: TextStyle(
                                    color: isEnabled
                                        ? AppColors.onlineGreen
                                        : AppColors.textMuted,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            "${plugin.type.displayName} • v${plugin.version}",
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Launch Button if active
                    if (isEnabled) ...[
                      IconButton(
                        tooltip: "Launch Plugin",
                        icon: const Icon(Icons.arrow_outward_rounded, size: 18),
                        color: AppColors.primary,
                        onPressed: () => _launchPlugin(plugin),
                      ),
                    ],

                    // Direct Toggle Switch
                    Switch(
                      value: isEnabled,
                      activeThumbColor: AppColors.primary,
                      activeTrackColor: AppColors.primary.withValues(
                        alpha: 0.35,
                      ),
                      inactiveThumbColor: Colors.grey.shade400,
                      inactiveTrackColor: Colors.grey.shade300,
                      onChanged: (val) {
                        HapticFeedback.mediumImpact();
                        pluginProv.togglePlugin(plugin.id, val);
                        ScaffoldMessenger.of(context).hideCurrentSnackBar();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              val
                                  ? "⚡ '${plugin.name}' turned ON!"
                                  : "🔌 '${plugin.name}' turned OFF.",
                            ),
                            duration: const Duration(seconds: 2),
                            behavior: SnackBarBehavior.floating,
                            backgroundColor: val
                                ? AppColors.success
                                : Colors.grey.shade900,
                          ),
                        );
                      },
                    ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPluginAvatar(PluginModel plugin) {
    IconData icon = Icons.extension_rounded;

    if (plugin.isHotPic) {
      icon = Icons.local_fire_department_rounded;
    } else if (plugin.isVegaMovies) {
      icon = Icons.movie_filter_rounded;
    } else if (plugin.isGaiaFlix) {
      icon = Icons.live_tv_rounded;
    } else if (plugin.isFrameXTV) {
      icon = Icons.movie_filter_rounded;
    } else if (plugin.isPWStudy) {
      icon = Icons.school_rounded;
    } else if (plugin.isIptv) {
      icon = Icons.tv_rounded;
    }

    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.20)),
      ),
      child: Center(child: Icon(icon, color: AppColors.primary, size: 20)),
    );
  }

  // ── SECTION 4: Recent Added Videos ─────────────────────────────────────────
  Widget _buildRecentVideosSection(
    List<LinkModel> links, {
    required bool showViewAll,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.video_collection_rounded,
                    color: AppColors.primary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Recently Added Videos",
                      style: GoogleFonts.outfit(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      "${links.length} Videos in your personal collection",
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (showViewAll && links.length > 3)
              TextButton(
                onPressed: () => setState(() => _activeCategory = 'recent'),
                child: Text(
                  "View All",
                  style: TextStyle(color: AppColors.primary, fontSize: 12),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),

        if (links.isEmpty) ...[
          _buildEmptyStateCard(
            icon: Icons.video_library_outlined,
            title: "No videos added yet",
            subtitle:
                "Use the 'Quick Add Video Link' box above to import your first video stream.",
            buttonText: "Add Link Now",
            onAction: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AddLinkScreen()),
            ),
          ),
        ] else ...[
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: links.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (ctx, idx) =>
                _buildVideoItemTile(links[idx], isRecent: true),
          ),
        ],
      ],
    );
  }

  // ── SECTION 5: Bookmarked Videos ───────────────────────────────────────────
  Widget _buildBookmarksSection(
    List<LinkModel> bookmarks, {
    required bool showViewAll,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.bookmark_rounded,
                    color: AppColors.primary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Bookmarked Videos",
                      style: GoogleFonts.outfit(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      "${bookmarks.length} Saved items",
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            TextButton.icon(
              onPressed: () {
                HapticFeedback.lightImpact();
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const MyLinksScreen(initialTab: 0),
                  ),
                );
              },
              icon: const Icon(Icons.open_in_new_rounded, size: 14),
              label: const Text("Manage Full", style: TextStyle(fontSize: 12)),
              style: TextButton.styleFrom(foregroundColor: AppColors.primary),
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (bookmarks.isEmpty) ...[
          _buildEmptyStateCard(
            icon: Icons.bookmark_border_rounded,
            title: "No bookmarked videos",
            subtitle:
                "Explore feeds and tap the bookmark ribbon to save your favorite videos here.",
            buttonText: "Browse Public Feed",
            onAction: () {
              if (widget.onSelectTab != null) {
                widget.onSelectTab!(0); // Switch to Home
              }
            },
          ),
        ] else ...[
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: bookmarks.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (ctx, idx) =>
                _buildVideoItemTile(bookmarks[idx], isRecent: false),
          ),
        ],
      ],
    );
  }

  // ── Video Item Tile (Fixed Systematic Structured Design) ─────────────────────
  Widget _buildVideoItemTile(LinkModel link, {required bool isRecent}) {
    final authUserId = context.read<AuthProvider>().userModel.uid;
    final isBookmarked = link.isSavedBy(authUserId);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          Navigator.push(context, VideoPlayerScreen.route(link: link));
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 84, // Fixed systematic uniform height
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppColors.glassBorder,
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // 1. Fixed Aspect Ratio Thumbnail
              SizedBox(
                width: 104,
                height: 68,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        color: AppColors.surfaceLight,
                        child: link.thumbnailUrl.isNotEmpty
                            ? FastNetworkImage(
                                imageUrl: link.thumbnailUrl,
                                fit: BoxFit.cover,
                              )
                            : Center(
                                child: Icon(
                                  Icons.movie_creation_outlined,
                                  color: AppColors.textMuted.withValues(alpha: 0.6),
                                  size: 26,
                                ),
                              ),
                      ),
                    ),
                    // Centered Micro Play Icon
                    Center(
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.58),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.35),
                            width: 1,
                          ),
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                    // Duration Pill
                    if (link.duration != null && link.duration!.trim().isNotEmpty)
                      Positioned(
                        bottom: 4,
                        right: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4.5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            link.duration!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),

              // 2. Center Info Column (Title + Structured Meta)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      link.title.trim().isNotEmpty ? link.title : "Untitled Stream",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.outfit(
                        color: AppColors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.1,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        // Category Tag with constrained width & ellipsis
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(
                                color: AppColors.primary.withValues(alpha: 0.18),
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              link.category.trim().isNotEmpty
                                  ? link.category
                                  : "General",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.primary,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        // Privacy indicator badge
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceLight,
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: AppColors.glassBorder,
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                link.isPublic
                                    ? Icons.public_rounded
                                    : Icons.lock_outline_rounded,
                                size: 10,
                                color: link.isPublic
                                    ? AppColors.onlineGreen
                                    : AppColors.textMuted,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                link.isPublic ? "Public" : "Private",
                                style: TextStyle(
                                  color: link.isPublic
                                      ? AppColors.onlineGreen
                                      : AppColors.textMuted,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // 3. Bookmark Action Button (Non-overlapping)
              Container(
                margin: const EdgeInsets.only(left: 4),
                child: IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  icon: Icon(
                    isBookmarked
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    color: isBookmarked ? AppColors.primary : AppColors.textMuted,
                    size: 21,
                  ),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    context.read<LinkProvider>().toggleBookmarkLink(
                      authUserId,
                      link,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Helper: Empty State Card ────────────────────────────────────────────────
  Widget _buildEmptyStateCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required String buttonText,
    required VoidCallback onAction,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 28, color: AppColors.primary),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: GoogleFonts.outfit(
              color: AppColors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: onAction,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              elevation: 0,
            ),
            child: Text(buttonText, style: const TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }
}
