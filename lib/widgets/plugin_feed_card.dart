import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/plugin_model.dart';
import '../models/hd_media_model.dart';
import '../models/vegamovies_model.dart';
import '../models/gaiaflix_model.dart';
import '../models/kamababa_model.dart';
import '../models/study_models.dart';
import '../providers/auth_provider.dart';
import '../providers/theme_provider.dart';
import '../services/plugin_service.dart';
import '../utils/app_router.dart';
import '../utils/constants.dart';
import 'animated_pressable.dart';
import '../services/domain_resolver_service.dart';
import '../utils/responsive_util.dart';
import 'fast_network_image.dart';
import 'in_app_notification.dart';
import '../views/chat/widgets/direct_media_share_sheet.dart';
import '../views/hd_movies/widgets/hd_episode_quality_sheet.dart';
import '../views/plugins/gaiaflix/gaiaflix_detail_screen.dart';
import '../views/plugins/vegamovies/vegamovies_detail_screen.dart';
import '../views/plugins/hotpic/hotpic_album_detail_screen.dart';
import '../views/plugins/kamababa/kamababa_detail_screen.dart';
import '../models/desi49_model.dart';
import '../views/plugins/desi49/desi49_detail_screen.dart';
import '../models/auntymaza_model.dart';
import '../views/plugins/auntymaza/auntymaza_detail_screen.dart';
import '../models/pornhub_model.dart';
import '../views/plugins/pornhub/pornhub_detail_screen.dart';
import '../models/xhamster_model.dart';
import '../views/plugins/xhamster/xhamster_detail_screen.dart';
import '../models/pimpbunny_model.dart';
import '../views/plugins/pimpbunny/pimpbunny_detail_screen.dart';
import '../views/study/batch_detail_screen.dart';
import '../views/study/study_home_screen.dart';
import '../models/framextv_model.dart';
import '../views/plugins/framextv/framextv_detail_screen.dart';

/// Modern Glassmorphic Card for Plugin Media Items in the Public Feed
class PluginFeedCard extends StatefulWidget {
  final PluginMediaItem item;
  final PluginModel? plugin;
  final bool inGrid;
  final VoidCallback? onTap;

  const PluginFeedCard({
    super.key,
    required this.item,
    this.plugin,
    this.inGrid = false,
    this.onTap,
  });

  @override
  State<PluginFeedCard> createState() => _PluginFeedCardState();
}

class _PluginFeedCardState extends State<PluginFeedCard> {
  bool _isHovered = false;
  bool _isSaving = false;

  PluginMediaItem get item => widget.item;
  PluginModel? get plugin => widget.plugin;


  IconData get _pluginIcon {
    final pId = item.pluginId.toLowerCase();
    if (pId.contains('framextv')) return Icons.movie_filter_rounded;
    if (pId.contains('hdhub')) return Icons.movie_filter_rounded;
    if (pId.contains('livetv') || pId.contains('iptv')) {
      return Icons.live_tv_rounded;
    }
    if (pId.contains('vegamovie')) return Icons.hd_rounded;
    if (pId.contains('gaiaflix')) return Icons.video_library_rounded;
    if (pId.contains('hotpic')) return Icons.photo_library_rounded;
    if (pId.contains('kamababa')) return Icons.play_circle_fill_rounded;
    if (pId.contains('desi49')) return Icons.bolt_rounded;
    if (pId.contains('auntymaza')) return Icons.whatshot_rounded;
    if (pId.contains('pornhub')) return Icons.play_circle_fill_rounded;
    if (pId.contains('xhamster')) return Icons.play_circle_fill_rounded;
    if (pId.contains('pimpbunny')) return Icons.play_circle_fill_rounded;
    if (pId.contains('pwstudy') || pId.contains('study')) {
      return Icons.school_rounded;
    }
    if (pId.contains('archive')) return Icons.public_rounded;
    return Icons.extension_rounded;
  }

  String get _pluginDisplayName {
    if (plugin != null) return plugin!.cleanDisplayName;
    final pId = item.pluginId.toLowerCase();
    if (pId.contains('framextv')) return 'FrameXTV';
    if (pId.contains('hdhub')) return 'HDHub4u';
    if (pId.contains('livetv') || pId.contains('iptv')) return 'Live TV';
    if (pId.contains('vegamovie')) return 'VegaMovies';
    if (pId.contains('gaiaflix')) return 'GaiaFlix';
    if (pId.contains('hotpic')) return 'HotPic';
    if (pId.contains('kamababa')) return 'KamaBaba';
    if (pId.contains('desi49')) return 'Desi49';
    if (pId.contains('auntymaza')) return 'AuntyMaza';
    if (pId.contains('pornhub')) return 'Pornhub';
    if (pId.contains('xhamster')) return 'xHamster';
    if (pId.contains('pimpbunny')) return 'PimpBunny';
    if (pId.contains('pwstudy')) return 'PW Study';
    if (pId.contains('archive')) return 'Archive.org';
    if (pId.contains('dailymotion')) return 'Dailymotion';
    return 'Plugin';
  }

  void _handleTap(BuildContext context) {
    HapticFeedback.lightImpact();
    if (widget.onTap != null) {
      widget.onTap!();
      return;
    }

    final pId = item.pluginId.toLowerCase();

    // 0. FrameXTV -> Open FrameXTVDetailScreen
    if (pId.contains('framextv') || item.extra.containsKey('frameXTVItem')) {
      FrameXTVItem? fxItem;
      if (item.extra.containsKey('frameXTVItem')) {
        final raw = item.extra['frameXTVItem'];
        if (raw is Map<String, dynamic>) {
          fxItem = FrameXTVItem.fromJson(raw);
        } else if (raw is Map) {
          fxItem = FrameXTVItem.fromJson(Map<String, dynamic>.from(raw));
        }
      }
      if (fxItem == null) {
        final idMatch = RegExp(r'framextv_(\d+)').firstMatch(item.id);
        final urlMatch = RegExp(r'/(?:movie|tv)/(\d+)').firstMatch(item.originalUrl);
        final tmdbId = (idMatch != null ? int.tryParse(idMatch.group(1)!) : null) ??
            (urlMatch != null ? int.tryParse(urlMatch.group(1)!) : null) ??
            int.tryParse(item.id.split('_').where((part) => int.tryParse(part) != null).firstOrNull ?? '') ??
            0;
        final isTv = item.category.toLowerCase().contains('series') ||
            item.category.toLowerCase().contains('tv') ||
            item.originalUrl.contains('/tv/');
        fxItem = FrameXTVItem(
          id: tmdbId,
          title: item.title,
          posterPath: item.thumbnailUrl,
          mediaType: isTv ? 'tv' : 'movie',
          overview: item.description,
        );
      }
      AppRouter.push(
        context,
        FrameXTVDetailScreen(item: fxItem),
      );
      return;
    }

    // 1. HDHub4u -> Show Episode & Quality Selection Sheet
    if (pId.contains('hdhub') || item.extra.containsKey('hdMediaItem')) {
      final hdJson = item.extra['hdMediaItem'];
      final hdItem = hdJson is Map<String, dynamic>
          ? HdMediaItem.fromJson(hdJson)
          : HdMediaItem(
              id: item.id.replaceFirst('hd_', ''),
              title: item.title,
              posterUrl: item.thumbnailUrl,
              postUrl: item.originalUrl,
              category: item.category,
            );
      HdEpisodeQualitySheet.show(context, hdItem);
      return;
    }

    // 2. VegaMovies -> Detail Screen
    if (pId.contains('vegamovie')) {
      AppRouter.push(
        context,
        VegaMovieDetailScreen(
          movie: VegaMovieItem(
            id: item.id,
            title: item.title,
            url: item.originalUrl,
            posterUrl: item.thumbnailUrl,
            category: item.category,
          ),
        ),
      );
      return;
    }

    // 3. GaiaFlix -> Detail Screen
    if (pId.contains('gaiaflix')) {
      final rawId = int.tryParse(item.id.replaceFirst('gaia_', '')) ?? 0;
      AppRouter.push(
        context,
        GaiaFlixDetailScreen(
          item: GaiaFlixItem(
            id: rawId,
            title: item.title,
            posterPath: item.thumbnailUrl,
            mediaType:
                (item.category.toLowerCase().contains('series') ||
                    item.category.toLowerCase().contains('tv'))
                ? 'tv'
                : 'movie',
          ),
        ),
      );
      return;
    }

    // 4. HotPic -> Album Detail Screen
    if (pId.contains('hotpic')) {
      AppRouter.push(
        context,
        HotPicAlbumDetailScreen(
          albumUrlOrId: item.originalUrl,
          initialTitle: item.title,
          initialCoverUrl: item.thumbnailUrl,
        ),
      );
      return;
    }

    // 5. KamaBaba -> Detail Screen or Play
    if (pId.contains('kamababa')) {
      final kbVideo = KamaBabaVideoItem(
        id: item.id.replaceFirst('kb_', ''),
        title: item.title,
        url: item.originalUrl,
        posterUrl: item.thumbnailUrl,
        duration: item.duration,
        directStreamUrl: item.streamUrl ?? '',
        categories: item.category.isNotEmpty ? [item.category] : const [],
      );
      AppRouter.push(
        context,
        KamaBabaDetailScreen(video: kbVideo),
      );
      return;
    }

    // Desi49 -> Detail Screen or Play
    if (pId.contains('desi49')) {
      final d49Video = Desi49VideoItem(
        id: item.id.replaceFirst('desi49_', ''),
        title: item.title,
        url: item.originalUrl,
        posterUrl: item.thumbnailUrl,
        duration: item.duration,
        directStreamUrl: item.streamUrl ?? '',
        categories: item.category.isNotEmpty ? [item.category] : const [],
      );
      AppRouter.push(
        context,
        Desi49DetailScreen(video: d49Video),
      );
      return;
    }

    // 5b. AuntyMaza -> Open AuntyMazaDetailScreen
    if (pId.contains('auntymaza')) {
      final amVideo = AuntyMazaVideoItem(
        id: item.id.replaceFirst('auntymaza_', ''),
        title: item.title,
        url: item.originalUrl,
        posterUrl: item.thumbnailUrl,
        duration: item.duration,
        directStreamUrl: item.streamUrl ?? '',
        categories: item.category.isNotEmpty ? [item.category] : const [],
      );
      AppRouter.push(
        context,
        AuntyMazaDetailScreen(video: amVideo),
      );
      return;
    }

    // 5c. Pornhub -> Open PornhubDetailScreen
    if (pId.contains('pornhub')) {
      final phVideo = PornhubVideoItem(
        id: item.id.replaceFirst('pornhub_', '').replaceFirst('ph_', ''),
        title: item.title,
        url: item.originalUrl,
        posterUrl: item.thumbnailUrl,
        duration: item.duration,
        directStreamUrl: item.streamUrl ?? '',
        categories: item.category.isNotEmpty ? [item.category] : const [],
      );
      AppRouter.push(
        context,
        PornhubDetailScreen(video: phVideo),
      );
      return;
    }

    // 5d. xHamster -> Open XHamsterDetailScreen
    if (pId.contains('xhamster')) {
      final xhVideo = XHamsterVideoItem(
        id: item.id.replaceFirst('xhamster_', '').replaceFirst('xh_', ''),
        title: item.title,
        url: item.originalUrl,
        posterUrl: item.thumbnailUrl,
        duration: item.duration,
        directStreamUrl: item.streamUrl ?? '',
        categories: item.category.isNotEmpty ? [item.category] : const [],
      );
      AppRouter.push(
        context,
        XHamsterDetailScreen(video: xhVideo),
      );
      return;
    }

    // 5e. PimpBunny -> Open PimpbunnyDetailScreen
    if (pId.contains('pimpbunny')) {
      final pbVideo = PimpbunnyVideoItem(
        id: item.id.replaceFirst('pimpbunny_', '').replaceFirst('pb_', ''),
        title: item.title,
        url: item.originalUrl,
        posterUrl: item.thumbnailUrl,
        duration: item.duration,
        directStreamUrl: item.streamUrl ?? '',
        categories: item.category.isNotEmpty ? [item.category] : const [],
      );
      AppRouter.push(
        context,
        PimpbunnyDetailScreen(video: pbVideo),
      );
      return;
    }

    // 6. PW Study Courses
    if (pId.contains('pwstudy') || pId.contains('study')) {
      if (item.extra.containsKey('batch')) {
        final batch = StudyBatch.fromJson(
          Map<String, dynamic>.from(item.extra['batch']),
        );
        AppRouter.push(
          context,
          BatchDetailScreen(batch: batch),
        );
      } else {
        AppRouter.push(
          context,
          const StudyHomeScreen(),
        );
      }
      return;
    }

    // 7. Live TV India / Archive.org / Direct Stream
    PluginService.instance.playMediaItem(context, item, plugin: plugin);
  }

  Future<void> _handleSaveToLibrary(BuildContext context) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    HapticFeedback.mediumImpact();
    try {
      final success = await PluginService.instance.saveMediaItemToDatabase(
        context,
        item,
        plugin: plugin,
      );
      if (context.mounted && !success) {
        InAppNotification.show(
          context,
          title: "Save Failed",
          message: "Could not save to library. Check internet connection.",
          type: NotificationType.error,
        );
      }
    } catch (e) {
      if (context.mounted) {
        InAppNotification.show(
          context,
          title: "Error",
          message: e.toString(),
          type: NotificationType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _handleShareToChat(BuildContext context) {
    HapticFeedback.selectionClick();
    final authUser = context.read<AuthProvider>().userModel;
    final link = item.toLinkModel(authUser.uid);
    DirectMediaShareSheet.showForLink(context, link);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final isDesktop = ResponsiveUtil.isDesktop(context);
    final inGrid = widget.inGrid || isDesktop;
    final accent = theme.primaryColor;
    final isLiveTv =
        item.pluginId.toLowerCase().contains('livetv') ||
        item.pluginId.toLowerCase().contains('iptv');

    final displayImageUrl = DomainResolverService.isHotPicUrl(item.thumbnailUrl)
        ? DomainResolverService.buildHotPicFullUrl(item.thumbnailUrl)
        : item.thumbnailUrl;

    return RepaintBoundary(
      child: MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedPressable(
        scaleFactor: 0.97,
        onTap: () => _handleTap(context),
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: EdgeInsets.only(bottom: inGrid ? 0 : 16),
          decoration: BoxDecoration(
            color: theme.cardBgColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _isHovered
                  ? accent.withValues(alpha: 0.85)
                  : theme.glassBorderColor.withValues(alpha: 0.55),
              width: _isHovered ? 1.4 : 1.0,
            ),
            boxShadow: [
              if (_isHovered)
                BoxShadow(
                  color: accent.withValues(alpha: 0.28),
                  blurRadius: 18,
                  spreadRadius: 1,
                  offset: const Offset(0, 4),
                )
              else
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: inGrid
              ? _buildGridContent(
                  context,
                  theme,
                  accent,
                  displayImageUrl,
                  isLiveTv,
                )
              : _buildListContent(
                  context,
                  theme,
                  accent,
                  displayImageUrl,
                  isLiveTv,
                ),
        ),
      ),
    ),
    );
  }

  // ── Grid Layout (Desktop & Tablets) ─────────────────────────────────────────
  Widget _buildGridContent(
    BuildContext context,
    ThemeProvider theme,
    Color accent,
    String imageUrl,
    bool isLiveTv,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Thumbnail Area with Badges
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildImage(imageUrl, isLiveTv),
              _buildGradientOverlay(),
              _buildTopBadges(accent),
              _buildBottomBadge(accent, isLiveTv),
              _buildPlayBadge(accent, isLiveTv),
            ],
          ),
        ),

        // 2. Information & Actions Footer
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.description.isNotEmpty
                          ? item.description
                          : (item.category.isNotEmpty
                                ? item.category
                                : _pluginDisplayName),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  _buildQuickActionButtons(context, accent),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── List Layout (Mobile Single Column) ──────────────────────────────────────
  Widget _buildListContent(
    BuildContext context,
    ThemeProvider theme,
    Color accent,
    String imageUrl,
    bool isLiveTv,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. 16:9 Aspect Ratio Media Thumbnail
        AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildImage(imageUrl, isLiveTv),
              _buildGradientOverlay(),
              _buildTopBadges(accent),
              _buildBottomBadge(accent, isLiveTv),
              _buildPlayBadge(accent, isLiveTv),
            ],
          ),
        ),

        // 2. Card Details
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Left: Plugin Source Avatar Circle
              Container(
                width: 36,
                height: 36,
                margin: const EdgeInsets.only(right: 11, top: 1),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: accent.withValues(alpha: 0.65),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.22),
                      blurRadius: 4,
                      offset: const Offset(0, 1.5),
                    ),
                  ],
                ),
                child: Center(
                  child: Icon(
                    _pluginIcon,
                    color: accent,
                    size: 18,
                  ),
                ),
              ),

              // Center: Item Title + Subtitle Metadata (Plugin Name • Category/Description)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                        letterSpacing: -0.1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.description.isNotEmpty
                          ? "$_pluginDisplayName • ${item.description}"
                          : (item.category.isNotEmpty
                                ? "$_pluginDisplayName • ${item.category}"
                                : _pluginDisplayName),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _buildQuickActionButtons(context, accent),
            ],
          ),
        ),
      ],
    );
  }

  // ── Sub-Components ─────────────────────────────────────────────────────────

  Widget _buildImage(String imageUrl, bool isLiveTv) {
    if (imageUrl.isEmpty) {
      return Container(
        color: const Color(0xFF1E293B),
        child: Center(
          child: Icon(_pluginIcon, size: 40, color: Colors.white24),
        ),
      );
    }
    return FastNetworkImage(
      imageUrl: imageUrl,
      fit: BoxFit.contain,
      showFullWithBlur: true,
      memCacheWidth: 400,
    );
  }

  Widget _buildGradientOverlay() {
    return Positioned.fill(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Colors.black.withValues(alpha: 0.55),
              Colors.transparent,
              Colors.black.withValues(alpha: 0.7),
            ],
            stops: const [0.0, 0.45, 1.0],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
      ),
    );
  }

  Widget _buildTopBadges(Color accent) {
    final bool is18Plus = item.pluginId.toLowerCase().contains('hotpic') ||
        item.pluginId.toLowerCase().contains('kamababa') ||
        item.pluginId.toLowerCase().contains('desi49') ||
        item.category.toLowerCase().contains('18+') ||
        item.category.toLowerCase().contains('adult');

    return Positioned(
      top: 8,
      left: 8,
      right: 8,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Plugin Source Badge Pill + optional 18+ tag
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.8),
                        width: 1.1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: 0.35),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(_pluginIcon, color: accent, size: 12),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            _pluginDisplayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (is18Plus) ...[
                  const SizedBox(width: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFF1744), Color(0xFFFF5252)],
                      ),
                      borderRadius: BorderRadius.circular(6),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFFF1744).withValues(alpha: 0.5),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                    child: const Text(
                      "18+",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          // Category Tag Badge
          if (item.category.isNotEmpty &&
              item.category != 'All' &&
              !item.category.toLowerCase().contains('18+'))
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white24, width: 0.8),
              ),
              child: Text(
                item.category,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBottomBadge(Color accent, bool isLiveTv) {
    if (isLiveTv) {
      return Positioned(
        bottom: 8,
        right: 8,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFEF4444),
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFEF4444).withValues(alpha: 0.5),
                blurRadius: 8,
              ),
            ],
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.circle, color: Colors.white, size: 7),
              SizedBox(width: 4),
              Text(
                "LIVE",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (item.duration.isNotEmpty) {
      return Positioned(
        bottom: 8,
        right: 8,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.8),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.white24, width: 0.6),
          ),
          child: Text(
            item.duration,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildPlayBadge(Color accent, bool isLiveTv) {
    return Positioned(
      bottom: 8,
      left: 8,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 3.5),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: _isHovered ? 0.90 : 0.75),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: _isHovered
                ? accent.withValues(alpha: 0.9)
                : Colors.white.withValues(alpha: 0.25),
            width: 0.8,
          ),
          boxShadow: const [
            BoxShadow(
              color: Colors.black45,
              blurRadius: 4,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.play_arrow_rounded, color: accent, size: 13),
            const SizedBox(width: 3),
            Text(
              isLiveTv ? "WATCH" : "PLAY",
              style: TextStyle(
                color: _isHovered ? accent : Colors.white,
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActionButtons(BuildContext context, Color accent) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. Save / Bookmark to Library Button (Now First)
        Tooltip(
          message: "Save to Library",
          child: AnimatedPressable(
            scaleFactor: 0.88,
            onTap: () => _handleSaveToLibrary(context),
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.16),
                shape: BoxShape.circle,
                border: Border.all(
                  color: accent.withValues(alpha: 0.6),
                  width: 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.28),
                    blurRadius: 6,
                    offset: const Offset(0, 1.5),
                  ),
                ],
              ),
              child: Center(
                child: _isSaving
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(accent),
                        ),
                      )
                    : Icon(
                        Icons.bookmark_add_rounded,
                        size: 16.5,
                        color: accent,
                      ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),

        // 2. Direct Share to Chat Button (Now Second)
        Tooltip(
          message: "Share to Chat",
          child: AnimatedPressable(
            scaleFactor: 0.88,
            onTap: () => _handleShareToChat(context),
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                shape: BoxShape.circle,
                border: Border.all(
                  color: accent.withValues(alpha: 0.65),
                  width: 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.25),
                    blurRadius: 6,
                    offset: const Offset(0, 1.5),
                  ),
                ],
              ),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Icon(
                    Icons.ios_share_rounded,
                    size: 15.5,
                    color: accent,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
