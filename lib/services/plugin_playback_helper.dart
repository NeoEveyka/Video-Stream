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
    if (cleanId.startsWith('gaiaflix_') || cleanId.contains('gaiaflix')) {
      return PluginService.gaiaflixOfficialPlugin;
    }
    if (cleanId.startsWith('desi49_') || cleanId.contains('desi49')) {
      return PluginService.desi49OfficialPlugin;
    }
    if (cleanId.startsWith('hotpic_') || cleanId.contains('hotpic')) {
      return PluginService.hotpicOfficialPlugin;
    }
    if (cleanId.startsWith('kamababa_') || cleanId.contains('kamababa')) {
      return PluginService.kamababaOfficialPlugin;
    }
    if (cleanId.startsWith('pimpbunny_') || cleanId.contains('pimpbunny')) {
      return PluginService.pimpbunnyOfficialPlugin;
    }
    if (cleanId.startsWith('tikporn_') || cleanId.contains('tikporn')) {
      return PluginService.tikpornOfficialPlugin;
    }
    if (cleanId.startsWith('pornhub_') || cleanId.contains('pornhub')) {
      return PluginService.pornhubOfficialPlugin;
    }
    if (cleanId.startsWith('xhamster_') || cleanId.contains('xhamster')) {
      return PluginService.xhamsterOfficialPlugin;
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

    // 1e. General scan across all loaded plugins
    for (final p in PluginService.instance.getAvailablePlugins()) {
      for (final domain in p.supportedDomains) {
        if (cleanUrl.contains(domain.toLowerCase())) {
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
      backgroundColor: const Color(0xFF0F172A),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) {
        bool isInstalling = false;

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
                        color: Colors.white24,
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
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                "Plugin Required for Playback • v${plugin.version}",
                                style: const TextStyle(
                                  color: Color(0xFF38BDF8),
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
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: Text(
                        "Yeh movie/video ${plugin.name} plugin se share ki gayi hai.\n\nIs video ko direct high-speed mein play karne ke liye ${plugin.name} plugin install hona zaroori hai. Install karne ke baad video turant play ho jayegi.",
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                          height: 1.45,
                        ),
                      ),
                    ),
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
                              foregroundColor: Colors.white70,
                              side: const BorderSide(color: Colors.white24),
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
                                    setModalState(() => isInstalling = true);
                                    HapticFeedback.mediumImpact();
                                    try {
                                      final pluginProv = sheetCtx
                                          .read<PluginProvider>();
                                      await pluginProv.installPlugin(plugin);
                                      if (sheetCtx.mounted) {
                                        Navigator.pop(sheetCtx, true);
                                      }
                                    } catch (e) {
                                      setModalState(() => isInstalling = false);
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

    // 1. Identify which plugin this video belongs to
    final plugin = detectPlugin(
      url: link.originalUrl,
      linkId: link.id,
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
    final cleanOriginalUrl =
        (extra?['originalUrl']?.toString() ?? link.originalUrl).trim();
    final effectiveLinkId = (extra?['linkId']?.toString() ?? link.id).trim();

    // ─── Playback Path 0: HotPic Album Detail Screen ───────────────────────
    final isHotpicAlbum =
        (extra?['shareType']?.toString() == 'hotpic_album') ||
        (extra?['shareType']?.toString() == 'album') ||
        link.category.toLowerCase() == 'hotpic album' ||
        link.category.toLowerCase() == 'album' ||
        cleanOriginalUrl.toLowerCase().contains('/album/') ||
        (cleanOriginalUrl.toLowerCase().contains('hotpic') &&
            cleanOriginalUrl.toLowerCase().contains('album')) ||
        effectiveLinkId.startsWith('hotpic_album_');

    if (isHotpicAlbum &&
        (cleanOriginalUrl.contains('hotpic') ||
            effectiveLinkId.contains('hotpic') ||
            (plugin?.isHotPic ?? false) ||
            cleanOriginalUrl.contains('/album/'))) {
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
        effectiveLinkId.startsWith('hd_') ||
        cleanOriginalUrl.contains('hubdrive') ||
        cleanOriginalUrl.contains('hubcloud') ||
        cleanOriginalUrl.contains('hdhub4u') ||
        cleanOriginalUrl.contains('4khdhub') ||
        cleanOriginalUrl.contains('hubstream');

    if (isHd) {
      final hdProvider = context.read<HdMoviesProvider>();

      // Try finding the exact movie in HDHub catalog
      if (hdProvider.catalog.isEmpty) {
        await hdProvider.loadCatalog();
      }

      HdMediaItem? matchedItem;
      if (extra?['hdMediaItem'] != null && extra!['hdMediaItem'] is Map) {
        try {
          matchedItem = HdMediaItem.fromJson(
            Map<String, dynamic>.from(extra['hdMediaItem']),
          );
        } catch (_) {}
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
            .replaceFirst(RegExp(r'^hd_'), '')
            .replaceFirst(RegExp(r'_\d+$'), ''),
        title: link.title,
        category: link.category.isNotEmpty ? link.category : 'Bollywood',
        posterUrl: link.thumbnailUrl,
        postUrl: cleanOriginalUrl,
        qualities:
            (cleanOriginalUrl.contains('hubdrive') ||
                cleanOriginalUrl.contains('hubcloud'))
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
      if (matchedItem.qualities.isEmpty && !matchedItem.isSeries) {
        try {
          final detailed = await hdProvider.getOrFetchMediaDetails(matchedItem);
          matchedItem = detailed;
        } catch (_) {}
      }

      final finalItem = matchedItem!;
      final primaryStream =
          (finalItem.qualities.isNotEmpty &&
              !cleanOriginalUrl.contains('hubdrive') &&
              !cleanOriginalUrl.contains('hubcloud'))
          ? finalItem.qualities.first.url
          : cleanOriginalUrl;

      final cleanLink = link.copyWith(
        id: effectiveLinkId.startsWith('hd_')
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
        effectiveLinkId.startsWith('framextv_') ||
        cleanOriginalUrl.contains('framextv');

    if (isFrameX) {
      final tmdbMatch = RegExp(
        r'(?:framextv_|/(?:movie|tv)/|[?&]id=)(\d+)',
      ).firstMatch('$effectiveLinkId $cleanOriginalUrl');
      final tmdbId = tmdbMatch != null
          ? int.tryParse(tmdbMatch.group(1)!)
          : null;
      final isTv =
          cleanOriginalUrl.contains('/tv/') ||
          link.category.toLowerCase().contains('series');

      FrameXTVItem? fxItem;
      if (extra?['frameXTVItem'] != null && extra!['frameXTVItem'] is Map) {
        try {
          fxItem = FrameXTVItem.fromJson(
            Map<String, dynamic>.from(extra['frameXTVItem']),
          );
        } catch (_) {}
      }

      if (fxItem == null && tmdbId != null) {
        try {
          fxItem = await FrameXTVService.instance.fetchItemDetails(
            id: tmdbId,
            mediaType: isTv ? 'tv' : 'movie',
          );
        } catch (_) {}
      }

      final cleanLink = link.copyWith(
        id: effectiveLinkId.startsWith('framextv_')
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
        effectiveLinkId.startsWith('wowmovie_') ||
        cleanOriginalUrl.contains('wowmovie') ||
        cleanOriginalUrl.contains('ultrashow.club') ||
        cleanOriginalUrl.contains('nxsha.space') ||
        cleanOriginalUrl.contains('modiplay.xyz') ||
        cleanOriginalUrl.contains('vidout.pages.dev') ||
        cleanOriginalUrl.contains('fmov.my') ||
        cleanOriginalUrl.contains('bingr.one');

    if (isWow) {
      final cleanLink = link.copyWith(
        id: effectiveLinkId.startsWith('wowmovie_')
            ? effectiveLinkId
            : 'wowmovie_${DateTime.now().millisecondsSinceEpoch}',
        originalUrl: cleanOriginalUrl,
      );

      Navigator.push(
        context,
        VideoPlayerScreen.route(link: cleanLink, isTempPlayback: true),
      );
      return;
    }

    // ─── Playback Path D: VegaMovies ───────────────────────────────────────
    final isVega =
        (plugin?.isVegaMovies ?? false) ||
        effectiveLinkId.startsWith('vm_') ||
        cleanOriginalUrl.contains('vegamovies') ||
        cleanOriginalUrl.contains('nexdrive');

    if (isVega) {
      final cleanLink = link.copyWith(
        id: effectiveLinkId.startsWith('vm_')
            ? effectiveLinkId
            : 'vm_${DateTime.now().millisecondsSinceEpoch}',
        originalUrl: cleanOriginalUrl,
      );

      Navigator.push(
        context,
        VideoPlayerScreen.route(link: cleanLink, isTempPlayback: true),
      );
      return;
    }

    // ─── Playback Path E: Dedicated Plugin Handlers (PimpBunny, Desi49, KamaBaba, etc.) ───
    String finalId = effectiveLinkId;
    final det =
        plugin ??
        detectPlugin(
          url: cleanOriginalUrl,
          linkId: effectiveLinkId,
          category: link.category,
          title: link.title,
        );
    if (det != null) {
      if (det.isDesi49 && !finalId.startsWith('desi49_')) {
        finalId = 'desi49_$finalId';
      } else if (det.isKamaBaba && !finalId.startsWith('kb_')) {
        finalId = 'kb_$finalId';
      } else if (det.isPimpbunny && !finalId.startsWith('pimpbunny_')) {
        finalId = 'pimpbunny_$finalId';
      } else if (det.isPornhub && !finalId.startsWith('pornhub_')) {
        finalId = 'pornhub_$finalId';
      } else if (det.isXHamster && !finalId.startsWith('xhamster_')) {
        finalId = 'xhamster_$finalId';
      } else if (det.isGaiaFlix && !finalId.startsWith('gaia_')) {
        finalId = 'gaia_$finalId';
      } else if (det.isVegaMovies && !finalId.startsWith('vm_')) {
        finalId = 'vm_$finalId';
      }
    }

    // Dedicated PimpBunny Pre-Resolution Handler:
    final isPimpbunny =
        (det?.isPimpbunny ?? false) ||
        finalId.startsWith('pimpbunny_') ||
        cleanOriginalUrl.contains('pimpbunny');

    if (isPimpbunny) {
      final pbId = finalId.startsWith('pimpbunny_')
          ? finalId
          : 'pimpbunny_$finalId';
      LinkModel pbCleanLink = link.copyWith(
        id: pbId,
        originalUrl: cleanOriginalUrl,
      );

      final cached = PimpbunnyService.instance.getCachedDetail(
        cleanOriginalUrl,
      );
      if (cached != null && cached.streamUrl.isNotEmpty) {
        pbCleanLink = pbCleanLink.copyWith(extractedMp4Url: cached.streamUrl);
      } else if (pbCleanLink.extractedMp4Url == null ||
          pbCleanLink.extractedMp4Url!.isEmpty) {
        try {
          final pbVideo = PimpbunnyVideoItem(
            id: pbId.replaceFirst(RegExp(r'^pimpbunny_'), ''),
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
        } catch (_) {}
      }

      if (!context.mounted) return;
      Navigator.push(
        context,
        VideoPlayerScreen.route(link: pbCleanLink, isTempPlayback: true),
      );
      return;
    }

    // Dedicated TikPorn Pre-Resolution Handler:
    final isTikPorn = (det?.isTikPorn ?? false) ||
        finalId.startsWith('tikporn_') ||
        cleanOriginalUrl.contains('tik.porn');

    if (isTikPorn) {
      var tpCleanLink = link.copyWith(
        id: finalId,
        originalUrl: cleanOriginalUrl,
        isPortrait: true,
      );

      if (tpCleanLink.extractedMp4Url == null ||
          tpCleanLink.extractedMp4Url!.isEmpty) {
        try {
          final cleanVidId = finalId.replaceFirst('tikporn_', '');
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
        } catch (_) {}
      }

      if (!context.mounted) return;
      final cleanVidId = finalId.replaceFirst('tikporn_', '');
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

    final cleanLink = link.copyWith(id: finalId, originalUrl: cleanOriginalUrl);

    if (!context.mounted) return;
    Navigator.push(
      context,
      VideoPlayerScreen.route(link: cleanLink, isTempPlayback: true),
    );
  }
}
