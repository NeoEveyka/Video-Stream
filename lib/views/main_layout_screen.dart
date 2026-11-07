import 'dart:async';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'home/home_feed_screen.dart';
import 'library/library_screen.dart';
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
import '../main.dart' show setMainLayoutMounted;
import '../utils/constants.dart';
import '../utils/responsive_util.dart';
import '../utils/back_to_top_helper.dart';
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
  final List<int> _tabHistory = [];
  DateTime? _lastBackPressTime;
  StreamSubscription? _intentTextStreamSubscription;
  bool _isSidebarCollapsed = false;
  final TextEditingController _desktopSearchController = TextEditingController();

  void _switchTab(int newIndex) {
    if (_currentIndex == newIndex) {
      if (newIndex == 0) {
        HomeFeedScreen.scrollToTop();
      } else {
        final tabKey = _AnimatedTabSwitcher.getTabKey(newIndex);
        final tabContext = tabKey.currentContext;
        if (tabContext != null) {
          BackToTopHelper.maybeScrollToTop(tabContext);
        }
      }
      return;
    }
    setState(() {
      _tabHistory.remove(newIndex);
      _tabHistory.add(_currentIndex);
      _currentIndex = newIndex;
    });
  }

  late final List<Widget> _screens;

  @override
  void initState() {
    super.initState();
    _screens = [
      HomeFeedScreen(
        key: HomeFeedScreen.globalKey,
        onSelectTab: (index) {
          _switchTab(index);
        },
      ),
      const DirectChatListScreen(),
      const AddLinkScreen(),
      LibraryScreen(
        onSelectTab: (index) {
          _switchTab(index);
        },
      ),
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
      setMainLayoutMounted(true);
      final auth = context.read<AuthProvider>();
      final user = auth.userModel;
      context.read<LinkProvider>().listenToStreams(user.uid);
      context.read<AlbumProvider>().listenToAlbumStreams(user.uid);
      if (!auth.isGuest) {
        context.read<DirectCallProvider>().init(user);
        context.read<DirectChatProvider>().init(user);
      }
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
          showAppUpdateDialog(context, update: update, isMandatory: update.isMandatory);
        }
      } catch (e) {
        debugPrint("Auto update check error: $e");
      }
    });
  }

  @override
  void dispose() {
    setMainLayoutMounted(false);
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
      VideoPlayerScreen.route(link: tempLink, isTempPlayback: true),
    );

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text("Playing shared video stream."),
        backgroundColor: AppColors.primary,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: "Save",
          textColor: Colors.amberAccent,
          onPressed: () => _saveSharedLinkPrivately(cleanUrl, userId),
        ),
      ),
    );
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
        description: "Shared via CNEVOZ share sheet.",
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

  bool _handleScrollToTopOnBack() {
    // 1. If currently on Home tab (index 0)
    if (_currentIndex == 0) {
      if (HomeFeedScreen.isCurrentScrolledDown()) {
        HomeFeedScreen.scrollToTop();
        return true;
      }
      final homeKey = _AnimatedTabSwitcher.getTabKey(0);
      final homeContext = homeKey.currentContext;
      if (homeContext != null && BackToTopHelper.maybeScrollToTop(homeContext)) {
        return true;
      }
      return false;
    }

    // 2. For any other active tab in the main layout
    final tabKey = _AnimatedTabSwitcher.getTabKey(_currentIndex);
    final tabContext = tabKey.currentContext;
    if (tabContext != null && BackToTopHelper.maybeScrollToTop(tabContext)) {
      return true;
    }

    return false;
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

        // 1. First, scroll the active screen/tab to top if scrolled down
        if (_handleScrollToTopOnBack()) {
          return;
        }

        // 2. If currently on Home screen (index 0):
        // Home screen NEVER navigates back to previous screens/tabs.
        // It scrolls to top first (handled above), then 2-press back exits the app.
        if (_currentIndex == 0) {
          _tabHistory.clear();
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
          return;
        }

        // 3. For any OTHER screen/tab: go back to the last recent tab/page
        while (_tabHistory.isNotEmpty) {
          final previousTab = _tabHistory.removeLast();
          if (previousTab != _currentIndex &&
              previousTab >= 0 &&
              previousTab < _screens.length) {
            setState(() {
              _currentIndex = previousTab;
            });
            return;
          }
        }

        // 4. If tab history is empty, return to Home (index 0)
        setState(() {
          _currentIndex = 0;
        });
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
                icon: Icons.celebration_outlined,
                activeIcon: Icons.celebration_rounded,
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
                icon: Icons.video_library_outlined,
                activeIcon: Icons.video_library_rounded,
                label: "Media Library",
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
                badgeCount: context.watch<AuthProvider>().isGuest
                    ? 0
                    : context.watch<DirectChatProvider>().getTotalUnreadCount(authUser.uid),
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
                onBackgroundImageError: (authUser.photoUrl.isNotEmpty) ? (_, _) {} : null,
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
          _switchTab(index);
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
              _switchTab(2);
            },
          ),
          IconButton(
            icon: const Icon(Icons.collections_bookmark_rounded, color: Colors.amber, size: 20),
            tooltip: "Collections & Albums",
            onPressed: () {
              _switchTab(7);
            },
          ),
          IconButton(
            icon: const Icon(Icons.live_tv_rounded, color: Colors.cyanAccent, size: 20),
            tooltip: "Live TV",
            onPressed: () {
              _switchTab(5);
            },
          ),
          Stack(
            clipBehavior: Clip.none,
            children: [
              IconButton(
                icon: const Icon(Icons.chat_bubble_outline_rounded, color: Colors.tealAccent, size: 20),
                tooltip: "Direct Chat",
                onPressed: () {
                  _switchTab(1);
                },
              ),
              Builder(
                builder: (ctx) {
                  final unread = ctx.watch<AuthProvider>().isGuest
                      ? 0
                      : ctx.watch<DirectChatProvider>().getTotalUnreadCount(authUser.uid);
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
              onTap: () => _switchTab(4),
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
                      onBackgroundImageError: (authUser.photoUrl.isNotEmpty) ? (_, _) {} : null,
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

        // 2. Responsive Floating Island Bottom Navigation Bar
        ValueListenableBuilder<bool>(
          valueListenable: scrollBarVisible,
          builder: (context, visible, child) {
            // Always show bottom bar when not on home tab
            final show = _currentIndex != 0 || visible;
            final islandBottom = navBottom > 0 ? (navBottom + 4) : 16.0;
            return AnimatedPositioned(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              left: 0,
              right: 0,
              bottom: show ? islandBottom : -(100 + navBottom),
              child: child!,
            );
          },
          child: Align(
            alignment: Alignment.bottomCenter,
            child: _buildIslandBottomBar(theme, authUser),
          ),
        ),

        // 3. Floating "Play by URL" Button (above floating island bar on right side, hidden on Chat tab)
        ValueListenableBuilder<bool>(
          valueListenable: scrollBarVisible,
          builder: (context, visible, _) {
            if (_currentIndex == 1) return const SizedBox.shrink();
            final show = _currentIndex != 0 || visible;
            final islandBottom = navBottom > 0 ? (navBottom + 4) : 16.0;
            return AnimatedPositioned(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              right: 20,
              bottom: show ? (islandBottom + 70) : -(100 + navBottom),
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

  Widget _buildIslandBottomBar(ThemeProvider theme, dynamic authUser) {
    return RepaintBoundary(
      child: Container(
      constraints: const BoxConstraints(maxWidth: 440),
      margin: const EdgeInsets.symmetric(horizontal: 16),
      height: 60,
      decoration: BoxDecoration(
        color: theme.isLightTheme
            ? Colors.white.withValues(alpha: 0.90)
            : const Color(0xFF0F172A).withValues(alpha: 0.86),
        borderRadius: BorderRadius.circular(34),
        border: Border.all(
          color: theme.isLightTheme
              ? const Color(0xFFE2E8F0)
              : Colors.white.withValues(alpha: 0.14),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: theme.isLightTheme
                ? Colors.black.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.45),
            blurRadius: 22,
            spreadRadius: 0,
            offset: const Offset(0, 6),
          ),
          if (!theme.isLightTheme)
            BoxShadow(
              color: theme.primaryColor.withValues(alpha: 0.08),
              blurRadius: 18,
              spreadRadius: -2,
              offset: const Offset(0, 0),
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(34),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildIslandNavItem(
                  theme: theme,
                  index: 0,
                  icon: Icons.home_rounded,
                  unselectedIcon: Icons.home_outlined,
                  label: "Home",
                  isSelected: _currentIndex == 0,
                ),
                _buildIslandNavItem(
                  theme: theme,
                  index: 3,
                  icon: Icons.video_library_rounded,
                  unselectedIcon: Icons.video_library_outlined,
                  label: "Library",
                  isSelected: _currentIndex == 3,
                ),
                _buildIslandNavItem(
                  theme: theme,
                  index: 1,
                  icon: Icons.chat_bubble_rounded,
                  unselectedIcon: Icons.chat_bubble_outline_rounded,
                  label: "Chat",
                  isSelected: _currentIndex == 1,
                  badgeCount: context.watch<AuthProvider>().isGuest
                      ? 0
                      : context
                          .watch<DirectChatProvider>()
                          .getTotalUnreadCount(authUser.uid),
                ),
                _buildIslandNavItem(
                  theme: theme,
                  index: 4,
                  icon: Icons.person_rounded,
                  unselectedIcon: Icons.person_outline_rounded,
                  label: "Profile",
                  isSelected: _currentIndex == 4,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
    );
  }

  Widget _buildIslandNavItem({
    required ThemeProvider theme,
    required int index,
    required IconData icon,
    required IconData unselectedIcon,
    required String label,
    required bool isSelected,
    int badgeCount = 0,
  }) {
    final activeBg = theme.isLightTheme
        ? theme.primaryColor
        : theme.primaryColor.withValues(alpha: 0.22);
    final activeContentColor = theme.isLightTheme
        ? Colors.white
        : theme.primaryLightColor;
    final inactiveColor = theme.isLightTheme
        ? const Color(0xFF64748B)
        : const Color(0xFF94A3B8);

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        _switchTab(index);
      },
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.symmetric(
          horizontal: isSelected ? 15 : 12,
          vertical: 8,
        ),
        decoration: BoxDecoration(
          color: isSelected ? activeBg : Colors.transparent,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isSelected
                ? (theme.isLightTheme
                    ? activeBg
                    : theme.primaryColor.withValues(alpha: 0.45))
                : Colors.transparent,
            width: 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: theme.primaryColor
                        .withValues(alpha: theme.isLightTheme ? 0.32 : 0.22),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Icon + badge
            Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Icon(
                  isSelected ? icon : unselectedIcon,
                  color: isSelected ? activeContentColor : inactiveColor,
                  size: 21,
                ),
                if (badgeCount > 0)
                  Positioned(
                    top: -4,
                    right: -6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: theme.isLightTheme
                              ? Colors.white
                              : const Color(0xFF0F172A),
                          width: 1.2,
                        ),
                      ),
                      constraints:
                          const BoxConstraints(minWidth: 14, minHeight: 14),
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

            // Animated expanding Label — only visible when active/isSelected!
            ClipRect(
              child: AnimatedSize(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                alignment: Alignment.centerLeft,
                child: isSelected
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(width: 7),
                          Text(
                            label,
                            maxLines: 1,
                            style: TextStyle(
                              color: activeContentColor,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
            ),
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

  static final Map<int, GlobalKey> tabKeys = {};
  static GlobalKey getTabKey(int index) => tabKeys.putIfAbsent(index, () => GlobalKey());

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
          return KeyedSubtree(
            key: _AnimatedTabSwitcher.getTabKey(index),
            child: RepaintBoundary(
              child: widget.screens[index],
            ),
          );
        }
        return const SizedBox.shrink();
      }),
    );
  }
}