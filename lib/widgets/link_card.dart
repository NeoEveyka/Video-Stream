import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/link_model.dart';
import '../utils/app_router.dart';
import '../utils/constants.dart';
import '../utils/content_filter_util.dart';
import '../providers/auth_provider.dart';
import '../providers/link_provider.dart';
import '../providers/album_provider.dart';
import '../providers/theme_provider.dart';
import '../views/player/video_player_screen.dart';
import '../views/player/image_viewer_screen.dart';
import '../views/watch_party/watch_party_lobby_screen.dart';
import '../services/url_extractor_service.dart';
import '../services/watch_history_service.dart';
import 'animated_pressable.dart';
import 'fast_network_image.dart';
import 'in_app_notification.dart';
import '../utils/responsive_util.dart';
import '../views/profile/public_profile_screen.dart';
import '../views/chat/widgets/direct_media_share_sheet.dart';

class LinkCard extends StatefulWidget {
  final LinkModel link;
  final VoidCallback? onExtractTap;
  final VoidCallback? onDeleteTap;
  final VoidCallback? onEditTap;
  final bool isOwner;
  final bool showManagementOptions;
  final bool isLocked;
  final bool isDemo;
  final VoidCallback? onLockedTap;
  final bool showDemoToggle;
  final bool isDemoSelected;
  final VoidCallback? onToggleDemo;
  final bool showSetCoverOption;
  final VoidCallback? onSetCoverTap;
  final bool showPublicPinOption;
  final bool isPublicPinned;
  final VoidCallback? onTogglePublicPin;
  // Playlist support: pass album links so VideoPlayerScreen can auto-play next
  final List<LinkModel>? playlist;
  final int playlistIndex;
  final bool inGrid;
  final bool inPortraitGrid;
  final bool pinterestMode;

  const LinkCard({
    super.key,
    required this.link,
    this.onExtractTap,
    this.onDeleteTap,
    this.onEditTap,
    this.isOwner = false,
    this.showManagementOptions = false,
    this.isLocked = false,
    this.isDemo = false,
    this.onLockedTap,
    this.showDemoToggle = false,
    this.isDemoSelected = false,
    this.onToggleDemo,
    this.showSetCoverOption = false,
    this.onSetCoverTap,
    this.showPublicPinOption = false,
    this.isPublicPinned = false,
    this.onTogglePublicPin,
    this.playlist,
    this.playlistIndex = 0,
    this.inGrid = false,
    this.inPortraitGrid = false,
    this.pinterestMode = false,
  });

  @override
  State<LinkCard> createState() => _LinkCardState();
}

class _LinkCardState extends State<LinkCard> {
  String? _liveThumbnailUrl;
  bool _isAutoFetching = false;
  bool _isHovered = false;
  bool? _optimisticBookmarked;

  @override
  void initState() {
    super.initState();
    _checkAndAutoFetchThumbnail();
  }

  @override
  void didUpdateWidget(covariant LinkCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _optimisticBookmarked = null;
    if (oldWidget.link != widget.link ||
        oldWidget.link.thumbnailUrl != widget.link.thumbnailUrl ||
        oldWidget.link.title != widget.link.title ||
        oldWidget.link.duration != widget.link.duration ||
        oldWidget.link.originalUrl != widget.link.originalUrl) {
      _checkAndAutoFetchThumbnail();
    }
  }

  static bool _isRawVideoOrHtmlUrl(String url, LinkModel link) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return false;
    final lower = trimmed.toLowerCase();
    final pathOnly = lower.split('?').first.split('#').first;
    if (pathOnly.endsWith('.mp4') ||
        pathOnly.endsWith('.m3u8') ||
        pathOnly.endsWith('.webm') ||
        pathOnly.endsWith('.mkv') ||
        pathOnly.endsWith('.mov') ||
        pathOnly.endsWith('.avi') ||
        pathOnly.endsWith('.flv') ||
        pathOnly.endsWith('.ts') ||
        pathOnly.endsWith('.html') ||
        pathOnly.endsWith('.htm') ||
        pathOnly.endsWith('.php')) {
      return true;
    }
    if (!link.isImage) {
      if (link.extractedMp4Url != null &&
          link.extractedMp4Url!.trim().isNotEmpty &&
          trimmed == link.extractedMp4Url!.trim()) {
        return true;
      }
      if (link.originalUrl.trim().isNotEmpty &&
          trimmed == link.originalUrl.trim()) {
        return true;
      }
    }
    return false;
  }

  void _checkAndAutoFetchThumbnail() {
    final thumb = widget.link.thumbnailUrl.trim();
    final String? existingThumb =
        (thumb.isNotEmpty && !_isRawVideoOrHtmlUrl(thumb, widget.link))
            ? thumb
            : null;

    _liveThumbnailUrl = existingThumb;

    if (existingThumb == null || existingThumb.isEmpty) {
      _autoFetchLiveThumbnail();
    }
  }

  Future<void> _autoFetchLiveThumbnail() async {
    final requestedUrl = widget.link.originalUrl;
    if (_isAutoFetching || requestedUrl.isEmpty) return;
    _isAutoFetching = true;

    try {
      final result = await UrlExtractorService.extractMediaUrl(
        requestedUrl,
      );
      if (!mounted || widget.link.originalUrl != requestedUrl) return;

      final freshThumb = result.thumbnailUrl;
      if (freshThumb != null &&
          freshThumb.isNotEmpty &&
          !_isRawVideoOrHtmlUrl(freshThumb, widget.link)) {
        final isCurrentR2 =
            widget.link.thumbnailUrl.contains('r2.cloudflarestorage.com') ||
            widget.link.thumbnailUrl.contains('pub-') ||
            widget.link.thumbnailUrl.contains('firebasestorage');
        final isFreshR2 =
            freshThumb.contains('r2.cloudflarestorage.com') ||
            freshThumb.contains('pub-') ||
            freshThumb.contains('firebasestorage');

        final finalThumb = (isCurrentR2 && !isFreshR2)
            ? widget.link.thumbnailUrl
            : freshThumb;

        setState(() {
          _liveThumbnailUrl = finalThumb;
        });

        // Update link in provider & firestore silently
        final updatedLink = widget.link.copyWith(
          thumbnailUrl: finalThumb,
          extractedMp4Url:
              result.extractedMp4Url ?? widget.link.extractedMp4Url,
          title: (result.title != null && result.title!.isNotEmpty)
              ? result.title
              : widget.link.title,
        );
        context.read<LinkProvider>().updateLink(updatedLink);
      }
    } catch (_) {
    } finally {
      _isAutoFetching = false;
    }
  }

  void _openPlayer(BuildContext context) {
    if (widget.isLocked) {
      if (widget.onLockedTap != null) widget.onLockedTap!();
      return;
    }

    if (widget.link.isProcessing) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(
                Icons.hourglass_top_rounded,
                color: Colors.amber,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.link.processingStatus ??
                      '⏳ Preparing video on server... Not ready to play yet!',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: Colors.grey.shade900,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          duration: const Duration(seconds: 3),
        ),
      );
      return;
    }

    if (widget.link.isImage) {
      final fullResUrl =
          (widget.link.extractedMp4Url != null &&
              widget.link.extractedMp4Url!.isNotEmpty)
          ? widget.link.extractedMp4Url!
          : (widget.link.originalUrl.isNotEmpty
                ? widget.link.originalUrl
                : (widget.link.thumbnailUrl.isNotEmpty
                      ? widget.link.thumbnailUrl
                      : (_liveThumbnailUrl ?? '')));

      AppRouter.push(
        context,
        ImageViewerScreen(
          imageUrl: fullResUrl,
          title: widget.link.title,
          originalUrl: widget.link.originalUrl,
        ),
      );
      return;
    }

    Navigator.push(
      context,
      VideoPlayerScreen.route(
        link: widget.link,
        playlist: widget.playlist,
        playlistIndex: widget.playlistIndex,
      ),
    ).then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _handleDefaultReExtract(
    BuildContext context,
    LinkModel targetLink,
  ) async {
    InAppNotification.show(
      context,
      title: "Re-extracting Stream...",
      message: "Fetching fresh video stream, title & thumbnail...",
      type: NotificationType.info,
    );

    try {
      final result = await UrlExtractorService.extractMediaUrl(
        targetLink.originalUrl,
        forceRefresh: true,
      );

      if (result.success ||
          result.extractedMp4Url != null ||
          (result.thumbnailUrl != null && result.thumbnailUrl!.isNotEmpty) ||
          (result.title != null && result.title!.isNotEmpty)) {
        // Preserve manual title if user explicitly set a custom title
        final shouldUpdateTitle =
            !targetLink.hasCustomTitle &&
            (result.title != null && result.title!.trim().isNotEmpty);

        final newTitle = shouldUpdateTitle
            ? result.title!.trim()
            : targetLink.title;

        final newCategory =
            (result.category != null &&
                result.category!.isNotEmpty &&
                result.category != 'Other')
            ? result.category!
            : targetLink.category;

        // Preserve manual thumbnail if user explicitly set a custom thumbnail
        final shouldUpdateThumb =
            !targetLink.hasCustomThumbnail &&
            (result.thumbnailUrl != null &&
                result.thumbnailUrl!.trim().isNotEmpty);

        final newThumb = shouldUpdateThumb
            ? result.thumbnailUrl!.trim()
            : targetLink.thumbnailUrl;

        // Extract fresh stream URL
        final newStream =
            (result.extractedMp4Url != null &&
                result.extractedMp4Url!.isNotEmpty)
            ? result.extractedMp4Url!
            : targetLink.extractedMp4Url;

        final updatedLink = targetLink.copyWith(
          extractedMp4Url: newStream,
          thumbnailUrl: newThumb,
          title: newTitle,
          category: newCategory,
          duration: (result.duration != null && result.duration!.isNotEmpty)
              ? result.duration
              : targetLink.duration,
          videoUploadDate:
              (result.videoUploadDate != null &&
                  result.videoUploadDate!.isNotEmpty)
              ? result.videoUploadDate
              : targetLink.videoUploadDate,
          hasCustomThumbnail: targetLink.hasCustomThumbnail,
          hasCustomTitle: targetLink.hasCustomTitle,
          extractedAt: DateTime.now(),
        );

        if (context.mounted) {
          setState(() {
            _liveThumbnailUrl = newThumb;
          });
          await context.read<LinkProvider>().updateLink(updatedLink);
          if (context.mounted) {
            context.read<AlbumProvider>().updateCachedLinkInAlbums(updatedLink);
          }
          if (context.mounted) {
            final hasManual =
                targetLink.hasCustomTitle || targetLink.hasCustomThumbnail;
            InAppNotification.show(
              context,
              title: "Re-extract Complete! 🎉",
              message: hasManual
                  ? "Stream refreshed while keeping your manual customizations safe!"
                  : "Successfully updated video stream, title & thumbnail!",
              type: NotificationType.success,
            );
          }
        }
      } else {
        if (context.mounted) {
          InAppNotification.show(
            context,
            title: "Re-extract Result",
            message: result.message.isNotEmpty
                ? result.message
                : "Could not extract fresh stream.",
            type: NotificationType.warning,
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        InAppNotification.show(
          context,
          title: "Extraction Error",
          message: e.toString(),
          type: NotificationType.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final link = widget.link;
    final currentUserId = context.select<AuthProvider, String>(
      (a) => a.userModel.uid,
    );
    final isOwner =
        widget.isOwner ||
        (currentUserId.isNotEmpty && link.userId == currentUserId);

    if (!ContentFilterUtil.isLinkVisible(
      link,
      isPublicContext: link.isPublic && !isOwner,
      currentUserId: currentUserId,
    )) {
      return const SizedBox.shrink();
    }

    final showManagementOptions = widget.showManagementOptions;
    final isLocked = widget.isLocked;
    final isDemo = widget.isDemo;

    final theme = context.watch<ThemeProvider>();
    final isSavedInProvider = context.select<LinkProvider, bool>(
      (p) => p.isLinkSaved(currentUserId, link),
    );
    final isBookmarked = _optimisticBookmarked ?? isSavedInProvider;
    final bool is18Plus = ContentFilterUtil.is18PlusLink(link);

    final VoidCallback effectiveExtractTap =
        widget.onExtractTap ?? () => _handleDefaultReExtract(context, link);

    String domainHost = '';
    try {
      final uri = Uri.parse(link.originalUrl);
      domainHost = uri.host.replaceFirst(RegExp(r'^www\.'), '');
    } catch (_) {}

    final String faviconUrl = domainHost.isNotEmpty
        ? 'https://www.google.com/s2/favicons?domain=$domainHost&sz=64'
        : '';

    final String candidateImageUrl =
        (_liveThumbnailUrl != null && _liveThumbnailUrl!.isNotEmpty)
            ? _liveThumbnailUrl!
            : (widget.link.thumbnailUrl.isNotEmpty
                ? widget.link.thumbnailUrl
                : (widget.link.isImage
                    ? ((widget.link.extractedMp4Url != null &&
                            widget.link.extractedMp4Url!.isNotEmpty)
                        ? widget.link.extractedMp4Url!
                        : widget.link.originalUrl)
                    : ''));

    final String rawImageUrl =
        (!link.isImage && _isRawVideoOrHtmlUrl(candidateImageUrl, link))
            ? ''
            : candidateImageUrl;

    final displayImageUrl = rawImageUrl.isNotEmpty &&
            DomainResolverService.isHotPicUrl(rawImageUrl)
        ? DomainResolverService.buildHotPicFullUrl(rawImageUrl)
        : rawImageUrl;

    final String? fallbackVideoUrl = !link.isImage
        ? ((link.extractedMp4Url != null &&
                link.extractedMp4Url!.trim().isNotEmpty)
            ? link.extractedMp4Url!.trim()
            : (link.originalUrl.trim().isNotEmpty
                ? link.originalUrl.trim()
                : null))
        : null;

    final watchEntry = WatchHistoryService.getCachedEntry(
      link.id,
      originalUrl: link.originalUrl,
    );
    final int watchPosMs = watchEntry?.positionMs ?? 0;
    final int watchDurMs = watchEntry?.totalDurationMs ?? 0;
    final double watchProgressPct = watchEntry?.watchProgressPercentage ?? 0.0;

    final isDesktop = ResponsiveUtil.isDesktop(context);
    final inGrid = widget.inGrid || isDesktop;
    final String cardDate =
        (link.videoUploadDate != null &&
            link.videoUploadDate!.trim().isNotEmpty)
        ? link.videoUploadDate!.trim()
        : _formatCardDate(link.createdAt);

    if (widget.pinterestMode) {
      return _buildPinterestLinkCard(
        context,
        theme,
        link,
        currentUserId,
        isBookmarked,
        displayImageUrl,
        cardDate,
        domainHost,
        isLocked,
      );
    }

    final isDarkCard = !theme.isLightTheme;
    final double cardRadius = inGrid ? 14.0 : 16.0;
    final cardContent = Container(
      margin: EdgeInsets.only(bottom: inGrid ? 0 : 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDarkCard
              ? [
                  theme.cardBgColor.withValues(alpha: 0.94),
                  const Color(0xFF111320).withValues(alpha: 0.96),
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
              ? AppColors.primaryLight.withValues(alpha: 0.9)
              : (isLocked
                    ? Colors.amber.withValues(alpha: 0.6)
                    : isDemo
                    ? AppColors.successGreen.withValues(alpha: 0.6)
                    : (isDarkCard
                        ? Colors.white.withValues(alpha: 0.13)
                        : theme.glassBorderColor.withValues(alpha: 0.75))),
          width: _isHovered ? 1.5 : 1.0,
        ),
        boxShadow: [
          if (_isHovered)
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.24),
              blurRadius: 14,
              offset: const Offset(0, 4),
            )
          else
            BoxShadow(
              color: Colors.black.withValues(alpha: isDarkCard ? 0.22 : 0.07),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(cardRadius),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── 1. YouTube 16:9 THUMBNAIL VIEWPORT ────────────────────────────
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Background Thumbnail Image
                  Container(
                    color: AppColors.surfaceLight,
                    child: (displayImageUrl.isNotEmpty ||
                            (fallbackVideoUrl != null &&
                                fallbackVideoUrl.isNotEmpty))
                        ? FastNetworkImage(
                            imageUrl: displayImageUrl,
                            videoUrl: fallbackVideoUrl,
                            fit: BoxFit.cover,
                            showFullWithBlur: false,
                            enhanceQuality: false,
                            memCacheWidth: inGrid ? 480 : 640,
                            customPlaceholder: _buildDefaultThumbnail(),
                          )
                        : _buildDefaultThumbnail(),
                  ),

                  // Top & Bottom Subtle Contrast Gradients
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.black.withValues(alpha: 0.45),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.75),
                          ],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0.0, 0.5, 1.0],
                        ),
                      ),
                    ),
                  ),

                  // Top Badges (Left: Pinned, Image, Free Demo; Right: Save & 3-Dots Buttons)
                  Positioned(
                    top: 8,
                    left: 8,
                    right: 8,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 5,
                            runSpacing: 4,
                            children: [
                              if (widget.isPublicPinned &&
                                  widget.showPublicPinOption)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [
                                        Color(0xFFFFD700),
                                        Color(0xFFFF8C00),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(7),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Colors.black45,
                                        blurRadius: 4,
                                        offset: Offset(0, 1),
                                      ),
                                    ],
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.push_pin_rounded,
                                        color: Colors.black,
                                        size: 10.5,
                                      ),
                                      SizedBox(width: 3),
                                      Text(
                                        "PINNED",
                                        style: TextStyle(
                                          color: Colors.black,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 0.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (link.isImage)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.75),
                                    borderRadius: BorderRadius.circular(7),
                                    border: Border.all(
                                      color: AppColors.primaryLight.withValues(
                                        alpha: 0.7,
                                      ),
                                      width: 0.9,
                                    ),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Colors.black38,
                                        blurRadius: 4,
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.image_rounded,
                                        color: AppColors.primaryLight,
                                        size: 10.5,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        "IMAGE",
                                        style: TextStyle(
                                          color: AppColors.primaryLight,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (isDemo)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.successGreen,
                                    borderRadius: BorderRadius.circular(7),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Colors.black38,
                                        blurRadius: 4,
                                      ),
                                    ],
                                  ),
                                  child: const Text(
                                    "DEMO",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                ),
                              if (is18Plus)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [
                                        Color(0xFFFF1744),
                                        Color(0xFFFF5252),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(7),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Colors.black45,
                                        blurRadius: 4,
                                        offset: Offset(0, 1),
                                      ),
                                    ],
                                  ),
                                  child: const Text(
                                    "18+",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),

                        // Top-Right Action Buttons (Save + Share + 3-Dots Menu)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // 1. Save / Bookmark Button (Now First)
                            AnimatedPressable(
                              scaleFactor: 0.88,
                              onTap: () {
                                HapticFeedback.lightImpact();
                                final nextState = !isBookmarked;
                                setState(() {
                                  _optimisticBookmarked = nextState;
                                });
                                context.read<LinkProvider>().toggleBookmarkLink(
                                  currentUserId,
                                  link,
                                );
                                InAppNotification.show(
                                  context,
                                  title: nextState
                                      ? "Saved to Library"
                                      : "Removed from Library",
                                  message: nextState
                                      ? "Link bookmarked to My Saved Links."
                                      : "Link removed from My Saved Links.",
                                  type: nextState
                                      ? NotificationType.success
                                      : NotificationType.info,
                                );
                              },
                              child: Tooltip(
                                message: isBookmarked
                                    ? "Saved in Library (Tap to remove)"
                                    : "Save to Library",
                                child: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: isBookmarked
                                        ? Colors.black.withValues(alpha: 0.78)
                                        : Colors.black.withValues(alpha: 0.65),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: isBookmarked
                                          ? const Color(0xFFFFB800).withValues(alpha: 0.9)
                                          : Colors.white.withValues(alpha: 0.35),
                                      width: isBookmarked ? 1.3 : 1.0,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: isBookmarked
                                            ? const Color(0xFFFFB800).withValues(alpha: 0.35)
                                            : Colors.black45,
                                        blurRadius: isBookmarked ? 8 : 5,
                                        offset: const Offset(0, 1.5),
                                      ),
                                    ],
                                  ),
                                  child: Center(
                                    child: Icon(
                                      isBookmarked
                                          ? Icons.bookmark_rounded
                                          : Icons.bookmark_add_outlined,
                                      color: isBookmarked
                                          ? const Color(0xFFFFB800)
                                          : Colors.white,
                                      size: 17,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            // 2. Direct Share to Chat Button (Now Second)
                            AnimatedPressable(
                              scaleFactor: 0.88,
                              onTap: () {
                                DirectMediaShareSheet.showForLink(
                                  context,
                                  link,
                                );
                              },
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.65),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppColors.primaryLight.withValues(
                                      alpha: 0.75,
                                    ),
                                    width: 1.0,
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Colors.black38,
                                      blurRadius: 4,
                                      offset: Offset(0, 1.5),
                                    ),
                                  ],
                                ),
                                child: Center(
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 2),
                                    child: Icon(
                                      Icons.ios_share_rounded,
                                      color: AppColors.primaryLight,
                                      size: 15.5,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Theme(
                              data: Theme.of(
                                context,
                              ).copyWith(cardColor: AppColors.surface),
                              child: PopupMenuButton<String>(
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 32,
                                ),
                                offset: const Offset(0, 36),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  side: BorderSide(
                                    color: AppColors.glassBorder,
                                    width: 1.1,
                                  ),
                                ),
                                onSelected: (value) {
                                  if (value == 'share') {
                                    DirectMediaShareSheet.showForLink(
                                      context,
                                      link,
                                    );
                                  } else if (value == 'party') {
                                    final playable =
                                        (link.extractedMp4Url != null &&
                                            link.extractedMp4Url!.isNotEmpty)
                                        ? link.extractedMp4Url!
                                        : link.originalUrl;
                                    AppRouter.push(
                                      context,
                                      WatchPartyLobbyScreen(
                                        prefillUrl: playable,
                                        prefillTitle: link.title,
                                      ),
                                    );
                                  } else if (value == 'toggle_demo' &&
                                      widget.onToggleDemo != null) {
                                    widget.onToggleDemo!();
                                  } else if (value == 'set_cover' &&
                                      widget.onSetCoverTap != null) {
                                    widget.onSetCoverTap!();
                                  } else if (value == 'reextract') {
                                    effectiveExtractTap();
                                  } else if (value == 'bookmark') {
                                    final nextState = !isBookmarked;
                                    setState(() {
                                      _optimisticBookmarked = nextState;
                                    });
                                    context
                                        .read<LinkProvider>()
                                        .toggleBookmarkLink(
                                          currentUserId,
                                          link,
                                        );
                                  } else if (value == 'pin' &&
                                      widget.onTogglePublicPin != null) {
                                    widget.onTogglePublicPin!();
                                  } else if (value == 'edit' &&
                                      widget.onEditTap != null) {
                                    widget.onEditTap!();
                                  } else if (value == 'delete' &&
                                      widget.onDeleteTap != null) {
                                    widget.onDeleteTap!();
                                  }
                                },
                                itemBuilder: (BuildContext context) =>
                                    <PopupMenuEntry<String>>[
                                      PopupMenuItem<String>(
                                        value: 'share',
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.ios_share_rounded,
                                              color: AppColors.primaryLight,
                                              size: 18,
                                            ),
                                            const SizedBox(width: 10),
                                            Text(
                                              'Share to Chat',
                                              style: TextStyle(
                                                color: AppColors.textPrimary,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (!link.isImage)
                                        PopupMenuItem<String>(
                                          value: 'party',
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.groups_rounded,
                                                color: AppColors.primaryLight,
                                                size: 18,
                                              ),
                                              const SizedBox(width: 10),
                                              Text(
                                                'Watch Party',
                                                style: TextStyle(
                                                  color: AppColors.textPrimary,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      if (widget.showDemoToggle &&
                                          widget.onToggleDemo != null)
                                        PopupMenuItem<String>(
                                          value: 'toggle_demo',
                                          child: Row(
                                            children: [
                                              Icon(
                                                widget.isDemoSelected
                                                    ? Icons.star_rounded
                                                    : Icons.star_border_rounded,
                                                color: Colors.amber,
                                                size: 18,
                                              ),
                                              const SizedBox(width: 10),
                                              Text(
                                                widget.isDemoSelected
                                                    ? 'Remove Free Demo'
                                                    : 'Set as Free Demo Video',
                                                style: TextStyle(
                                                  color: AppColors.textPrimary,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      if (widget.showSetCoverOption &&
                                          widget.onSetCoverTap != null)
                                        PopupMenuItem<String>(
                                          value: 'set_cover',
                                          child: Row(
                                            children: [
                                              const Icon(
                                                Icons.collections_rounded,
                                                color: Colors.cyanAccent,
                                                size: 18,
                                              ),
                                              const SizedBox(width: 10),
                                              Text(
                                                'Set as Album Cover',
                                                style: TextStyle(
                                                  color: AppColors.textPrimary,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      PopupMenuItem<String>(
                                        value: 'reextract',
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.refresh_rounded,
                                              color: AppColors.primaryLight,
                                              size: 18,
                                            ),
                                            const SizedBox(width: 10),
                                            Text(
                                              'Re-extract Stream',
                                              style: TextStyle(
                                                color: AppColors.textPrimary,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      PopupMenuItem<String>(
                                        value: 'bookmark',
                                        child: Row(
                                          children: [
                                            Icon(
                                              isBookmarked
                                                  ? Icons.bookmark_rounded
                                                  : Icons.bookmark_add_outlined,
                                              color: isBookmarked
                                                  ? const Color(0xFFFFB800)
                                                  : AppColors.textSecondary,
                                              size: 18,
                                            ),
                                            const SizedBox(width: 10),
                                            Text(
                                              isBookmarked
                                                  ? 'Saved in Library (Tap to remove)'
                                                  : 'Save to Library',
                                              style: TextStyle(
                                                color: isBookmarked
                                                    ? const Color(0xFFFFB800)
                                                    : AppColors.textPrimary,
                                                fontSize: 13,
                                                fontWeight: isBookmarked
                                                    ? FontWeight.bold
                                                    : FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (widget.showPublicPinOption &&
                                          widget.onTogglePublicPin != null)
                                        PopupMenuItem<String>(
                                          value: 'pin',
                                          child: Row(
                                            children: [
                                              Icon(
                                                widget.isPublicPinned
                                                    ? Icons.push_pin_rounded
                                                    : Icons.push_pin_outlined,
                                                color: Colors.amber,
                                                size: 18,
                                              ),
                                              const SizedBox(width: 10),
                                              Text(
                                                widget.isPublicPinned
                                                    ? 'Unpin from Top'
                                                    : 'Pin to Top',
                                                style: TextStyle(
                                                  color: AppColors.textPrimary,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      if (widget.onEditTap != null)
                                        PopupMenuItem<String>(
                                          value: 'edit',
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.edit_rounded,
                                                color: AppColors.secondary,
                                                size: 18,
                                              ),
                                              const SizedBox(width: 10),
                                              Text(
                                                'Edit Video',
                                                style: TextStyle(
                                                  color: AppColors.textPrimary,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      if (widget.onDeleteTap != null)
                                        PopupMenuItem<String>(
                                          value: 'delete',
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.delete_outline_rounded,
                                                color: AppColors.danger,
                                                size: 18,
                                              ),
                                              const SizedBox(width: 10),
                                              const Text(
                                                'Delete Video',
                                                style: TextStyle(
                                                  color: Colors.redAccent,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                child: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.65),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.3,
                                      ),
                                      width: 1.0,
                                    ),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Colors.black45,
                                        blurRadius: 4,
                                        offset: Offset(0, 1.5),
                                      ),
                                    ],
                                  ),
                                  child: const Center(
                                    child: Icon(
                                      Icons.more_vert_rounded,
                                      color: Colors.white,
                                      size: 16.5,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Bottom-Right YouTube Duration Badge
                  if (!link.isImage &&
                      link.duration != null &&
                      link.duration!.trim().isNotEmpty)
                    Positioned(
                      bottom: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.8),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.18),
                            width: 0.6,
                          ),
                          boxShadow: const [
                            BoxShadow(color: Colors.black45, blurRadius: 4),
                          ],
                        ),
                        child: Text(
                          link.duration!.trim(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                    ),

                  // Bottom-Left Watched Progress Pill Badge
                  if (watchPosMs > 2000 && !link.isImage && !isLocked)
                    Positioned(
                      bottom: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: Colors.redAccent.withValues(alpha: 0.8),
                            width: 0.8,
                          ),
                        ),
                        child: Text(
                          watchDurMs > 0
                              ? "${watchProgressPct.round()}% WATCHED"
                              : "RESUME ${(watchPosMs ~/ 60000)}:${((watchPosMs ~/ 1000) % 60).toString().padLeft(2, '0')}",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    )
                  else if (!link.isImage && !isLocked)
                    Positioned(
                      bottom: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.22),
                            width: 0.7,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.play_arrow_rounded,
                              color: AppColors.primary,
                              size: 13,
                            ),
                            const SizedBox(width: 3),
                            const Text(
                              "PLAY",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Bottom Edge Red Watch History Progress Bar
                  if (watchPosMs > 2000 && !link.isImage)
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: Container(
                        height: 3,
                        color: Colors.black45,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor:
                                (watchProgressPct > 0
                                        ? (watchProgressPct / 100.0)
                                        : 0.35)
                                    .clamp(0.02, 1.0),
                            child: Container(color: const Color(0xFFFF0000)),
                          ),
                        ),
                      ),
                    ),

                  // Locked Center Overlay Badge
                  if (isLocked)
                    Positioned.fill(
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black87,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.amber, width: 1.2),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.lock_rounded,
                                color: Colors.amber,
                                size: 14,
                              ),
                              SizedBox(width: 5),
                              Text(
                                "LOCKED",
                                style: TextStyle(
                                  color: Colors.amber,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                  // Processing Overlay
                  if (link.isProcessing)
                    Positioned.fill(
                      child: Container(
                        color: Colors.black87,
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.amber,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                link.processingStatus ?? 'Processing...',
                                style: const TextStyle(
                                  color: Colors.amber,
                                  fontSize: 10.5,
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
            ),

            // ── 2. YOUTUBE VIDEO METADATA & ACTIONS FOOTER ────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 11, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Left: Channel / Creator / Domain Avatar Circle
                      GestureDetector(
                        onTap: (link.userId.isNotEmpty)
                            ? () {
                                PublicProfileScreen.open(
                                  context,
                                  userId: link.userId,
                                  userName: link.userName.isNotEmpty
                                      ? link.userName
                                      : domainHost,
                                  userAvatar: link.userAvatar,
                                );
                              }
                            : null,
                        child: Container(
                          width: 36,
                          height: 36,
                          margin: const EdgeInsets.only(right: 11, top: 1),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.16),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: link.userAvatar.isNotEmpty
                                  ? AppColors.primaryLight.withValues(
                                      alpha: 0.65,
                                    )
                                  : AppColors.glassBorder.withValues(
                                      alpha: 0.6,
                                    ),
                              width: link.userAvatar.isNotEmpty ? 1.4 : 0.9,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.25),
                                blurRadius: 4,
                                offset: const Offset(0, 1.5),
                              ),
                            ],
                          ),
                          child: ClipOval(
                            child:
                                (link.userAvatar.isNotEmpty ||
                                    faviconUrl.isNotEmpty)
                                ? SizedBox(
                                    width: 36,
                                    height: 36,
                                    child: AspectRatio(
                                      aspectRatio: 1.0,
                                      child: FastNetworkImage(
                                        imageUrl: link.userAvatar.isNotEmpty
                                            ? link.userAvatar
                                            : faviconUrl,
                                        width: 36,
                                        height: 36,
                                        memCacheWidth: 256,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  )
                                : Center(
                                    child: Text(
                                      (link.userName.isNotEmpty
                                              ? link.userName[0]
                                              : (domainHost.isNotEmpty
                                                    ? domainHost[0]
                                                    : 'V'))
                                          .toUpperCase(),
                                      style: TextStyle(
                                        color: AppColors.primaryLight,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14.5,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      ),

                      // Center: Video Title + Single Metadata Line (Domain & Date)
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              link.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 13.5,
                                height: 1.25,
                                letterSpacing: -0.1,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    domainHost.isNotEmpty
                                        ? "$domainHost • $cardDate"
                                        : (link.userName.isNotEmpty
                                              ? "${link.userName} • $cardDate"
                                              : cardDate),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: AppColors.textSecondary,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),
                                ),
                                if (link.category.isNotEmpty &&
                                    link.category != 'Other') ...[
                                  const SizedBox(width: 6),
                                  Flexible(
                                    fit: FlexFit.loose,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5.5,
                                        vertical: 1.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: is18Plus
                                            ? const Color(0xFFFF1744).withValues(alpha: 0.15)
                                            : AppColors.surfaceLight.withValues(
                                                alpha: 0.8,
                                              ),
                                        borderRadius: BorderRadius.circular(5),
                                        border: Border.all(
                                          color: is18Plus
                                              ? const Color(0xFFFF1744).withValues(alpha: 0.5)
                                              : AppColors.glassBorder.withValues(
                                                  alpha: 0.75,
                                                ),
                                          width: 0.7,
                                        ),
                                      ),
                                      child: Text(
                                        link.category,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: is18Plus
                                              ? const Color(0xFFFF5252)
                                              : AppColors.textSecondary,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  // Owner Public/Private Switch Toggle
                  if (showManagementOptions && isOwner) ...[
                    const SizedBox(height: 6),
                    Divider(color: AppColors.glassBorder, height: 1),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Icon(
                                link.isPublic
                                    ? Icons.public_rounded
                                    : Icons.lock_outline_rounded,
                                size: 13,
                                color: link.isPublic
                                    ? AppColors.primaryLight
                                    : AppColors.warningYellow,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  link.isPublic
                                      ? "Public Feed (ON)"
                                      : "Private Collection",
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: link.isPublic
                                        ? AppColors.primaryLight
                                        : AppColors.warningYellow,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        SizedBox(
                          height: 22,
                          child: Switch(
                            value: link.isPublic,
                            activeThumbColor: AppColors.primaryLight,
                            activeTrackColor: AppColors.primary.withValues(
                              alpha: 0.3,
                            ),
                            inactiveThumbColor: AppColors.textMuted,
                            inactiveTrackColor: AppColors.glassBorder,
                            onChanged: (val) {
                              final updatedLink = link.copyWith(isPublic: val);
                              context.read<LinkProvider>().updateLink(
                                updatedLink,
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );

    final interactiveCard = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedScale(
        scale: _isHovered ? 1.015 : 1.0,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        child: AnimatedPressable(
          scaleFactor: 0.97,
          onTap: () => _openPlayer(context),
          borderRadius: BorderRadius.circular(16),
          child: cardContent,
        ),
      ),
    );

    return RepaintBoundary(
      child: inGrid ? interactiveCard : Center(child: interactiveCard),
    );
  }

  Widget _buildPinterestLinkCard(
    BuildContext context,
    ThemeProvider theme,
    LinkModel link,
    String currentUserId,
    bool isBookmarked,
    String displayImageUrl,
    String cardDate,
    String domainHost,
    bool isLocked,
  ) {
    final double aspectRatio = link.isPortrait ? 0.68 : (16 / 10);
    final bool is18Plus = ContentFilterUtil.is18PlusLink(link);
    final String candidateImageUrl =
        (_liveThumbnailUrl != null && _liveThumbnailUrl!.isNotEmpty)
            ? _liveThumbnailUrl!
            : (link.thumbnailUrl.isNotEmpty
                ? link.thumbnailUrl
                : (link.isImage
                    ? ((link.extractedMp4Url != null &&
                            link.extractedMp4Url!.isNotEmpty)
                        ? link.extractedMp4Url!
                        : link.originalUrl)
                    : ''));
    final String safeImageUrl =
        (!link.isImage && _isRawVideoOrHtmlUrl(candidateImageUrl, link))
            ? ''
            : candidateImageUrl;
    final String effectivePinterestImageUrl = safeImageUrl.isNotEmpty &&
            DomainResolverService.isHotPicUrl(safeImageUrl)
        ? DomainResolverService.buildHotPicFullUrl(safeImageUrl)
        : safeImageUrl;
    final String? fallbackVideoUrl = !link.isImage
        ? ((link.extractedMp4Url != null &&
                link.extractedMp4Url!.trim().isNotEmpty)
            ? link.extractedMp4Url!.trim()
            : (link.originalUrl.trim().isNotEmpty
                ? link.originalUrl.trim()
                : null))
        : null;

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
              onTap: () => _openPlayer(context),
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
                      if (effectivePinterestImageUrl.isNotEmpty ||
                          (fallbackVideoUrl != null &&
                              fallbackVideoUrl.isNotEmpty))
                        FastNetworkImage(
                          imageUrl: effectivePinterestImageUrl,
                          videoUrl: fallbackVideoUrl,
                          fit: BoxFit.cover,
                          showFullWithBlur: false,
                          enhanceQuality: false,
                          memCacheWidth: 480,
                          customPlaceholder: _buildDefaultThumbnail(),
                        )
                      else
                        _buildDefaultThumbnail(),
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
                              if (!link.isImage &&
                                  link.duration != null &&
                                  link.duration!.trim().isNotEmpty) ...[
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
                                    link.duration!.trim(),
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
                      else if (!link.isImage &&
                          link.duration != null &&
                          link.duration!.trim().isNotEmpty)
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
                              link.duration!.trim(),
                              style: const TextStyle(
                                color: Colors.black87,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        )
                      else if (widget.isPublicPinned && widget.showPublicPinOption)
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.star_rounded, color: Colors.amber, size: 12),
                                SizedBox(width: 3),
                                Text(
                                  "PINNED",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (isLocked)
                        Positioned.fill(
                          child: Container(
                            color: Colors.black45,
                            child: const Center(
                              child: Icon(Icons.lock_rounded, color: Colors.amber, size: 28),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            height: 26,
            child: Align(
              alignment: Alignment.centerRight,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _showPinterestLinkDetailsSheet(
                  context,
                  link,
                  currentUserId,
                  displayImageUrl,
                  cardDate,
                  domainHost,
                ),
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

  void _showPinterestLinkDetailsSheet(
    BuildContext context,
    LinkModel link,
    String currentUserId,
    String displayImageUrl,
    String cardDate,
    String domainHost,
  ) {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final isSavedInProvider = ctx.select<LinkProvider, bool>(
              (p) => p.isLinkSaved(currentUserId, link),
            );
            final saved = _optimisticBookmarked ?? isSavedInProvider;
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
                      if (displayImageUrl.isNotEmpty)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: FastNetworkImage(
                            imageUrl: displayImageUrl,
                            width: 56,
                            height: 76,
                            fit: BoxFit.cover,
                            memCacheWidth: 240,
                          ),
                        ),
                      if (displayImageUrl.isNotEmpty) const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              link.cleanTitle,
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
                                if (link.userName.isNotEmpty) link.userName else domainHost,
                                if (link.category.isNotEmpty) link.category,
                                if (link.duration != null && link.duration!.isNotEmpty)
                                  link.duration!,
                                cardDate,
                              ].join(' • '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.primaryLight,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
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
                            _openPlayer(context);
                          },
                          icon: Icon(
                            link.isImage ? Icons.image_rounded : Icons.play_arrow_rounded,
                            size: 18,
                          ),
                          label: Text(link.isImage ? "View" : "Play"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          final nextState = !saved;
                          setState(() => _optimisticBookmarked = nextState);
                          setSheetState(() {});
                          ctx.read<LinkProvider>().toggleBookmarkLink(currentUserId, link);
                          InAppNotification.show(
                            context,
                            title: nextState ? "Saved to Library" : "Removed from Library",
                            message: nextState
                                ? "Link bookmarked to My Saved Links."
                                : "Link removed from My Saved Links.",
                            type: nextState ? NotificationType.success : NotificationType.info,
                          );
                        },
                        icon: Icon(
                          saved ? Icons.bookmark_rounded : Icons.bookmark_add_outlined,
                          size: 17,
                          color: saved ? const Color(0xFFFFB800) : AppColors.textPrimary,
                        ),
                        label: Text(
                          saved ? "Saved" : "Save",
                          style: TextStyle(
                            color: saved ? const Color(0xFFFFB800) : AppColors.textPrimary,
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
                          DirectMediaShareSheet.showForLink(context, link);
                        },
                        icon: Icon(Icons.share_rounded, color: AppColors.textPrimary),
                        tooltip: "Share",
                      ),
                      if (widget.isOwner && widget.onDeleteTap != null)
                        IconButton(
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            widget.onDeleteTap?.call();
                          },
                          icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                          tooltip: "Delete",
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

  String _formatCardDate(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inDays > 365) {
      return "${dt.day}/${dt.month}/${dt.year}";
    } else if (diff.inDays >= 30) {
      final months = (diff.inDays / 30).floor();
      return "$months mo ago";
    } else if (diff.inDays > 0) {
      return "${diff.inDays}d ago";
    } else if (diff.inHours > 0) {
      return "${diff.inHours}h ago";
    } else if (diff.inMinutes > 0) {
      return "${diff.inMinutes}m ago";
    } else {
      return "Just now";
    }
  }

  Widget _buildDefaultThumbnail() {
    return Container(
      color: AppColors.surface,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              widget.link.isImage
                  ? Icons.image_rounded
                  : Icons.video_library_rounded,
              color: widget.link.isImage ? Colors.cyan : AppColors.textMuted,
              size: 40,
            ),
            const SizedBox(height: 6),
            Text(
              widget.link.isImage
                  ? "Image Preview"
                  : "${AppConstants.appName} Player",
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
