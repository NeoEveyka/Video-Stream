import 'package:provider/provider.dart';
import '../../../providers/auth_provider.dart';
import '../../chat/widgets/direct_media_share_sheet.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/pimpbunny_model.dart';
import '../../../services/pimpbunny_service.dart';
import 'pimpbunny_explorer_screen.dart';
import 'widgets/pimpbunny_video_card.dart';

/// Fixed-layout metrics used across the whole screen.
/// Every block is locked to one of these sizes so the page keeps the exact
/// same rhythm no matter what the extractor returns.
class _Metrics {
  const _Metrics._();

  static const double pagePadding = 16;
  static const double maxContentWidth = 720;

  static const double sectionGap = 16;
  static const double cardRadius = 16;
  static const double cardPadding = 14;

  static const double pillHeight = 26;
  static const double gridGap = 12;

  static const double heroRadius = 18;
  static const double playButtonSize = 64;
}

/// Full Featured Dedicated Detail Screen for a PimpBunny video
class PimpbunnyDetailScreen extends StatefulWidget {
  final PimpbunnyVideoItem video;
  final List<PimpbunnyVideoItem>? playlist;
  final int playlistIndex;

  const PimpbunnyDetailScreen({
    super.key,
    required this.video,
    this.playlist,
    this.playlistIndex = 0,
  });

  @override
  State<PimpbunnyDetailScreen> createState() => _PimpbunnyDetailScreenState();
}

class _PimpbunnyDetailScreenState extends State<PimpbunnyDetailScreen> {
  PimpbunnyVideoDetail? _detail;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isTagsExpanded = false;

  static const Color brandPrimary = Color(0xFFFF1B79); // Vibrant PimpBunny Pink
  static const Color brandAccent = Color(0xFFFF4081);
  static const Color bgDark = Color(0xFF10121A);
  static const Color cardDark = Color(0xFF1A1D27);
  static const Color bgLight = Color(0xFFF4F5F9);

  Color _fg(bool isDark) => isDark ? Colors.white : const Color(0xFF111319);

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() => _isLoading = true);
    try {
      final detail = await PimpbunnyService.instance.fetchVideoDetail(
        widget.video,
      );
      if (mounted) {
        setState(() {
          _detail = detail;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading PimpBunny video detail: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _shareVideo() {
    final authUser = context.read<AuthProvider>().userModel;
    final link = widget.video.toLinkModel(authUser.uid, streamUrl: _detail?.streamUrl);
    DirectMediaShareSheet.showForLink(
      context,
      link,
      extraData: {
        'pluginId': PimpbunnyService.pluginId,
        'linkId': 'pimpbunny_${widget.video.id}',
        'originalUrl': widget.video.url,
        if (_detail?.streamUrl != null && _detail!.streamUrl.isNotEmpty)
          'extractedMp4Url': _detail!.streamUrl,
      },
    );
  }

  void _openUploader(String uploader) {
    if (uploader.trim().isEmpty) return;
    HapticFeedback.lightImpact();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PimpbunnyExplorerScreen(
          initialSearchQuery: uploader.trim(),
          titleOverride: uploader.trim(),
        ),
      ),
    );
  }

  void _openCategoryOrTag(String tag) {
    if (tag.trim().isEmpty) return;
    HapticFeedback.lightImpact();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PimpbunnyExplorerScreen(
          initialSearchQuery: tag.trim(),
          titleOverride: tag.trim(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? bgDark : bgLight,
      appBar: _buildAppBar(context, isDark),
      body: SafeArea(
        top: false,
        child: _isLoading
            ? const Center(
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: CircularProgressIndicator(
                    color: brandPrimary,
                    strokeWidth: 2.5,
                  ),
                ),
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  final contentWidth = math.max(
                    0.0,
                    math.min(
                      constraints.maxWidth - _Metrics.pagePadding * 2,
                      _Metrics.maxContentWidth,
                    ),
                  );

                  return SingleChildScrollView(
                    physics: const BouncingScrollPhysics(
                      parent: AlwaysScrollableScrollPhysics(),
                    ),
                    padding: const EdgeInsets.fromLTRB(
                      _Metrics.pagePadding,
                      12,
                      _Metrics.pagePadding,
                      28,
                    ),
                    child: Center(
                      child: SizedBox(
                        width: contentWidth,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // 1. Fixed 16:9 hero player
                            _buildHeroBanner(context),

                            // 2. Title + fixed-height metadata pills
                            const SizedBox(height: _Metrics.sectionGap),
                            _buildInfoCard(isDark),

                            // 3. Two equal fixed-height action buttons
                            const SizedBox(height: _Metrics.sectionGap),
                            _buildActionButtons(context),

                            // 4. Direct qualities -> fixed uniform grid
                            if (_detail != null &&
                                _detail!.qualities.isNotEmpty) ...[
                              const SizedBox(height: _Metrics.sectionGap),
                              _buildQualitiesSection(isDark),
                            ],

                            // 5. Description
                            if (_detail != null &&
                                _detail!.description.isNotEmpty) ...[
                              const SizedBox(height: _Metrics.sectionGap),
                              _buildDescriptionSection(isDark),
                            ],

                            // 6. Categories & tags -> fixed uniform grid
                            if (_detail != null &&
                                (_detail!.categories.isNotEmpty ||
                                    _detail!.tags.isNotEmpty)) ...[
                              const SizedBox(height: _Metrics.sectionGap),
                              _buildTagsSection(isDark),
                            ],

                            // 7. Related videos -> fixed extent grid
                            if (_detail != null &&
                                _detail!.relatedVideos.isNotEmpty) ...[
                              const SizedBox(height: _Metrics.sectionGap + 4),
                              _buildRelatedVideosSection(context, isDark),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  // ── App bar ────────────────────────────────────────────────────────────────

  PreferredSizeWidget _buildAppBar(BuildContext context, bool isDark) {
    return AppBar(
      backgroundColor: isDark ? const Color(0xFF141620) : Colors.white,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: 56,
      centerTitle: true,
      leadingWidth: 52,
      iconTheme: IconThemeData(color: _fg(isDark), size: 20),
      leading: IconButton(
        onPressed: () => Navigator.pop(context),
        tooltip: 'Back',
        icon: const Icon(Icons.arrow_back_ios_new_rounded),
        style: IconButton.styleFrom(
          minimumSize: const Size(40, 40),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      title: Text(
        widget.video.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: _fg(isDark),
        ),
      ),
      actions: [
        IconButton(
          onPressed: _shareVideo,
          tooltip: 'Share',
          icon: const Icon(Icons.share_rounded),
        ),
        IconButton(
          onPressed: () =>
              PimpbunnyService.instance.openExternalUrl(widget.video.url),
          tooltip: 'Open in browser',
          icon: const Icon(Icons.open_in_browser_rounded),
        ),
        const SizedBox(width: 4),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(
          height: 1,
          color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.06),
        ),
      ),
    );
  }

  // ── 1. Hero ────────────────────────────────────────────────────────────────

  Widget _buildHeroBanner(BuildContext context) {
    final poster = _detail?.video.posterUrl ?? widget.video.posterUrl;
    final duration = (_detail?.video.duration ?? widget.video.duration).trim();

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_Metrics.heroRadius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_Metrics.heroRadius),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: Color(0xFF0B0C12)),
              if (poster.isNotEmpty)
                CachedNetworkImage(
                  imageUrl: poster,
                  fit: BoxFit.cover,
                  fadeInDuration: const Duration(milliseconds: 180),
                  httpHeaders: const {
                    'User-Agent':
                        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
                    'Referer': 'https://pimpbunny.com/',
                  },
                  placeholder: (context, url) =>
                      const ColoredBox(color: Color(0xFF0B0C12)),
                  errorWidget: (context, url, error) => const Center(
                    child: Icon(
                      Icons.play_circle_outline_rounded,
                      size: 48,
                      color: Colors.white24,
                    ),
                  ),
                ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.18),
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.72),
                    ],
                    stops: const [0, 0.52, 1],
                  ),
                ),
              ),

              // Fixed-size play button
              Center(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _playVideo(context),
                    customBorder: const CircleBorder(),
                    child: Container(
                      width: _Metrics.playButtonSize,
                      height: _Metrics.playButtonSize,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          colors: [brandPrimary, brandAccent],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: brandPrimary.withValues(alpha: 0.45),
                            blurRadius: 22,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        size: 34,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),

              // Fixed-size duration badge
              if (duration.isNotEmpty)
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 26),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.82),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                    ),
                    child: Text(
                      duration,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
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

  // ── 2. Title + metadata ────────────────────────────────────────────────────

  Widget _buildInfoCard(bool isDark) {
    final title = _detail?.video.title ?? widget.video.title;
    final uploader = _detail?.uploader ?? widget.video.uploader;
    final views = _detail?.views ?? widget.video.views;
    final quality = _detail?.video.quality ?? widget.video.quality;

    return _SectionCard(
      isDark: isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              height: 1.35,
              letterSpacing: -0.2,
              color: _fg(isDark),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (uploader.isNotEmpty)
                _MetaPill(
                  icon: Icons.person_rounded,
                  label: uploader,
                  accent: brandPrimary,
                  isDark: isDark,
                  maxWidth: 220,
                  onTap: () => _openUploader(uploader),
                  showChevron: true,
                ),
              if (views.isNotEmpty)
                _MetaPill(
                  icon: Icons.visibility_outlined,
                  label: '$views views',
                  isDark: isDark,
                  maxWidth: 150,
                ),
              if (quality.isNotEmpty)
                _MetaPill(
                  icon: Icons.high_quality_rounded,
                  label: quality,
                  isDark: isDark,
                  maxWidth: 110,
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ── 3. Actions ─────────────────────────────────────────────────────────────

  Widget _buildActionButtons(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SizedBox(
      height: 48,
      child: Row(
        children: [
          // 1. Watch Now
          Expanded(
            flex: 3,
            child: ElevatedButton(
              onPressed: () => _playVideo(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: brandPrimary,
                foregroundColor: Colors.white,
                elevation: 4,
                shadowColor: brandPrimary.withValues(alpha: 0.4),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.play_arrow_rounded, size: 22),
                  SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      "Watch Now",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),

          // 2. Save
          Expanded(
            flex: 2,
            child: OutlinedButton(
              onPressed: _isSaving ? null : () => _saveToLibrary(context),
              style: OutlinedButton.styleFrom(
                foregroundColor: brandPrimary,
                disabledForegroundColor: brandPrimary.withValues(alpha: 0.5),
                side: BorderSide(
                  color: brandPrimary.withValues(alpha: 0.75),
                  width: 1.2,
                ),
                backgroundColor: brandPrimary.withValues(alpha: 0.08),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_isSaving)
                    const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: brandPrimary,
                      ),
                    )
                  else
                    const Icon(Icons.bookmark_add_outlined, size: 18),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      _isSaving ? "Saving..." : "Save",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),

          // 3. Share
          Expanded(
            flex: 2,
            child: OutlinedButton(
              onPressed: _shareVideo,
              style: OutlinedButton.styleFrom(
                foregroundColor: isDark ? Colors.white70 : const Color(0xFF374151),
                side: BorderSide(
                  color: isDark ? Colors.white24 : Colors.black12,
                  width: 1.2,
                ),
                backgroundColor: isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.black.withValues(alpha: 0.03),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.share_rounded, size: 17),
                  SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      "Share",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── 4. Qualities (Single structured line, compact) ─────────────────────────

  Widget _buildQualitiesSection(bool isDark) {
    final entries = _detail!.qualities.entries.toList(growable: false);

    return _SectionCard(
      isDark: isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionHeader(
            icon: Icons.high_quality_rounded,
            title: "Available Direct Qualities",
            trailing: '${entries.length}',
            isDark: isDark,
          ),
          const SizedBox(height: 10),
          // Single compact line for qualities
          entries.length <= 4
              ? Row(
                  children: entries.map((entry) {
                    final isHighlighted = _isHighQuality(entry.key);
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: SizedBox(
                          height: 34,
                          child: _QualityTile(
                            label: entry.key,
                            isHighlighted: isHighlighted,
                            isDark: isDark,
                            onTap: () {
                              HapticFeedback.lightImpact();
                              PimpbunnyService.instance.playVideo(
                                context,
                                video: _detail!.video,
                                chosenQuality: entry.key,
                                playlist: widget.playlist,
                                playlistIndex: widget.playlistIndex,
                              );
                            },
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                )
              : SizedBox(
                  height: 34,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: entries.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (context, idx) {
                      final entry = entries[idx];
                      final isHighlighted = _isHighQuality(entry.key);
                      return SizedBox(
                        width: 78,
                        child: _QualityTile(
                          label: entry.key,
                          isHighlighted: isHighlighted,
                          isDark: isDark,
                          onTap: () {
                            HapticFeedback.lightImpact();
                            PimpbunnyService.instance.playVideo(
                              context,
                              video: _detail!.video,
                              chosenQuality: entry.key,
                              playlist: widget.playlist,
                              playlistIndex: widget.playlistIndex,
                            );
                          },
                        ),
                      );
                    },
                  ),
                ),
        ],
      ),
    );
  }

  static bool _isHighQuality(String label) {
    final lower = label.toLowerCase();
    return lower.contains('1080') ||
        lower.contains('1440') ||
        lower.contains('4k') ||
        lower.contains('2160');
  }

  // ── 5. Description ─────────────────────────────────────────────────────────

  Widget _buildDescriptionSection(bool isDark) {
    return _SectionCard(
      isDark: isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionHeader(
            icon: Icons.notes_rounded,
            title: "About this video",
            isDark: isDark,
          ),
          const SizedBox(height: 10),
          Text(
            _detail!.description,
            style: TextStyle(
              fontSize: 13,
              height: 1.5,
              color: isDark ? Colors.white70 : const Color(0xFF4B5563),
            ),
          ),
        ],
      ),
    );
  }

  // ── 6. Categories & tags (Max 3 lines with smooth View More / View Less) ───

  Widget _buildTagsSection(bool isDark) {
    final chips = <String>{
      ..._detail!.categories,
      ..._detail!.tags,
    }.toList(growable: false);

    final bool hasMoreTags = chips.length > 8;

    return _SectionCard(
      isDark: isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionHeader(
            icon: Icons.sell_rounded,
            title: "Categories & Tags",
            trailing: '${chips.length}',
            isDark: isDark,
          ),
          const SizedBox(height: 10),
          Stack(
            children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeInOut,
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: _isTagsExpanded || !hasMoreTags ? double.infinity : 106,
                  ),
                  child: ClipRect(
                    child: Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: chips.map((tag) {
                        return Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () => _openCategoryOrTag(tag),
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.05)
                                    : const Color(0xFFF3F4F8),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isDark ? Colors.white12 : Colors.black12,
                                  width: 0.7,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.sell_outlined,
                                    size: 11,
                                    color: brandPrimary.withValues(alpha: 0.85),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    tag,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.85)
                                          : const Color(0xFF374151),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ),

              // Gradient fade scrim at bottom edge when collapsed
              if (!_isTagsExpanded && hasMoreTags)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 32,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            (isDark ? cardDark : Colors.white).withValues(alpha: 0.0),
                            isDark ? cardDark : Colors.white,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),

          // Systematic View More / View Less Toggle Button
          if (hasMoreTags) ...[
            const SizedBox(height: 6),
            InkWell(
              onTap: () {
                HapticFeedback.lightImpact();
                setState(() => _isTagsExpanded = !_isTagsExpanded);
              },
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _isTagsExpanded
                          ? "View Less"
                          : "View More (${chips.length} tags)",
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: brandPrimary,
                        letterSpacing: 0.2,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _isTagsExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: brandPrimary,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── 7. Related videos ──────────────────────────────────────────────────────

  Widget _buildRelatedVideosSection(BuildContext context, bool isDark) {
    final related = _detail!.relatedVideos;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: _SectionHeader(
            icon: Icons.recommend_rounded,
            title: "Related Videos",
            trailing: '${related.length}',
            isDark: isDark,
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 620 ? 3 : 2;
            final itemWidth =
                (constraints.maxWidth - _Metrics.gridGap * (columns - 1)) /
                columns;
            final itemExtent = itemWidth * 9 / 16 + 120;

            return GridView.builder(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: _Metrics.gridGap,
                mainAxisSpacing: _Metrics.gridGap,
                mainAxisExtent: itemExtent,
              ),
              itemCount: related.length,
              itemBuilder: (ctx, idx) {
                return PimpbunnyVideoCard(
                  video: related[idx],
                  playlist: related,
                  playlistIndex: idx,
                  isCompactGrid: true,
                );
              },
            );
          },
        ),
      ],
    );
  }

  // ── Playback / library ─────────────────────────────────────────────────────

  void _playVideo(BuildContext context) {
    HapticFeedback.lightImpact();
    PimpbunnyService.instance.playVideo(
      context,
      video: _detail?.video ?? widget.video,
      playlist: widget.playlist ?? _detail?.relatedVideos,
      playlistIndex: widget.playlistIndex,
    );
  }

  Future<void> _saveToLibrary(BuildContext context) async {
    setState(() => _isSaving = true);
    await PimpbunnyService.instance.saveToSavedLinks(
      context,
      _detail?.video ?? widget.video,
    );
    if (mounted) setState(() => _isSaving = false);
  }
}

// ── Reusable fixed-size pieces ───────────────────────────────────────────────

/// Rounded surface used by every content block so the page has a single,
/// predictable card size/padding.
class _SectionCard extends StatelessWidget {
  final Widget child;
  final bool isDark;

  const _SectionCard({required this.child, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(_Metrics.cardPadding),
      decoration: BoxDecoration(
        color: isDark ? _PimpbunnyDetailScreenState.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(_Metrics.cardRadius),
        border: Border.all(
          color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.07),
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: child,
    );
  }
}

/// One-line section title with an optional fixed-size counter badge.
class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? trailing;
  final bool isDark;

  const _SectionHeader({
    required this.icon,
    required this.title,
    required this.isDark,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: _PimpbunnyDetailScreenState.brandPrimary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.1,
              color: isDark ? Colors.white : const Color(0xFF111319),
            ),
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          Container(
            constraints: const BoxConstraints(minHeight: 22),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _PimpbunnyDetailScreenState.brandPrimary.withValues(
                alpha: 0.12,
              ),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              trailing!,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: _PimpbunnyDetailScreenState.brandPrimary,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Fixed-height metadata chip (uploader / views / quality).
class _MetaPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isDark;
  final Color? accent;
  final double maxWidth;
  final VoidCallback? onTap;
  final bool showChevron;

  const _MetaPill({
    required this.icon,
    required this.label,
    required this.isDark,
    required this.maxWidth,
    this.accent,
    this.onTap,
    this.showChevron = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = accent ?? (isDark ? Colors.white70 : const Color(0xFF4B5563));

    final pill = Container(
      constraints: const BoxConstraints(minHeight: _Metrics.pillHeight),
      padding: EdgeInsets.symmetric(horizontal: showChevron ? 10 : 9, vertical: 4),
      decoration: BoxDecoration(
        color: accent != null
            ? accent!.withValues(alpha: 0.12)
            : (isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : const Color(0xFFF3F4F8)),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: accent != null
              ? accent!.withValues(alpha: 0.35)
              : (isDark ? Colors.white12 : Colors.black12),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
          if (showChevron) ...[
            const SizedBox(width: 4),
            Icon(Icons.arrow_forward_ios_rounded, size: 8.5, color: color),
          ],
        ],
      ),
    );

    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: pill,
        ),
      );
    }

    return pill;
  }
}

/// Uniform quality tile used in the qualities grid.
class _QualityTile extends StatelessWidget {
  final String label;
  final bool isHighlighted;
  final bool isDark;
  final VoidCallback onTap;

  const _QualityTile({
    required this.label,
    required this.isHighlighted,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const primary = _PimpbunnyDetailScreenState.brandPrimary;
    final foreground = isHighlighted
        ? primary
        : (isDark ? Colors.white : const Color(0xFF111319));

    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          color: isHighlighted
              ? primary.withValues(alpha: 0.12)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : const Color(0xFFF3F4F8)),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isHighlighted
                ? primary.withValues(alpha: 0.55)
                : (isDark ? Colors.white24 : Colors.black12),
            width: isHighlighted ? 1.1 : 0.8,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.play_circle_fill_rounded,
                  size: 13,
                  color: isHighlighted
                      ? primary
                      : (isDark ? Colors.white60 : Colors.black45),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: foreground,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
