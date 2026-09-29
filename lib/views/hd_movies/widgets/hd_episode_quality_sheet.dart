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

  const HdEpisodeQualitySheet({
    super.key,
    required this.mediaItem,
  });

  static Future<void> show(BuildContext context, HdMediaItem item) async {
    final result = await showModalBottomSheet<_SelectedQualityResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => HdEpisodeQualitySheet(mediaItem: item),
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
  int _currentStep = 0; // 0: Select Episode (if series) / Select Quality (if movie), 1: Select Quality for Episode
  bool _isCountdownActive = false;
  int _countdownSeconds = 3; // Fast slick countdown for user comfort

  @override
  void initState() {
    super.initState();
    _currentItem = widget.mediaItem;
    _fetchDetails();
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
    setState(() {
      _selectedEpisode = episode;
      _isCountdownActive = true;
      _countdownSeconds = 2;
    });

    try {
      final provider = context.read<HdMoviesProvider>();
      final resolvedEp = await provider.fetchEpisodeQualities(episode);

      if (!mounted) return;
      setState(() {
        _selectedEpisode = resolvedEp;
        _isCountdownActive = false;
        _currentStep = 1;
      });
    } catch (e) {
      if (!mounted) return;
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
    final isDesktop = screenWidth > 680;

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
      child: Center(
        child: Container(
          constraints: BoxConstraints(
            maxWidth: isDesktop ? 620 : double.infinity,
            maxHeight: MediaQuery.of(context).size.height * 0.88,
          ),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF10131E) : Colors.white,
            borderRadius: isDesktop
                ? BorderRadius.circular(24)
                : const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(
              color: isDark ? AppColors.glassBorder : Colors.grey.shade200,
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.4),
                blurRadius: 30,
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
                width: 42,
                height: 4.5,
                decoration: BoxDecoration(
                  color: Colors.grey.withOpacity(0.35),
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
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 74,
                      height: 110,
                      child: FastNetworkImage(
                        imageUrl: _currentItem.posterUrl,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  // Title and badges
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _currentItem.title,
                          style: TextStyle(
                            color: isDark ? Colors.white : Colors.black87,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            height: 1.2,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        // Badges Row
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _buildPill(
                              text: isSeries ? "Web Series" : "Movie",
                              color: AppColors.primary,
                              icon: isSeries ? Icons.tv_rounded : Icons.movie_rounded,
                            ),
                            _buildPill(
                              text: _currentItem.year,
                              color: Colors.blueAccent,
                            ),
                            _buildPill(
                              text: "★ ${_currentItem.rating}",
                              color: Colors.amber,
                              textColor: Colors.amber.shade200,
                            ),
                            _buildPill(
                              text: _currentItem.audioLanguage,
                              color: const Color(0xFF10B981),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isSeries
                              ? (_currentStep == 0
                                  ? "Select an Episode to watch"
                                  : "Selected: ${_selectedEpisode?.title ?? 'Episode 1'}")
                              : "Select streaming quality",
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      color: isDark ? Colors.white70 : Colors.black54,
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
                              ? _buildEpisodesList()
                              : _buildQualityOptionsForEpisode())
                          : _buildMovieQualitiesList(),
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
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.18),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.4), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 10, color: textColor ?? color),
            const SizedBox(width: 3),
          ],
          Text(
            text,
            style: TextStyle(
              color: textColor ?? color,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingState() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 36,
            height: 36,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            "Fetching HubCloud fast links...",
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCountdownState() {
    return Container(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primary.withOpacity(0.15),
              border: Border.all(color: AppColors.primary, width: 2),
            ),
            child: Center(
              child: Text(
                "$_countdownSeconds",
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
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
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
            icon: const Icon(Icons.bolt_rounded, size: 18),
            label: const Text("Skip & Continue", style: TextStyle(fontWeight: FontWeight.bold)),
            onPressed: () {
              setState(() {
                _isCountdownActive = false;
                _currentStep = 1;
              });
            },
          ),
        ],
      ),
    );
  }

  /// Grid / List of Episodes
  Widget _buildEpisodesList() {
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
              const SizedBox(height: 12),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                onPressed: () {
                  setState(() {
                    _currentStep = 1;
                    _selectedEpisode = const HdEpisodeItem(episodeNumber: 1, title: 'Episode 1');
                  });
                },
                child: const Text("Play Episode 1 (Direct Stream)"),
              )
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: episodes.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final ep = episodes[index];
        return Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _onSelectEpisode(ep),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.04),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.white.withOpacity(0.08),
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.primary.withOpacity(0.4)),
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
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ep.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          "Multiple Qualities Available • Fast CDN",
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
                      color: AppColors.secondary.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.secondary.withOpacity(0.4)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          "Watch",
                          style: TextStyle(
                            color: AppColors.secondary,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 3),
                        Icon(
                          Icons.play_circle_fill_rounded,
                          size: 14,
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
      },
    );
  }

  /// Step 2: Quality options for selected episode
  Widget _buildQualityOptionsForEpisode() {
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
          child: _buildQualitiesListWidget(qualities),
        ),
      ],
    );
  }

  /// Single Movie Qualities List
  Widget _buildMovieQualitiesList() {
    return _buildQualitiesListWidget(_currentItem.qualities);
  }

  Widget _buildQualitiesListWidget(List<HdQualityOption> qualities) {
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
        final is4K = q.quality.toUpperCase().contains('4K');
        final is1080 = q.quality.contains('1080');
        final is720 = q.quality.contains('720');

        Color qualityColor = const Color(0xFF10B981);
        if (is4K) {
          qualityColor = const Color(0xFFF59E0B);
        } else if (is1080) {
          qualityColor = AppColors.secondary;
        } else if (is720) {
          qualityColor = AppColors.primary;
        }

        return Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _onSelectQuality(q),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    qualityColor.withOpacity(0.12),
                    Colors.white.withOpacity(0.03),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: qualityColor.withOpacity(0.35),
                  width: 1.2,
                ),
              ),
              child: Row(
                children: [
                  // Quality badge box
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: qualityColor.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: qualityColor.withOpacity(0.6)),
                    ),
                    child: Center(
                      child: Text(
                        q.quality,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: qualityColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  // Details
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              "${q.quality} Quality",
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (q.size.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  q.size,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (q.serverUrls.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 5,
                            runSpacing: 4,
                            children: q.serverUrls.map((sUrl) {
                              String label = "Server";
                              if (sUrl.contains("hubdrive") || sUrl.contains("drive")) {
                                label = "Drive";
                              } else if (sUrl.contains("hubcdn") || sUrl.contains("instant")) {
                                label = "Instant";
                              } else if (sUrl.contains("hubcloud") || sUrl.contains("direct")) {
                                label = "Direct";
                              }
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
                                ),
                                child: Text(
                                  label,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ] else ...[
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(Icons.headset_rounded, size: 12, color: AppColors.textSecondary),
                              const SizedBox(width: 4),
                              Text(
                                q.audio,
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Icon(Icons.dns_rounded, size: 12, color: AppColors.textSecondary),
                              const SizedBox(width: 4),
                              Text(
                                q.sourceName,
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  // Play button icon
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [qualityColor, qualityColor.withOpacity(0.8)],
                      ),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: qualityColor.withOpacity(0.4),
                          blurRadius: 8,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
