import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/plugin_model.dart';
import '../providers/plugin_provider.dart';
import '../providers/theme_provider.dart';
import '../services/playback_settings_service.dart';
import '../services/plugin_service.dart';
import '../utils/app_router.dart';
import '../utils/constants.dart';
import '../views/hd_movies/hd_movies_screen.dart';
import '../views/live_tv/live_tv_screen.dart';
import '../views/plugins/framextv/framextv_explorer_screen.dart';
import '../views/plugins/wowmovie/wowmovie_explorer_screen.dart';
import '../views/plugins/gaiaflix/gaiaflix_explorer_screen.dart';
import '../views/plugins/hotpic/hotpic_explorer_screen.dart';
import '../views/plugins/kamababa/kamababa_explorer_screen.dart';
import '../views/plugins/desi49/desi49_explorer_screen.dart';
import '../views/plugins/pornhub/pornhub_explorer_screen.dart';
import '../views/plugins/xhamster/xhamster_explorer_screen.dart';
import '../views/plugins/pimpbunny/pimpbunny_explorer_screen.dart';
import '../views/plugins/plugin_catalog_screen.dart';
import '../views/plugins/plugins_screen.dart';
import '../views/plugins/vegamovies/vegamovies_explorer_screen.dart';
import '../views/profile/sub_screens/adult_content_settings_screen.dart';
import '../views/study/study_home_screen.dart';
import 'animated_pressable.dart';

/// Professional Home Screen Section showcasing Installed Plugins & Extensions
/// Right below the Trending Now carousel.
class HomeInstalledPluginsSection extends StatelessWidget {
  final VoidCallback? onManagePlugins;

  const HomeInstalledPluginsSection({
    super.key,
    this.onManagePlugins,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Provider.of<ThemeProvider>(context);

    return Consumer<PluginProvider>(
      builder: (context, pluginProv, _) {
        // Collect installed plugins and ensure core default plugins (HDHub4u & FrameXTV)
        // are pinned at the front, while hiding utility extractor plugins like Dailymotion & Archive.org
        final List<PluginModel> plugins = _getOrderedInstalledPlugins(pluginProv);
        final activeCount = plugins.where((p) => p.isEnabled).length;

        return Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── 1. Professional Section Header ────────────────────────────
              _buildSectionHeader(context, theme, activeCount),

              const SizedBox(height: 12),

              // ── 2. Horizontal Plugins & Extensions Carousel ───────────────
              SizedBox(
                height: 195,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  itemCount: plugins.length + 1, // +1 for "Explore More" Hub card
                  separatorBuilder: (context, index) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    if (index < plugins.length) {
                      final plugin = plugins[index];
                      return _InstalledPluginCard(
                        plugin: plugin,
                        theme: theme,
                        onTap: () => _openPluginPage(context, plugin, pluginProv),
                      );
                    } else {
                      // Last item is the dedicated Explore Store / Extensions Hub card
                      return _ExploreMoreHubCard(
                        theme: theme,
                        onTap: () => _openPluginsHub(context),
                      );
                    }
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Organizes installed plugins so HDHub4u and FrameXTV are always present and at index 0 & 1,
  /// while excluding extractor/utility plugins like Dailymotion and Archive.org
  List<PluginModel> _getOrderedInstalledPlugins(PluginProvider pluginProv) {
    final list = List<PluginModel>.from(
      pluginProv.installedPlugins.where(
        (p) =>
            !p.isDailyMotion &&
            !p.isArchiveOrg &&
            !p.id.toLowerCase().contains('dailymotion') &&
            !p.id.toLowerCase().contains('archive') &&
            !p.name.toLowerCase().contains('dailymotion') &&
            !p.name.toLowerCase().contains('archive'),
      ),
    );

    // Ensure HDHub4u is present
    if (!list.any((p) => p.isHdhub)) {
      list.add(
        PluginService.hdhub4uOfficialPlugin.copyWith(
          isInstalled: true,
          isEnabled: true,
        ),
      );
    }

    // Ensure FrameXTV is present
    if (!list.any((p) => p.isFrameXTV)) {
      list.add(
        PluginService.framextvOfficialPlugin.copyWith(
          isInstalled: true,
          isEnabled: true,
        ),
      );
    }


    // Sort to place HDHub 4u, FrameXTV, and WowMovie as top default cards
    list.sort((a, b) {
      final aCore = a.isHdhub ? 0 : (a.isFrameXTV ? 1 : (a.isWowMovie ? 2 : 3));
      final bCore = b.isHdhub ? 0 : (b.isFrameXTV ? 1 : (b.isWowMovie ? 2 : 3));
      if (aCore != bCore) return aCore.compareTo(bCore);
      return a.name.compareTo(b.name);
    });

    return list;
  }

  /// Section Header with Icon, Title, Active Count Badge, and "Explore Hub" Action
  Widget _buildSectionHeader(
    BuildContext context,
    ThemeProvider theme,
    int installedCount,
  ) {
    final isDark = !theme.isLightTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Icon Container with futuristic gradient
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Center(
              child: Icon(
                Icons.extension_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Titles & Status Pill
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Text(
                      "Installed Plugins",
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: theme.textPrimaryColor,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Active badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0xFF10B981).withValues(alpha: 0.28),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 5,
                            height: 5,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color(0xFF10B981),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            "$installedCount Active",
                            style: const TextStyle(
                              color: Color(0xFF10B981),
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  "Streaming engines & direct media scrapers",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: theme.textSecondaryColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // "Explore Hub" Action Button
          AnimatedPressable(
            scaleFactor: 0.94,
            onTap: () => _openPluginsHub(context),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 3.5,
              ),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF1F2433)
                    : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF334155)
                      : const Color(0xFFCBD5E1),
                  width: 0.9,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.travel_explore_rounded,
                    size: 11,
                    color: Color(0xFF6366F1),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    "Plugins Hub",
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: theme.textPrimaryColor,
                    ),
                  ),
                  const SizedBox(width: 2.5),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 7.5,
                    color: theme.textSecondaryColor,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Opens the central Plugins and Extensions page smoothly
  void _openPluginsHub(BuildContext context) {
    HapticFeedback.selectionClick();
    if (onManagePlugins != null) {
      onManagePlugins!();
      return;
    }
    AppRouter.push(
      context,
      const PluginsScreen(),
    );
  }

  /// Systematic and smooth opening for ANY clicked plugin
  Future<void> _openPluginPage(
    BuildContext context,
    PluginModel plugin,
    PluginProvider prov,
  ) async {
    HapticFeedback.lightImpact();

    // 1. Ensure plugin is enabled
    if (!plugin.isEnabled) {
      await prov.togglePlugin(plugin.id, true);
    }

    // 2. Parental / Adult Content Protection Check
    if (plugin.is18Plus && PlaybackSettingsService.hideAdultContent) {
      if (!context.mounted) return;
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: AppColors.glassBorder),
          ),
          title: const Row(
            children: [
              Icon(Icons.lock_rounded, color: Color(0xFFFF1744)),
              SizedBox(width: 8),
              Text(
                "Adult Content Hidden",
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: const Text(
            "Adult content is currently hidden in your app settings. Would you like to adjust Adult Content settings to view this source?",
            style: TextStyle(fontSize: 13),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF1744),
                foregroundColor: Colors.white,
              ),
              child: const Text("Settings"),
            ),
          ],
        ),
      );

      if (proceed == true && context.mounted) {
        AppRouter.push(
          context,
          const AdultContentSettingsScreen(),
        );
      }
      return;
    }

    // 3. Resolve target destination screen systematically
    Widget destination;

    if (plugin.isHdhub) {
      destination = const HdMoviesScreen();
    } else if (plugin.isFrameXTV) {
      destination = const FrameXTVExplorerScreen();
    } else if (plugin.isWowMovie) {
      destination = const WowMovieExplorerScreen();
    } else if (plugin.isVegaMovies) {
      destination = const VegaMoviesExplorerScreen();
    } else if (plugin.isGaiaFlix) {
      destination = const GaiaFlixExplorerScreen();
    } else if (plugin.isHotPic) {
      destination = const HotPicExplorerScreen();
    } else if (plugin.isKamaBaba) {
      destination = const KamaBabaExplorerScreen();
    } else if (plugin.isDesi49) {
      destination = const Desi49ExplorerScreen();

    } else if (plugin.isPornhub) {
      destination = const PornhubExplorerScreen();
    } else if (plugin.isXHamster) {
      destination = const XHamsterExplorerScreen();
    } else if (plugin.isPimpbunny) {
      destination = const PimpbunnyExplorerScreen();
    } else if (plugin.isPWStudy) {
      destination = const StudyHomeScreen();
    } else if (plugin.isIptv) {
      destination = const LiveTvScreen();
    } else {
      // General scraper or community catalog
      destination = PluginCatalogScreen(plugin: plugin);
    }

    // 4. Smooth, buttery transition
    if (context.mounted) {
      await AppRouter.push(context, destination);
    }
  }
}

/// ── High-End Installed Plugin Card ──────────────────────────────────────────
class _InstalledPluginCard extends StatelessWidget {
  final PluginModel plugin;
  final ThemeProvider theme;
  final VoidCallback onTap;

  const _InstalledPluginCard({
    required this.plugin,
    required this.theme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = !theme.isLightTheme;
    final info = _getPluginStyleInfo(plugin);

    return AnimatedPressable(
      scaleFactor: 0.95,
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
          width: 172,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF131722) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: info.accentColor.withValues(alpha: isDark ? 0.32 : 0.22),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: info.accentColor.withValues(alpha: isDark ? 0.08 : 0.06),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
              if (!isDark)
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
            ],
            gradient: isDark
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      info.accentColor.withValues(alpha: 0.12),
                      const Color(0xFF131722),
                      const Color(0xFF0F121B),
                    ],
                    stops: const [0.0, 0.45, 1.0],
                  )
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // ── Top Row: Icon + Badge (DEFAULT or ACTIVE) ──
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // App / Source Icon
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          info.accentColor.withValues(alpha: 0.25),
                          info.accentColor.withValues(alpha: 0.08),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: info.accentColor.withValues(alpha: 0.35),
                        width: 1,
                      ),
                    ),
                    child: Center(
                      child: Icon(
                        info.iconData,
                        color: info.accentColor,
                        size: 20,
                      ),
                    ),
                  ),

                  // Badge: DEFAULT for HDHub & FrameXTV, or active state
                  if (info.isDefault)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: info.badgeGradient,
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(6),
                        boxShadow: [
                          BoxShadow(
                            color: info.badgeGradient.first
                                .withValues(alpha: 0.4),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.star_rounded,
                            size: 10,
                            color: Colors.white,
                          ),
                          SizedBox(width: 2),
                          Text(
                            "DEFAULT",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 8.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: info.accentColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: info.accentColor.withValues(alpha: 0.3),
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        info.badgeLabel,
                        style: TextStyle(
                          color: info.accentColor,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                ],
              ),

              // ── Middle Section: Name, Category & Tagline ──
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    info.title,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: theme.textPrimaryColor,
                      letterSpacing: -0.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Container(
                        width: 4,
                        height: 4,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: info.accentColor,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          info.category,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: info.accentColor,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    info.subtitle,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: theme.textSecondaryColor,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),

              // ── Bottom Action Button: "Launch Source" ──
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: info.accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: info.accentColor.withValues(alpha: 0.28),
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.play_circle_fill_rounded,
                      size: 13,
                      color: info.accentColor,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      "Open Source",
                      style: TextStyle(
                        color: info.accentColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 11,
                      color: info.accentColor,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

  /// Computes professional styling, colors, category labels & taglines
  _PluginStyleInfo _getPluginStyleInfo(PluginModel plugin) {
    if (plugin.isHdhub) {
      return _PluginStyleInfo(
        title: "HDHub 4u",
        category: "Bollywood & 4K",
        subtitle: "Latest Movies & Series",
        accentColor: const Color(0xFFE50914),
        iconData: Icons.movie_filter_rounded,
        isDefault: true,
        badgeGradient: const [Color(0xFFE50914), Color(0xFFFF5252)],
        badgeLabel: "DEFAULT",
      );
    } else if (plugin.isFrameXTV) {
      return _PluginStyleInfo(
        title: "FrameXTV",
        category: "Cinema & Series",
        subtitle: "Multi-Server & Anime",
        accentColor: const Color(0xFF6366F1),
        iconData: Icons.movie_creation_rounded,
        isDefault: true,
        badgeGradient: const [Color(0xFF6366F1), Color(0xFF38BDF8)],
        badgeLabel: "DEFAULT",
      );
    } else if (plugin.isWowMovie) {
      return _PluginStyleInfo(
        title: "WowMovie",
        category: "Movies & Series",
        subtitle: "Bollywood & Hollywood",
        accentColor: const Color(0xFFE50914),
        iconData: Icons.movie_filter_rounded,
        isDefault: true,
        badgeGradient: const [Color(0xFFE50914), Color(0xFFFF5252)],
        badgeLabel: "OFFICIAL",
      );
    } else if (plugin.isVegaMovies) {
      return _PluginStyleInfo(
        title: "VegaMovies",
        category: "Dual Audio & 4K",
        subtitle: "Direct Server Streams",
        accentColor: const Color(0xFFEF4444),
        iconData: Icons.hd_rounded,
        isDefault: false,
        badgeGradient: const [Color(0xFFEF4444), Color(0xFFFF8C00)],
        badgeLabel: "INSTALLED",
      );
    } else if (plugin.isGaiaFlix) {
      return _PluginStyleInfo(
        title: "GaiaFlix",
        category: "Curated Cinema",
        subtitle: "High Bitrate Catalog",
        accentColor: const Color(0xFF8B5CF6),
        iconData: Icons.video_library_rounded,
        isDefault: false,
        badgeGradient: const [Color(0xFF8B5CF6), Color(0xFFEC4899)],
        badgeLabel: "INSTALLED",
      );
    } else if (plugin.isIptv) {
      return _PluginStyleInfo(
        title: "Live TV India",
        category: "100+ Live Channels",
        subtitle: "News, Sports & Music",
        accentColor: const Color(0xFF10B981),
        iconData: Icons.live_tv_rounded,
        isDefault: false,
        badgeGradient: const [Color(0xFF10B981), Color(0xFF06B6D4)],
        badgeLabel: "IPTV",
      );
    } else if (plugin.isHotPic) {
      return _PluginStyleInfo(
        title: "HotPic",
        category: "18+ Adult Content",
        subtitle: "Albums & Video Streams",
        accentColor: const Color(0xFFFF1744),
        iconData: Icons.local_fire_department_rounded,
        isDefault: false,
        badgeGradient: const [Color(0xFFFF1744), Color(0xFFFF8C00)],
        badgeLabel: "18+",
      );
    } else if (plugin.isKamaBaba) {
      return _PluginStyleInfo(
        title: "KamaBaba",
        category: "18+ Adult Cinema",
        subtitle: "Fast Video Player",
        accentColor: const Color(0xFFFF6D00),
        iconData: Icons.play_circle_fill_rounded,
        isDefault: false,
        badgeGradient: const [Color(0xFFFF6D00), Color(0xFFFF3D00)],
        badgeLabel: "18+",
      );
    } else if (plugin.isDesi49) {
      return _PluginStyleInfo(
        title: "Desi49",
        category: "18+ Adult Streams",
        subtitle: "Go Engine Player",
        accentColor: const Color(0xFFE91E63),
        iconData: Icons.bolt_rounded,
        isDefault: false,
        badgeGradient: const [Color(0xFFFF4081), Color(0xFFE91E63)],
        badgeLabel: "18+",
      );

    } else if (plugin.isPornhub) {
      return _PluginStyleInfo(
        title: "Pornhub",
        category: "18+ Adult Videos",
        subtitle: "HD Video Player",
        accentColor: const Color(0xFFFFA31A),
        iconData: Icons.play_circle_fill_rounded,
        isDefault: false,
        badgeGradient: const [Color(0xFFFFA31A), Color(0xFFFF8C00)],
        badgeLabel: "18+",
      );
    } else if (plugin.isXHamster) {
      return _PluginStyleInfo(
        title: "xHamster",
        category: "18+ Adult Videos",
        subtitle: "4K UHD Player",
        accentColor: const Color(0xFFFF2D55),
        iconData: Icons.play_circle_fill_rounded,
        isDefault: false,
        badgeGradient: const [Color(0xFFFF2D55), Color(0xFFC2185B)],
        badgeLabel: "4K 18+",
      );
    } else if (plugin.isPimpbunny) {
      return _PluginStyleInfo(
        title: "PimpBunny",
        category: "18+ Adult Videos",
        subtitle: "HD Video Player",
        accentColor: const Color(0xFFFF1B79),
        iconData: Icons.play_circle_fill_rounded,
        isDefault: false,
        badgeGradient: const [Color(0xFFFF1B79), Color(0xFFFF4081)],
        badgeLabel: "18+",
      );
    } else if (plugin.isPWStudy) {
      return _PluginStyleInfo(
        title: "PW Study",
        category: "Lectures & Courses",
        subtitle: "Education Portal",
        accentColor: const Color(0xFF3B82F6),
        iconData: Icons.school_rounded,
        isDefault: false,
        badgeGradient: const [Color(0xFF3B82F6), Color(0xFF6366F1)],
        badgeLabel: "STUDY",
      );
    } else {
      return _PluginStyleInfo(
        title: plugin.cleanDisplayName,
        category: plugin.categoryGroup,
        subtitle: plugin.author.isNotEmpty ? "by ${plugin.author}" : "Scraper",
        accentColor: const Color(0xFF06B6D4),
        iconData: Icons.extension_rounded,
        isDefault: false,
        badgeGradient: const [Color(0xFF06B6D4), Color(0xFF6366F1)],
        badgeLabel: "EXTENSION",
      );
    }
  }
}

/// Helper model for plugin card presentation
class _PluginStyleInfo {
  final String title;
  final String category;
  final String subtitle;
  final Color accentColor;
  final IconData iconData;
  final bool isDefault;
  final List<Color> badgeGradient;
  final String badgeLabel;

  _PluginStyleInfo({
    required this.title,
    required this.category,
    required this.subtitle,
    required this.accentColor,
    required this.iconData,
    required this.isDefault,
    required this.badgeGradient,
    required this.badgeLabel,
  });
}

/// ── Dedicated "Explore More / Extensions Hub" Card ───────────────────────────
class _ExploreMoreHubCard extends StatelessWidget {
  final ThemeProvider theme;
  final VoidCallback onTap;

  const _ExploreMoreHubCard({
    required this.theme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = !theme.isLightTheme;

    return AnimatedPressable(
      scaleFactor: 0.95,
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
          width: 155,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF151926)
                : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: const Color(0xFF6366F1).withValues(alpha: 0.35),
              width: 1.2,
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                const Color(0xFF6366F1).withValues(alpha: isDark ? 0.16 : 0.08),
                const Color(0xFF8B5CF6).withValues(alpha: isDark ? 0.08 : 0.04),
                isDark ? const Color(0xFF131722) : Colors.white,
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF6366F1).withValues(alpha: 0.08),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Top Action Icon
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.4),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Center(
                  child: Icon(
                    Icons.add_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
              ),

              // Middle text
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    "Explore More",
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: theme.textPrimaryColor,
                      letterSpacing: -0.2,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    "Browse 15+ Extensions, IPTV & Scrapers",
                    style: TextStyle(
                      fontSize: 10,
                      color: theme.textSecondaryColor,
                      fontWeight: FontWeight.w500,
                      height: 1.2,
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),

              // Bottom Button
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                  ),
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.grid_view_rounded,
                      size: 11,
                      color: Colors.white,
                    ),
                    SizedBox(width: 4),
                    Text(
                      "Open Hub",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Spacer(),
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 9,
                      color: Colors.white,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
}
