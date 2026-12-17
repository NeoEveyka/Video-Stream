import '../services/pimpbunny_service.dart';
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
import '../providers/link_provider.dart';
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
  final bool pinterestMode;
  final bool showPluginBadge;
  final VoidCallback? onTap;

  const PluginFeedCard({
    super.key,
    required this.item,
    this.plugin,
    this.inGrid = false,
    this.pinterestMode = false,
    this.showPluginBadge = true,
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

  Future<void> _handleSaveToLibrary(BuildContext context, {bool isSaved = false}) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    HapticFeedback.mediumImpact();
    try {
      final auth = context.read<AuthProvider>();
      final linkProv = context.read<LinkProvider>();
      final linkModel = item.toLinkModel(auth.userModel.uid);

      await linkProv.toggleBookmarkLink(auth.userModel.uid, linkModel);
      final isNowSaved = linkProv.isLinkSaved(auth.userModel.uid, linkModel);
      if (context.mounted) {
        InAppNotification.show(
          context,
          title: isNowSaved ? "Bookmark Saved 📌" : "Removed Bookmark 🔖",
          message: isNowSaved
              ? "Link saved to My Saved Links!"
              : "Link removed from My Saved Links.",
          type: isNowSaved ? NotificationType.success : NotificationType.info,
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
    DirectMediaShareSheet.showForLink(
      context,
      link,
      extraData: {
        'pluginId': item.pluginId,
        'linkId': item.id,
        'originalUrl': item.originalUrl,
        if (item.hasStream) 'extractedMp4Url': item.streamUrl,
        ...item.extra,
      },
    );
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
        : (item.thumbnailUrl.contains('pimpbunny')
            ? PimpbunnyService.sanitizePimpbunnyImageUrl(item.thumbnailUrl)
            : item.thumbnailUrl);

    if (widget.pinterestMode) {
      return _buildPinterestCard(context, theme, accent, displayImageUrl, isLiveTv);
    }

    final double cardRadius = inGrid ? 14.0 : 16.0;
    return RepaintBoundary(
      child: MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedPressable(
        scaleFactor: 0.97,
        onTap: () => _handleTap(context),
        borderRadius: BorderRadius.circular(cardRadius),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: EdgeInsets.only(bottom: inGrid ? 0 : 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: !theme.isLightTheme
                  ? [
                      theme.cardBgColor.withValues(alpha: 0.94),
                      const Color(0xFF111422).withValues(alpha: 0.96),
                    ]
                  : [
                      Colors.white.withValues(alpha: 0.96),
                      const Color(0xFFF8FAFC).withValues(alpha: 0.98),
                    ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(cardRadius),
            border: Border.all(
              color: _isHovered
                  ? accent.withValues(alpha: 0.85)
                  : (!theme.isLightTheme
                      ? Colors.white.withValues(alpha: 0.13)
                      : theme.glassBorderColor.withValues(alpha: 0.70)),
              width: _isHovered ? 1.3 : 1.0,
            ),
            boxShadow: [
              if (_isHovered)
                BoxShadow(
                  color: accent.withValues(alpha: 0.22),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                )
              else
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: theme.isLightTheme ? 0.07 : 0.22,
                  ),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(cardRadius),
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
    ),
    );
  }

  bool get _is18PlusItem {
    final pId = item.pluginId.toLowerCase();
    final cat = item.category.toLowerCase();
    final url = item.originalUrl.toLowerCase();
    final title = item.title.toLowerCase();
    return (widget.plugin?.is18Plus == true) ||
        pId.contains('mydesi') ||
        pId.contains('tikporn') ||
        pId.contains('pimpbunny') ||
        pId.contains('hotpic') ||
        pId.contains('kamababa') ||
        pId.contains('desi49') ||
        pId.contains('pornhub') ||
        pId.contains('xhamster') ||
        cat.contains('18+') ||
        cat.contains('adult') ||
        cat.contains('nsfw') ||
        cat.contains('pimpbunny') ||
        url.contains('mydesi') ||
        url.contains('tikporn') ||
        url.contains('pimpbunny') ||
        url.contains('pornhub') ||
        url.contains('xhamster') ||
        url.contains('desi49') ||
        url.contains('kamababa') ||
        url.contains('hotpic') ||
        title.contains('18+') ||
        title.contains('[18+]');
  }

  Widget _buildPinterestCard(
    BuildContext context,
    ThemeProvider theme,
    Color accent,
    String imageUrl,
    bool isLiveTv,
  ) {
    final pId = item.pluginId.toLowerCase();
    final cat = item.category.toLowerCase();
    final bool is18Plus = _is18PlusItem;
    final bool isPosterPortrait = pId.contains('framextv') ||
        pId.contains('gaiaflix') ||
        pId.contains('hdhub') ||
        pId.contains('vegamovie') ||
        pId.contains('hotpic') ||
        cat.contains('movie') ||
        cat.contains('series') ||
        cat.contains('anime');
    final double aspectRatio = isPosterPortrait ? 0.67 : (16 / 10);

    final String topBadgeLabel = is18Plus
        ? '18+'
        : (item.category.trim().isNotEmpty
            ? item.category.trim()
            : _pluginDisplayName);

    return RepaintBoundary(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _isHovered = true),
            onExit: (_) => setState(() => _isHovered = false),
            child: AnimatedPressable(
              scaleFactor: 0.97,
              borderRadius: BorderRadius.circular(14),
              onTap: () => _handleTap(context),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: theme.isLightTheme
                      ? Colors.grey.shade200
                      : const Color(0xFF141724),
                  border: Border.all(
                    color: theme.glassBorderColor.withValues(
                      alpha: theme.isLightTheme ? 0.6 : 0.45,
                    ),
                    width: 0.8,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: theme.isLightTheme ? 0.08 : 0.16,
                      ),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: AspectRatio(
                  aspectRatio: aspectRatio,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (imageUrl.isEmpty)
                        _buildImage(imageUrl, isLiveTv)
                      else
                        FastNetworkImage(
                          imageUrl: imageUrl,
                          fit: BoxFit.cover,
                          showFullWithBlur: false,
                          enhanceQuality: false,
                          memCacheWidth: 480,
                        ),
                      if (is18Plus)
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFFFF1744),
                                      Color(0xFFFF5252),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Text(
                                  "18+",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ),
                              if (item.duration.isNotEmpty) ...[
                                const SizedBox(width: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.90),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    item.duration,
                                    style: const TextStyle(
                                      color: Colors.black87,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        )
                      else if (item.duration.isNotEmpty)
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.90),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              item.duration,
                              style: const TextStyle(
                                color: Colors.black87,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        )
                      else if (topBadgeLabel.isNotEmpty)
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 120),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3.5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              topBadgeLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Thin Pinterest 3-dot row below thumbnail
          SizedBox(
            height: 26,
            child: Align(
              alignment: Alignment.centerRight,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _showPinterestDetailsSheet(context, accent, imageUrl),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Icon(
                    Icons.more_horiz_rounded,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showPinterestDetailsSheet(
    BuildContext context,
    Color accent,
    String imageUrl,
  ) {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final uid = ctx.read<AuthProvider>().userModel.uid;
            final isSaved = ctx.select<LinkProvider, bool>(
              (p) => p.isLinkSaved(uid, item.toLinkModel(uid)),
            );
            return Container(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 16),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (imageUrl.isNotEmpty)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: FastNetworkImage(
                            imageUrl: imageUrl,
                            width: 56,
                            height: 76,
                            fit: BoxFit.cover,
                            memCacheWidth: 240,
                          ),
                        ),
                      if (imageUrl.isNotEmpty) const SizedBox(width: 12),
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
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              [
                                _pluginDisplayName,
                                if (item.category.isNotEmpty) item.category,
                                if (item.duration.isNotEmpty) item.duration,
                              ].join(' • '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: accent,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (item.description.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                item.description,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            _handleTap(context);
                          },
                          icon: const Icon(Icons.open_in_new_rounded, size: 17),
                          label: const Text("Open"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: accent,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await _handleSaveToLibrary(context, isSaved: isSaved);
                          setSheetState(() {});
                        },
                        icon: Icon(
                          isSaved ? Icons.bookmark_rounded : Icons.bookmark_add_outlined,
                          size: 17,
                          color: isSaved ? const Color(0xFFFFB800) : AppColors.textPrimary,
                        ),
                        label: Text(
                          isSaved ? "Saved" : "Save",
                          style: TextStyle(
                            color: isSaved ? const Color(0xFFFFB800) : AppColors.textPrimary,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: AppColors.glassBorder),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        onPressed: () {
                          Navigator.pop(sheetCtx);
                          _handleShareToChat(context);
                        },
                        icon: Icon(Icons.share_rounded, color: AppColors.textPrimary),
                        tooltip: "Share",
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ── Grid Layout (Desktop & Tablets & Mobile Search Grid) ─────────────────────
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
        // 1. Fixed Poster Thumbnail Area with Badges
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

        // 2. Structured Information & Actions Footer with Fixed Height
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Fixed-height 2-line title container ensures all cards align horizontally
              SizedBox(
                height: 32,
                child: Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
              const SizedBox(height: 5),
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
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  _buildQuickActionButtons(context, accent, compact: true),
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
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF1E2538), Color(0xFF111625)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_pluginIcon, size: 28, color: Colors.white24),
              const SizedBox(height: 4),
              Text(
                "NO POSTER",
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.3),
                  fontSize: 8.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return FastNetworkImage(
      imageUrl: imageUrl,
      fit: BoxFit.cover,
      showFullWithBlur: false,
      enhanceQuality: false,
      memCacheWidth: 480,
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
              Colors.black.withValues(alpha: 0.75),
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
    final bool is18Plus = _is18PlusItem;

    final bool showPlugin = widget.showPluginBadge;

    String? ratingStr;
    final ratingMatch = RegExp(r'(\d+(?:\.\d+)?)\s*★').firstMatch(item.description);
    if (ratingMatch != null) {
      ratingStr = ratingMatch.group(1);
    }

    return Positioned(
      top: 6,
      left: 6,
      right: 6,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Plugin Source Badge Pill + optional 18+ tag
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Builder(
                  builder: (ctx) {
                    final uid = ctx.select<AuthProvider, String>((a) => a.userModel.uid);
                    final isSaved = ctx.select<LinkProvider, bool>(
                      (p) => p.isLinkSaved(uid, item.toLinkModel(uid)),
                    );
                    if (!isSaved) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 2.5),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFFFB800), Color(0xFFFF8C00)],
                          ),
                          borderRadius: BorderRadius.circular(6),
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black45,
                              blurRadius: 3,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.bookmark_rounded, color: Colors.black, size: 9),
                            SizedBox(width: 2.5),
                            Text(
                              "SAVED",
                              style: TextStyle(
                                color: Colors.black,
                                fontSize: 8.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                if (showPlugin)
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.82),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.75),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(_pluginIcon, color: accent, size: 10),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              _pluginDisplayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (is18Plus) ...[
                  if (showPlugin) const SizedBox(width: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFF1744), Color(0xFFFF5252)],
                      ),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: const Text(
                      "18+",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 8.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 4),
          // Category Tag Badge or Rating Badge
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (ratingStr != null && ratingStr.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.82),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.amber.withValues(alpha: 0.45), width: 0.7),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.star_rounded, color: Colors.amber, size: 10.5),
                      const SizedBox(width: 2),
                      Text(
                        ratingStr,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 8.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
              ],
              if (item.category.isNotEmpty &&
                  item.category != 'All' &&
                  !item.category.toLowerCase().contains('18+') &&
                  !item.category.toLowerCase().contains('adult') &&
                  item.category.toLowerCase() != _pluginDisplayName.toLowerCase())
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 96),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.white24, width: 0.6),
                      ),
                      child: Text(
                        item.category,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBadge(Color accent, bool isLiveTv) {
    if (isLiveTv) {
      return Positioned(
        bottom: 6,
        right: 6,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 2.5),
          decoration: BoxDecoration(
            color: const Color(0xFFEF4444),
            borderRadius: BorderRadius.circular(6),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFEF4444).withValues(alpha: 0.4),
                blurRadius: 6,
              ),
            ],
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.circle, color: Colors.white, size: 6),
              SizedBox(width: 3),
              Text(
                "LIVE",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 8.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (item.duration.isNotEmpty) {
      return Positioned(
        bottom: 6,
        right: 6,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.75),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: Colors.white24, width: 0.5),
          ),
          child: Text(
            item.duration,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 8.5,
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
      bottom: 6,
      left: 6,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: _isHovered ? 0.90 : 0.75),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: _isHovered
                ? accent.withValues(alpha: 0.9)
                : Colors.white.withValues(alpha: 0.25),
            width: 0.7,
          ),
          boxShadow: const [
            BoxShadow(
              color: Colors.black45,
              blurRadius: 3,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.play_arrow_rounded, color: accent, size: 12),
            const SizedBox(width: 2),
            Text(
              isLiveTv ? "WATCH" : "PLAY",
              style: TextStyle(
                color: _isHovered ? accent : Colors.white,
                fontSize: 8.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActionButtons(
    BuildContext context,
    Color accent, {
    bool compact = false,
  }) {
    final uid = context.select<AuthProvider, String>((a) => a.userModel.uid);
    final isSaved = context.select<LinkProvider, bool>(
      (p) => p.isLinkSaved(uid, item.toLinkModel(uid)),
    );

    final double btnSize = compact ? 26.0 : 32.0;
    final double iconSize = compact ? 13.0 : 16.0;
    final double shareIconSize = compact ? 12.5 : 15.0;
    final double radius = compact ? 7.0 : 16.0;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. Save / Bookmark to Library Button
        Tooltip(
          message: isSaved ? "Saved in Library (Tap to remove)" : "Save to Library",
          child: AnimatedPressable(
            scaleFactor: 0.88,
            onTap: () => _handleSaveToLibrary(context, isSaved: isSaved),
            child: Container(
              width: btnSize,
              height: btnSize,
              decoration: isSaved
                  ? BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFFB800), Color(0xFFFF8C00)],
                      ),
                      borderRadius: BorderRadius.circular(radius),
                      border: Border.all(color: Colors.white, width: 1.2),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFFF9100).withValues(alpha: 0.5),
                          blurRadius: compact ? 4 : 8,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    )
                  : BoxDecoration(
                      color: accent.withValues(alpha: compact ? 0.12 : 0.16),
                      borderRadius: BorderRadius.circular(radius),
                      border: Border.all(
                        color: accent.withValues(alpha: compact ? 0.45 : 0.6),
                        width: 0.9,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: compact ? 0.15 : 0.28),
                          blurRadius: compact ? 3 : 6,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
              child: Center(
                child: _isSaving
                    ? SizedBox(
                        width: compact ? 11 : 14,
                        height: compact ? 11 : 14,
                        child: CircularProgressIndicator(
                          strokeWidth: compact ? 1.6 : 2,
                          valueColor: AlwaysStoppedAnimation<Color>(isSaved ? Colors.black : accent),
                        ),
                      )
                    : Icon(
                        isSaved ? Icons.bookmark_rounded : Icons.bookmark_add_rounded,
                        size: iconSize,
                        color: isSaved ? Colors.black : accent,
                      ),
              ),
            ),
          ),
        ),
        SizedBox(width: compact ? 4 : 8),

        // 2. Direct Share to Chat Button
        Tooltip(
          message: "Share to Chat",
          child: AnimatedPressable(
            scaleFactor: 0.88,
            onTap: () => _handleShareToChat(context),
            child: Container(
              width: btnSize,
              height: btnSize,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: compact ? 0.10 : 0.14),
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(
                  color: accent.withValues(alpha: compact ? 0.45 : 0.65),
                  width: 0.9,
                ),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: compact ? 0.15 : 0.25),
                    blurRadius: compact ? 3 : 6,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Center(
                child: Padding(
                  padding: EdgeInsets.only(bottom: compact ? 1 : 2),
                  child: Icon(
                    Icons.ios_share_rounded,
                    size: shareIconSize,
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
