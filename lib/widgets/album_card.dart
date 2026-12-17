import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/album_model.dart';
import '../providers/link_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/album_provider.dart';
import '../providers/theme_provider.dart';
import '../services/cloudflare_db_service.dart';
import '../services/domain_resolver_service.dart';
import '../utils/app_router.dart';
import '../utils/constants.dart';
import 'animated_pressable.dart';
import '../utils/content_filter_util.dart';
import '../views/albums/album_detail_screen.dart';
import '../views/profile/public_profile_screen.dart';
import 'fast_network_image.dart';
import 'create_album_dialog.dart';
import 'delete_album_dialog.dart';
import 'reorder_album_items_sheet.dart';

/// Global In-Memory Cache for Resolved Album Cover Thumbnails
class AlbumCoverCache {
  static final Map<String, String> _cache = {};

  static String? get(String albumId) => _cache[albumId];

  static void set(String albumId, String coverUrl) {
    if (coverUrl.trim().isNotEmpty) {
      _cache[albumId] = coverUrl.trim();
    }
  }
}

/// Fixed-size Album Card used both in horizontal carousel (Home Feed)
/// and in the vertical Albums Screen list.
class AlbumCard extends StatefulWidget {
  final AlbumModel album;

  /// true  → compact fixed 160×220 card for horizontal Home Feed carousel
  /// false → full-width card for AlbumsScreen vertical list
  final bool isHorizontal;
  final bool isGrid;
  final bool compactLibrary;
  final bool showPublicPinOption;
  final bool isPublicPinned;
  final VoidCallback? onTogglePublicPin;

  const AlbumCard({
    super.key,
    required this.album,
    this.isHorizontal = false,
    this.isGrid = false,
    this.compactLibrary = false,
    this.showPublicPinOption = false,
    this.isPublicPinned = false,
    this.onTogglePublicPin,
  });

  @override
  State<AlbumCard> createState() => _AlbumCardState();
}

class _AlbumCardState extends State<AlbumCard> {
  // ─── Fixed Sizes ──────────────────────────────────────────
  static const double _hCardWidth = 160.0;
  static const double _hCardHeight = 220.0;

  double get _cardRadius => (widget.isGrid || widget.compactLibrary)
      ? 14.0
      : (widget.isHorizontal ? 18.0 : 16.0);

  String _fetchedCover = '';
  bool _isFetching = false;
  bool _isHovered = false;

  @override
  void initState() {
    super.initState();
    _resolveCover();
  }

  @override
  void didUpdateWidget(covariant AlbumCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.album.id != widget.album.id ||
        oldWidget.album.coverUrl != widget.album.coverUrl ||
        oldWidget.album.linkIds.length != widget.album.linkIds.length) {
      _resolveCover();
    }
  }

  void _resolveCover() {
    if (widget.album.coverUrl.trim().isNotEmpty) {
      _fetchedCover = widget.album.coverUrl.trim();
      AlbumCoverCache.set(widget.album.id, _fetchedCover);
      return;
    }

    final cached = AlbumCoverCache.get(widget.album.id);
    if (cached != null && cached.isNotEmpty) {
      _fetchedCover = cached;
      return;
    }

    _fetchCoverFromDb();
  }

  Future<void> _fetchCoverFromDb() async {
    if (_isFetching) return;
    _isFetching = true;

    try {
      final links = await CloudflareDbService.instance.getLinksForAlbum(widget.album);
      if (links.isNotEmpty) {
        if (mounted) {
          context.read<AlbumProvider>().cacheAlbumLinks(widget.album.id, links);
        }
        for (final l in links) {
          if (l.thumbnailUrl.trim().isNotEmpty) {
            final foundThumb = l.thumbnailUrl.trim();
            AlbumCoverCache.set(widget.album.id, foundThumb);
            if (mounted) {
              setState(() {
                _fetchedCover = foundThumb;
              });
            }
            // Only persist resolved cover to Cloudflare DB if current user owns the album
            final currentUserId =
                mounted ? context.read<AuthProvider>().userModel.uid : '';
            final isOwner =
                currentUserId.isNotEmpty && widget.album.userId == currentUserId;
            if (isOwner) {
              final updatedAlbum = widget.album.copyWith(coverUrl: foundThumb);
              CloudflareDbService.instance.updateAlbum(updatedAlbum);
            }
            break;
          }
        }
      }
    } catch (_) {
    } finally {
      _isFetching = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = context.select<AuthProvider, String>((a) => a.userModel.uid);
    final isBookmarked = widget.album.isSavedBy(currentUserId);
    final linkProvider = context.read<LinkProvider>();
    final albumProvider = context.read<AlbumProvider>();

    final allLinks = linkProvider.allRawLinks;

    String effectiveCover = widget.album.getEffectiveCoverUrl(allLinks);
    if (effectiveCover.isEmpty && _fetchedCover.isNotEmpty) {
      effectiveCover = _fetchedCover;
    }
    if (DomainResolverService.isHotPicUrl(effectiveCover)) {
      effectiveCover = DomainResolverService.buildHotPicFullUrl(effectiveCover);
    }

    final counts = albumProvider.getAlbumCounts(
      widget.album,
      allLinks,
    );
    final int videoCount = counts.videoCount;
    final int photoCount = counts.photoCount;
    final int folderCount = counts.subAlbumCount;

    final bool hasDemo = widget.album.isPaid &&
        !widget.album.isUnlockedForUser(currentUserId, allAlbums: albumProvider.accessibleAlbums) &&
        (widget.album.demoLinkIds.isNotEmpty ||
            (widget.album.demoLinkId.isNotEmpty &&
                widget.album.demoLinkId.trim().isNotEmpty) ||
            (widget.album.demoLinkUrl.isNotEmpty &&
                widget.album.demoLinkUrl.trim().isNotEmpty));

    final bool isOwner = currentUserId.isNotEmpty &&
        (widget.album.userId.isEmpty || widget.album.userId == currentUserId);

    if (!ContentFilterUtil.isAlbumVisible(
      widget.album,
      allLinks,
      isPublicContext: widget.album.isPublic && !isOwner,
      currentUserId: currentUserId,
      allAlbums: albumProvider.accessibleAlbums,
    )) {

      return const SizedBox.shrink();
    }

    final cardWidget = widget.compactLibrary
        ? _buildCompactLibraryCard(context, currentUserId, isOwner, isBookmarked, effectiveCover, videoCount, photoCount, folderCount)
        : (widget.isHorizontal
            ? _buildHorizontalCard(context, currentUserId, isOwner, isBookmarked, effectiveCover, videoCount, photoCount, folderCount, hasDemo)
            : widget.isGrid
                ? _buildGridCard(context, currentUserId, isOwner, isBookmarked, effectiveCover, videoCount, photoCount, folderCount, hasDemo)
                : _buildVerticalCard(context, currentUserId, isOwner, isBookmarked, effectiveCover, videoCount, photoCount, folderCount, hasDemo));

    return RepaintBoundary(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: AnimatedScale(
          scale: _isHovered ? 1.02 : 1.0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: AnimatedPressable(
            scaleFactor: 0.96,
            borderRadius: BorderRadius.circular(_cardRadius),
            onTap: () => AppRouter.push(
              context,
              AlbumDetailScreen(album: widget.album),
            ),
            child: widget.compactLibrary
                ? cardWidget
                : Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: _buildStackedAlbumFrame(child: cardWidget),
                  ),
          ),
        ),
      ),
    );
  }

  /// Clean, structured Album Card for Library screen (no overflowing stack layers or badge clutter)
  Widget _buildCompactLibraryCard(
    BuildContext context,
    String currentUserId,
    bool isOwner,
    bool isBookmarked,
    String cover,
    int videoCount,
    int photoCount,
    int folderCount,
  ) {
    final theme = context.watch<ThemeProvider>();
    final totalMedia = videoCount + photoCount;
    final subtitleParts = <String>[
      if (folderCount > 0) "$folderCount ${folderCount == 1 ? 'folder' : 'folders'}",
      "$totalMedia ${totalMedia == 1 ? 'item' : 'items'}",
      if (!isOwner && widget.album.userName.isNotEmpty) widget.album.userName,
    ];

    final isDark = !theme.isLightTheme;
    return Container(
      decoration: BoxDecoration(
        color: theme.cardBgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.glassBorderColor,
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.20 : 0.07),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                _buildCoverImage(cover),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.25),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.65),
                        ],
                        stops: const [0.0, 0.45, 1.0],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!isOwner)
                        _buildBookmarkButton(context, currentUserId, isBookmarked, compact: true),
                      if (isOwner) ...[
                        _buildManageButton(context, currentUserId, compact: true),
                      ],
                    ],
                  ),
                ),
                if (totalMedia > 0 || folderCount > 0)
                  Positioned(
                    bottom: 6,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        totalMedia > 0 ? "$totalMedia items" : "$folderCount folders",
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
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.album.title.replaceAll('[18+]', '').trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitleParts.join(' • '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 3D Stacked Card Effect for Album cards (gives physical album / collection stack look)
  Widget _buildStackedAlbumFrame({required Widget child}) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          top: -4,
          left: 6,
          right: 6,
          bottom: 4,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(_cardRadius),
              border: Border.all(
                color: AppColors.primaryLight.withValues(alpha: 0.35),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.20),
                  blurRadius: 6,
                ),
              ],
            ),
          ),
        ),
        child,
      ],
    );
  }

  /// Distinctive "ALBUM" Folder Badge
  Widget _albumFolderBadge({bool compact = false}) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 5 : 7, vertical: compact ? 2.5 : 3.5),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.primary, AppColors.primaryLight],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(6),
        boxShadow: const [
          BoxShadow(color: Colors.black45, blurRadius: 4, offset: Offset(0, 1)),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.folder_copy_rounded,
            color: Colors.white,
            size: compact ? 9.5 : 12,
          ),
          const SizedBox(width: 3),
          Text(
            "ALBUM",
            style: TextStyle(
              color: Colors.white,
              fontSize: compact ? 8.5 : 10,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // GRID CARD (2-Column) – used in AlbumsScreen 2-col Grid View
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildGridCard(
      BuildContext context, String currentUserId, bool isOwner, bool isBookmarked, String cover, int videoCount, int photoCount, int folderCount, bool hasDemo) {
    final theme = context.watch<ThemeProvider>();
    final isDark = !theme.isLightTheme;
    return Container(
      decoration: BoxDecoration(
        color: theme.cardBgColor,
        borderRadius: BorderRadius.circular(_cardRadius),
        border: Border.all(
          color: widget.album.isPaid
              ? Colors.amber.withValues(alpha: 0.6)
              : theme.glassBorderColor,
          width: widget.album.isPaid ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_cardRadius - 0.5),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // ── Full Card Thumbnail Cover ────────────────
            _buildCoverImage(cover),

            // ── Dark Gradient Overlay ──────────────────
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.black.withValues(alpha: 0.35),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.75),
                    Colors.black.withValues(alpha: 0.95),
                  ],
                  stops: const [0.0, 0.3, 0.7, 1.0],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),

            // ── Top Badges & Action Buttons (Single Flex Row avoids overlap) ──
            Positioned(
              top: 5,
              left: 6,
              right: 6,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        _albumFolderBadge(compact: true),
                        _priceBadge(context, compact: true),
                        if (widget.album.description.contains('[18+]') ||
                            widget.album.title.contains('[18+]'))
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: Colors.redAccent.shade700,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              "18+",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        if (widget.isPublicPinned && widget.showPublicPinOption)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2.5),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(colors: [
                                Color(0xFFFFD700),
                                Color(0xFFFF8C00)
                              ]),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.push_pin_rounded,
                                    color: Colors.black, size: 10),
                                SizedBox(width: 2),
                                Text(
                                  "PINNED",
                                  style: TextStyle(
                                      color: Colors.black,
                                      fontSize: 9,
                                      fontWeight: FontWeight.w900),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.showPublicPinOption &&
                          widget.onTogglePublicPin != null) ...[
                        GestureDetector(
                          onTap: widget.onTogglePublicPin,
                          child: Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: widget.isPublicPinned
                                  ? Colors.amber
                                  : Colors.black.withValues(alpha: 0.6),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.amber),
                            ),
                            child: Icon(
                              widget.isPublicPinned
                                  ? Icons.push_pin_rounded
                                  : Icons.push_pin_outlined,
                              color: widget.isPublicPinned
                                  ? Colors.black
                                  : Colors.amber,
                              size: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                      ],
                      if (hasDemo) ...[
                        _demoBadge(compact: true),
                        const SizedBox(width: 4),
                      ],
                      _buildBookmarkButton(context, currentUserId, isBookmarked,
                          compact: true),
                      const SizedBox(width: 4),
                      _buildManageButton(context, currentUserId, compact: true),
                    ],
                  ),
                ],
              ),
            ),

            // ── Bottom Meta Section ─────────────────────
            Positioned(
              bottom: 8,
              left: 8,
              right: 8,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _countPill(videoCount: videoCount, photoCount: photoCount, folderCount: folderCount, large: false),
                  const SizedBox(height: 5),
                  Text(
                    widget.album.title.replaceAll('[18+]', '').trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12.5,
                      height: 1.25,
                      shadows: [
                        Shadow(color: Colors.black, blurRadius: 4),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  GestureDetector(
                    onTap: () {
                      PublicProfileScreen.open(
                        context,
                        userId: widget.album.userId,
                        userName: widget.album.userName,
                        userAvatar: widget.album.userAvatar,
                      );
                    },
                    child: Row(
                      children: [
                        Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.primaryLight,
                          ),
                          child: ClipOval(
                            child: widget.album.userAvatar.isNotEmpty
                                ? FastNetworkImage(
                                    imageUrl: widget.album.userAvatar,
                                    width: 16,
                                    height: 16,
                                    memCacheWidth: 60,
                                    fit: BoxFit.cover,
                                  )
                                : Center(
                                    child: Text(
                                      widget.album.userName.isNotEmpty
                                          ? widget.album.userName[0].toUpperCase()
                                          : 'U',
                                      style: const TextStyle(
                                          color: Colors.white, fontSize: 7.5, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            widget.album.userName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 10.5,
                              shadows: [
                                Shadow(color: Colors.black, blurRadius: 4),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // HORIZONTAL (fixed 160×220) – used in Home Feed & Sub-Albums carousel
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildHorizontalCard(
      BuildContext context, String currentUserId, bool isOwner, bool isBookmarked, String cover, int videoCount, int photoCount, int folderCount, bool hasDemo) {
    final theme = context.watch<ThemeProvider>();
    final isDark = !theme.isLightTheme;
    return Container(
      width: _hCardWidth,
      height: _hCardHeight,
      margin: const EdgeInsets.only(right: 12),
      decoration: BoxDecoration(
        color: theme.cardBgColor,
        borderRadius: BorderRadius.circular(_cardRadius),
        border: Border.all(
          color: widget.album.isPaid
              ? Colors.amber.withValues(alpha: 0.65)
              : theme.glassBorderColor,
          width: widget.album.isPaid ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.24 : 0.09),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_cardRadius - 0.5),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // ── Full-Card Thumbnail Cover ────────────────
            _buildCoverImage(cover),

            // ── Full Gradient Overlay for Readability ─────
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.black.withValues(alpha: 0.35),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.75),
                    Colors.black.withValues(alpha: 0.95),
                  ],
                  stops: const [0.0, 0.3, 0.7, 1.0],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),

            // ── Top Badges & Action Buttons ────────────────
            Positioned(
              top: 4,
              left: 5,
              right: 5,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        _albumFolderBadge(compact: true),
                        _priceBadge(context, compact: true),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (hasDemo) ...[
                        _demoBadge(compact: true),
                        const SizedBox(width: 4),
                      ],
                      _buildBookmarkButton(context, currentUserId, isBookmarked,
                          compact: true),
                      const SizedBox(width: 4),
                      _buildManageButton(context, currentUserId, compact: true),
                    ],
                  ),
                ],
              ),
            ),

            // ── Bottom Info Overlay ───────────────────────
            Positioned(
              bottom: 8,
              left: 8,
              right: 8,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _countPill(videoCount: videoCount, photoCount: photoCount, folderCount: folderCount),
                  const SizedBox(height: 5),
                  Text(
                    widget.album.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12.5,
                      height: 1.25,
                      shadows: [
                        Shadow(color: Colors.black, blurRadius: 4),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Container(
                        width: 15,
                        height: 15,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.primaryLight,
                        ),
                        child: ClipOval(
                          child: widget.album.userAvatar.isNotEmpty
                              ? FastNetworkImage(
                                  imageUrl: widget.album.userAvatar,
                                  width: 15,
                                  height: 15,
                                  memCacheWidth: 60,
                                  fit: BoxFit.cover,
                                )
                              : Center(
                                  child: Text(
                                    widget.album.userName.isNotEmpty
                                        ? widget.album.userName[0].toUpperCase()
                                        : 'U',
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 7, fontWeight: FontWeight.bold),
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          widget.album.userName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 10.5,
                            shadows: [
                              Shadow(color: Colors.black, blurRadius: 4),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // VERTICAL (full-width) – used in AlbumsScreen list
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildVerticalCard(
      BuildContext context, String currentUserId, bool isOwner, bool isBookmarked, String cover, int videoCount, int photoCount, int folderCount, bool hasDemo) {
    final lowerCover = cover.toLowerCase();

    // 1. Use explicit Firestore field set by admin at album creation/edit time.
    // 2. Fallback: URL heuristic for clearly vertical-source URLs only.
    final bool isPortrait = widget.album.thumbnailIsPortrait ||
        lowerCover.contains('portrait') ||
        lowerCover.contains('/shorts/') ||
        lowerCover.contains('shorts') ||
        lowerCover.contains('/reel/') ||
        lowerCover.contains('reel') ||
        lowerCover.contains('tiktok') ||
        lowerCover.contains('instagr.am') ||
        lowerCover.contains('pinterest') ||
        lowerCover.contains('pin.it');

    final double thumbAspect = isPortrait
        ? AppConstants.portraitCardAspectRatio
        : AppConstants.horizontalCardAspectRatio;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(_cardRadius),
        border: Border.all(
          color: widget.album.isPaid
              ? Colors.amber.withValues(alpha: 0.55)
              : AppColors.glassBorder,
          width: widget.album.isPaid ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: ThemeProvider.isCurrentLight ? 0.08 : 0.24,
            ),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_cardRadius - 0.5),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Thumbnail ──────────────────────────────
            AspectRatio(
              aspectRatio: thumbAspect,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _buildCoverImage(cover, isPortrait: isPortrait),

                  // Gradient
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.black.withValues(alpha: 0.25),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.72),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),

                  // Top left: price badge
                  Positioned(
                    top: 6,
                    left: 8,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _albumFolderBadge(compact: false),
                        const SizedBox(width: 6),
                        _priceBadge(context),
                      ],
                    ),
                  ),

                  // Top right: Action buttons (Demo Badge, Bookmark Button, 3-Dots Manage Button, Admin Pin)
                  Positioned(
                    top: 6,
                    right: 8,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.showPublicPinOption && widget.onTogglePublicPin != null) ...[
                          GestureDetector(
                            onTap: widget.onTogglePublicPin,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                              decoration: BoxDecoration(
                                color: widget.isPublicPinned ? Colors.amber : Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.amber),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    widget.isPublicPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                                    color: widget.isPublicPinned ? Colors.black : Colors.amber,
                                    size: 13,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    widget.isPublicPinned ? "Pinned" : "Pin",
                                    style: TextStyle(
                                      color: widget.isPublicPinned ? Colors.black : Colors.amber,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        if (hasDemo) ...[
                          _demoBadge(),
                          const SizedBox(width: 6),
                        ],
                        _buildBookmarkButton(context, currentUserId, isBookmarked),
                        const SizedBox(width: 6),
                        _buildManageButton(context, currentUserId),
                      ],
                    ),
                  ),

                  // Bottom left: video count
                  Positioned(
                    bottom: 10,
                    left: 12,
                    child: _countPill(videoCount: videoCount, photoCount: photoCount, folderCount: folderCount, large: true),
                  ),
                ],
              ),
            ),

            // ── Info Row ────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Avatar
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.primaryLight.withValues(alpha: 0.2),
                      border: Border.all(
                        color: AppColors.primaryLight.withValues(alpha: 0.5),
                        width: 1,
                      ),
                    ),
                    child: ClipOval(
                      child: widget.album.userAvatar.isNotEmpty
                          ? FastNetworkImage(
                              imageUrl: widget.album.userAvatar,
                              width: 36,
                              height: 36,
                              memCacheWidth: 100,
                              fit: BoxFit.cover,
                            )
                          : Center(
                              child: Text(
                                widget.album.userName.isNotEmpty
                                    ? widget.album.userName[0].toUpperCase()
                                    : 'U',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.album.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'By ${widget.album.userName} • ${widget.album.isPublic ? 'Public' : 'Private'} Collection',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                        if (widget.album.description.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            widget.album.description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Arrow
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.primaryLight,
                      size: 18,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _priceBadge(BuildContext context, {bool compact = false}) {
    final currentUserId = context.select<AuthProvider, String>((a) => a.userModel.uid);
    final isPurchased = widget.album.purchasedUserIds.contains(currentUserId);
    final isOwner = widget.album.userId == currentUserId;

    Color badgeColor;
    IconData badgeIcon;
    String badgeText;
    Color textColor;

    if (widget.album.isPaid) {
      if (isOwner) {
        badgeColor = AppColors.successGreen;
        badgeIcon = Icons.verified_user_rounded;
        badgeText = 'OWNER';
        textColor = Colors.white;
      } else if (isPurchased) {
        final isExpired = widget.album.isSubscriptionExpired(currentUserId);
        if (isExpired) {
          badgeColor = Colors.redAccent;
          badgeIcon = Icons.timer_off_rounded;
          badgeText = 'EXPIRED';
          textColor = Colors.white;
        } else {
          badgeColor = AppColors.successGreen;
          badgeIcon = Icons.check_circle_rounded;
          badgeText = widget.album.saleType == 'subscription' ? 'SUBSCRIBED' : 'PURCHASED';
          textColor = Colors.white;
        }
      } else {
        badgeColor = Colors.amber;
        badgeIcon = widget.album.saleType == 'subscription' ? Icons.update_rounded : Icons.workspace_premium_rounded;
        final durShort = widget.album.subscriptionDuration == '1_day'
            ? '/day'
            : widget.album.subscriptionDuration == '7_days'
                ? '/7d'
                : widget.album.subscriptionDuration == '1_year'
                    ? '/yr'
                    : '/mo';
        badgeText = widget.album.saleType == 'subscription'
            ? 'RENTAL ₹${widget.album.price.toStringAsFixed(0)}$durShort'
            : 'PREMIUM ₹${widget.album.price.toStringAsFixed(0)}';
        textColor = Colors.black;
      }
    } else if (!widget.album.isPublic) {
      badgeColor = Colors.purple.shade700;
      badgeIcon = Icons.lock_rounded;
      badgeText = 'PRIVATE';
      textColor = Colors.white;
    } else {
      badgeColor = AppColors.primary;
      badgeIcon = Icons.folder_special_rounded;
      badgeText = 'FREE';
      textColor = Colors.white;
    }

    if (badgeText == 'PRIVATE' && compact) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.purple.shade700.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(6),
          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4)],
        ),
        child: const Icon(
          Icons.lock_rounded,
          color: Colors.white,
          size: 10.5,
        ),
      );
    }

    return Flexible(
      fit: FlexFit.loose,
      child: Container(
        padding: EdgeInsets.symmetric(
            horizontal: compact ? 7 : 9, vertical: compact ? 3 : 4),
        decoration: BoxDecoration(
          color: badgeColor,
          borderRadius: BorderRadius.circular(7),
          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4)],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              badgeIcon,
              color: textColor,
              size: compact ? 10 : 12,
            ),
            const SizedBox(width: 3),
            Flexible(
              child: Text(
                badgeText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: textColor,
                  fontSize: compact ? 9 : 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _demoBadge({bool compact = false}) {
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: compact ? 6 : 8, vertical: compact ? 3 : 4),
      decoration: BoxDecoration(
        color: AppColors.successGreen,
        borderRadius: BorderRadius.circular(7),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.play_circle_fill_rounded,
              color: Colors.white, size: compact ? 10 : 12),
          const SizedBox(width: 3),
          Text(
            'DEMO',
            style: TextStyle(
              color: Colors.white,
              fontSize: compact ? 9 : 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _countPill({
    required int videoCount,
    required int photoCount,
    required int folderCount,
    bool large = false,
  }) {
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        if (videoCount > 0)
          Container(
            padding: EdgeInsets.symmetric(horizontal: large ? 8 : 6, vertical: large ? 3.5 : 2.5),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.82),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.4), width: 0.8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.movie_creation_rounded, color: AppColors.primaryLight, size: large ? 12 : 10.5),
                const SizedBox(width: 3.5),
                Text(
                  '$videoCount',
                  style: TextStyle(color: Colors.white, fontSize: large ? 10.5 : 9.5, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        if (photoCount > 0)
          Container(
            padding: EdgeInsets.symmetric(horizontal: large ? 8 : 6, vertical: large ? 3.5 : 2.5),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.82),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.success.withValues(alpha: 0.4), width: 0.8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.photo_library_rounded, color: AppColors.success, size: large ? 12 : 10.5),
                const SizedBox(width: 3.5),
                Text(
                  '$photoCount',
                  style: TextStyle(color: Colors.white, fontSize: large ? 10.5 : 9.5, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        if (folderCount > 0)
          Container(
            padding: EdgeInsets.symmetric(horizontal: large ? 8 : 6, vertical: large ? 3.5 : 2.5),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.82),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.amber.withValues(alpha: 0.4), width: 0.8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.folder_copy_rounded, color: Colors.amber, size: large ? 12 : 10.5),
                const SizedBox(width: 3.5),
                Text(
                  '$folderCount',
                  style: TextStyle(color: Colors.amber, fontSize: large ? 10.5 : 9.5, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        if (videoCount == 0 && photoCount == 0 && folderCount == 0)
          Container(
            padding: EdgeInsets.symmetric(horizontal: large ? 8 : 6, vertical: large ? 3.5 : 2.5),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.82),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.white24, width: 0.8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.folder_open_rounded, color: Colors.white70, size: large ? 12 : 10.5),
                const SizedBox(width: 3.5),
                Text(
                  '0 Items',
                  style: TextStyle(color: Colors.white70, fontSize: large ? 10.5 : 9.5, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildBookmarkButton(
      BuildContext context, String currentUserId, bool isBookmarked,
      {bool compact = false}) {
    return GestureDetector(
      onTap: () {
        if (currentUserId.isEmpty) return;
        context.read<AlbumProvider>().toggleBookmarkAlbum(currentUserId, widget.album);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isBookmarked
                  ? "Removed from Bookmarked Albums"
                  : "Saved to Bookmarked Albums!",
            ),
            backgroundColor: isBookmarked ? AppColors.textMuted : AppColors.primary,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
      },
      child: Container(
        width: compact ? 26 : 28,
        height: compact ? 26 : 28,
        decoration: BoxDecoration(
          color: isBookmarked
              ? AppColors.primary.withValues(alpha: 0.85)
              : Colors.black.withValues(alpha: 0.65),
          shape: BoxShape.circle,
          border: Border.all(
            color: isBookmarked
                ? AppColors.primaryLight.withValues(alpha: 0.8)
                : Colors.white.withValues(alpha: 0.22),
            width: 0.9,
          ),
          boxShadow: const [
            BoxShadow(
              color: Colors.black38,
              blurRadius: 4,
              offset: Offset(0, 1.5),
            ),
          ],
        ),
        child: Icon(
          isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded,
          color: Colors.white,
          size: compact ? 13 : 15,
        ),
      ),
    );
  }

  Widget _buildManageButton(
      BuildContext context, String currentUserId,
      {bool compact = false}) {
    return GestureDetector(
      onTap: () => _showAlbumManageOptions(context),
      child: Container(
        width: compact ? 26 : 28,
        height: compact ? 26 : 28,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.65),
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.22),
            width: 0.9,
          ),
          boxShadow: const [
            BoxShadow(
              color: Colors.black38,
              blurRadius: 4,
              offset: Offset(0, 1.5),
            ),
          ],
        ),
        child: Icon(
          Icons.settings_rounded,
          color: Colors.white,
          size: compact ? 13 : 15,
        ),
      ),
    );
  }

  void _showAlbumManageOptions(BuildContext context) {
    final authProvider = context.read<AuthProvider>();
    final currentUserId = authProvider.userModel.uid;
    final isAdmin = authProvider.isAdmin;
    final isOwner = currentUserId.isNotEmpty &&
        (widget.album.userId.isEmpty || widget.album.userId == currentUserId || isAdmin);
    final isBookmarked = widget.album.isSavedBy(currentUserId);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(top: BorderSide(color: AppColors.glassBorder)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.folder_special_rounded, color: AppColors.primaryLight, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.album.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          "Created by ${widget.album.userName.isNotEmpty ? widget.album.userName : 'Anonymous'}",
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Divider(color: AppColors.glassBorder),
              const SizedBox(height: 8),

              // Bookmark Option
              ListTile(
                leading: Icon(
                  isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded,
                  color: AppColors.primaryLight,
                ),
                title: Text(
                  isBookmarked ? "Remove Bookmark" : "Bookmark Album",
                  style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
                ),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  context.read<AlbumProvider>().toggleBookmarkAlbum(currentUserId, widget.album);
                },
              ),

              // Admin Pin/Unpin Option for Public Albums
              if (widget.showPublicPinOption && widget.onTogglePublicPin != null)
                ListTile(
                  leading: Icon(
                    widget.isPublicPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                    color: Colors.amber,
                  ),
                  title: Text(
                    widget.isPublicPinned ? "Unpin Album from Public Feed" : "Pin Album to Public Feed Top",
                    style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    widget.isPublicPinned
                        ? "Remove this public album from top of Public Feed"
                        : "Pin this public album to the very top of Public Feed",
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                  ),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    widget.onTogglePublicPin!();
                  },
                ),

              // Sequence & Reorder Items Option
              if (isOwner)
                ListTile(
                  leading: Icon(Icons.swap_vert_rounded, color: AppColors.primaryLight),
                  title: Text("Sequence & Reorder Items", style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold)),
                  subtitle: Text("Choose which sub-album, video & photo appears at top", style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
                  onTap: () async {
                    Navigator.pop(sheetCtx);
                    final albumProvider = context.read<AlbumProvider>();

                    final subAlbums = albumProvider.accessibleAlbums
                        .where((a) => a.parentAlbumId == widget.album.id || widget.album.subAlbumIds.contains(a.id))
                        .toList();

                    final albumLinks = await CloudflareDbService.instance.getLinksForAlbum(widget.album);

                    if (context.mounted) {
                      ReorderAlbumItemsSheet.show(
                        context,
                        album: widget.album,
                        subAlbums: subAlbums,
                        albumLinks: albumLinks,
                      );
                    }
                  },
                ),

              // Edit Option
              if (isOwner)
                ListTile(
                  leading: const Icon(Icons.edit_rounded, color: Colors.amber),
                  title: Text("Edit Collection Details", style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                  subtitle: Text("Change title, description or cover image", style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    showCreateAlbumDialog(context, albumToEdit: widget.album);
                  },
                ),

              // Delete Option
              if (isOwner)
                ListTile(
                  leading: const Icon(Icons.delete_forever_rounded, color: Colors.redAccent),
                  title: const Text("Delete Collection", style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                  subtitle: Text("Permanently delete this album collection", style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _confirmDeleteAlbum(context);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmDeleteAlbum(BuildContext context) {
    DeleteAlbumDialog.showOptions(
      context,
      album: widget.album,
    );
  }

  Widget _buildCoverImage(String cover, {bool isPortrait = false}) {
    if (cover.isEmpty) return _defaultCover();

    return FastNetworkImage(
      imageUrl: cover,
      fit: BoxFit.cover,
      showFullWithBlur: false,
      enhanceQuality: false,
      memCacheWidth: 480,
    );
  }

  Widget _defaultCover() {
    return Container(
      color: AppColors.surfaceLight,
      child: Center(
        child: Icon(
          Icons.folder_special_rounded,
          color: AppColors.primaryLight.withValues(alpha: 0.5),
          size: 40,
        ),
      ),
    );
  }
}