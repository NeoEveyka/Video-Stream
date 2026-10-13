import 'dart:async';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'home/home_feed_screen.dart';
import 'my_links/my_links_screen.dart';
import 'add_link/add_link_screen.dart';
import 'profile/profile_screen.dart';
import 'profile/sub_screens/extracted_links_screen.dart';
import 'live_tv/live_tv_screen.dart';
import 'watch_party/watch_party_lobby_screen.dart';
import 'albums/albums_screen.dart';
import 'chat/direct_chat_list_screen.dart';
import 'wallet/wallet_screen.dart';
import 'study/study_home_screen.dart';
import 'plugins/plugins_screen.dart';
import '../utils/constants.dart';
import '../utils/responsive_util.dart';
import '../providers/theme_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/link_provider.dart';
import '../providers/album_provider.dart';
import '../providers/app_lock_provider.dart';
import '../providers/in_app_mini_player_provider.dart';
import '../providers/direct_call_provider.dart';
import '../providers/direct_chat_provider.dart';
import '../providers/plugin_provider.dart';
import '../models/link_model.dart';
import '../services/url_extractor_service.dart';
import '../services/app_notification_service.dart';
import '../services/app_update_service.dart';
import '../widgets/app_update_dialog.dart';
import '../widgets/glass_widgets.dart';
import 'player/video_player_screen.dart';
import 'player/play_by_url_screen.dart';

class MainLayoutScreen extends StatefulWidget {
  const MainLayoutScreen({super.key});

  @override
  State<MainLayoutScreen> createState() => _MainLayoutScreenState();
}

class _MainLayoutScreenState extends State<MainLayoutScreen> {
  int _currentIndex = 0;
  DateTime? _lastBackPressTime;
  StreamSubscription? _intentTextStreamSubscription;
  bool _isSidebarCollapsed = false;
  final TextEditingController _desktopSearchController = TextEditingController();

  late final List<Widget> _screens;

  @override
  void initState() {
    super.initState();
    _screens = [
      HomeFeedScreen(
        onSelectTab: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
      ),
      const DirectChatListScreen(),
      const AddLinkScreen(),
      const MyLinksScreen(initialTab: 0),
      const ProfileScreen(),
      const LiveTvScreen(),
      const WatchPartyLobbyScreen(),
      const AlbumsScreen(),
      const ExtractedLinksScreen(),
      const WalletScreen(),
      const StudyHomeScreen(),
      const PluginsScreen(),
    ];
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final user = context.read<AuthProvider>().userModel;
      context.read<LinkProvider>().listenToStreams(user.uid);
      context.read<AlbumProvider>().listenToAlbumStreams(user.uid);
      context.read<DirectCallProvider>().init(user);
      context.read<DirectChatProvider>().init(user);
      await AppNotificationService.requestPermission();
      await AppNotificationService.syncFCMToken(user.uid);
      _initSharingListener();
      _checkAppUpdates();
    });
  }

  void _checkAppUpdates() {
    Future.delayed(const Duration(seconds: 3), () async {
      if (!mounted) return;
      try {
        final enabled = await AppUpdateService.instance.isAutoCheckEnabled();
        if (!enabled) return;

        final update = await AppUpdateService.instance.checkForUpdate();
        if (update != null && mounted) {
          showAppUpdateDialog(context, update: update);
        }
      } catch (e) {
        debugPrint("Auto update check error: $e");
      }
    });
  }

  @override
  void dispose() {
    _desktopSearchController.dispose();
    _intentTextStreamSubscription?.cancel();
    super.dispose();
  }

  void _initSharingListener() {
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }

    final user = context.read<AuthProvider>().userModel;
    if (user.uid.isEmpty) return;

    // 1. Listen for incoming shares while app is open in background/memory
    _intentTextStreamSubscription =
        ReceiveSharingIntent.instance.getMediaStream().listen((value) {
      if (value.isNotEmpty) {
        _handleSharedText(value.first.path, user.uid);
      }
    }, onError: (err) {
      debugPrint("getMediaStream error: $err");
    });

    // 2. Handle sharing intent when app is opened from closed state (cold start)
    ReceiveSharingIntent.instance.getInitialMedia().then((value) {
      if (value.isNotEmpty) {
        _handleSharedText(value.first.path, user.uid);
      }
      ReceiveSharingIntent.instance.reset();
    }).catchError((err) {
      debugPrint("getInitialMedia error: $err");
    });
  }

  String? _extractUrl(String text) {
    final regExp = RegExp(r'(https?://[^\s]+)');
    final match = regExp.firstMatch(text);
    return match?.group(0);
  }

  void _handleSharedText(String text, String userId) {
    final cleanUrl = _extractUrl(text);
    if (cleanUrl == null) return;

    // 1. Play instantly
    final tempLink = LinkModel(
      id: 'temp_${DateTime.now().millisecondsSinceEpoch}',
      userId: userId,
      title: "Shared Playback",
      originalUrl: cleanUrl,
      isPublic: false,
      createdAt: DateTime.now(),
    );

    Navigator.push(
      context,
      VideoPlayerScreen.route(link: tempLink),
    );

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text("Playing shared video... Saving privately to your library."),
        backgroundColor: AppColors.primary,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
      ),
    );

    // 2. Save privately in background
    _saveSharedLinkPrivately(cleanUrl, userId);
  }

  Future<void> _saveSharedLinkPrivately(String url, String userId) async {
    final authProvider = context.read<AuthProvider>();
    final linkProvider = context.read<LinkProvider>();

    if (linkProvider.isUrlAlreadySaved(url)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Already saved in your library!"),
            backgroundColor: AppColors.warningYellow,
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 3),
          ),
        );
      }
      return;
    }

    final userName = authProvider.userModel.displayName;
    final userAvatar = authProvider.userModel.photoUrl;

    try {
      final result = await UrlExtractorService.extractMediaUrl(url);

      final title = (result.title != null && result.title!.isNotEmpty)
          ? result.title!
          : "Shared Video Link";

      final thumbnailUrl =
          (result.thumbnailUrl != null && result.thumbnailUrl!.isNotEmpty)
              ? result.thumbnailUrl!
              : "";

      final extractedUrl = (result.extractedMp4Url != null &&
              UrlExtractorService.shouldSaveExtractedUrl(result.extractedMp4Url!))
          ? result.extractedMp4Url
          : null;

      final finalLink = LinkModel(
        id: 'share_${DateTime.now().millisecondsSinceEpoch}',
        userId: userId,
        userName: userName,
        userAvatar: userAvatar,
        title: title,
        description: "Shared via HeyEV share sheet.",
        originalUrl: url,
        extractedMp4Url: extractedUrl,
        thumbnailUrl: thumbnailUrl,
        category: "Other",
        isPublic: false, // Force Private
        createdAt: DateTime.now(),
      );

      final success = await linkProvider.addLink(finalLink);

      if (success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Saved privately to library: $title"),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      debugPrint("Error saving shared link: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final isDesktop = ResponsiveUtil.isDesktop(context);
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final navBottom = (bottomInset > 0 ? bottomInset + 4 : 12).toDouble();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;

        if (_currentIndex != 0) {
          setState(() {
            _currentIndex = 0;
          });
          return;
        }

        final now = DateTime.now();
        if (_lastBackPressTime == null ||
            now.difference(_lastBackPressTime!) > const Duration(seconds: 2)) {
          _lastBackPressTime = now;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Press back again to exit"),
              duration: Duration(seconds: 2),
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }

        try {
          context.read<AppLockProvider>().lockApp();
          final miniPlayer = context.read<InAppMiniPlayerProvider>();
          if (!miniPlayer.isVisible) {
            miniPlayer.forcePauseIfInvisible();
          }
        } catch (_) {}

        SystemNavigator.pop();
      },
      child: Scaffold(
        backgroundColor: theme.backgroundColor,
        body: GlassBackground(
          child: isDesktop
              ? _buildDesktopLayout(theme)
              : _buildMobileLayout(theme, navBottom),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // DESKTOP WORKSPACE LAYOUT (PC / Large Screen Experience)
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildDesktopLayout(ThemeProvider theme) {
    final authUser = context.watch<AuthProvider>().userModel;

    return Row(
      children: [
        // ── 1. Collapsible Desktop Navigation Sidebar ─────────────────────────
        AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          width: _isSidebarCollapsed ? 76 : 255,
          decoration: BoxDecoration(
            color: theme.cardBgColor.withValues(alpha: 0.82),
            border: Border(
              right: BorderSide(
                color: AppColors.glassBorderHighlight,
                width: 1.2,
              ),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 16,
                offset: const Offset(4, 0),
              ),
            ],
          ),
          child: _buildDesktopSidebar(theme, authUser),
        ),

        // ── 2. Primary Desktop Viewport & Top Header ─────────────────────────
        Expanded(
          child: Column(
            children: [
              // Global Desktop Header
              _buildDesktopTopBar(theme, authUser),

              // Animated Main Content Area
              Expanded(
                child: _AnimatedTabSwitcher(
                  currentIndex: _currentIndex,
                  screens: _screens,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDesktopSidebar(ThemeProvider theme, dynamic authUser) {
    return Column(
      children: [
        // ── Header: Brand Logo, App Title, and Collapse Toggle ───────────────
        Container(
          height: 66,
          padding: EdgeInsets.symmetric(horizontal: _isSidebarCollapsed ? 12 : 18),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: theme.glassBorderColor.withValues(alpha: 0.4),
                width: 1.0,
              ),
            ),
          ),
          child: Row(
            mainAxisAlignment: _isSidebarCollapsed
                ? MainAxisAlignment.center
                : MainAxisAlignment.spaceBetween,
            children: [
              if (!_isSidebarCollapsed)
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        gradient: AppColors.primaryGradient,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: AppColors.glowShadow,
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          AppConstants.appName,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.3,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            "DESKTOP PRO",
                            style: TextStyle(
                              color: AppColors.primaryLight,
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              IconButton(
                icon: Icon(
                  _isSidebarCollapsed
                      ? Icons.menu_rounded
                      : Icons.menu_open_rounded,
                  color: AppColors.textMuted,
                  size: 20,
                ),
                tooltip: _isSidebarCollapsed ? "Expand Sidebar" : "Collapse Sidebar",
                onPressed: () {
                  setState(() => _isSidebarCollapsed = !_isSidebarCollapsed);
                },
              ),
            ],
          ),
        ),

        // ── Quick Action: Play by URL Button ─────────────────────────────────
        Padding(
          padding: EdgeInsets.fromLTRB(
            _isSidebarCollapsed ? 8 : 14,
            14,
            _isSidebarCollapsed ? 8 : 14,
            10,
          ),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const PlayByUrlScreen()),
                );
              },
              child: Container(
                height: 42,
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: AppColors.glowShadow,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.play_circle_fill_rounded,
                        color: Colors.white, size: 20),
                    if (!_isSidebarCollapsed) ...[
                      const SizedBox(width: 8),
                      const Text(
                        "Play by URL",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),

        // ── Scrollable Grouped Navigation List ────────────────────────────────
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            children: [
              _buildSidebarCategoryHeader("EXPLORE"),
              _buildSidebarItem(
                index: 0,
                icon: Icons.home_outlined,
                activeIcon: Icons.home_rounded,
                label: "Public Feed",
                activeColor: AppColors.primaryLight,
              ),
              _buildSidebarItem(
                index: 5,
                icon: Icons.live_tv_outlined,
                activeIcon: Icons.live_tv_rounded,
                label: "Live TV Channels",
                activeColor: Colors.amber,
              ),
              _buildSidebarItem(
                index: 6,
                icon: Icons.group_work_outlined,
                activeIcon: Icons.group_work_rounded,
                label: "Watch Party",
                activeColor: const Color(0xFF6C5CE7),
              ),
              if (context.watch<PluginProvider>().isPluginActive('in.stream.pwstudy') ||
                  context.watch<PluginProvider>().activePlugins.any((p) => p.isPWStudy))
                _buildSidebarItem(
                  index: 10,
                  icon: Icons.school_outlined,
                  activeIcon: Icons.school_rounded,
                  label: "PW Study Courses",
                  activeColor: const Color(0xFF818CF8),
                ),

              const SizedBox(height: 12),
              _buildSidebarCategoryHeader("LIBRARY"),
              _buildSidebarItem(
                index: 8,
                icon: Icons.flash_on_outlined,
                activeIcon: Icons.flash_on_rounded,
                label: "Recent & Extracted",
                activeColor: AppColors.success,
              ),
              _buildSidebarItem(
                index: 3,
                icon: Icons.bookmark_border_rounded,
                activeIcon: Icons.bookmark_rounded,
                label: "Bookmarks",
                activeColor: Colors.cyanAccent,
              ),
              _buildSidebarItem(
                index: 7,
                icon: Icons.collections_bookmark_outlined,
                activeIcon: Icons.collections_bookmark_rounded,
                label: "Collections & Albums",
                activeColor: Colors.orangeAccent,
              ),
              _buildSidebarItem(
                index: 11,
                icon: Icons.extension_outlined,
                activeIcon: Icons.extension_rounded,
                label: "Plugins & Extensions",
                activeColor: const Color(0xFF6366F1),
              ),

              const SizedBox(height: 12),
              _buildSidebarCategoryHeader("CREATOR & COMMUNITY"),
              _buildSidebarItem(
                index: 1,
                icon: Icons.chat_bubble_outline_rounded,
                activeIcon: Icons.chat_bubble_rounded,
                label: "Direct Messages",
                activeColor: Colors.tealAccent,
                badgeCount: context.watch<DirectChatProvider>().getTotalUnreadCount(authUser.uid),
              ),
              _buildSidebarItem(
                index: 9,
                icon: Icons.account_balance_wallet_outlined,
                activeIcon: Icons.account_balance_wallet_rounded,
                label: "Wallet & Earnings",
                activeColor: Colors.lightGreenAccent,
              ),
              _buildSidebarItem(
                index: 2,
                icon: Icons.add_circle_outline_rounded,
                activeIcon: Icons.add_circle_rounded,
                label: "Add New Link",
                activeColor: AppColors.primaryLight,
              ),

              const SizedBox(height: 12),
              _buildSidebarCategoryHeader("ACCOUNT"),
              _buildSidebarItem(
                index: 4,
                icon: Icons.person_outline_rounded,
                activeIcon: Icons.person_rounded,
                label: "Profile & Settings",
                activeColor: AppColors.primaryLight,
              ),
            ],
          ),
        ),

        // ── Bottom: User Summary & Theme Controls ───────────────────────────
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: _isSidebarCollapsed ? 8 : 14,
            vertical: 12,
          ),
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: theme.glassBorderColor.withValues(alpha: 0.4),
                width: 1.0,
              ),
            ),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: AppColors.primary.withValues(alpha: 0.3),
                backgroundImage: (authUser.photoUrl.isNotEmpty)
                    ? CachedNetworkImageProvider(authUser.photoUrl)
                    : null,
                onBackgroundImageError: (_, _) {},
                child: (authUser.photoUrl.isEmpty)
                    ? Text(
                        (authUser.displayName.isNotEmpty)
                            ? authUser.displayName[0].toUpperCase()
                            : "U",
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      )
                    : null,
              ),
              if (!_isSidebarCollapsed) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        authUser.displayName.isNotEmpty ? authUser.displayName : "EV User",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        authUser.email.isNotEmpty ? authUser.email : "Online",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(
                    theme.isLightTheme ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                    color: AppColors.textMuted,
                    size: 18,
                  ),
                  tooltip: "Toggle Theme",
                  onPressed: () => theme.setThemeIndex(theme.isLightTheme ? 0 : 4),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSidebarCategoryHeader(String title) {
    if (_isSidebarCollapsed) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Divider(color: AppColors.glassBorder, height: 1),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(left: 10, top: 4, bottom: 6),
      child: Text(
        title,
        style: TextStyle(
          color: AppColors.textMuted.withValues(alpha: 0.7),
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.0,
        ),
      ),
    );
  }

  Widget _buildSidebarItem({
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required Color activeColor,
    int badgeCount = 0,
  }) {
    final isSelected = _currentIndex == index;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () {
          setState(() => _currentIndex = index);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(vertical: 2.5),
          padding: EdgeInsets.symmetric(
            horizontal: _isSidebarCollapsed ? 8 : 12,
            vertical: 9.5,
          ),
          decoration: BoxDecoration(
            color: isSelected
                ? activeColor.withValues(alpha: 0.16)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected
                  ? activeColor.withValues(alpha: 0.45)
                  : Colors.transparent,
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisAlignment: _isSidebarCollapsed
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    isSelected ? activeIcon : icon,
                    color: isSelected ? activeColor : AppColors.textMuted,
                    size: 20,
                  ),
                  if (badgeCount > 0)
                    Positioned(
                      top: -4,
                      right: -6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFF0F172A), width: 1),
                        ),
                        constraints: const BoxConstraints(minWidth: 14, minHeight: 14),
                        alignment: Alignment.center,
                        child: Text(
                          badgeCount > 99 ? '99+' : '$badgeCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 8.5,
                            fontWeight: FontWeight.w800,
                            height: 1.1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              if (!_isSidebarCollapsed) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isSelected
                          ? (ThemeProvider.isCurrentLight ? activeColor : Colors.white)
                          : AppColors.textSecondary,
                      fontSize: 13,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                if (badgeCount > 0)
                  Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      badgeCount > 99 ? '99+' : '$badgeCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                if (isSelected)
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: activeColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: activeColor.withValues(alpha: 0.8),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopTopBar(ThemeProvider theme, dynamic authUser) {
    return Container(
      height: 66,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: theme.backgroundColor.withValues(alpha: 0.82),
        border: Border(
          bottom: BorderSide(
            color: AppColors.glassBorderHighlight,
            width: 1.0,
          ),
        ),
      ),
      child: Row(
        children: [
          // ── Search Bar Input ───────────────────────────────────────────────
          Expanded(
            child: Container(
              height: 42,
              constraints: const BoxConstraints(maxWidth: 580),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: theme.cardBgColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: theme.glassBorderColor),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.shadowColor,
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, color: AppColors.primaryLight, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _desktopSearchController,
                      style: TextStyle(color: AppColors.textPrimary, fontSize: 13.5),
                      decoration: InputDecoration(
                        hintText: "Search public streams, channels, albums...",
                        hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 13),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      onChanged: (val) {
                        context.read<LinkProvider>().setSearchQuery(val.trim());
                      },
                    ),
                  ),
                  if (_desktopSearchController.text.isNotEmpty)
                    GestureDetector(
                      onTap: () {
                        _desktopSearchController.clear();
                        context.read<LinkProvider>().setSearchQuery("");
                        setState(() {});
                      },
                      child: Icon(Icons.close_rounded, color: AppColors.textMuted, size: 18),
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(width: 16),

          // ── Action Buttons ────────────────────────────────────────────────
          IconButton(
            icon: Icon(Icons.add_link_rounded, color: AppColors.primaryLight, size: 22),
            tooltip: "Add Link",
            onPressed: () {
              setState(() => _currentIndex = 2);
            },
          ),
          IconButton(
            icon: const Icon(Icons.collections_bookmark_rounded, color: Colors.amber, size: 20),
            tooltip: "Collections & Albums",
            onPressed: () {
              setState(() => _currentIndex = 7);
            },
          ),
          IconButton(
            icon: const Icon(Icons.live_tv_rounded, color: Colors.cyanAccent, size: 20),
            tooltip: "Live TV",
            onPressed: () {
              setState(() => _currentIndex = 5);
            },
          ),
          Stack(
            clipBehavior: Clip.none,
            children: [
              IconButton(
                icon: const Icon(Icons.chat_bubble_outline_rounded, color: Colors.tealAccent, size: 20),
                tooltip: "Direct Chat",
                onPressed: () {
                  setState(() => _currentIndex = 1);
                },
              ),
              Builder(
                builder: (ctx) {
                  final unread = ctx.watch<DirectChatProvider>().getTotalUnreadCount(authUser.uid);
                  if (unread <= 0) return const SizedBox.shrink();
                  return Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      constraints: const BoxConstraints(minWidth: 14, minHeight: 14),
                      alignment: Alignment.center,
                      child: Text(
                        unread > 99 ? '99+' : '$unread',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),

          const SizedBox(width: 8),

          // Profile Pill Shortcut
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => setState(() => _currentIndex = 4),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: theme.cardBgColor,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: theme.glassBorderColor),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: AppColors.primary,
                      backgroundImage: (authUser.photoUrl.isNotEmpty)
                          ? CachedNetworkImageProvider(authUser.photoUrl)
                          : null,
                      onBackgroundImageError: (_, _) {},
                      child: (authUser.photoUrl.isEmpty)
                          ? const Icon(Icons.person, size: 14, color: Colors.white)
                          : null,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      authUser.displayName.isNotEmpty ? authUser.displayName : "Account",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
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

  // ═══════════════════════════════════════════════════════════════════════════
  // MOBILE NAVIGATION LAYOUT (Unchanged Mobile Experience)
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildMobileLayout(ThemeProvider theme, double navBottom) {
    final authUser = context.watch<AuthProvider>().userModel;
    return Stack(
      children: [
        // 1. Full-Height Screen Viewport with animated tab switching
        Positioned.fill(
          child: _AnimatedTabSwitcher(
            currentIndex: _currentIndex,
            screens: _screens,
          ),
        ),

        // 2. Scroll-Aware Floating Bottom Navigation Bar
        ValueListenableBuilder<bool>(
          valueListenable: scrollBarVisible,
          builder: (context, visible, child) {
            // Always show bottom bar when not on home tab
            final show = _currentIndex != 0 || visible;
            return AnimatedPositioned(
              duration: const Duration(milliseconds: 200),
              curve: Curves.fastEaseInToSlowEaseOut,
              left: 16,
              right: 16,
              bottom: show ? navBottom : -(80 + navBottom),
              child: child!,
            );
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(32),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.navBarBg,
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(
                    color: AppColors.glassBorderHighlight,
                    width: 1.2,
                  ),
                  gradient: AppColors.glassDockGradient,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.35),
                      blurRadius: 20,
                      spreadRadius: 2,
                      offset: const Offset(0, 8),
                    ),
                    BoxShadow(
                      color: AppColors.primaryLight.withValues(alpha: 0.12),
                      blurRadius: 14,
                      offset: const Offset(0, -1),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildNavItem(
                      index: 0,
                      icon: Icons.home_outlined,
                      activeIcon: Icons.home_rounded,
                      label: "Home",
                      activeColor: AppColors.primaryLight,
                    ),
                    _buildNavItem(
                      index: 1,
                      icon: Icons.chat_bubble_outline_rounded,
                      activeIcon: Icons.chat_bubble_rounded,
                      label: "Chats",
                      activeColor: const Color(0xFF38BDF8),
                      badgeCount: context.watch<DirectChatProvider>().getTotalUnreadCount(authUser.uid),
                    ),
                    _buildNavItem(
                      index: 2,
                      icon: Icons.add_circle_outline_rounded,
                      activeIcon: Icons.add_circle_rounded,
                      label: "Add",
                      activeColor: AppColors.primaryLight,
                      isCenter: true,
                    ),
                    _buildNavItem(
                      index: 3,
                      icon: Icons.bookmark_border_rounded,
                      activeIcon: Icons.bookmark_rounded,
                      label: "Bookmarks",
                      activeColor: AppColors.primaryLight,
                    ),
                    _buildNavItem(
                      index: 4,
                      icon: Icons.person_outline_rounded,
                      activeIcon: Icons.person_rounded,
                      label: "Profile",
                      activeColor: AppColors.primaryLight,
                      customAvatar: (authUser.photoUrl.isNotEmpty)
                          ? CircleAvatar(
                              radius: 10,
                              backgroundColor: AppColors.primaryLight,
                              backgroundImage: CachedNetworkImageProvider(authUser.photoUrl),
                              onBackgroundImageError: (_, _) {},
                            )
                          : null,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // 3. Floating "Play by URL" Button (above nav bar on right side)
        ValueListenableBuilder<bool>(
          valueListenable: scrollBarVisible,
          builder: (context, visible, _) {
            final show = _currentIndex != 0 || visible;
            return AnimatedPositioned(
              duration: const Duration(milliseconds: 200),
              curve: Curves.fastEaseInToSlowEaseOut,
              right: 20,
              bottom: show ? (navBottom + 74) : navBottom + 10,
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const PlayByUrlScreen(),
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: AppColors.glowShadow,
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.play_circle_rounded,
                          color: Colors.white, size: 19),
                      SizedBox(width: 7),
                      Text(
                        "Play URL",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildNavItem({
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required Color activeColor,
    bool isCenter = false,
    Widget? customAvatar,
    int badgeCount = 0,
  }) {
    final isSelected = _currentIndex == index;

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _currentIndex = index);
      },
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.symmetric(
          horizontal: isSelected ? 14 : 10,
          vertical: 8,
        ),
        decoration: BoxDecoration(
          color: isSelected
              ? activeColor.withValues(alpha: 0.18)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(22),
          border: isSelected
              ? Border.all(color: activeColor.withValues(alpha: 0.45), width: 1.2)
              : Border.all(color: Colors.transparent),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: activeColor.withValues(alpha: 0.25),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedScale(
                  duration: const Duration(milliseconds: 200),
                  scale: isSelected ? 1.12 : 1.0,
                  child: customAvatar != null
                      ? Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isSelected ? activeColor : Colors.transparent,
                              width: 1.5,
                            ),
                          ),
                          child: customAvatar,
                        )
                      : Icon(
                          isSelected ? activeIcon : icon,
                          size: isCenter ? 22 : 19,
                          color: isSelected ? activeColor : AppColors.textMuted,
                        ),
                ),
                if (badgeCount > 0)
                  Positioned(
                    top: -4,
                    right: -6,
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: badgeCount > 9 ? 4 : 2,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF0F172A), width: 1.4),
                      ),
                      constraints: const BoxConstraints(minWidth: 15, minHeight: 15),
                      alignment: Alignment.center,
                      child: Text(
                        badgeCount > 99 ? '99+' : '$badgeCount',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w900,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (isSelected) ...[
              const SizedBox(width: 6),
              AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: isSelected ? 1.0 : 0.0,
                child: Text(
                  label,
                  style: TextStyle(
                    color: activeColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.1,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Lazy Animated Tab Switcher — only instantiates and mounts tabs when they are first visited!
class _AnimatedTabSwitcher extends StatefulWidget {
  final int currentIndex;
  final List<Widget> screens;

  const _AnimatedTabSwitcher({
    required this.currentIndex,
    required this.screens,
  });

  @override
  State<_AnimatedTabSwitcher> createState() => _AnimatedTabSwitcherState();
}

class _AnimatedTabSwitcherState extends State<_AnimatedTabSwitcher> {
  late final Set<int> _activatedIndices;

  @override
  void initState() {
    super.initState();
    _activatedIndices = {widget.currentIndex};
  }

  @override
  void didUpdateWidget(_AnimatedTabSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_activatedIndices.contains(widget.currentIndex)) {
      _activatedIndices.add(widget.currentIndex);
    }
  }

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: widget.currentIndex,
      children: List<Widget>.generate(widget.screens.length, (index) {
        if (_activatedIndices.contains(index)) {
          return RepaintBoundary(
            child: widget.screens[index],
          );
        }
        return const SizedBox.shrink();
      }),
    );
  }
}