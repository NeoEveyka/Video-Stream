import '../../../models/link_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../services/plugin_service.dart';
import '../../chat/widgets/direct_media_share_sheet.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/hd_media_model.dart';
import '../../../providers/hd_movies_provider.dart';
import '../../../utils/constants.dart';
import '../../../widgets/fast_network_image.dart';

class _SelectedQualityResult {
  final HdMediaItem mediaItem;
  final HdQualityOption quality;
  final HdEpisodeItem? episode;

  const _SelectedQualityResult({
    required this.mediaItem,
    required this.quality,
    this.episode,
  });
}

class HdEpisodeQualitySheet extends StatefulWidget {
  final HdMediaItem mediaItem;
  final HdEpisodeItem? initialEpisode;

  const HdEpisodeQualitySheet({
    super.key,
    required this.mediaItem,
    this.initialEpisode,
  });

  static HdQualityOption _buildFastestAutoQuality(List<HdQualityOption> qualities) {
    final primary = qualities.first;
    final allUrls = <String>{
      if (primary.url.isNotEmpty) primary.url,
      ...primary.serverUrls,
      for (final q in qualities) ...[
        if (q.url.isNotEmpty) q.url,
        ...q.serverUrls,
      ],
    }.toList();
    return HdQualityOption(
      quality: primary.quality.isNotEmpty ? primary.quality : 'Auto (Fastest)',
      url: primary.url,
      size: primary.size,
      audio: primary.audio,
      sourceName: primary.sourceName,
      serverUrls: allUrls,
    );
  }

  static Future<void> show(
    BuildContext context,
    HdMediaItem item, {
    HdEpisodeItem? initialEpisode,
  }) async {
    final provider = context.read<HdMoviesProvider>();

    // 1. Direct episode play if initialEpisode was passed
    if (initialEpisode != null) {
      HdEpisodeItem resolvedEp = initialEpisode;
      if (resolvedEp.qualities.isEmpty) {
        _showFastLoadingDialog(context, "Loading ${resolvedEp.title}...");
        try {
          resolvedEp = await provider.fetchEpisodeQualities(resolvedEp);
        } finally {
          if (context.mounted && Navigator.of(context, rootNavigator: true).canPop()) {
            Navigator.of(context, rootNavigator: true).pop();
          }
        }
      }
      if (context.mounted && resolvedEp.qualities.isNotEmpty) {
        await provider.resolveAndPlayStream(
          context,
          mediaItem: item,
          quality: _buildFastestAutoQuality(resolvedEp.qualities),
          episode: resolvedEp,
        );
      }
      return;
    }

    // 2. Fetch details first if not cached yet
    HdMediaItem detailed = item;
    if (detailed.qualities.isEmpty && detailed.episodes.isEmpty) {
      _showFastLoadingDialog(context, "Loading ${item.cleanTitle}...");
      try {
        detailed = await provider.getOrFetchMediaDetails(item);
      } finally {
        if (context.mounted && Navigator.of(context, rootNavigator: true).canPop()) {
          Navigator.of(context, rootNavigator: true).pop();
        }
      }
    }

    if (!context.mounted) return;

    final isSeries = detailed.isSeries || detailed.episodes.isNotEmpty;

    // 3. MOVIE: Direct play immediately using fastest resolving quality (NO quality picker!)
    if (!isSeries && detailed.qualities.isNotEmpty) {
      await provider.resolveAndPlayStream(
        context,
        mediaItem: detailed,
        quality: _buildFastestAutoQuality(detailed.qualities),
      );
      return;
    }

    // 4. SERIES: Show episodes list; tapping any episode plays directly with fastest quality
    final result = await showModalBottomSheet<_SelectedQualityResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => HdEpisodeQualitySheet(
        mediaItem: detailed,
        initialEpisode: initialEpisode,
      ),
    );

    if (result != null && context.mounted) {
      await provider.resolveAndPlayStream(
        context,
        mediaItem: result.mediaItem,
        quality: result.quality,
        episode: result.episode,
      );
    }
  }

  static void _showFastLoadingDialog(BuildContext context, String message) {
    showDialog(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: Center(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 32),
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
            decoration: BoxDecoration(
              color: const Color(0xFF111420),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                  ),
                ),
                const SizedBox(width: 14),
                Flexible(
                  child: Text(
                    message,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.none,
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

  @override
  State<HdEpisodeQualitySheet> createState() => _HdEpisodeQualitySheetState();
}

class _HdEpisodeQualitySheetState extends State<HdEpisodeQualitySheet> {
  late HdMediaItem _currentItem;
  bool _isLoadingDetails = false;
  HdEpisodeItem? _selectedEpisode;
  int _currentStep = 0; // 0: Select Episode / Movie Qualities, 1: Select Quality for Episode
  bool _isCountdownActive = false;
  int _countdownSeconds = 3;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _currentItem = widget.mediaItem;
    if (widget.initialEpisode != null) {
      _selectedEpisode = widget.initialEpisode;
      _onSelectEpisode(widget.initialEpisode!);
    } else {
      _fetchDetails();
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchDetails() async {
    if (_currentItem.qualities.isNotEmpty || _currentItem.episodes.isNotEmpty) {
      return;
    }

    setState(() => _isLoadingDetails = true);
    final provider = context.read<HdMoviesProvider>();
    final detailed = await provider.getOrFetchMediaDetails(_currentItem);
    if (mounted) {
      setState(() {
        _currentItem = detailed;
        _isLoadingDetails = false;
      });
    }
  }

  Future<void> _onSelectEpisode(HdEpisodeItem episode) async {
    _countdownTimer?.cancel();

    // If episode already has qualities, play immediately with fastest quality!
    if (episode.qualities.isNotEmpty) {
      Navigator.of(context).pop(_SelectedQualityResult(
        mediaItem: _currentItem,
        quality: HdEpisodeQualitySheet._buildFastestAutoQuality(episode.qualities),
        episode: episode,
      ));
      return;
    }

    setState(() {
      _selectedEpisode = episode;
      _isLoadingDetails = true;
    });

    final provider = context.read<HdMoviesProvider>();
    HdEpisodeItem resolved = episode;
    try {
      resolved = await provider.fetchEpisodeQualities(episode);
    } catch (_) {}

    if (!mounted) return;
    if (resolved.qualities.isNotEmpty) {
      Navigator.of(context).pop(_SelectedQualityResult(
        mediaItem: _currentItem,
        quality: HdEpisodeQualitySheet._buildFastestAutoQuality(resolved.qualities),
        episode: resolved,
      ));
    } else {
      setState(() {
        _isLoadingDetails = false;
        _selectedEpisode = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("No playable streams found for this episode."),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  void _skipCountdown() {
    _countdownTimer?.cancel();
    if (mounted) {
      setState(() {
        _isCountdownActive = false;
        _currentStep = 1;
      });
    }
  }

  void _onSelectQuality(HdQualityOption quality) {
    Navigator.of(context).pop(_SelectedQualityResult(
      mediaItem: _currentItem,
      quality: quality,
      episode: _selectedEpisode,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isSeries = _currentItem.isSeries || _currentItem.episodes.isNotEmpty;

    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 700;

    return Center(
      child: Container(
        constraints: BoxConstraints(
          maxWidth: isDesktop ? 680 : double.infinity,
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF111420) : Colors.white,
          borderRadius: isDesktop
              ? BorderRadius.circular(24)
              : const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(
            color: isDark ? Colors.white.withValues(alpha: 0.12) : Colors.grey.shade300,
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.65 : 0.2),
              blurRadius: 32,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
              // Drag handle indicator
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
                  width: 44,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.grey.withValues(alpha: 0.35) : Colors.grey.shade400,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),

              // Header summary info (Poster, Title, Rating, Category)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Poster Thumbnail
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark ? Colors.white.withValues(alpha: 0.18) : Colors.black.withValues(alpha: 0.08),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          width: isDesktop ? 78 : 68,
                          height: isDesktop ? 112 : 98,
                          child: FastNetworkImage(
                            imageUrl: _currentItem.posterUrl,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),

                    // Title and metadata badges
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _currentItem.cleanTitle,
                            style: TextStyle(
                              color: isDark ? Colors.white : Colors.black87,
                              fontWeight: FontWeight.bold,
                              fontSize: isDesktop ? 16.5 : 15,
                              height: 1.25,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 7),
                          // Badges Row
                          Wrap(
                            spacing: 6,
                            runSpacing: 5,
                            children: [
                              _buildPill(
                                isDark: isDark,
                                text: isSeries ? "Web Series" : "Movie",
                                color: AppColors.primary,
                                icon: isSeries ? Icons.tv_rounded : Icons.movie_rounded,
                              ),
                              if (_currentItem.year.isNotEmpty)
                                _buildPill(
                                  isDark: isDark,
                                  text: _currentItem.year,
                                  color: Colors.blueAccent,
                                ),
                              if (_currentItem.rating.isNotEmpty && _currentItem.rating != '0.0')
                                _buildPill(
                                  isDark: isDark,
                                  text: "★ ${_currentItem.rating}",
                                  color: Colors.amber.shade700,
                                ),
                              if (_currentItem.audioLanguage.isNotEmpty)
                                _buildPill(
                                  isDark: isDark,
                                  text: _currentItem.audioLanguage,
                                  color: Colors.teal,
                                  textColor: isDark ? Colors.tealAccent.shade100 : Colors.teal.shade800,
                                ),
                            ],
                          ),
                          if (_selectedEpisode != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              "Selected: ${_selectedEpisode!.title}",
                              style: TextStyle(
                                color: isDark ? Colors.cyanAccent : AppColors.primary,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    // Share Button
                    IconButton(
                      icon: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.black.withValues(alpha: 0.06),
                        ),
                        child: Icon(
                          Icons.share_rounded,
                          size: 18,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                      onPressed: () {
                        final authUser = context.read<AuthProvider>().userModel;
                        final link = LinkModel(
                          id: 'hd_${_currentItem.id}',
                          userId: authUser.uid,
                          userName: authUser.displayName,
                          title: _currentItem.cleanTitle,
                          description: _currentItem.description,
                          originalUrl: _currentItem.postUrl,
                          thumbnailUrl: _currentItem.posterUrl,
                          category: _currentItem.category,
                          createdAt: DateTime.now(),
                        );
                        DirectMediaShareSheet.showForLink(
                          context,
                          link,
                          extraData: {
                            'pluginId': PluginService.hdhub4uOfficialPlugin.id,
                            'linkId': 'hd_${_currentItem.id}',
                            'originalUrl': _currentItem.postUrl,
                            'hdMediaItem': _currentItem.toJson(),
                          },
                        );
                      },
                    ),
                    const SizedBox(width: 4),

                    // Close Button
                    IconButton(
                      icon: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.black.withValues(alpha: 0.06),
                        ),
                        child: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),

              Divider(
                height: 1,
                thickness: 1,
                color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.grey.shade200,
              ),

              // Content body
              Flexible(
                child: _isLoadingDetails
                    ? _buildLoadingState(isDark)
                    : _isCountdownActive
                        ? _buildCountdownState(isDark)
                        : isSeries
                            ? (_currentStep == 0
                                ? _buildEpisodesList(isDesktop, isDark)
                                : _buildQualityOptionsForEpisode(isDesktop, isDark))
                            : _buildMovieQualitiesList(isDesktop, isDark),
              ),
            ],
          ),
        ),
      );
  }

  Widget _buildPill({
    required bool isDark,
    required String text,
    required Color color,
    Color? textColor,
    IconData? icon,
  }) {
    final effectiveTextColor = textColor ?? (isDark ? color : color.withValues(alpha: 0.9));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.16 : 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: isDark ? 0.35 : 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: effectiveTextColor),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: TextStyle(
              color: effectiveTextColor,
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingState(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 38,
            height: 38,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            "Fetching HubCloud fast links...",
            style: TextStyle(
              color: isDark ? AppColors.textSecondary : Colors.black87,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCountdownState(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 80,
            height: 80,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 80,
                  height: 80,
                  child: CircularProgressIndicator(
                    value: _countdownSeconds / 3.0,
                    strokeWidth: 3.5,
                    backgroundColor: isDark ? Colors.white12 : Colors.grey.shade200,
                    valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                  ),
                ),
                Container(
                  width: 66,
                  height: 66,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.primary.withValues(alpha: 0.16),
                  ),
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
                      child: Text(
                        "$_countdownSeconds",
                        key: ValueKey<int>(_countdownSeconds),
                        style: TextStyle(
                          color: isDark ? Colors.white : AppColors.primary,
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            "Connecting to Cloudflare Fast Stream...",
            style: TextStyle(
              color: isDark ? Colors.white : Colors.black87,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "Preparing links for ${_selectedEpisode?.title ?? 'Episode'}",
            style: TextStyle(
              color: isDark ? AppColors.textSecondary : Colors.black54,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 22),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              elevation: 4,
            ),
            icon: const Icon(Icons.bolt_rounded, size: 18, color: Colors.white),
            label: const Text("Skip & Continue", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            onPressed: _skipCountdown,
          ),
        ],
      ),
    );
  }

  /// Grid / List of Episodes
  Widget _buildEpisodesList(bool isDesktop, bool isDark) {
    final episodes = _currentItem.episodes;
    if (episodes.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.movie_filter_outlined, size: 40, color: Colors.grey),
              const SizedBox(height: 10),
              Text(
                "No episodes found for this series.",
                style: TextStyle(color: isDark ? Colors.white70 : Colors.black87),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  elevation: 4,
                  shadowColor: AppColors.primary.withValues(alpha: 0.4),
                ),
                icon: const Icon(Icons.play_circle_fill_rounded, size: 20, color: Colors.white),
                onPressed: () {
                  setState(() {
                    _currentStep = 1;
                    _selectedEpisode = const HdEpisodeItem(episodeNumber: 1, title: 'Episode 1');
                  });
                },
                label: const Text(
                  "Play Episode 1 (Direct Stream)",
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5),
                ),
              )
            ],
          ),
        ),
      );
    }

    if (isDesktop) {
      return GridView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 3.8,
        ),
        itemCount: episodes.length,
        itemBuilder: (context, index) => _buildEpisodeItemCard(episodes[index], isDark),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: episodes.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) => _buildEpisodeItemCard(episodes[index], isDark),
    );
  }

  Widget _buildEpisodeItemCard(HdEpisodeItem ep, bool isDark) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _onSelectEpisode(ep),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.08),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.primary.withValues(alpha: 0.4)),
                ),
                child: Center(
                  child: Text(
                    "E${ep.episodeNumber}",
                    style: TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      ep.title,
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87,
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      ep.qualities.isNotEmpty
                          ? "${ep.qualities.map((q) => q.quality.split(' ').first).toSet().join(' • ')} • Fast CDN"
                          : "Multiple Qualities • Fast CDN",
                      style: TextStyle(
                        color: isDark ? AppColors.textSecondary : Colors.black54,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.secondary.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.secondary.withValues(alpha: 0.4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      "Watch",
                      style: TextStyle(
                        color: AppColors.secondary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Icon(
                      Icons.play_circle_fill_rounded,
                      size: 13,
                      color: AppColors.secondary,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Step 2: Quality options for selected episode
  Widget _buildQualityOptionsForEpisode(bool isDesktop, bool isDark) {
    final ep = _selectedEpisode;
    final qualities = (ep != null && ep.qualities.isNotEmpty)
        ? ep.qualities
        : _currentItem.qualities;

    return Column(
      children: [
        // Top navigation bar for Episode Quality
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              IconButton(
                icon: Icon(
                  Icons.arrow_back_rounded,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
                onPressed: () {
                  setState(() {
                    _currentStep = 0;
                    _selectedEpisode = null;
                  });
                },
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  "${ep?.title ?? 'Episode'} • Select Quality",
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
        ),
        Divider(
          height: 1,
          thickness: 0.8,
          color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.grey.shade200,
        ),
        Expanded(
          child: _buildQualitiesListWidget(qualities, isDesktop, isDark),
        ),
      ],
    );
  }

  /// Single Movie Qualities List
  Widget _buildMovieQualitiesList(bool isDesktop, bool isDark) {
    return _buildQualitiesListWidget(_currentItem.qualities, isDesktop, isDark);
  }

  Widget _buildQualitiesListWidget(List<HdQualityOption> qualities, bool isDesktop, bool isDark) {
    final effectiveQualities = qualities.isNotEmpty
        ? qualities
        : [
            HdQualityOption(
              quality: '720p HD',
              size: 'Fast Direct Stream',
              url: _currentItem.postUrl,
              sourceName: 'HubCloud Direct',
              serverUrls: [_currentItem.postUrl],
            ),
            HdQualityOption(
              quality: '1080p FHD',
              size: 'High Definition',
              url: _currentItem.postUrl,
              sourceName: 'Instant CDN',
              serverUrls: [_currentItem.postUrl],
            ),
            HdQualityOption(
              quality: '480p SD',
              size: 'Data Saver',
              url: _currentItem.postUrl,
              sourceName: 'Direct Server',
              serverUrls: [_currentItem.postUrl],
            ),
          ];

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: effectiveQualities.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final q = effectiveQualities[index];
        return _buildQualityCard(q, isDesktop, isDark);
      },
    );
  }

  /// Parses quality string into clean primary resolution and extra tags
  Widget _buildQualityCard(HdQualityOption q, bool isDesktop, bool isDark) {
    final raw = q.quality.trim();
    final lower = raw.toLowerCase();

    // 1. Identify primary resolution
    String primaryRes = "720p";
    if (lower.contains("4k") || lower.contains("2160p")) {
      primaryRes = "4K UHD";
    } else if (lower.contains("1080p")) {
      primaryRes = "1080p";
    } else if (lower.contains("720p")) {
      primaryRes = "720p";
    } else if (lower.contains("480p")) {
      primaryRes = "480p";
    } else if (lower.contains("360p")) {
      primaryRes = "360p";
    }

    // 2. Identify extra feature tags (10-Bit, HEVC, HDR, etc.)
    final List<String> extraTags = [];
    if (lower.contains("10bit") || lower.contains("10-bit")) {
      extraTags.add("10-Bit");
    }
    if (lower.contains("hevc") || lower.contains("h.265") || lower.contains("x265")) {
      extraTags.add("HEVC");
    }
    if (lower.contains("hdr")) {
      extraTags.add("HDR");
    }
    if (lower.contains("60fps")) {
      extraTags.add("60 FPS");
    }

    final is4K = primaryRes == "4K UHD";
    final is1080 = primaryRes == "1080p";
    final is720 = primaryRes == "720p";

    Color qualityColor = isDark ? const Color(0xFF10B981) : const Color(0xFF059669); // Green for 480p / standard
    if (is4K) {
      qualityColor = isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706); // Amber / Gold for 4K
    } else if (is1080) {
      qualityColor = AppColors.secondary; // Violet / Cyan for 1080p
    } else if (is720) {
      qualityColor = AppColors.primary; // Red / Coral for 720p
    }

    // Deduplicate server tags
    final Set<String> uniqueServerLabels = {};
    for (final sUrl in q.serverUrls) {
      final sLower = sUrl.toLowerCase();
      if (sLower.contains("drive") || sLower.contains("hubdrive")) {
        uniqueServerLabels.add("⚡ HubDrive");
      } else if (sLower.contains("instant") || sLower.contains("hubcdn")) {
        uniqueServerLabels.add("🚀 Instant CDN");
      } else if (sLower.contains("direct") || sLower.contains("hubcloud")) {
        uniqueServerLabels.add("☁️ Direct Fast");
      } else {
        uniqueServerLabels.add("Cloud Server");
      }
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _onSelectQuality(q),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                qualityColor.withValues(alpha: isDark ? 0.12 : 0.08),
                isDark ? Colors.white.withValues(alpha: 0.03) : Colors.black.withValues(alpha: 0.02),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: qualityColor.withValues(alpha: isDark ? 0.35 : 0.4),
              width: 1.2,
            ),
          ),
          child: Row(
            children: [
              // Clean, unclipped Resolution Badge
              Container(
                width: is4K ? 64 : 54,
                height: 48,
                decoration: BoxDecoration(
                  color: qualityColor.withValues(alpha: isDark ? 0.18 : 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: qualityColor.withValues(alpha: 0.6)),
                ),
                child: Center(
                  child: Text(
                    primaryRes,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: qualityColor,
                      fontWeight: FontWeight.w900,
                      fontSize: is4K ? 12 : 13.5,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),

              // Details & Badges
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          "$primaryRes Quality",
                          style: TextStyle(
                            color: isDark ? Colors.white : Colors.black87,
                            fontWeight: FontWeight.bold,
                            fontSize: 14.5,
                          ),
                        ),
                        if (q.size.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.black.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              q.size,
                              style: TextStyle(
                                color: isDark ? Colors.white70 : Colors.black87,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 5),

                    // Feature tags (10-Bit, HEVC) & Server options
                    Wrap(
                      spacing: 5,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final tag in extraTags)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: qualityColor.withValues(alpha: isDark ? 0.2 : 0.12),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: qualityColor.withValues(alpha: 0.4)),
                            ),
                            child: Text(
                              tag,
                              style: TextStyle(
                                color: qualityColor,
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        for (final sLabel in uniqueServerLabels)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: isDark ? Colors.white.withValues(alpha: 0.14) : Colors.black.withValues(alpha: 0.1)),
                            ),
                            child: Text(
                              sLabel,
                              style: TextStyle(
                                color: isDark ? Colors.white70 : Colors.black87,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),

              // Play action button
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [qualityColor, qualityColor.withValues(alpha: 0.8)],
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: qualityColor.withValues(alpha: 0.4),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
