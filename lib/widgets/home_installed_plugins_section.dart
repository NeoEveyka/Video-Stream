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
import '../views/plugins/mydesi/mydesi_explorer_screen.dart';
import '../views/plugins/pornhub/pornhub_explorer_screen.dart';
import '../views/plugins/xhamster/xhamster_explorer_screen.dart';
import '../views/plugins/pimpbunny/pimpbunny_explorer_screen.dart';
import '../views/plugins/tikporn/tikporn_explorer_screen.dart';
import '../views/plugins/plugin_catalog_screen.dart';
import '../views/plugins/plugins_screen.dart';
import '../views/plugins/vegamovies/vegamovies_explorer_screen.dart';
import '../views/profile/sub_screens/adult_content_settings_screen.dart';
import '../views/study/study_home_screen.dart';
import 'animated_pressable.dart';

/// Professional Home Screen Section showcasing Installed Plugins & Extensions
/// Redesigned with two-tone wavy glass cards matching high-end streaming consoles.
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
        final List<PluginModel> plugins = _getOrderedInstalledPlugins(pluginProv);
        final activeCount = plugins.where((p) => p.isEnabled).length;

        return Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── 1. Structured Section Header ──────────────────────────────
              _buildSectionHeader(context, theme, activeCount),

              const SizedBox(height: 10),

              // ── 2. Horizontal Plugins & Extensions Carousel ───────────────
              SizedBox(
                height: MediaQuery.sizeOf(context).width < 600 ? 208 : 216,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  itemCount: plugins.length + 1, // +1 for "Explore More" Hub card
                  separatorBuilder: (context, index) => const SizedBox(width: 14),
                  itemBuilder: (context, index) {
                    if (index < plugins.length) {
                      final plugin = plugins[index];
                      return _InstalledPluginCard(
                        plugin: plugin,
                        theme: theme,
                        onTap: () => _openPluginPage(context, plugin, pluginProv),
                        onSettingsTap: () => _showPluginOptionsSheet(
                          context,
                          plugin,
                          pluginProv,
                          theme,
                        ),
                      );
                    } else {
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
    final bool hideAdultPlugins = PlaybackSettingsService.hideAdultContent;
    final list = List<PluginModel>.from(
      pluginProv.installedPlugins.where(
        (p) =>
            (!hideAdultPlugins || !p.is18Plus) &&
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

  /// Header with Squircle Icon, Title, Subtitle, and Right Active Status Pill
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
          // Icon Container with purple-indigo gradient
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: const Center(
              child: Icon(
                Icons.extension_rounded,
                color: Colors.white,
                size: 22,
              ),
            ),
          ),
          const SizedBox(width: 12),

          // Titles: Installed Plugins & subtitle
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "Installed Plugins",
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: theme.textPrimaryColor,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  "Streaming engines & direct media sources",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: theme.textSecondaryColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // Active Status Pill (e.g., 🟢 7 Active >)
          AnimatedPressable(
            scaleFactor: 0.94,
            onTap: () => _openPluginsHub(context),
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 5,
              ),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF13221C)
                    : const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: const Color(0xFF10B981).withValues(alpha: 0.3),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF10B981).withValues(alpha: 0.08),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFF10B981),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    "$installedCount Active",
                    style: TextStyle(
                      color: isDark
                          ? const Color(0xFF34D399)
                          : const Color(0xFF047857),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: isDark
                        ? const Color(0xFF34D399)
                        : const Color(0xFF047857),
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
    } else if (plugin.isMydesi) {
      destination = const MydesiExplorerScreen();
    } else if (plugin.isPornhub) {
      destination = const PornhubExplorerScreen();
    } else if (plugin.isXHamster) {
      destination = const XHamsterExplorerScreen();
    } else if (plugin.isPimpbunny) {
      destination = const PimpbunnyExplorerScreen();
    } else if (plugin.isTikPorn) {
      destination = const TikPornExplorerScreen();
    } else if (plugin.isPWStudy) {
      destination = const StudyHomeScreen();
    } else if (plugin.isIptv) {
      destination = const LiveTvScreen();
    } else {
      destination = PluginCatalogScreen(plugin: plugin);
    }

    // 4. Smooth transition
    if (context.mounted) {
      await AppRouter.push(context, destination);
    }
  }

  /// Plugin Quick Actions / Settings Bottom Sheet
  void _showPluginOptionsSheet(
    BuildContext context,
    PluginModel plugin,
    PluginProvider prov,
    ThemeProvider theme,
  ) {
    HapticFeedback.lightImpact();
    final isDark = !theme.isLightTheme;
    final info = _getPluginStyleInfo(plugin);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: theme.cardBgColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(
              color: info.accentColor.withValues(alpha: 0.25),
              width: 1.2,
            ),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Pull Bar
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : Colors.black12,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Plugin Header Details
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [info.accentColor, info.accentColorLight],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: Icon(
                        info.iconData,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          info.title,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: theme.textPrimaryColor,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          "${info.category} • ${info.subtitle}",
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.textSecondaryColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: info.accentColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: info.accentColor.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      plugin.isEnabled ? "ACTIVE" : "INACTIVE",
                      style: TextStyle(
                        color: info.accentColor,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),
              const Divider(height: 1, thickness: 0.8),
              const SizedBox(height: 14),

              // Actions
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: info.accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: info.accentColor,
                  ),
                ),
                title: Text(
                  "Open Engine Explorer",
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: theme.textPrimaryColor,
                  ),
                ),
                subtitle: Text(
                  "Browse streams, trending movies & series",
                  style: TextStyle(
                    fontSize: 11.5,
                    color: theme.textSecondaryColor,
                  ),
                ),
                trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                onTap: () {
                  Navigator.pop(ctx);
                  _openPluginPage(context, plugin, prov);
                },
              ),

              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.power_settings_new_rounded,
                    color: Color(0xFF10B981),
                  ),
                ),
                title: Text(
                  plugin.isEnabled ? "Plugin Enabled" : "Plugin Disabled",
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: theme.textPrimaryColor,
                  ),
                ),
                subtitle: Text(
                  plugin.isEnabled ? "Toggle off to disable this source" : "Toggle on to enable streams",
                  style: TextStyle(
                    fontSize: 11.5,
                    color: theme.textSecondaryColor,
                  ),
                ),
                trailing: Switch(
                  value: plugin.isEnabled,
                  activeThumbColor: info.accentColor,
                  onChanged: (val) async {
                    await prov.togglePlugin(plugin.id, val);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                ),
              ),

              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.tune_rounded,
                    color: Color(0xFF6366F1),
                  ),
                ),
                title: Text(
                  "Manage in Plugins Hub",
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: theme.textPrimaryColor,
                  ),
                ),
                subtitle: Text(
                  "Configure servers, proxy & community catalog",
                  style: TextStyle(
                    fontSize: 11.5,
                    color: theme.textSecondaryColor,
                  ),
                ),
                trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                onTap: () {
                  Navigator.pop(ctx);
                  _openPluginsHub(context);
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

/// ── High-End Two-Tone Wavy Installed Plugin Card ───────────────────────────
class _InstalledPluginCard extends StatelessWidget {
  final PluginModel plugin;
  final ThemeProvider theme;
  final VoidCallback onTap;
  final VoidCallback onSettingsTap;

  const _InstalledPluginCard({
    required this.plugin,
    required this.theme,
    required this.onTap,
    required this.onSettingsTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = !theme.isLightTheme;
    final info = _getPluginStyleInfo(plugin);

    return AnimatedPressable(
      scaleFactor: 0.96,
      borderRadius: BorderRadius.circular(24),
      onTap: onTap,
      child: Container(
        width: 285,
        height: double.infinity,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: info.accentColor.withValues(alpha: isDark ? 0.45 : 0.35),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: info.accentColor.withValues(alpha: isDark ? 0.18 : 0.12),
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Stack(
            children: [
              // ── Layer 1: Dark Header Background with Watermark ──────────
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [info.darkBgStart, info.darkBgEnd],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                ),
              ),

              // Watermark Graphic in Top-Right
              Positioned(
                top: -12,
                right: -12,
                child: Opacity(
                  opacity: 0.10,
                  child: Icon(
                    info.watermarkIcon,
                    size: 105,
                    color: Colors.white,
                  ),
                ),
              ),

              // ── Layer 2: Top Content (Squircle Icon + Text + Badge) ──────
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 96,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Squircle App Icon with Glowing Shadow
                      Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [info.accentColor, info.accentColorLight],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(15),
                          boxShadow: [
                            BoxShadow(
                              color: info.accentColor.withValues(alpha: 0.45),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Center(
                          child: plugin.isMydesi
                              ? Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    RichText(
                                      text: const TextSpan(
                                        children: [
                                          TextSpan(
                                            text: "My",
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w900,
                                              fontSize: 12.5,
                                              letterSpacing: -0.5,
                                            ),
                                          ),
                                          TextSpan(
                                            text: "desi",
                                            style: TextStyle(
                                              color: Color(0xFFFFD54F),
                                              fontWeight: FontWeight.w900,
                                              fontSize: 12.5,
                                              letterSpacing: -0.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0.5),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.4),
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                      child: const Text(
                                        "18+ HD",
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 7.5,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                  ],
                                )
                              : Icon(
                                  info.iconData,
                                  color: Colors.white,
                                  size: 26,
                                ),
                        ),
                      ),
                      const SizedBox(width: 12),

                      // Title & Subtitles
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              info.title,
                              style: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                letterSpacing: -0.2,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2.5),
                            Row(
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: info.accentColor,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    info.category,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: info.accentColorLight,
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
                                fontWeight: FontWeight.w500,
                                color: Colors.white.withValues(alpha: 0.72),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),

                      // Top Right Badge (e.g. ★ DEFAULT)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: info.badgeGradient,
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [
                            BoxShadow(
                              color: info.badgeGradient.first.withValues(alpha: 0.4),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 11,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              info.badgeLabel,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // ── Layer 3: Lower Wave Container (Features + Action Buttons) ──
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                top: 86,
                child: ClipPath(
                  clipper: _SmoothWaveClipper(),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: isDark
                          ? LinearGradient(
                              colors: [
                                theme.cardBgColor,
                                theme.surfaceColor,
                              ],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            )
                          : LinearGradient(
                              colors: [
                                theme.cardBgColor,
                                theme.secondaryBackgroundColor,
                              ],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                    ),
                    padding: const EdgeInsets.fromLTRB(14, 20, 14, 12),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Features row: e.g. ⚡ Fast | 🛡️ Stable | ★ HD Quality
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            Flexible(
                              child: _buildFeatureItem(
                                info.features[0],
                                theme,
                              ),
                            ),
                            Container(
                              width: 1,
                              height: 12,
                              color: theme.glassBorderColor,
                            ),
                            Flexible(
                              child: _buildFeatureItem(
                                info.features[1],
                                theme,
                              ),
                            ),
                            Container(
                              width: 1,
                              height: 12,
                              color: theme.glassBorderColor,
                            ),
                            Flexible(
                              child: _buildFeatureItem(
                                info.features[2],
                                theme,
                              ),
                            ),
                          ],
                        ),

                        // Actions Row: Pill "Open Source" + Settings Gear Icon
                        Row(
                          children: [
                            // Main "Open Source" Button
                            Expanded(
                              child: GestureDetector(
                                onTap: onTap,
                                child: Container(
                                  height: 38,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        info.accentColor,
                                        info.accentColorLight,
                                      ],
                                      begin: Alignment.centerLeft,
                                      end: Alignment.centerRight,
                                    ),
                                    borderRadius: BorderRadius.circular(19),
                                    boxShadow: [
                                      BoxShadow(
                                        color: info.accentColor
                                            .withValues(alpha: 0.35),
                                        blurRadius: 8,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.play_arrow_rounded,
                                        color: Colors.white,
                                        size: 18,
                                      ),
                                      SizedBox(width: 5),
                                      Text(
                                        "Open Source",
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),

                            // Secondary Settings Button
                            GestureDetector(
                              onTap: onSettingsTap,
                              child: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: theme.secondaryBackgroundColor,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: theme.glassBorderColor,
                                    width: 1,
                                  ),
                                ),
                                child: Center(
                                  child: Icon(
                                    Icons.settings_outlined,
                                    size: 18,
                                    color: theme.textPrimaryColor,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFeatureItem(_PluginFeature feature, ThemeProvider theme) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          feature.icon,
          size: 12.5,
          color: feature.color,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            feature.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: theme.textPrimaryColor,
            ),
          ),
        ),
      ],
    );
  }
}

/// Feature highlight item model
class _PluginFeature {
  final IconData icon;
  final String label;
  final Color color;

  const _PluginFeature({
    required this.icon,
    required this.label,
    required this.color,
  });
}

/// Style information model for structured plugin cards
class _PluginStyleInfo {
  final String title;
  final String category;
  final String subtitle;
  final Color accentColor;
  final Color accentColorLight;
  final Color darkBgStart;
  final Color darkBgEnd;
  final IconData iconData;
  final bool isDefault;
  final List<Color> badgeGradient;
  final String badgeLabel;
  final List<_PluginFeature> features;
  final IconData watermarkIcon;

  _PluginStyleInfo({
    required this.title,
    required this.category,
    required this.subtitle,
    required this.accentColor,
    required this.accentColorLight,
    required this.darkBgStart,
    required this.darkBgEnd,
    required this.iconData,
    required this.isDefault,
    required this.badgeGradient,
    required this.badgeLabel,
    required this.features,
    required this.watermarkIcon,
  });
}

/// Smooth S-curve wave clipper separating dark top and light/frosted bottom
class _SmoothWaveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path();
    path.moveTo(0, 14);
    // Dip down smoothly towards center-left
    path.cubicTo(
      size.width * 0.25, 23,
      size.width * 0.45, 21,
      size.width * 0.68, 7,
    );
    // Smooth crest towards right
    path.cubicTo(
      size.width * 0.82, 0,
      size.width * 0.94, 3,
      size.width, 9,
    );
    // Down to bottom-right
    path.lineTo(size.width, size.height);
    // To bottom-left
    path.lineTo(0, size.height);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(CustomClipper<Path> oldClipper) => false;
}

/// Computes styling, colors, category labels, icons & features for plugins
_PluginStyleInfo _getPluginStyleInfo(PluginModel plugin) {
  if (plugin.isHdhub) {
    return _PluginStyleInfo(
      title: "HDHub 4u",
      category: "Bollywood & 4K",
      subtitle: "Latest Movies & Series",
      accentColor: const Color(0xFFE50914),
      accentColorLight: const Color(0xFFFF5252),
      darkBgStart: const Color(0xFF180A0E),
      darkBgEnd: const Color(0xFF280B14),
      iconData: Icons.workspace_premium_rounded,
      isDefault: true,
      badgeGradient: const [Color(0xFFE50914), Color(0xFFFF5252)],
      badgeLabel: "DEFAULT",
      features: const [
        _PluginFeature(
          icon: Icons.bolt_rounded,
          label: "Fast",
          color: Color(0xFFEF4444),
        ),
        _PluginFeature(
          icon: Icons.verified_user_rounded,
          label: "Stable",
          color: Color(0xFF10B981),
        ),
        _PluginFeature(
          icon: Icons.star_rounded,
          label: "HD Quality",
          color: Color(0xFFE50914),
        ),
      ],
      watermarkIcon: Icons.theaters_rounded,
    );
  } else if (plugin.isFrameXTV) {
    return _PluginStyleInfo(
      title: "FrameXTV",
      category: "Cinema & Series",
      subtitle: "Multi-Server & Anime",
      accentColor: const Color(0xFF6366F1),
      accentColorLight: const Color(0xFF38BDF8),
      darkBgStart: const Color(0xFF0D0F26),
      darkBgEnd: const Color(0xFF15183E),
      iconData: Icons.movie_creation_rounded,
      isDefault: true,
      badgeGradient: const [Color(0xFF6366F1), Color(0xFF38BDF8)],
      badgeLabel: "DEFAULT",
      features: const [
        _PluginFeature(
          icon: Icons.bolt_rounded,
          label: "Fast",
          color: Color(0xFF6366F1),
        ),
        _PluginFeature(
          icon: Icons.verified_user_rounded,
          label: "Secure",
          color: Color(0xFF10B981),
        ),
        _PluginFeature(
          icon: Icons.star_rounded,
          label: "Multi-Server",
          color: Color(0xFF6366F1),
        ),
      ],
      watermarkIcon: Icons.movie_filter_rounded,
    );
  } else if (plugin.isWowMovie) {
    return _PluginStyleInfo(
      title: "WowMovie",
      category: "Movies & Series",
      subtitle: "Bollywood & Hollywood",
      accentColor: const Color(0xFFE11D48),
      accentColorLight: const Color(0xFFFB7185),
      darkBgStart: const Color(0xFF1C0A12),
      darkBgEnd: const Color(0xFF2B0E1B),
      iconData: Icons.movie_filter_rounded,
      isDefault: true,
      badgeGradient: const [Color(0xFFE11D48), Color(0xFFFB7185)],
      badgeLabel: "OFFICIAL",
      features: const [
        _PluginFeature(
          icon: Icons.bolt_rounded,
          label: "Fast",
          color: Color(0xFFE11D48),
        ),
        _PluginFeature(
          icon: Icons.verified_user_rounded,
          label: "Stable",
          color: Color(0xFF10B981),
        ),
        _PluginFeature(
          icon: Icons.star_rounded,
          label: "Dual Audio",
          color: Color(0xFFE11D48),
        ),
      ],
      watermarkIcon: Icons.theaters_rounded,
    );
  } else if (plugin.isVegaMovies) {
    return _PluginStyleInfo(
      title: "VegaMovies",
      category: "Dual Audio & 4K",
      subtitle: "Direct Server Streams",
      accentColor: const Color(0xFFF97316),
      accentColorLight: const Color(0xFFFB923C),
      darkBgStart: const Color(0xFF1F1106),
      darkBgEnd: const Color(0xFF2E170A),
      iconData: Icons.hd_rounded,
      isDefault: false,
      badgeGradient: const [Color(0xFFF97316), Color(0xFFFBBF24)],
      badgeLabel: "INSTALLED",
      features: const [
        _PluginFeature(
          icon: Icons.bolt_rounded,
          label: "Fast CDN",
          color: Color(0xFFF97316),
        ),
        _PluginFeature(
          icon: Icons.verified_user_rounded,
          label: "Secure",
          color: Color(0xFF10B981),
        ),
        _PluginFeature(
          icon: Icons.star_rounded,
          label: "4K UHD",
          color: Color(0xFFF97316),
        ),
      ],
      watermarkIcon: Icons.hd_rounded,
    );
  } else if (plugin.isGaiaFlix) {
    return _PluginStyleInfo(
      title: "GaiaFlix",
      category: "Curated Cinema",
      subtitle: "High Bitrate Catalog",
      accentColor: const Color(0xFF8B5CF6),
      accentColorLight: const Color(0xFFA78BFA),
      darkBgStart: const Color(0xFF130D24),
      darkBgEnd: const Color(0xFF1D1438),
      iconData: Icons.video_library_rounded,
      isDefault: false,
      badgeGradient: const [Color(0xFF8B5CF6), Color(0xFFEC4899)],
      badgeLabel: "INSTALLED",
      features: const [
        _PluginFeature(
          icon: Icons.bolt_rounded,
          label: "Lossless",
          color: Color(0xFF8B5CF6),
        ),
        _PluginFeature(
          icon: Icons.verified_user_rounded,
          label: "Curated",
          color: Color(0xFF10B981),
        ),
        _PluginFeature(
          icon: Icons.star_rounded,
          label: "Subtitles",
          color: Color(0xFF8B5CF6),
        ),
      ],
      watermarkIcon: Icons.video_library_rounded,
    );
  } else if (plugin.isIptv) {
    return _PluginStyleInfo(
      title: "Live TV India",
      category: "100+ Live Channels",
      subtitle: "News, Sports & Music",
      accentColor: const Color(0xFF10B981),
      accentColorLight: const Color(0xFF34D399),
      darkBgStart: const Color(0xFF061A14),
      darkBgEnd: const Color(0xFF0A2B20),
      iconData: Icons.live_tv_rounded,
      isDefault: false,
      badgeGradient: const [Color(0xFF10B981), Color(0xFF06B6D4)],
      badgeLabel: "IPTV",
      features: const [
        _PluginFeature(
          icon: Icons.bolt_rounded,
          label: "Live 24/7",
          color: Color(0xFF10B981),
        ),
        _PluginFeature(
          icon: Icons.verified_user_rounded,
          label: "Low Lag",
          color: Color(0xFF10B981),
        ),
        _PluginFeature(
          icon: Icons.star_rounded,
          label: "All Channels",
          color: Color(0xFF10B981),
        ),
      ],
      watermarkIcon: Icons.live_tv_rounded,
    );
  } else if (plugin.isHotPic) {
    return _PluginStyleInfo(
      title: "HotPic",
      category: "18+ Adult Content",
      subtitle: "Albums & Video Streams",
      accentColor: const Color(0xFFFF1744),
      accentColorLight: const Color(0xFFFF5252),
      darkBgStart: const Color(0xFF22070D),
      darkBgEnd: const Color(0xFF2E0911),
      iconData: Icons.local_fire_department_rounded,
      isDefault: false,
      badgeGradient: const [Color(0xFFFF1744), Color(0xFFFF8C00)],
      badgeLabel: "18+",
      features: const [
        _PluginFeature(
          icon: Icons.bolt_rounded,
          label: "Fast",
          color: Color(0xFFFF1744),
        ),
        _PluginFeature(
          icon: Icons.verified_user_rounded,
          label: "Private",
          color: Color(0xFF10B981),
        ),
        _PluginFeature(
          icon: Icons.star_rounded,
          label: "Albums",
          color: Color(0xFFFF1744),
        ),
      ],
      watermarkIcon: Icons.photo_library_rounded,
    );
  } else if (plugin.isKamaBaba) {
    return _PluginStyleInfo(
      title: "KamaBaba",
      category: "18+ Adult Cinema",
      subtitle: "Fast Video Player",
      accentColor: const Color(0xFFFF6D00),
      accentColorLight: const Color(0xFFFF9E80),
      darkBgStart: const Color(0xFF1F0D03),
      darkBgEnd: const Color(0xFF2D1204),
      iconData: Icons.play_circle_fill_rounded,
      isDefault: false,
      badgeGradient: const [Color(0xFFFF6D00), Color(0xFFFF3D00)],
      badgeLabel: "18+",
      features: const [
        _PluginFeature(
          icon: Icons.bolt_rounded,
          label: "Fast",
          color: Color(0xFFFF6D00),
        ),
        _PluginFeature(
          icon: Icons.verified_user_rounded,
          label: "Private",
          color: Color(0xFF10B981),
        ),
        _PluginFeature(
          icon: Icons.star_rounded,
          label: "HD Videos",
          color: Color(0xFFFF6D00),
        ),
      ],
      watermarkIcon: Icons.play_circle_fill_rounded,
    );
  } else if (plugin.isDesi49) {
    return _PluginStyleInfo(
      title: "Desi49",
      category: "18+ Adult Streams",
      subtitle: "Go Engine Player",
      accentColor: const Color(0xFFE91E63),
      accentColorLight: const Color(0xFFF48FB1),
      darkBgStart: const Color(0xFF200713),
      darkBgEnd: const Color(0xFF2D091B),
      iconData: Icons.bolt_rounded,
      isDefault: false,
      badgeGradient: const [Color(0xFFFF4081), Color(0xFFE91E63)],
      badgeLabel: "18+",
      features: const [
        _PluginFeature(
          icon: Icons.bolt_rounded,
          label: "Fast",
          color: Color(0xFFE91E63),
        ),
        _PluginFeature(
          icon: Icons.verified_user_rounded,
          label: "Private",
          color: Color(0xFF10B981),
        ),
        _PluginFeature(
          icon: Icons.star_rounded,
          label: "Direct Go",
          color: Color(0xFFE91E63),
        ),
      ],
      watermarkIcon: Icons.bolt_rounded,
    );
  } else if (plugin.isMydesi) {
    return _PluginStyleInfo(
      title: "Mydesi",
      category: "18+ Adult Streams",
      subtitle: "HD MMS & Desi Clips",
      accentColor: const Color(0xFFE11D48),
      accentColorLight: const Color(0xFFFB7185),
      darkBgStart: const Color(0xFF1E0A12),
      darkBgEnd: const Color(0xFF2C0D1A),
      iconData: Icons.local_fire_department_rounded,
      isDefault: false,
      badgeGradient: const [Color(0xFFE11D48), Color(0xFFBE123C)],
      badgeLabel: "18+ DESI",
      features: const [
        _PluginFeature(
          icon: Icons.bolt_rounded,
          label: "Fast",
          color: Color(0xFFE11D48),
        ),
        _PluginFeature(
          icon: Icons.verified_user_rounded,
          label: "Private",
          color: Color(0xFF10B981),
        ),
        _PluginFeature(
          icon: Icons.star_rounded,
          label: "HD 1080p",
          color: Color(0xFFE11D48),
        ),
      ],
      watermarkIcon: Icons.local_fire_department_rounded,
    );
  } else if (plugin.isPornhub) {
    return _PluginStyleInfo(
      title: "Pornhub",
      category: "18+ Adult Videos",
      subtitle: "HD Video Player",
      accentColor: const Color(0xFFFFA31A),
      accentColorLight: const Color(0xFFFFC04D),
      darkBgStart: const Color(0xFF1C1304),
      darkBgEnd: const Color(0xFF2B1C06),
      iconData: Icons.play_circle_fill_rounded,
      isDefault: false,
      badgeGradient: const [Color(0xFFFFA31A), Color(0xFFFF8C00)],
      badgeLabel: "18+",
      features: const [
        _PluginFeature(
          icon: Icons.bolt_rounded,
          label: "Fast",
          color: Color(0xFFFFA31A),
        ),
        _PluginFeature(
          icon: Icons.verified_user_rounded,
          label: "Private",
          color: Color(0xFF10B981),
        ),
        _PluginFeature(
          icon: Icons.star_rounded,
          label: "HD 1080p",
          color: Color(0xFFFFA31A),
        ),
      ],
      watermarkIcon: Icons.play_circle_fill_rounded,
    );
  } else if (plugin.isXHamster) {
    return _PluginStyleInfo(
      title: "xHamster",
      category: "18+ Adult Videos",
      subtitle: "4K UHD Player",
      accentColor: const Color(0xFFFF2D55),
      accentColorLight: const Color(0xFFFF6482),
      darkBgStart: const Color(0xFF20060E),
      darkBgEnd: const Color(0xFF2E0915),
      iconData: Icons.play_circle_fill_rounded,
      isDefault: false,
      badgeGradient: const [Color(0xFFFF2D55), Color(0xFFC2185B)],
      badgeLabel: "4K 18+",
      features: const [
        _PluginFeature(
          icon: Icons.bolt_rounded,
          label: "Fast",
          color: Color(0xFFFF2D55),
        ),
        _PluginFeature(
          icon: Icons.verified_user_rounded,
          label: "Private",
          color: Color(0xFF10B981),
        ),
        _PluginFeature(
          icon: Icons.star_rounded,
          label: "4K UHD",
          color: Color(0xFFFF2D55),
        ),
      ],
      watermarkIcon: Icons.play_circle_fill_rounded,
    );
  } else if (plugin.isPimpbunny) {
    return _PluginStyleInfo(
      title: "PimpBunny",
      category: "18+ Adult Videos",
      subtitle: "HD Video Player",
      accentColor: const Color(0xFFFF1B79),
      accentColorLight: const Color(0xFFFF5299),
      darkBgStart: const Color(0xFF220512),
      darkBgEnd: const Color(0xFF31071B),
      iconData: Icons.play_circle_fill_rounded,
      isDefault: false,
      badgeGradient: const [Color(0xFFFF1B79), Color(0xFFFF4081)],
      badgeLabel: "18+",
      features: const [
        _PluginFeature(
          icon: Icons.bolt_rounded,
          label: "Fast",
          color: Color(0xFFFF1B79),
        ),
        _PluginFeature(
          icon: Icons.verified_user_rounded,
          label: "Private",
          color: Color(0xFF10B981),
        ),
        _PluginFeature(
          icon: Icons.star_rounded,
          label: "Direct HD",
          color: Color(0xFFFF1B79),
        ),
      ],
      watermarkIcon: Icons.play_circle_fill_rounded,
    );
  } else if (plugin.isPWStudy) {
    return _PluginStyleInfo(
      title: "PW Study",
      category: "Lectures & Courses",
      subtitle: "Education Portal",
      accentColor: const Color(0xFF3B82F6),
      accentColorLight: const Color(0xFF60A5FA),
      darkBgStart: const Color(0xFF09142A),
      darkBgEnd: const Color(0xFF102044),
      iconData: Icons.school_rounded,
      isDefault: false,
      badgeGradient: const [Color(0xFF3B82F6), Color(0xFF6366F1)],
      badgeLabel: "STUDY",
      features: const [
        _PluginFeature(
          icon: Icons.bolt_rounded,
          label: "Lectures",
          color: Color(0xFF3B82F6),
        ),
        _PluginFeature(
          icon: Icons.verified_user_rounded,
          label: "Notes",
          color: Color(0xFF10B981),
        ),
        _PluginFeature(
          icon: Icons.star_rounded,
          label: "Batches",
          color: Color(0xFF3B82F6),
        ),
      ],
      watermarkIcon: Icons.school_rounded,
    );
  } else {
    return _PluginStyleInfo(
      title: plugin.cleanDisplayName,
      category: plugin.categoryGroup,
      subtitle: plugin.author.isNotEmpty ? "by ${plugin.author}" : "Scraper",
      accentColor: const Color(0xFF06B6D4),
      accentColorLight: const Color(0xFF67E8F9),
      darkBgStart: const Color(0xFF06181C),
      darkBgEnd: const Color(0xFF0C242A),
      iconData: Icons.extension_rounded,
      isDefault: false,
      badgeGradient: const [Color(0xFF06B6D4), Color(0xFF6366F1)],
      badgeLabel: "EXTENSION",
      features: const [
        _PluginFeature(
          icon: Icons.bolt_rounded,
          label: "Fast",
          color: Color(0xFF06B6D4),
        ),
        _PluginFeature(
          icon: Icons.verified_user_rounded,
          label: "Verified",
          color: Color(0xFF10B981),
        ),
        _PluginFeature(
          icon: Icons.star_rounded,
          label: "Direct",
          color: Color(0xFF06B6D4),
        ),
      ],
      watermarkIcon: Icons.extension_rounded,
    );
  }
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
      scaleFactor: 0.96,
      borderRadius: BorderRadius.circular(24),
      onTap: onTap,
      child: Container(
        width: 285,
        height: double.infinity,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: const Color(0xFF6366F1).withValues(alpha: isDark ? 0.45 : 0.35),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF6366F1).withValues(alpha: isDark ? 0.18 : 0.12),
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Stack(
            children: [
              // Dark Top Section Background
              Positioned.fill(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF140F2D), Color(0xFF22164A)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                ),
              ),

              // Watermark
              const Positioned(
                top: -12,
                right: -12,
                child: Opacity(
                  opacity: 0.10,
                  child: Icon(
                    Icons.travel_explore_rounded,
                    size: 105,
                    color: Colors.white,
                  ),
                ),
              ),

              // Top Content
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 96,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(15),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF6366F1).withValues(alpha: 0.45),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Icon(
                            Icons.grid_view_rounded,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text(
                              "Plugins Store",
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 2.5),
                            Row(
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Color(0xFF8B5CF6),
                                  ),
                                ),
                                const SizedBox(width: 5),
                                const Text(
                                  "Community Hub",
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFA78BFA),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              "15+ Scrapers & Extensions",
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                                color: Colors.white.withValues(alpha: 0.72),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          "HUB",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Lower Wave Section
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                top: 86,
                child: ClipPath(
                  clipper: _SmoothWaveClipper(),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: isDark
                          ? LinearGradient(
                              colors: [
                                theme.cardBgColor,
                                theme.surfaceColor,
                              ],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            )
                          : LinearGradient(
                              colors: [
                                theme.cardBgColor,
                                theme.secondaryBackgroundColor,
                              ],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                    ),
                    padding: const EdgeInsets.fromLTRB(14, 20, 14, 12),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Features row
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            Flexible(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.bolt_rounded,
                                    size: 12.5,
                                    color: Color(0xFF6366F1),
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      "Fast Setup",
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: theme.textPrimaryColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              width: 1,
                              height: 12,
                              color: theme.glassBorderColor,
                            ),
                            Flexible(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.verified_user_rounded,
                                    size: 12.5,
                                    color: Color(0xFF10B981),
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      "100% Free",
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: theme.textPrimaryColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              width: 1,
                              height: 12,
                              color: theme.glassBorderColor,
                            ),
                            Flexible(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.star_rounded,
                                    size: 12.5,
                                    color: Color(0xFF8B5CF6),
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      "Verified",
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: theme.textPrimaryColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        // Action Button
                        GestureDetector(
                          onTap: onTap,
                          child: Container(
                            height: 38,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                              ),
                              borderRadius: BorderRadius.circular(19),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.travel_explore_rounded,
                                  color: Colors.white,
                                  size: 17,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  "Explore All Plugins",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                  ),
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
            ],
          ),
        ),
      ),
    );
  }
}
