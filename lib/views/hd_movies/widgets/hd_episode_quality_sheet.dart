import 'dart:async';
import 'dart:ui';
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

  static Future<void> show(
    BuildContext context,
    HdMediaItem item, {
    HdEpisodeItem? initialEpisode,
  }) async {
    final result = await showModalBottomSheet<_SelectedQualityResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => HdEpisodeQualitySheet(
        mediaItem: item,
        initialEpisode: initialEpisode,
      ),
    );

    if (result != null && context.mounted) {
      final provider = context.read<HdMoviesProvider>();
      await provider.resolveAndPlayStream(
        context,
        mediaItem: result.mediaItem,
        quality: result.quality,
        episode: result.episode,
      );
    }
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

  void _onSelectEpisode(HdEpisodeItem episode) {
    _countdownTimer?.cancel();

    if (episode.qualities.isNotEmpty) {
      setState(() {
        _selectedEpisode = episode;
        _isCountdownActive = false;
        _currentStep = 1;
      });
      return;
    }

    setState(() {
      _selectedEpisode = episode;
      _isCountdownActive = true;
      _countdownSeconds = 3;
    });

    final provider = context.read<HdMoviesProvider>();
    final fetchFuture = provider.fetchEpisodeQualities(episode);

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (!mounted) {
        timer.cancel();
        return;
      }

      if (_countdownSeconds > 1) {
        setState(() {
          _countdownSeconds--;
        });
      } else {
        timer.cancel();
        HdEpisodeItem resolved = episode;
        try {
          resolved = await fetchFuture.timeout(const Duration(seconds: 3));
        } catch (_) {}

        if (mounted) {
          setState(() {
            _selectedEpisode = resolved;
            _isCountdownActive = false;
            _currentStep = 1;
          });
        }
      }
    });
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

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
      child: Center(
        child: Container(
          constraints: BoxConstraints(
            maxWidth: isDesktop ? 680 : double.infinity,
            maxHeight: MediaQuery.of(context).size.height * 0.88,
          ),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0F131E) : Colors.white,
            borderRadius: isDesktop
                ? BorderRadius.circular(24)
                : const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(
              color: isDark ? Colors.white.withValues(alpha: 0.12) : Colors.grey.shade300,
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 36,
                spreadRadius: 4,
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
                    color: Colors.grey.withValues(alpha: 0.35),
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
                        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.4),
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
                                text: isSeries ? "Web Series" : "Movie",
                                color: AppColors.primary,
                                icon: isSeries ? Icons.tv_rounded : Icons.movie_rounded,
                              ),
                              if (_currentItem.year.isNotEmpty)
                                _buildPill(
                                  text: _currentItem.year,
                                  color: Colors.blueAccent,
                                ),
                              if (_currentItem.rating.isNotEmpty && _currentItem.rating != '0.0')
                                _buildPill(
                                  text: "★ ${_currentItem.rating}",
                                  color: Colors.amber,
                                ),
                              if (_currentItem.audioLanguage.isNotEmpty)
                                _buildPill(
                                  text: _currentItem.audioLanguage,
                                  color: Colors.tealAccent,
                                  textColor: Colors.tealAccent.shade100,
                                ),
                            ],
                          ),
                          if (_selectedEpisode != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              "Selected: ${_selectedEpisode!.title}",
                              style: const TextStyle(
                                color: Colors.cyanAccent,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    // Close Button
                    IconButton(
                      icon: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.1),
                        ),
                        child: const Icon(Icons.close_rounded, size: 18, color: Colors.white70),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),

              const Divider(height: 1, thickness: 1),

              // Content body
              Flexible(
                child: _isLoadingDetails
                    ? _buildLoadingState()
                    : _isCountdownActive
                        ? _buildCountdownState()
                        : isSeries
                            ? (_currentStep == 0
                                ? _buildEpisodesList(isDesktop)
                                : _buildQualityOptionsForEpisode(isDesktop))
                            : _buildMovieQualitiesList(isDesktop),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPill({
    required String text,
    required Color color,
    Color? textColor,
    IconData? icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: textColor ?? color),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: TextStyle(
              color: textColor ?? color,
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingState() {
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
              color: AppColors.textSecondary,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCountdownState() {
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
                    backgroundColor: Colors.white12,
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
                        style: const TextStyle(
                          color: Colors.white,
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
          const Text(
            "Connecting to Cloudflare Fast Stream...",
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "Preparing links for ${_selectedEpisode?.title ?? 'Episode'}",
            style: TextStyle(
              color: AppColors.textSecondary,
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
            icon: const Icon(Icons.bolt_rounded, size: 18),
            label: const Text("Skip & Continue", style: TextStyle(fontWeight: FontWeight.bold)),
            onPressed: _skipCountdown,
          ),
        ],
      ),
    );
  }

  /// Grid / List of Episodes
  Widget _buildEpisodesList(bool isDesktop) {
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
              const Text(
                "No episodes found for this series.",
                style: TextStyle(color: Colors.white70),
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
        itemBuilder: (context, index) => _buildEpisodeItemCard(episodes[index]),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: episodes.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) => _buildEpisodeItemCard(episodes[index]),
    );
  }

  Widget _buildEpisodeItemCard(HdEpisodeItem ep) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _onSelectEpisode(ep),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.08),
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
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "Multiple Qualities • Fast CDN",
                      style: TextStyle(
                        color: AppColors.textSecondary,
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
  Widget _buildQualityOptionsForEpisode(bool isDesktop) {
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
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white70),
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
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 0.8),
        Expanded(
          child: _buildQualitiesListWidget(qualities, isDesktop),
        ),
      ],
    );
  }

  /// Single Movie Qualities List
  Widget _buildMovieQualitiesList(bool isDesktop) {
    return _buildQualitiesListWidget(_currentItem.qualities, isDesktop);
  }

  Widget _buildQualitiesListWidget(List<HdQualityOption> qualities, bool isDesktop) {
    if (qualities.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.speed_rounded, size: 40, color: Colors.grey),
              const SizedBox(height: 10),
              const Text(
                "Loading direct stream links...",
                style: TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text("Launch Fast Instant Stream"),
                onPressed: () {
                  _onSelectQuality(
                    HdQualityOption(
                      quality: '720p',
                      size: 'Direct Stream',
                      url: _currentItem.postUrl,
                      sourceName: 'HubCloud Direct',
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: qualities.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final q = qualities[index];
        return _buildQualityCard(q, isDesktop);
      },
    );
  }

  /// Parses quality string into clean primary resolution and extra tags
  /// to eliminate squished/clipped text inside badges!
  Widget _buildQualityCard(HdQualityOption q, bool isDesktop) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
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

    Color qualityColor = const Color(0xFF10B981); // Green for 480p / standard
    if (is4K) {
      qualityColor = const Color(0xFFF59E0B); // Amber / Gold for 4K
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
                isDark ? Colors.white.withValues(alpha: 0.03) : AppColors.surface,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: qualityColor.withValues(alpha: 0.35),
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
                  color: qualityColor.withValues(alpha: 0.18),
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
                            color: isDark ? Colors.white : AppColors.textPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: 14.5,
                          ),
                        ),
                        if (q.size.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: isDark ? Colors.white.withValues(alpha: 0.1) : AppColors.glassBorder,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              q.size,
                              style: TextStyle(
                                color: isDark ? Colors.white70 : AppColors.textSecondary,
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
                              color: qualityColor.withValues(alpha: 0.2),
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
                              color: isDark ? Colors.white.withValues(alpha: 0.08) : AppColors.glassBorder,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: isDark ? Colors.white.withValues(alpha: 0.14) : AppColors.glassBorder),
                            ),
                            child: Text(
                              sLabel,
                              style: TextStyle(
                                color: isDark ? Colors.white70 : AppColors.textSecondary,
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
                      spreadRadius: 1,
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
