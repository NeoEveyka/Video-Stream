import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/link_model.dart';
import '../models/plugin_model.dart';
import '../models/hd_media_model.dart';
import '../models/framextv_model.dart';
import '../models/pimpbunny_model.dart';
import '../models/tikporn_model.dart';
import '../providers/hd_movies_provider.dart';
import '../providers/plugin_provider.dart';
import '../services/plugin_service.dart';
import '../services/framextv_service.dart';
import '../services/pimpbunny_service.dart';
import '../services/tikporn_service.dart';
import '../utils/constants.dart';
import '../views/plugins/tikporn/widgets/tikporn_reels_player_screen.dart';
import '../views/player/video_player_screen.dart';
import '../views/plugins/hotpic/hotpic_album_detail_screen.dart';

/// Centralized Helper to identify plugins for shared media, enforce plugin installation
/// and execute native playback exactly as if played directly inside the source plugin.
class PluginPlaybackHelper {
  PluginPlaybackHelper._();

  /// 1. Detect which Plugin owns a given piece of media
  static PluginModel? detectPlugin({
    required String url,
    String? linkId,
    String? category,
    String? title,
    Map<String, dynamic>? extra,
  }) {
    final cleanUrl = url.toLowerCase().trim();
    final cleanId = (linkId ?? '').toLowerCase().trim();
    final cleanCat = (category ?? '').toLowerCase().trim();
    final cleanTitle = (title ?? '').toLowerCase().trim();
    final extraPluginId = extra?['pluginId']?.toString();

    // 1a. Explicit pluginId match
    if (extraPluginId != null && extraPluginId.isNotEmpty) {
      final available = PluginService.instance.getAvailablePlugins();
      final match = available.where((p) => p.id == extraPluginId).firstOrNull;
      if (match != null) return match;
    }

    // 1b. Check Link ID patterns
    if (cleanId.startsWith('hd_') || cleanId.contains('hdhub')) {
      return PluginService.hdhub4uOfficialPlugin;
    }
    if (cleanId.startsWith('framextv_') || cleanId.contains('framextv')) {
      return PluginService.framextvOfficialPlugin;
    }
    if (cleanId.startsWith('wowmovie_') || cleanId.contains('wowmovie')) {
      return PluginService.wowmovieOfficialPlugin;
    }
    if (cleanId.startsWith('vm_') || cleanId.contains('vegamovie')) {
      return PluginService.vegamoviesOfficialPlugin;
    }
    if (cleanId.startsWith('gaiaflix_') ||
        cleanId.startsWith('gaia_') ||
        cleanId.contains('gaiaflix')) {
      return PluginService.gaiaflixOfficialPlugin;
    }
    if (cleanId.startsWith('desi49_') || cleanId.contains('desi49')) {
      return PluginService.desi49OfficialPlugin;
    }
    if (cleanId.startsWith('mydesi_') || cleanId.contains('mydesi')) {
      return PluginService.mydesiOfficialPlugin;
    }
    if (cleanId.startsWith('hotpic_') ||
        cleanId.startsWith('hp_') ||
        cleanId.contains('hotpic')) {
      return PluginService.hotpicOfficialPlugin;
    }
    if (cleanId.startsWith('kamababa_') ||
        cleanId.startsWith('kb_') ||
        cleanId.contains('kamababa')) {
      return PluginService.kamababaOfficialPlugin;
    }
    if (cleanId.startsWith('pimpbunny_') ||
        cleanId.startsWith('pb_') ||
        cleanId.contains('pimpbunny')) {
      return PluginService.pimpbunnyOfficialPlugin;
    }
    if (cleanId.startsWith('tikporn_') ||
        cleanId.startsWith('tp_') ||
        cleanId.contains('tikporn')) {
      return PluginService.tikpornOfficialPlugin;
    }
    if (cleanId.startsWith('pornhub_') ||
        cleanId.startsWith('ph_') ||
        cleanId.contains('pornhub')) {
      return PluginService.pornhubOfficialPlugin;
    }
    if (cleanId.startsWith('xhamster_') ||
        cleanId.startsWith('xh_') ||
        cleanId.contains('xhamster')) {
      return PluginService.xhamsterOfficialPlugin;
    }
    if (cleanId.startsWith('ia_') ||
        cleanId.startsWith('archive_') ||
        cleanId.contains('archiveorg')) {
      return PluginService.archiveorgOfficialPlugin;
    }
    if (cleanId.startsWith('dm_') ||
        cleanId.startsWith('dailymotion_') ||
        cleanId.contains('dailymotion')) {
      return PluginService.dailymotionOfficialPlugin;
    }
    if (cleanId.startsWith('pw_') ||
        cleanId.contains('pwstudy') ||
        cleanId.contains('pw_study')) {
      return PluginService.pwStudyOfficialPlugin;
    }
    if (cleanId.startsWith('livetv_') ||
        cleanId.startsWith('channel_') ||
        cleanId.contains('iptv')) {
      return PluginService.livetvOfficialPlugin;
    }

    // 1c. Check URL domain signatures
    if (cleanUrl.contains('hdhub4u') ||
        cleanUrl.contains('hubdrive') ||
        cleanUrl.contains('hubcloud') ||
        cleanUrl.contains('hubstream') ||
        cleanUrl.contains('4khdhub') ||
        cleanUrl.contains('r2.cloudflarestorage.com/hub/')) {
      return PluginService.hdhub4uOfficialPlugin;
    }

    if (cleanUrl.contains('framextv') ||
        cleanUrl.contains('dragonballzfans') ||
        cleanUrl.contains('fcxmb') ||
        cleanUrl.contains('films365')) {
      return PluginService.framextvOfficialPlugin;
    }

    if (cleanUrl.contains('wowmovie') ||
        cleanUrl.contains('ultrashow.club') ||
        cleanUrl.contains('nxsha.space') ||
        cleanUrl.contains('modiplay.xyz') ||
        cleanUrl.contains('vidout.pages.dev') ||
        cleanUrl.contains('fmov.my') ||
        cleanUrl.contains('bingr.one') ||
        cleanUrl.contains('vidbolt.xyz') ||
        cleanUrl.contains('vidrift.net')) {
      return PluginService.wowmovieOfficialPlugin;
    }

    if (cleanUrl.contains('vegamovies') ||
        cleanUrl.contains('nexdrive') ||
        cleanUrl.contains('fast-dl')) {
      return PluginService.vegamoviesOfficialPlugin;
    }

    if (cleanUrl.contains('gaiaflix')) {
      return PluginService.gaiaflixOfficialPlugin;
    }

    if (cleanUrl.contains('desi49')) {
      return PluginService.desi49OfficialPlugin;
    }

    if (cleanUrl.contains('mydesi') || cleanUrl.contains('p4455.com')) {
      return PluginService.mydesiOfficialPlugin;
    }

    if (cleanUrl.contains('hotpic')) {
      return PluginService.hotpicOfficialPlugin;
    }

    if (cleanUrl.contains('kamababa')) {
      return PluginService.kamababaOfficialPlugin;
    }

    if (cleanUrl.contains('pimpbunny')) {
      return PluginService.pimpbunnyOfficialPlugin;
    }

    if (cleanUrl.contains('tik.porn') || cleanUrl.contains('tikporn')) {
      return PluginService.tikpornOfficialPlugin;
    }

    if (cleanUrl.contains('pornhub')) {
      return PluginService.pornhubOfficialPlugin;
    }

    if (cleanUrl.contains('xhamster')) {
      return PluginService.xhamsterOfficialPlugin;
    }

    if (cleanUrl.contains('archive.org')) {
      return PluginService.archiveorgOfficialPlugin;
    }

    if (cleanUrl.contains('dailymotion.com') || cleanUrl.contains('dai.ly')) {
      return PluginService.dailymotionOfficialPlugin;
    }

    if (cleanUrl.contains('pwthor.live') ||
        cleanUrl.contains('physicswallah.live') ||
        cleanUrl.contains('pw.live')) {
      return PluginService.pwStudyOfficialPlugin;
    }

    // 1d. Check Category & Title context
    if (cleanCat.contains('hdhub') || cleanTitle.contains('hdhub')) {
      return PluginService.hdhub4uOfficialPlugin;
    }
    if (cleanCat.contains('framextv') || cleanTitle.contains('framextv')) {
      return PluginService.framextvOfficialPlugin;
    }
    if (cleanCat.contains('wowmovie') || cleanTitle.contains('wowmovie')) {
      return PluginService.wowmovieOfficialPlugin;
    }
    if (cleanCat.contains('mydesi') || cleanTitle.contains('mydesi')) {
      return PluginService.mydesiOfficialPlugin;
    }
    if (cleanCat.contains('dailymotion') || cleanTitle.contains('dailymotion')) {
      return PluginService.dailymotionOfficialPlugin;
    }
    if (cleanCat.contains('archive.org') ||
        cleanCat == 'public domain / archive') {
      return PluginService.archiveorgOfficialPlugin;
    }

    // 1e. General scan across all loaded plugins
    for (final p in PluginService.instance.getAvailablePlugins()) {
      for (final domain in p.supportedDomains) {
        final cleanDomain = domain.toLowerCase().trim();
        if (cleanDomain.isNotEmpty && cleanUrl.contains(cleanDomain)) {
          return p;
        }
      }
    }

    return null;
  }

  /// 2. Check if plugin is active; if not, show an intuitive BottomSheet prompt asking user to install.
  /// Returns `true` if plugin is ready to use, `false` if user dismissed or cancelled.
  static Future<bool> checkAndPromptPluginInstallation(
    BuildContext context,
    PluginModel plugin,
  ) async {
    final pluginService = PluginService.instance;
    if (pluginService.isPluginActive(plugin.id)) {
      return true; // Already installed and enabled!
    }

    // Prompt user to install / enable plugin
    final installed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) {
        bool isInstalling = false;
        String? installError;

        return StatefulBuilder(
          builder: (context, setModalState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Handle Bar
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.glassBorder,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Plugin Icon & Badge
                    Row(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFE50914), Color(0xFFFF5252)],
                            ),
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(
                                  0xFFE50914,
                                ).withValues(alpha: 0.35),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.extension_rounded,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                plugin.name,
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                "Plugin Required for Playback • v${plugin.version}",
                                style: TextStyle(
                                  color: AppColors.primaryLight,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Explanation
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.cardBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.glassBorder),
                      ),
                      child: Text(
                        "Yeh movie/video ${plugin.name} plugin se share ki gayi hai.\n\nIs video ko direct high-speed mein play karne ke liye ${plugin.name} plugin install hona zaroori hai. Install karne ke baad video turant play ho jayegi.",
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                          height: 1.45,
                        ),
                      ),
                    ),
                    if (installError != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.error.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: AppColors.error.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          installError!,
                          style: const TextStyle(
                            color: AppColors.error,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),

                    // Action Buttons
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: isInstalling
                                ? null
                                : () => Navigator.pop(sheetCtx, false),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.textSecondary,
                              side: BorderSide(color: AppColors.glassBorder),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text("Cancel"),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton(
                            onPressed: isInstalling
                                ? null
                                : () async {
                                    setModalState(() {
                                      isInstalling = true;
                                      installError = null;
                                    });
                                    HapticFeedback.mediumImpact();
                                    try {
                                      final pluginProv = sheetCtx
                                          .read<PluginProvider>();
                                      final ok = await pluginProv.installPlugin(
                                        plugin,
                                      );
                                      if (!ok) {
                                        if (sheetCtx.mounted) {
                                          setModalState(() {
                                            isInstalling = false;
                                            installError =
                                                'Failed to install ${plugin.name}. Please try again.';
                                          });
                                          ScaffoldMessenger.maybeOf(
                                            sheetCtx,
                                          )?.showSnackBar(
                                            SnackBar(
                                              content: Text(installError!),
                                              backgroundColor: AppColors.error,
                                              behavior:
                                                  SnackBarBehavior.floating,
                                            ),
                                          );
                                        }
                                        return;
                                      }
                                      if (sheetCtx.mounted) {
                                        Navigator.pop(sheetCtx, true);
                                      }
                                    } catch (e) {
                                      debugPrint(
                                        'Plugin installation error (${plugin.id}): $e',
                                      );
                                      if (sheetCtx.mounted) {
                                        setModalState(() {
                                          isInstalling = false;
                                          installError =
                                              'Failed to install ${plugin.name}. Please try again.';
                                        });
                                        ScaffoldMessenger.maybeOf(
                                          sheetCtx,
                                        )?.showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Install error: ${e.toString()}',
                                            ),
                                            backgroundColor: AppColors.error,
                                            behavior:
                                                SnackBarBehavior.floating,
                                          ),
                                        );
                                      }
                                    }
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFE50914),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              elevation: 4,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: isInstalling
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.download_rounded, size: 18),
                                      SizedBox(width: 6),
                                      Text(
                                        "Install & Play Now",
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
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
      },
    );

    return installed == true;
  }

  /// 3. Executes Native Playback EXACTLY as if played inside the Source Plugin
  static Future<void> playSharedMedia(
    BuildContext context, {
    required LinkModel link,
    Map<String, dynamic>? extra,
  }) async {
    HapticFeedback.lightImpact();

    final cleanOriginalUrl =
        (extra?['originalUrl']?.toString() ?? link.originalUrl).trim();
    final lowerOriginalUrl = cleanOriginalUrl.toLowerCase();
    final effectiveLinkId = (extra?['linkId']?.toString() ?? link.id).trim();
    final lowerLinkId = effectiveLinkId.toLowerCase();

    // 1. Identify which plugin this video belongs to
    final plugin = detectPlugin(
      url: cleanOriginalUrl.isNotEmpty ? cleanOriginalUrl : link.originalUrl,
      linkId: effectiveLinkId.isNotEmpty ? effectiveLinkId : link.id,
      category: link.category,
      title: link.title,
      extra: extra,
    );

    // 2. If it belongs to a plugin, verify installation status
    if (plugin != null) {
      final ready = await checkAndPromptPluginInstallation(context, plugin);
      if (!ready || !context.mounted) return;
    }

    // 3. Play EXACTLY as inside the plugin!

    // ─── Playback Path 0: HotPic Album Detail Screen ───────────────────────
    final isHotpicAlbum =
        (extra?['shareType']?.toString() == 'hotpic_album') ||
        (extra?['shareType']?.toString() == 'album') ||
        link.category.toLowerCase() == 'hotpic album' ||
        link.category.toLowerCase() == 'album' ||
        lowerOriginalUrl.contains('/album/') ||
        (lowerOriginalUrl.contains('hotpic') &&
            lowerOriginalUrl.contains('album')) ||
        lowerLinkId.startsWith('hotpic_album_');

    if (isHotpicAlbum &&
        (lowerOriginalUrl.contains('hotpic') ||
            lowerLinkId.contains('hotpic') ||
            (plugin?.isHotPic ?? false) ||
            lowerOriginalUrl.contains('/album/'))) {
      if (!context.mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => HotPicAlbumDetailScreen(
            albumUrlOrId: cleanOriginalUrl,
            initialTitle: link.title,
            initialCoverUrl: link.thumbnailUrl.isNotEmpty
                ? link.thumbnailUrl
                : null,
          ),
        ),
      );
      return;
    }

    // ─── Playback Path A: HDHub4u ──────────────────────────────────────────
    final isHd =
        (plugin?.isHdhub ?? false) ||
        lowerLinkId.startsWith('hd_') ||
        lowerOriginalUrl.contains('hubdrive') ||
        lowerOriginalUrl.contains('hubcloud') ||
        lowerOriginalUrl.contains('hdhub4u') ||
        lowerOriginalUrl.contains('4khdhub') ||
        lowerOriginalUrl.contains('hubstream');

    if (isHd) {
      final hdProvider = context.read<HdMoviesProvider>();

      // Try finding the exact movie in HDHub catalog
      if (hdProvider.catalog.isEmpty) {
        try {
          await hdProvider.loadCatalog();
        } catch (e) {
          debugPrint('PluginPlaybackHelper: HDHub catalog preload failed: $e');
        }
      }

      HdMediaItem? matchedItem;
      if (extra?['hdMediaItem'] != null && extra!['hdMediaItem'] is Map) {
        try {
          matchedItem = HdMediaItem.fromJson(
            Map<String, dynamic>.from(extra['hdMediaItem']),
          );
        } catch (e) {
          debugPrint('PluginPlaybackHelper: failed to parse hdMediaItem: $e');
        }
      }

      matchedItem ??= hdProvider.catalog
          .where(
            (m) =>
                effectiveLinkId.contains(m.id) ||
                m.title.toLowerCase().contains(link.title.toLowerCase()) ||
                link.title.toLowerCase().contains(m.title.toLowerCase()),
          )
          .firstOrNull;

      // If still not matched, synthesize clean item so full player features work
      matchedItem ??= HdMediaItem(
        id: effectiveLinkId
            .replaceFirst(RegExp(r'^hd_', caseSensitive: false), '')
            .replaceFirst(RegExp(r'_\d+$'), ''),
        title: link.title,
        category: link.category.isNotEmpty ? link.category : 'Bollywood',
        posterUrl: link.thumbnailUrl,
        postUrl: cleanOriginalUrl,
        qualities:
            (lowerOriginalUrl.contains('hubdrive') ||
                lowerOriginalUrl.contains('hubcloud'))
            ? [
                HdQualityOption(
                  quality: 'HD Stream',
                  url: cleanOriginalUrl,
                  size: link.duration ?? '',
                  audio: 'Original',
                  sourceName: 'HubDrive / HubCloud',
                ),
              ]
            : const [],
      );

      // CRITICAL: If qualities are empty (because it was shared via postUrl from Home or Plugin page),
      // resolve the post details now so matchedItem has real HubDrive/HubCloud links!
      HdMediaItem resolvedItem = matchedItem;
      bool hdPreResolveFailed = false;
      if (resolvedItem.qualities.isEmpty && !resolvedItem.isSeries) {
        try {
          final detailed = await hdProvider.getOrFetchMediaDetails(resolvedItem);
          resolvedItem = detailed;
        } catch (e) {
          hdPreResolveFailed = true;
          debugPrint(
            'PluginPlaybackHelper: HDHub pre-resolution failed for ${resolvedItem.postUrl}: $e',
          );
        }
      }

      matchedItem = resolvedItem;
      final finalItem = resolvedItem;
      final primaryStream =
          (finalItem.qualities.isNotEmpty &&
              !lowerOriginalUrl.contains('hubdrive') &&
              !lowerOriginalUrl.contains('hubcloud'))
          ? finalItem.qualities.first.url
          : cleanOriginalUrl;

      if (primaryStream.isEmpty &&
          finalItem.qualities.isEmpty &&
          !finalItem.isSeries) {
        if (context.mounted) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: Text(
                'Unable to resolve HDHub4u stream link. Please try again.',
              ),
              backgroundColor: AppColors.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }

      if (hdPreResolveFailed && context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text(
              'Could not pre-load HD qualities; attempting fallback stream.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }

      final cleanLink = link.copyWith(
        id: lowerLinkId.startsWith('hd_')
            ? effectiveLinkId
            : 'hd_${finalItem.id}',
        userId: 'system_hd_movies',
        userName: 'HD Hub Movies',
        originalUrl: primaryStream,
      );

      if (!context.mounted) return;
      Navigator.push(
        context,
        VideoPlayerScreen.route(
          link: cleanLink,
          hdMediaItem: matchedItem,
          isTempPlayback: true,
        ),
      );
      return;
    }

    // ─── Playback Path B: FrameXTV ─────────────────────────────────────────
    final isFrameX =
        (plugin?.isFrameXTV ?? false) ||
        lowerLinkId.startsWith('framextv_') ||
        lowerOriginalUrl.contains('framextv');

    if (isFrameX) {
      final tmdbMatch = RegExp(
        r'(?:framextv_|/(?:movie|tv)/|[?&]id=)(\d+)',
        caseSensitive: false,
      ).firstMatch('$effectiveLinkId $cleanOriginalUrl');
      final tmdbId = tmdbMatch != null
          ? int.tryParse(tmdbMatch.group(1)!)
          : null;
      final isTv =
          lowerOriginalUrl.contains('/tv/') ||
          link.category.toLowerCase().contains('series');

      FrameXTVItem? fxItem;
      if (extra?['frameXTVItem'] != null && extra!['frameXTVItem'] is Map) {
        try {
          fxItem = FrameXTVItem.fromJson(
            Map<String, dynamic>.from(extra['frameXTVItem']),
          );
        } catch (e) {
          debugPrint('PluginPlaybackHelper: failed to parse frameXTVItem: $e');
        }
      }

      bool fxPreResolveFailed = false;
      if (fxItem == null && tmdbId != null) {
        try {
          fxItem = await FrameXTVService.instance.fetchItemDetails(
            id: tmdbId,
            mediaType: isTv ? 'tv' : 'movie',
          );
        } catch (e) {
          fxPreResolveFailed = true;
          debugPrint(
            'PluginPlaybackHelper: FrameXTV pre-resolution failed for tmdbId=$tmdbId: $e',
          );
        }
      }

      if (fxItem == null && cleanOriginalUrl.isEmpty) {
        if (context.mounted) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: Text('Unable to load FrameXTV stream details.'),
              backgroundColor: AppColors.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }

      if (fxPreResolveFailed && context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text(
              'Could not load FrameXTV metadata; opening fallback player.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }

      final cleanLink = link.copyWith(
        id: lowerLinkId.startsWith('framextv_')
            ? effectiveLinkId
            : 'framextv_${tmdbId ?? 0}',
        originalUrl: cleanOriginalUrl,
      );

      if (!context.mounted) return;
      Navigator.push(
        context,
        VideoPlayerScreen.route(
          link: cleanLink,
          frameXtvItem: fxItem,
          isTempPlayback: true,
        ),
      );
      return;
    }

    // ─── Playback Path C: WowMovie ─────────────────────────────────────────
    final isWow =
        (plugin?.isWowMovie ?? false) ||
        lowerLinkId.startsWith('wowmovie_') ||
        lowerOriginalUrl.contains('wowmovie') ||
        lowerOriginalUrl.contains('ultrashow.club') ||
        lowerOriginalUrl.contains('nxsha.space') ||
        lowerOriginalUrl.contains('modiplay.xyz') ||
        lowerOriginalUrl.contains('vidout.pages.dev') ||
        lowerOriginalUrl.contains('fmov.my') ||
        lowerOriginalUrl.contains('bingr.one') ||
        lowerOriginalUrl.contains('vidbolt.xyz') ||
        lowerOriginalUrl.contains('vidrift.net');

    if (isWow) {
      final cleanLink = link.copyWith(
        id: lowerLinkId.startsWith('wowmovie_')
            ? effectiveLinkId
            : 'wowmovie_${DateTime.now().millisecondsSinceEpoch}',
        originalUrl: cleanOriginalUrl,
      );

      if (!context.mounted) return;
      Navigator.push(
        context,
        VideoPlayerScreen.route(link: cleanLink, isTempPlayback: true),
      );
      return;
    }

    // ─── Playback Path D: VegaMovies ───────────────────────────────────────
    final isVega =
        (plugin?.isVegaMovies ?? false) ||
        lowerLinkId.startsWith('vm_') ||
        lowerOriginalUrl.contains('vegamovies') ||
        lowerOriginalUrl.contains('nexdrive') ||
        lowerOriginalUrl.contains('fast-dl');

    if (isVega) {
      final cleanLink = link.copyWith(
        id: lowerLinkId.startsWith('vm_')
            ? effectiveLinkId
            : 'vm_${DateTime.now().millisecondsSinceEpoch}',
        originalUrl: cleanOriginalUrl,
      );

      if (!context.mounted) return;
      Navigator.push(
        context,
        VideoPlayerScreen.route(link: cleanLink, isTempPlayback: true),
      );
      return;
    }

    // ─── Playback Path E: Dedicated Plugin Handlers (PimpBunny, Desi49, KamaBaba, Mydesi, etc.) ───
    String finalId = effectiveLinkId;
    if (plugin != null) {
      if (plugin.isDesi49 && !lowerLinkId.startsWith('desi49_')) {
        finalId = 'desi49_$finalId';
      } else if (plugin.isKamaBaba &&
          !lowerLinkId.startsWith('kb_') &&
          !lowerLinkId.startsWith('kamababa_')) {
        finalId = 'kb_$finalId';
      } else if (plugin.isMydesi && !lowerLinkId.startsWith('mydesi_')) {
        finalId = 'mydesi_$finalId';
      } else if (plugin.isPimpbunny &&
          !lowerLinkId.startsWith('pimpbunny_') &&
          !lowerLinkId.startsWith('pb_')) {
        finalId = 'pimpbunny_$finalId';
      } else if (plugin.isTikPorn &&
          !lowerLinkId.startsWith('tikporn_') &&
          !lowerLinkId.startsWith('tp_')) {
        finalId = 'tikporn_$finalId';
      } else if (plugin.isPornhub &&
          !lowerLinkId.startsWith('pornhub_') &&
          !lowerLinkId.startsWith('ph_')) {
        finalId = 'pornhub_$finalId';
      } else if (plugin.isXHamster &&
          !lowerLinkId.startsWith('xhamster_') &&
          !lowerLinkId.startsWith('xh_')) {
        finalId = 'xhamster_$finalId';
      } else if (plugin.isGaiaFlix &&
          !lowerLinkId.startsWith('gaia_') &&
          !lowerLinkId.startsWith('gaiaflix_')) {
        finalId = 'gaia_$finalId';
      } else if (plugin.isVegaMovies && !lowerLinkId.startsWith('vm_')) {
        finalId = 'vm_$finalId';
      } else if (plugin.isArchiveOrg &&
          !lowerLinkId.startsWith('ia_') &&
          !lowerLinkId.startsWith('archive_')) {
        finalId = 'ia_$finalId';
      } else if (plugin.isDailyMotion &&
          !lowerLinkId.startsWith('dm_') &&
          !lowerLinkId.startsWith('dailymotion_')) {
        finalId = 'dm_$finalId';
      } else if (plugin.isHotPic &&
          !lowerLinkId.startsWith('hotpic_') &&
          !lowerLinkId.startsWith('hp_')) {
        finalId = 'hotpic_$finalId';
      } else if (plugin.isPWStudy && !lowerLinkId.startsWith('pw_')) {
        finalId = 'pw_$finalId';
      } else if (plugin.isIptv &&
          !lowerLinkId.startsWith('livetv_') &&
          !lowerLinkId.startsWith('channel_')) {
        finalId = 'livetv_$finalId';
      }
    }
    final lowerFinalId = finalId.toLowerCase();

    // Dedicated PimpBunny Pre-Resolution Handler:
    final isPimpbunny =
        (plugin?.isPimpbunny ?? false) ||
        lowerFinalId.startsWith('pimpbunny_') ||
        lowerFinalId.startsWith('pb_') ||
        lowerOriginalUrl.contains('pimpbunny');

    if (isPimpbunny) {
      final pbId = lowerFinalId.startsWith('pimpbunny_')
          ? finalId
          : 'pimpbunny_${finalId.replaceFirst(RegExp(r'^pb_', caseSensitive: false), '')}';
      LinkModel pbCleanLink = link.copyWith(
        id: pbId,
        originalUrl: cleanOriginalUrl,
      );

      bool pbPreResolveFailed = false;
      final cached = PimpbunnyService.instance.getCachedDetail(
        cleanOriginalUrl,
      );
      if (cached != null && cached.streamUrl.isNotEmpty) {
        pbCleanLink = pbCleanLink.copyWith(extractedMp4Url: cached.streamUrl);
      } else if (pbCleanLink.extractedMp4Url == null ||
          pbCleanLink.extractedMp4Url!.isEmpty) {
        try {
          final pbVideo = PimpbunnyVideoItem(
            id: pbId.replaceFirst(RegExp(r'^pimpbunny_', caseSensitive: false), ''),
            title: link.title,
            url: cleanOriginalUrl,
            posterUrl: link.thumbnailUrl,
          );
          final detail = await PimpbunnyService.instance
              .fetchVideoDetail(pbVideo)
              .timeout(const Duration(milliseconds: 3500));
          if (detail != null && detail.streamUrl.isNotEmpty) {
            pbCleanLink = pbCleanLink.copyWith(
              extractedMp4Url: detail.streamUrl,
            );
          }
        } catch (e) {
          pbPreResolveFailed = true;
          debugPrint(
            'PluginPlaybackHelper: PimpBunny pre-resolution failed for $cleanOriginalUrl: $e',
          );
        }
      }

      if ((pbCleanLink.extractedMp4Url == null ||
              pbCleanLink.extractedMp4Url!.isEmpty) &&
          cleanOriginalUrl.isEmpty) {
        if (context.mounted) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: Text('Unable to resolve PimpBunny stream URL.'),
              backgroundColor: AppColors.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }

      if (pbPreResolveFailed && context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text(
              'Fast stream pre-resolution failed; loading fallback stream...',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }

      if (!context.mounted) return;
      Navigator.push(
        context,
        VideoPlayerScreen.route(link: pbCleanLink, isTempPlayback: true),
      );
      return;
    }

    // Dedicated TikPorn Pre-Resolution Handler:
    final isTikPorn =
        (plugin?.isTikPorn ?? false) ||
        lowerFinalId.startsWith('tikporn_') ||
        lowerFinalId.startsWith('tp_') ||
        lowerOriginalUrl.contains('tik.porn') ||
        lowerOriginalUrl.contains('tikporn');

    if (isTikPorn) {
      var tpCleanLink = link.copyWith(
        id: finalId,
        originalUrl: cleanOriginalUrl,
        isPortrait: true,
      );

      bool tpPreResolveFailed = false;
      final cleanVidId = finalId.replaceFirst(
        RegExp(r'^(?:tikporn_|tp_)', caseSensitive: false),
        '',
      );
      if (tpCleanLink.extractedMp4Url == null ||
          tpCleanLink.extractedMp4Url!.isEmpty) {
        try {
          final tpVideo = TikPornVideoItem(
            id: cleanVidId,
            title: tpCleanLink.title,
            url: cleanOriginalUrl,
            posterUrl: tpCleanLink.thumbnailUrl,
          );
          final stream = await TikPornService.instance
              .resolveStreamFast(tpVideo)
              .timeout(const Duration(milliseconds: 3500));
          if (stream != null && stream.isNotEmpty) {
            tpCleanLink = tpCleanLink.copyWith(extractedMp4Url: stream);
          }
        } catch (e) {
          tpPreResolveFailed = true;
          debugPrint(
            'PluginPlaybackHelper: TikPorn pre-resolution failed for $cleanOriginalUrl: $e',
          );
        }
      }

      if ((tpCleanLink.extractedMp4Url == null ||
              tpCleanLink.extractedMp4Url!.isEmpty) &&
          cleanOriginalUrl.isEmpty) {
        if (context.mounted) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: Text('Unable to resolve TikPorn stream URL.'),
              backgroundColor: AppColors.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }

      if (tpPreResolveFailed && context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text(
              'Fast stream pre-resolution failed; loading fallback stream...',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }

      if (!context.mounted) return;
      final tpVideo = TikPornVideoItem(
        id: cleanVidId,
        title: tpCleanLink.title,
        url: cleanOriginalUrl,
        posterUrl: tpCleanLink.thumbnailUrl,
        extractedMp4Url: tpCleanLink.extractedMp4Url,
      );
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TikPornReelsPlayerScreen(playlist: [tpVideo]),
        ),
      );
      return;
    }

    if (cleanOriginalUrl.isEmpty &&
        (link.extractedMp4Url == null || link.extractedMp4Url!.isEmpty)) {
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text('No playable media URL found for this item.'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    final cleanLink = link.copyWith(id: finalId, originalUrl: cleanOriginalUrl);

    if (!context.mounted) return;
    Navigator.push(
      context,
      VideoPlayerScreen.route(link: cleanLink, isTempPlayback: true),
    );
  }
}
