import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../models/link_model.dart';
import '../../models/plugin_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/link_provider.dart';
import '../../providers/plugin_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/watch_party_provider.dart';
import '../../providers/liked_videos_provider.dart';
import '../../services/url_extractor_service.dart';
import '../../utils/constants.dart';
import '../player/video_player_screen.dart';
import '../plugins/framextv/framextv_explorer_screen.dart';
import '../plugins/gaiaflix/gaiaflix_explorer_screen.dart';
import '../plugins/hotpic/hotpic_explorer_screen.dart';
import '../plugins/kamababa/kamababa_explorer_screen.dart';
import '../plugins/plugins_screen.dart';
import '../plugins/vegamovies/vegamovies_explorer_screen.dart';
import '../study/study_home_screen.dart';
import '../watch_party/watch_party_room_screen.dart';
import '../watch_party/widgets/watch_party_password_dialog.dart';
import 'widgets/library_bookmarks_section.dart';
import 'widgets/library_category_chips.dart';
import 'widgets/library_header.dart';
import 'widgets/library_liked_section.dart';
import 'widgets/library_metric_card.dart';
import 'widgets/library_plugins_section.dart';
import 'widgets/library_quick_add_card.dart';
import 'widgets/library_recent_section.dart';
import 'widgets/library_search_bar.dart';
import 'widgets/library_watch_party_card.dart';

/// Systematic, modular, and highly structured Library Screen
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
      final directStream = (extractRes.extractedMp4Url != null &&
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
    final likedProv = context.watch<LikedVideosProvider>();
    final likedVideos = likedProv.likedVideos;
    final installedPlugins = pluginProv.installedPlugins
        .where((p) => !p.isDailyMotion && !p.isArchiveOrg)
        .toList();
    final activePluginsCount = installedPlugins.where((p) => p.isEnabled).length;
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

    final filteredLiked = query.isEmpty
        ? likedVideos
        : likedVideos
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
            await likedProv.load(authUser.uid);
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              // 1. Top Brand Header
              const SliverToBoxAdapter(
                child: LibraryHeader(),
              ),

              // 2. Structured Dashboard Metric Counter Grid
              SliverToBoxAdapter(
                child: LibraryMetricsGrid(
                  savedCount: bookmarkedVideos.length,
                  recentCount: userUploaded.length,
                  likedCount: likedVideos.length,
                  pluginsCount: activePluginsCount,
                  hasPartyRoom: currentPartyRoom != null,
                ),
              ),

              // 3. Category / Filter Selector Bar
              SliverToBoxAdapter(
                child: LibraryCategoryChips(
                  activeCategory: _activeCategory,
                  recentCount: userUploaded.length,
                  bookmarkCount: bookmarkedVideos.length,
                  likedCount: likedVideos.length,
                  pluginCount: activePluginsCount,
                  onCategorySelected: (cat) =>
                      setState(() => _activeCategory = cat),
                ),
              ),

              // 4. Modern Search Bar
              SliverToBoxAdapter(
                child: LibrarySearchBar(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  onClear: () {
                    _searchController.clear();
                    setState(() {});
                  },
                ),
              ),

              // 5. Dynamic Content Section based on _activeCategory
              if (_activeCategory == 'hub') ...[
                // HUB VIEW: Systematic All-in-One Dashboard
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // A. Quick Add / Play Card
                        LibraryQuickAddCard(
                          controller: _quickUrlController,
                          isSaving: _isQuickSaving,
                          onInstantPlay: _handleQuickPlay,
                          onSaveToLibrary: _handleQuickSave,
                          onPaste: _pasteFromClipboard,
                        ),
                        const SizedBox(height: 14),

                        // B. Watch Party Status Card (if live room)
                        if (currentPartyRoom != null) ...[
                          LibraryWatchPartyCard(
                            currentRoom: currentPartyRoom,
                            isJoining: _isJoiningParty,
                            onJoinWithCode: _showJoinPartyDialog,
                          ),
                          const SizedBox(height: 14),
                        ],

                        // C. Plugins Section
                        LibraryPluginsSection(
                          pluginProv: pluginProv,
                          plugins: installedPlugins.take(4).toList(),
                          showViewAll: true,
                          onLaunchPlugin: _launchPlugin,
                        ),
                        const SizedBox(height: 14),

                        // D. Liked Videos Section
                        LibraryLikedSection(
                          likedVideos: filteredLiked.take(6).toList(),
                          showViewAll: true,
                          onViewAll: () =>
                              setState(() => _activeCategory = 'liked'),
                        ),
                        const SizedBox(height: 14),

                        // E. Recent Added Videos Section
                        LibraryRecentSection(
                          links: filteredRecent.take(6).toList(),
                          showViewAll: true,
                          onViewAll: () =>
                              setState(() => _activeCategory = 'recent'),
                        ),
                        const SizedBox(height: 14),

                        // F. Bookmarked Videos Section
                        LibraryBookmarksSection(
                          bookmarks: filteredBookmarks.take(6).toList(),
                          showViewAll: true,
                          onSelectTab: widget.onSelectTab,
                        ),
                        const SizedBox(height: 80),
                      ],
                    ),
                  ),
                ),
              ] else if (_activeCategory == 'liked') ...[
                // LIKED VIDEOS FOCUSED VIEW
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LibraryLikedSection(
                          likedVideos: filteredLiked,
                          showViewAll: false,
                        ),
                        const SizedBox(height: 80),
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
                        LibraryQuickAddCard(
                          controller: _quickUrlController,
                          isSaving: _isQuickSaving,
                          onInstantPlay: _handleQuickPlay,
                          onSaveToLibrary: _handleQuickSave,
                          onPaste: _pasteFromClipboard,
                        ),
                        const SizedBox(height: 14),
                        LibraryRecentSection(
                          links: filteredRecent,
                          showViewAll: false,
                        ),
                        const SizedBox(height: 80),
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
                        LibraryBookmarksSection(
                          bookmarks: filteredBookmarks,
                          showViewAll: false,
                          onSelectTab: widget.onSelectTab,
                        ),
                        const SizedBox(height: 80),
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
                        LibraryPluginsSection(
                          pluginProv: pluginProv,
                          plugins: filteredPlugins,
                          showViewAll: false,
                          onLaunchPlugin: _launchPlugin,
                        ),
                        const SizedBox(height: 80),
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
                        LibraryWatchPartyCard(
                          currentRoom: currentPartyRoom,
                          isJoining: _isJoiningParty,
                          onJoinWithCode: _showJoinPartyDialog,
                          expandedView: true,
                        ),
                        const SizedBox(height: 14),
                        LibraryPartyQuickRoomsView(partyProv: partyProv),
                        const SizedBox(height: 80),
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
}
