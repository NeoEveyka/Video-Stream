import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';
import 'package:chewie/chewie.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt_exp;
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffprobe_kit.dart';
import '../../models/link_model.dart';
import '../../utils/constants.dart';
import '../../utils/content_filter_util.dart';
import '../../utils/responsive_util.dart';
import '../../utils/string_utils.dart';
import '../../providers/auth_provider.dart';
import '../../providers/link_provider.dart';
import '../../providers/album_provider.dart';
import '../../providers/liked_videos_provider.dart';
import '../../providers/theme_provider.dart';
import '../../services/url_extractor_service.dart';
import '../../services/hls_downloader_service.dart';
import '../../services/youtube_downloader_service.dart';
import '../../services/download_notification_service.dart';
import '../../services/playback_settings_service.dart';
import '../../services/media_notification_service.dart';
import '../../services/pip_service.dart';
import '../../services/watch_history_service.dart';
import '../../services/recent_stream_service.dart';
import '../../services/cloudflare_db_service.dart';
import '../../services/study_key_service.dart';
import '../../services/hd_movies_service.dart';
import '../../services/kamababa_service.dart';
import '../../services/hotpic_service.dart';
import '../../services/framextv_stream_extractor.dart';
import '../../services/framextv_service.dart';
import '../../models/framextv_model.dart';
import '../../services/vegamovies_service.dart';
import '../../models/desi49_model.dart';
import '../../services/desi49_service.dart';
import '../../models/pimpbunny_model.dart';
import '../../services/pimpbunny_service.dart';
import '../../providers/in_app_mini_player_provider.dart';
import '../../providers/watch_party_provider.dart';
import '../../providers/hd_movies_provider.dart';
import '../../models/hd_media_model.dart';
import '../../models/wowmovie_model.dart';
import '../../services/wowmovie_service.dart';
import '../hd_movies/widgets/hd_episode_quality_sheet.dart';
import '../../widgets/edit_link_dialog.dart';
import '../../widgets/fast_network_image.dart';
import '../watch_party/watch_party_room_screen.dart';
import 'fullscreen_video_player.dart';
import '../../utils/fullscreen_system_ui_helper.dart';
import '../profile/public_profile_screen.dart';
import '../chat/widgets/direct_media_share_sheet.dart';
import 'package:media_kit/media_kit.dart' as mk;
import '../../services/app_media_kit_video_player.dart';
import '../../services/global_playback_manager.dart';
import '../../main.dart' show appRouteObserver;

class VideoPlayerScreen extends StatefulWidget {
  final LinkModel link;
  // Optional playlist \u2014 pass all album links and the current index for auto-next
  final List<LinkModel>? playlist;
  final int playlistIndex;

  final bool isTempPlayback;
  final HdMediaItem? hdMediaItem;
  final HdEpisodeItem? currentHdEpisode;
  final FrameXTVItem? frameXtvItem;
  final List<FrameXTVEpisode>? frameXtvEpisodes;
  final int? initialSeason;
  final int? initialFrameXtvServer;
  final Map<String, String>? initialQualities;
  final Map<String, String>? initialSubtitles;

  final VideoPlayerController? existingVideoPlayerController;
  final ChewieController? existingChewieController;
  final YoutubePlayerController? existingYoutubeController;
  final bool? existingIsYouTube;

  const VideoPlayerScreen({
    super.key,
    required this.link,
    this.playlist,
    this.playlistIndex = 0,
    this.isTempPlayback = false,
    this.hdMediaItem,
    this.currentHdEpisode,
    this.frameXtvItem,
    this.frameXtvEpisodes,
    this.initialSeason,
    this.initialFrameXtvServer,
    this.initialQualities,
    this.initialSubtitles,
    this.existingVideoPlayerController,
    this.existingChewieController,
    this.existingYoutubeController,
    this.existingIsYouTube,
  });

  /// Smooth Fade & Slide Page Route transition for opening & closing VideoPlayerScreen
  static Route<void> route({
    required LinkModel link,
    List<LinkModel>? playlist,
    int playlistIndex = 0,
    bool isTempPlayback = false,
    HdMediaItem? hdMediaItem,
    HdEpisodeItem? currentHdEpisode,
    FrameXTVItem? frameXtvItem,
    List<FrameXTVEpisode>? frameXtvEpisodes,
    int? initialSeason,
    int? initialFrameXtvServer,
    Map<String, String>? initialQualities,
    Map<String, String>? initialSubtitles,
    VideoPlayerController? existingVideoPlayerController,
    ChewieController? existingChewieController,
    YoutubePlayerController? existingYoutubeController,
    bool? existingIsYouTube,
  }) {
    return PageRouteBuilder(
      pageBuilder: (context, animation, secondaryAnimation) =>
          VideoPlayerScreen(
            link: link,
            playlist: playlist,
            playlistIndex: playlistIndex,
            isTempPlayback: isTempPlayback,
            hdMediaItem: hdMediaItem,
            currentHdEpisode: currentHdEpisode,
            frameXtvItem: frameXtvItem,
            frameXtvEpisodes: frameXtvEpisodes,
            initialSeason: initialSeason,
            initialFrameXtvServer: initialFrameXtvServer,
            initialQualities: initialQualities,
            initialSubtitles: initialSubtitles,
            existingVideoPlayerController: existingVideoPlayerController,
            existingChewieController: existingChewieController,
            existingYoutubeController: existingYoutubeController,
            existingIsYouTube: existingIsYouTube,
          ),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final slideTween = Tween<Offset>(
          begin: const Offset(0.0, 0.06),
          end: Offset.zero,
        ).chain(CurveTween(curve: Curves.easeOutCubic));

        final fadeTween = Tween<double>(
          begin: 0.0,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeInOut));

        return SlideTransition(
          position: animation.drive(slideTween),
          child: FadeTransition(
            opacity: animation.drive(fadeTween),
            child: child,
          ),
        );
      },
      transitionDuration: const Duration(milliseconds: 240),
      reverseTransitionDuration: const Duration(milliseconds: 200),
    );
  }

  /// Extracts YouTube video ID from various YouTube URL formats
  static String? extractYouTubeId(String url) {
    return YoutubePlayer.convertUrlToId(url);
  }

  /// Checks if the URL is a YouTube URL
  static bool isYouTubeUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('youtube.com/watch') ||
        lower.contains('youtu.be/') ||
        lower.contains('youtube.com/shorts/') ||
        lower.contains('youtube.com/embed/');
  }

  /// Checks if URL is a direct playable media file (.mp4, .m3u8, etc)
  /// Strict check: extension must be in the PATH (before '?'), not just anywhere in the URL.
  static bool isDirectMediaUrl(String url) {
    if (url.isEmpty) return false;
    final lower = url.toLowerCase();

    // Proxied direct media streams (e.g. /api/proxy?url=... or /proxy?url=...)
    if (lower.contains('/proxy?url=') || lower.contains('/api/proxy?url=')) {
      try {
        final uri = Uri.parse(url);
        final inner = uri.queryParameters['url'] ?? '';
        if (inner.isNotEmpty) {
          final innerLower = inner.toLowerCase();
          final innerPath = innerLower.split('?').first.split('#').first;
          if (innerPath.endsWith('.mp4') ||
              innerPath.endsWith('.m3u8') ||
              innerPath.endsWith('.webm') ||
              innerPath.endsWith('.mkv') ||
              innerPath.endsWith('.ts')) {
            return true;
          }
        }
      } catch (_) {}
    }

    if (lower.contains('/stream/') || lower.contains('tg-streamer')) {
      return true;
    }
    if (lower.contains('cloudflarestorage.com') ||
        lower.contains('amazonaws.com') ||
        lower.contains('firebasestorage.googleapis.com')) {
      return true;
    }
    if (lower.contains('media.bin') ||
        lower.contains('/umbrella/media/') ||
        lower.contains('/gaiaflix-hls') ||
        lower.contains('rousav.tech') ||
        lower.contains('/api/proxy?url=') ||
        lower.contains('/proxy?url=') ||
        lower.contains('dragonballzfans.xyz') ||
        lower.contains('workers.dev') ||
        lower.contains('surify.online') ||
        lower.contains('fcxmb.com') ||
        lower.contains('films365.org') ||
        lower.contains('vdrk.site') ||
        lower.contains('proxy?data=') ||
        lower.contains('api.framextv.xyz') ||
        lower.contains('framextv.cc') ||
        lower.contains('framextv.xyz') ||
        lower.contains('framextv.tech') ||
        lower.contains('framextv.pro')) {
      return true;
    }
    final pathOnly = lower.split('?').first.split('#').first;
    return pathOnly.endsWith('.mp4') ||
        pathOnly.endsWith('.m3u8') ||
        pathOnly.endsWith('.mov') ||
        pathOnly.endsWith('.flv') ||
        pathOnly.endsWith('.webm') ||
        pathOnly.endsWith('.m4v') ||
        pathOnly.endsWith('.avi') ||
        pathOnly.endsWith('.mkv') ||
        pathOnly.endsWith('.bin') ||
        pathOnly.endsWith('.ts') ||
        pathOnly.endsWith('.mpd');
  }

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen>
    with WidgetsBindingObserver, RouteAware {
  late LinkModel _currentLink;
  String? _playbackSessionId;

  void _pausePlayerImmediately() {
    try {
      _videoPlayerController?.pause();
    } catch (_) {}
    try {
      _chewieController?.pause();
    } catch (_) {}
    try {
      _youtubeController?.pause();
    } catch (_) {}
    try {
      _webViewController?.runJavaScript(
        "document.querySelectorAll('video, audio').forEach(el => el.pause());",
      );
    } catch (_) {}
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final modalRoute = ModalRoute.of(context);
    if (modalRoute != null) {
      appRouteObserver.subscribe(this, modalRoute);
    }
  }

  @override
  void didPushNext() {
    // When another route is pushed on top of this player, immediately pause playback
    // UNLESS we are entering fullscreen (which shares the same controller).
    final isEnteringFullscreen =
        _isFullScreenActive || (_chewieController?.isFullScreen == true);
    if (!isEnteringFullscreen) {
      _pausePlayerImmediately();
    }
    super.didPushNext();
  }

  @override
  void didPopNext() {
    // Returned back to this player
    if (_playbackSessionId != null) {
      GlobalPlaybackManager.instance.requestPlaybackAuthority(
        sessionId: _playbackSessionId!,
        onStopRequested: () {
          if (mounted) _pausePlayerImmediately();
        },
      );
    }
    super.didPopNext();
  }

  // Playlist support
  late List<LinkModel> _playlist;
  late int _playlistIndex;

  // For regular video player (MP4/stream)
  VideoPlayerController? _videoPlayerController;
  ChewieController? _chewieController;
  String? _activePlayingDirectUrl;
  Map<String, String>? _activeStreamHeaders;

  // For YouTube player
  YoutubePlayerController? _youtubeController;

  bool _isYouTube = false;
  bool _isWebPlayer = false;
  WebViewController? _webViewController;
  bool _isInitializing = true;
  bool _isExtractingInBackground = false;
  bool _isAutoNextPending = false;
  bool _userPaused = false; // ignore: prefer_final_fields
  bool _isDescriptionExpanded = false;
  String _statusMessage = "Loading high-speed video player...";
  String? _errorMessage;
  Duration _lastKnownPosition = Duration.zero;
  String? _lastSyncedDurationForLinkId;
  Duration? _lastSyncedRawDuration;
  _SubtitleCue? _lastActiveCue;
  bool? _lastWakelockState;
  bool? _lastPipEnabledState;
  bool? _lastPipIsPlayingState;
  double _lastKnownAspectRatio = 16 / 9;

  // Advanced Live Video-Reactive Ambient Light System (Inner + Outer Player Glow)
  bool _ambientModeEnabled = PlaybackSettingsService.ambientMode;
  final ValueNotifier<
    ({Color left, Color right, Color top, Color bottom, Color accent})
  >
  _ambientPaletteNotifier = ValueNotifier((
    left: const Color(0xFF6366F1),
    right: const Color(0xFFEC4899),
    top: const Color(0xFF8B5CF6),
    bottom: const Color(0xFF38BDF8),
    accent: const Color(0xFF38BDF8),
  ));
  String? _lastAmbientThumbUrl;
  final GlobalKey _videoFrameBoundaryKey = GlobalKey();
  Timer? _ambientSampleTimer;
  bool _isSamplingAmbientFrame = false;

  // Video Quality Selection
  String _selectedQuality = "Auto (Adaptive)";
  final Map<String, String> _parsedQualities = {};

  // PimpBunny same-host relay (used only when direct CDN playback fails).
  String? _pbRelayUrl;
  String? _pbRelayPageUrl;

  // Video Subtitles System
  final Map<String, String> _parsedSubtitles = {};
  String _selectedSubtitle = "Off";
  List<_SubtitleCue> _loadedSubtitleCues = [];
  String _activeSubtitleText = "";

  // FrameXTV Multi-Server Engine
  String? _frameXtvActiveServer;
  final ValueNotifier<String?> _frameXtvActiveServerNotifier =
      ValueNotifier<String?>(null);
  bool _isSwitchingServer = false;
  FrameXTVItem? _frameXtvItem;
  List<FrameXTVEpisode> _frameXtvEpisodes = [];
  int _frameXtvSelectedSeason = 1;
  bool _isFetchingFrameXTVEpisodes = false;
  List<LinkModel> _frameXtvFetchedRecs = [];
  bool _isFetchingFrameXTVRecs = false;
  String _lastFrameXTVRecVideoId = '';

  // HD Media & Series Context
  HdMediaItem? _currentHdMediaItem;
  HdEpisodeItem? _currentHdEpisode;
  int? _prefetchedHdEpNum;
  bool _isSwitchingHdEpisode = false;
  bool _isLoadingHdDetails = false;
  String _hdRelatedCategoryFilter = 'All';

  // Recommendation Cache \u2014 built once per player session, never reshuffled mid-session.
  // Only refreshed when a brand-new video is opened from outside the player.
  List<LinkModel> _cachedRecommendations = [];
  String _recommendationSessionKey =
      ''; // tracks which opening-video seeded the cache
  String _activeRecommendationFilter = 'All';
  List<LinkModel> _kamaBabaFetchedRecs = [];
  bool _isFetchingKamaBabaRecs = false;
  String _lastKamaBabaRecVideoId = '';
  List<LinkModel> _hotPicFetchedRecs = [];
  bool _isFetchingHotPicRecs = false;
  String? _lastHotPicRecVideoId;
  List<LinkModel> _pimpBunnyFetchedRecs = [];
  bool _isFetchingPimpBunnyRecs = false;
  String? _lastPimpBunnyRecVideoId;
  bool _isPlaylistQueueExpanded = true;

  final bool _isFullScreenActive = false;
  final ValueNotifier<int> _fullScreenNotifier = ValueNotifier<int>(0);
  bool _shouldRestoreFullScreen = false;
  Orientation? _lastOrientation;
  bool _userExitedFullscreenManually = false;
  final FocusNode _desktopKeyboardFocusNode = FocusNode();

  List<HdQualityOption> _getAvailableHdQualities() {
    if (_currentHdEpisode != null && _currentHdEpisode!.qualities.isNotEmpty) {
      return _currentHdEpisode!.qualities;
    }
    if (_currentHdMediaItem != null &&
        _currentHdMediaItem!.qualities.isNotEmpty) {
      return _currentHdMediaItem!.qualities;
    }
    return [];
  }

  void _syncHdQualitiesToRegistry() {
    final hdQualities = _getAvailableHdQualities();
    for (final q in hdQualities) {
      _parsedQualities[q.quality] = q.url;
    }
  }

  Future<void> _initHdMediaContext() async {
    final hdProvider = context.read<HdMoviesProvider>();

    // Detect active quality from link title or description e.g. [1080p]
    final qualityMatch = RegExp(
      r'\[(480p|720p|1080p|4K\s*UHD|4K|2160p)\]',
      caseSensitive: false,
    ).firstMatch(_currentLink.title);
    if (qualityMatch != null) {
      final detectedQ = qualityMatch.group(1);
      if (detectedQ != null && detectedQ.isNotEmpty) {
        _selectedQuality = detectedQ;
      }
    }

    // 1. If widget didn't pass hdMediaItem, but the link is an HDHub link (id starts with 'hd_', contains 'hdhub', or hubcloud/hubdrive)
    if (_currentHdMediaItem == null &&
        (_currentLink.id.startsWith("hd_") ||
            _currentLink.id.contains("hdhub") ||
            _currentLink.originalUrl.contains("hubdrive") ||
            _currentLink.originalUrl.contains("hubcloud") ||
            _currentLink.originalUrl.contains("hdhub4u"))) {
      if (hdProvider.catalog.isEmpty) {
        await hdProvider.loadCatalog();
      }
      final match = hdProvider.catalog
          .where(
            (m) =>
                _currentLink.id.contains(m.id) ||
                _currentLink.title.toLowerCase().contains(
                  m.title.toLowerCase(),
                ) ||
                m.title.toLowerCase().contains(
                  _currentLink.title.toLowerCase(),
                ),
          )
          .firstOrNull;
      if (match != null) {
        _currentHdMediaItem = match;
      }
    }

    _syncHdQualitiesToRegistry();

    if (_currentHdMediaItem == null) return;

    // 2. If it's a Series and episodes are empty, or Movie and qualities are empty, fetch full details
    final isSeries =
        _currentHdMediaItem!.isSeries ||
        _currentHdMediaItem!.episodes.isNotEmpty ||
        _currentHdMediaItem!.category.toLowerCase().contains('series');
    if ((isSeries && _currentHdMediaItem!.episodes.isEmpty) ||
        (!isSeries && _currentHdMediaItem!.qualities.isEmpty)) {
      if (mounted) setState(() => _isLoadingHdDetails = true);
      final detailed = await hdProvider.getOrFetchMediaDetails(
        _currentHdMediaItem!,
      );
      if (mounted) {
        setState(() {
          _currentHdMediaItem = detailed;
          _isLoadingHdDetails = false;
          _syncHdQualitiesToRegistry();
        });
      }
    } else {
      _syncHdQualitiesToRegistry();
    }

    // 3. Ensure catalog is loaded for recommendations
    if (hdProvider.catalog.isEmpty) {
      hdProvider.loadCatalog();
    }

    // 4. Pre-warm the next HDHub4u episode for instant Auto-Next / Play Next
    _prefetchNextHdEpisode();
  }

  HdEpisodeItem? _getNextHdEpisode() {
    final episodes = _currentHdMediaItem?.episodes;
    if (episodes == null || episodes.isEmpty) return null;
    final currentEpNum = _currentHdEpisode?.episodeNumber ?? 1;
    final idx = episodes.indexWhere((e) => e.episodeNumber == currentEpNum);
    if (idx != -1 && idx + 1 < episodes.length) {
      return episodes[idx + 1];
    }
    return null;
  }

  HdQualityOption _pickPreferredHdQuality(
    List<HdQualityOption> qualities, {
    String? preferredLabel,
  }) {
    if (preferredLabel != null && preferredLabel.isNotEmpty) {
      final lowerPref = preferredLabel.toLowerCase();
      for (final tag in ['480', '720', '1080', '4k', '2160']) {
        if (lowerPref.contains(tag)) {
          final match = qualities
              .where((q) => q.quality.toLowerCase().contains(tag))
              .firstOrNull;
          if (match != null) return match;
        }
      }
    }
    return qualities.first;
  }

  Future<void> _prefetchNextHdEpisode() async {
    final nextEp = _getNextHdEpisode();
    if (nextEp == null || _prefetchedHdEpNum == nextEp.episodeNumber) return;
    _prefetchedHdEpNum = nextEp.episodeNumber;

    try {
      HdEpisodeItem resolvedEp = nextEp;
      if (resolvedEp.qualities.isEmpty) {
        resolvedEp = await HdMoviesService.instance
            .fetchEpisodeQualitiesViaHubLinks(nextEp);
        if (!mounted || _currentHdMediaItem == null) return;
        if (resolvedEp.qualities.isNotEmpty) {
          final updatedEpisodes = _currentHdMediaItem!.episodes
              .map(
                (e) => e.episodeNumber == resolvedEp.episodeNumber
                    ? resolvedEp
                    : e,
              )
              .toList();
          setState(() {
            _currentHdMediaItem = _currentHdMediaItem!.copyWith(
              episodes: updatedEpisodes,
            );
          });
        }
      }

      if (resolvedEp.qualities.isNotEmpty) {
        final chosen = _pickPreferredHdQuality(
          resolvedEp.qualities,
          preferredLabel: _selectedQuality,
        );
        final serverUrls = <String>{
          if (chosen.url.isNotEmpty) chosen.url,
          ...chosen.serverUrls,
          for (final q in resolvedEp.qualities) ...[
            if (q.url.isNotEmpty) q.url,
            ...q.serverUrls,
          ],
        }.toList();
        final epTitle =
            "${_currentHdMediaItem?.cleanTitle ?? _currentLink.title} - ${resolvedEp.title} (${chosen.quality})";
        HdMoviesService.instance.prefetchStreamUrl(
          chosen.url,
          title: epTitle,
          serverUrls: serverUrls,
        );
      }
    } catch (e) {
      debugPrint("HD next episode prefetch note: $e");
    }
  }

  /// Smoothly switch HDHub4u episodes in-place without pushing a new VideoPlayerScreen
  Future<void> _playHdEpisode(
    HdEpisodeItem episode, {
    HdQualityOption? preferredQuality,
  }) async {
    if (_isSwitchingHdEpisode || _isDisposed || !mounted) return;
    _isSwitchingHdEpisode = true;

    HapticFeedback.mediumImpact();
    _cancelCountdown();
    _pausePlayerImmediately();
    _bufferingStallTimer?.cancel();
    _showInPlayerToast("Loading Episode ${episode.episodeNumber}...");

    setState(() {
      _isInitializing = true;
      _isAutoNextPending = true;
      _errorMessage = null;
      _statusMessage = "⚡ Loading Episode ${episode.episodeNumber}...";
    });

    try {
      HdEpisodeItem resolvedEp = episode;
      if (resolvedEp.qualities.isEmpty) {
        resolvedEp = await HdMoviesService.instance
            .fetchEpisodeQualitiesViaHubLinks(episode);
        if (!mounted || _isDisposed) return;
        if (_currentHdMediaItem != null && resolvedEp.qualities.isNotEmpty) {
          final updatedEpisodes = _currentHdMediaItem!.episodes
              .map(
                (e) => e.episodeNumber == resolvedEp.episodeNumber
                    ? resolvedEp
                    : e,
              )
              .toList();
          _currentHdMediaItem = _currentHdMediaItem!.copyWith(
            episodes: updatedEpisodes,
          );
        }
      }

      if (resolvedEp.qualities.isEmpty) {
        if (mounted) {
          setState(() {
            _isInitializing = false;
            _isAutoNextPending = false;
            _errorMessage =
                "No playable streams found for ${resolvedEp.title}.";
          });
        }
        return;
      }

      final chosenQuality =
          preferredQuality ??
          _pickPreferredHdQuality(
            resolvedEp.qualities,
            preferredLabel: _selectedQuality,
          );

      final serverUrls = <String>{
        if (chosenQuality.url.isNotEmpty) chosenQuality.url,
        ...chosenQuality.serverUrls,
        for (final q in resolvedEp.qualities) ...[
          if (q.url.isNotEmpty) q.url,
          ...q.serverUrls,
        ],
      }.toList();

      final baseTitle = _currentHdMediaItem?.cleanTitle ?? _currentLink.title;
      final newLink = LinkModel(
        id: "hd_${_currentHdMediaItem?.id ?? 'series'}_ep${resolvedEp.episodeNumber}_${DateTime.now().millisecondsSinceEpoch}",
        userId: "system_hd_movies",
        userName: "HD Hub Movies",
        title: "$baseTitle - ${resolvedEp.title} [${chosenQuality.quality}]",
        originalUrl: chosenQuality.url,
        extractedMp4Url: null,
        thumbnailUrl:
            _currentHdMediaItem?.posterUrl ?? _currentLink.thumbnailUrl,
        category: _currentHdMediaItem?.category ?? 'Web Series',
        description:
            "${chosenQuality.quality} • ${chosenQuality.audio} • ${chosenQuality.size} • ${chosenQuality.sourceName}",
        createdAt: DateTime.now(),
      );

      _playbackSessionId = 'vps_${newLink.id}_${identityHashCode(this)}';
      GlobalPlaybackManager.instance.requestPlaybackAuthority(
        sessionId: _playbackSessionId!,
        onStopRequested: () {
          if (mounted) _pausePlayerImmediately();
        },
      );
      _prepareForControllerSwitch();
      _disposeControllers();

      if (!mounted || _isDisposed) return;
      setState(() {
        _currentHdEpisode = resolvedEp;
        _currentLink = newLink;
        _lastKnownPosition = Duration.zero;
        _selectedQuality = chosenQuality.quality;
        _resetSeekAndRecoveryState();
        _isAutoNextPending = false;
        _parsedQualities.clear();
        _syncHdQualitiesToRegistry();
        _isExtractingInBackground = true;
        _statusMessage =
            "Connecting to ${resolvedEp.title} (${chosenQuality.quality})...";
      });
      _fullScreenNotifier.value++;

      final targetTitle =
          "$baseTitle - ${resolvedEp.title} (${chosenQuality.quality})";
      final resolvedUrl = await HdMoviesService.instance
          .resolvePlayableStreamUrl(
            chosenQuality.url,
            title: targetTitle,
            serverUrls: serverUrls,
          );

      if (!mounted || _isDisposed) return;
      setState(() => _isExtractingInBackground = false);

      if (resolvedUrl != null && resolvedUrl.isNotEmpty) {
        _healLinkWithWorkingUrl(resolvedUrl);
        setState(
          () => _statusMessage =
              "Buffering ${resolvedEp.title} (${chosenQuality.quality})...",
        );
        final ok = await _tryPlay(resolvedUrl, startAtPosition: Duration.zero);
        if (ok) {
          _prefetchNextHdEpisode();
          return;
        }
      }

      if (mounted) {
        setState(() {
          _isInitializing = false;
          _errorMessage =
              "Could not load stream for ${resolvedEp.title}. Tap another episode or quality.";
        });
      }
    } catch (e) {
      debugPrint("In-player HD episode switch error: $e");
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _isExtractingInBackground = false;
          _isAutoNextPending = false;
          _errorMessage = "Failed to load ${episode.title}.";
        });
      }
    } finally {
      _isSwitchingHdEpisode = false;
      if (mounted && _isAutoNextPending) {
        setState(() => _isAutoNextPending = false);
      }
    }
  }

  /// Best known display title of the currently playing FrameXTV item.
  /// Used to verify that a mirror serves the same movie/series as the poster.
  String? get _frameXtvExpectedTitle {
    final itemTitle = _frameXtvItem?.title.trim() ?? '';
    if (itemTitle.isNotEmpty) return itemTitle;
    final linkTitle = _currentLink.title.trim();
    return linkTitle.isEmpty ? null : linkTitle;
  }

  int? _extractFrameXTVTmdbId() {
    // 1. Prioritize current link ID
    final idMatch = RegExp(r'framextv_(\d+)').firstMatch(_currentLink.id);
    if (idMatch != null) return int.tryParse(idMatch.group(1)!);
    // 2. Original URL /movie/123 or /tv/123
    final urlMatch = RegExp(
      r'/(?:movie|tv)/(\d+)',
    ).firstMatch(_currentLink.originalUrl);
    if (urlMatch != null) return int.tryParse(urlMatch.group(1)!);
    // 3. Query param id=123 or tmdb=123
    final queryMatch = RegExp(
      r'[?&](?:id|tmdb|tmdb_id)=(\d+)',
    ).firstMatch(_currentLink.originalUrl);
    if (queryMatch != null) return int.tryParse(queryMatch.group(1)!);
    // 4. Fallback to _frameXtvItem only if it matches current link
    if (_frameXtvItem != null && _frameXtvItem!.id > 0)
      return _frameXtvItem!.id;
    return null;
  }

  int? _extractFrameXTVServerId() {
    final srvMatch =
        RegExp(
          r'framextv_\d+_(?:\d+_\d+|movie)_(\d+)',
        ).firstMatch(_currentLink.id) ??
        RegExp(r'framextv_\d+.*_(\d+)$').firstMatch(_currentLink.id);
    if (srvMatch != null) return int.tryParse(srvMatch.group(1)!);
    final urlMatch = RegExp(
      r'[?&](?:server|server_id)=(\d+)',
    ).firstMatch(_currentLink.originalUrl);
    if (urlMatch != null) return int.tryParse(urlMatch.group(1)!);
    return null;
  }

  bool get _isFrameXTVSeries {
    if (!_isFrameXTVMedia) return false;
    if (_currentLink.id.contains('_movie_') ||
        _currentLink.originalUrl.contains('/movie/'))
      return false;
    final tmdbId = _extractFrameXTVTmdbId();
    if (_frameXtvItem != null && _frameXtvItem!.id == tmdbId)
      return _frameXtvItem!.isTv;
    final cat = _currentLink.category.toLowerCase();
    if (cat.contains('movie')) return false;
    if (cat.contains('series') || cat.contains('tv') || cat.contains('show'))
      return true;
    if (_currentLink.originalUrl.contains('/tv/')) return true;
    final idMatch = RegExp(
      r'framextv_(\d+)_(\d+)_(\d+)',
    ).firstMatch(_currentLink.id);
    if (idMatch != null) return true;
    return false;
  }

  int get _currentFrameXTVSeasonNumber {
    final idMatch = RegExp(
      r'framextv_(\d+)_(\d+)(?:_(\d+))?',
    ).firstMatch(_currentLink.id);
    if (idMatch != null && idMatch.group(2) != null)
      return int.tryParse(idMatch.group(2)!) ?? 1;
    final sMatch = RegExp(r'[Ss](\d+)').firstMatch(_currentLink.title);
    if (sMatch != null) return int.tryParse(sMatch.group(1)!) ?? 1;
    final urlMatch = RegExp(
      r'/embed/tv/\d+/(\d+)',
    ).firstMatch(_currentLink.originalUrl);
    if (urlMatch != null) return int.tryParse(urlMatch.group(1)!) ?? 1;
    return _frameXtvSelectedSeason;
  }

  int get _currentFrameXTVEpisodeNumber {
    final idMatch = RegExp(
      r'framextv_(\d+)_(\d+)_(\d+)',
    ).firstMatch(_currentLink.id);
    if (idMatch != null && idMatch.group(3) != null)
      return int.tryParse(idMatch.group(3)!) ?? 1;
    final epMatch = RegExp(r'[Ee](\d+)').firstMatch(_currentLink.title);
    if (epMatch != null) return int.tryParse(epMatch.group(1)!) ?? 1;
    final urlMatch = RegExp(
      r'/embed/tv/\d+/\d+/(\d+)',
    ).firstMatch(_currentLink.originalUrl);
    if (urlMatch != null) return int.tryParse(urlMatch.group(1)!) ?? 1;
    return 1;
  }

  Future<void> _initFrameXTVContext() async {
    if (!_isFrameXTVMedia) return;

    final idMatch = RegExp(
      r'framextv_(\d+)(?:_(\d+)_(\d+))?',
    ).firstMatch(_currentLink.id);
    if (idMatch != null && idMatch.group(2) != null) {
      _frameXtvSelectedSeason =
          int.tryParse(idMatch.group(2)!) ?? _frameXtvSelectedSeason;
    }

    final tmdbId = _extractFrameXTVTmdbId();
    if (tmdbId == null) return;

    final isTv = _isFrameXTVSeries;

    // Reset cached details if current link is for a DIFFERENT media item
    if (_frameXtvItem != null && _frameXtvItem!.id != tmdbId) {
      _frameXtvItem = null;
      _frameXtvEpisodes.clear();
      _frameXtvFetchedRecs.clear();
    }

    if (_frameXtvItem == null) {
      try {
        final details = await FrameXTVService.instance.fetchItemDetails(
          id: tmdbId,
          mediaType: isTv ? 'tv' : 'movie',
        );
        if (mounted && details != null) {
          setState(() {
            _frameXtvItem = details;
            if ((_currentLink.duration == null ||
                    _currentLink.duration!.isEmpty) &&
                details.formattedRuntime.isNotEmpty) {
              _currentLink = _currentLink.copyWith(
                duration: details.formattedRuntime,
              );
            }
          });
          if (details.isTv && _frameXtvEpisodes.isEmpty) {
            _fetchFrameXTVEpisodes(_frameXtvSelectedSeason);
          }
        }
      } catch (e) {
        debugPrint("FrameXTV player init details error: $e");
      }
    } else if (_frameXtvItem!.isTv && _frameXtvEpisodes.isEmpty) {
      _fetchFrameXTVEpisodes(_frameXtvSelectedSeason);
    }
  }

  Future<void> _fetchFrameXTVEpisodes(int season) async {
    if (_isFetchingFrameXTVEpisodes) return;
    final tmdbId = _extractFrameXTVTmdbId();
    if (tmdbId == null) return;

    setState(() => _isFetchingFrameXTVEpisodes = true);
    try {
      final eps = await FrameXTVService.instance.fetchSeasonEpisodes(
        tvId: tmdbId,
        seasonNumber: season,
      );
      if (mounted) {
        setState(() {
          _frameXtvEpisodes = eps;
          _frameXtvSelectedSeason = season;
          _isFetchingFrameXTVEpisodes = false;
        });
      }
    } catch (e) {
      debugPrint("FrameXTV fetch episodes error: $e");
      if (mounted) setState(() => _isFetchingFrameXTVEpisodes = false);
    }
  }

  void _switchFrameXTVSeason(int season) {
    if (_frameXtvSelectedSeason == season && _frameXtvEpisodes.isNotEmpty)
      return;
    _fetchFrameXTVEpisodes(season);
  }

  Future<void> _playFrameXTVEpisode(FrameXTVEpisode episode) async {
    final tmdbId = _extractFrameXTVTmdbId();
    if (tmdbId == null) return;

    HapticFeedback.mediumImpact();
    _cancelCountdown();
    _pausePlayerImmediately();

    final s = episode.seasonNumber;
    final ep = episode.episodeNumber;
    final baseTitle =
        _frameXtvItem?.title ??
        _currentLink.title
            .split(' S0')
            .first
            .split(' S1')
            .first
            .split(' S2')
            .first;
    final epSuffix =
        " S${s.toString().padLeft(2, '0')}E${ep.toString().padLeft(2, '0')}${episode.name.isNotEmpty ? ' - ${episode.name}' : ''}";

    _showInPlayerToast("Connecting to Season $s Episode $ep...");

    setState(() {
      _isInitializing = true;
      _statusMessage = "⚡ Connecting to Season $s Episode $ep...";
    });

    try {
      final activeServer = FrameXTVStreamExtractor.servers.firstWhere(
        (srv) => srv.name == _frameXtvActiveServer,
        orElse: () => FrameXTVStreamExtractor.defaultServer,
      );
      final res = await FrameXTVStreamExtractor.instance.resolveStream(
        serverId: activeServer.id,
        mediaType: 'tv',
        tmdbId: tmdbId,
        season: s,
        episode: ep,
        expectedTitle: baseTitle,
      );

      if (!mounted) return;

      if (res.isDirectMedia && res.url.isNotEmpty) {
        String streamToPlay = res.url;
        if (res.audioTracks != null && res.audioTracks!.isNotEmpty) {
          final hindiTrack = res.audioTracks!
              .where((t) => t.isHindi)
              .firstOrNull;
          if (hindiTrack != null && hindiTrack.url.isNotEmpty) {
            streamToPlay = hindiTrack.url;
          }
        }

        final auth = context.read<AuthProvider>();
        final uid = auth.isAuthenticated ? auth.userModel.uid : 'guest';
        final uName = auth.isAuthenticated
            ? auth.userModel.displayName
            : 'Guest User';
        final uAvatar = auth.isAuthenticated ? auth.userModel.photoUrl : '';

        final epDuration = episode.formattedRuntime.isNotEmpty
            ? episode.formattedRuntime
            : (_frameXtvItem?.formattedRuntime ?? '');

        final newLink = LinkModel(
          id: 'framextv_${tmdbId}_${s}_$ep',
          userId: uid,
          userName: uName,
          userAvatar: uAvatar,
          title: "$baseTitle$epSuffix",
          description: episode.overview.isNotEmpty
              ? episode.overview
              : (_frameXtvItem?.overview ?? ''),
          duration: epDuration,
          originalUrl: streamToPlay,
          extractedMp4Url: streamToPlay,
          thumbnailUrl: episode.stillUrl.isNotEmpty
              ? episode.stillUrl
              : (_frameXtvItem?.posterUrl ?? _currentLink.thumbnailUrl),
          category: 'Series',
          createdAt: DateTime.now(),
        );

        WatchHistoryService.record(newLink.id, link: newLink);

        _playbackSessionId = 'vps_${newLink.id}_${identityHashCode(this)}';
        GlobalPlaybackManager.instance.requestPlaybackAuthority(
          sessionId: _playbackSessionId!,
          onStopRequested: () {
            if (mounted) _pausePlayerImmediately();
          },
        );
        _prepareForControllerSwitch();
        _disposeControllers();

        setState(() {
          _currentLink = newLink;
          _frameXtvSelectedSeason = s;
          _lastKnownPosition = Duration.zero;
          _selectedQuality = "Auto (Adaptive)";
          _parsedQualities.clear();
          _parsedQualities["Auto (Adaptive)"] = streamToPlay;
          if (res.qualities != null && res.qualities!.isNotEmpty) {
            for (final entry in res.qualities!.entries) {
              final k = entry.key.toLowerCase();
              if (!k.contains('auto') &&
                  !k.contains('royal') &&
                  !k.contains('bravo') &&
                  !k.contains('echo') &&
                  !k.contains('foxtrot') &&
                  !k.contains('worker') &&
                  !k.contains('vps')) {
                _parsedQualities[entry.key] = entry.value;
              }
            }
          }
          if (res.audioTracks != null && res.audioTracks!.isNotEmpty) {
            _parsedAudioTracks.clear();
            for (final at in res.audioTracks!) {
              _parsedAudioTracks.add(
                HlsAudioTrack(
                  rawName: at.trackId ?? at.label,
                  displayName: at.label,
                  language: at.language,
                  uri: at.url,
                  isDefault: at.isDefault,
                ),
              );
            }
            _parsedAudioTracks.sort((a, b) {
              final aHindi =
                  a.language.toLowerCase().contains('hin') ||
                  a.displayName.toLowerCase().contains('hindi');
              final bHindi =
                  b.language.toLowerCase().contains('hin') ||
                  b.displayName.toLowerCase().contains('hindi');
              if (aHindi && !bHindi) return -1;
              if (!aHindi && bHindi) return 1;
              return 0;
            });
            final defaultTrack = _parsedAudioTracks.firstWhere(
              (t) => t.isDefault,
              orElse: () => _parsedAudioTracks.first,
            );
            _selectedAudioTrack = defaultTrack.displayName;
          }
          if (res.subtitles != null && res.subtitles!.isNotEmpty) {
            _parsedSubtitles.clear();
            _parsedSubtitles.addAll(res.subtitles!);
          }
          if (streamToPlay.toLowerCase().contains('.m3u8')) {
            _discoverQualitiesInBackground(streamToPlay);
          }
          _errorMessage = null;
          _statusMessage = "Loading episode...";
        });

        _initializePlayer();
        context.read<LinkProvider>().recordVideoPlay(newLink.id, link: newLink);
      } else if (!res.isDirectMedia && res.url.isNotEmpty) {
        setState(() {
          _isInitializing = false;
          _statusMessage = "Loading web stream player...";
        });
        _initWebPlayer(res.url);
      } else {
        setState(() => _isInitializing = false);
        _showInPlayerToast(
          "Stream protected by provider. Please choose another server.",
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isInitializing = false);
        _showInPlayerToast("Error playing episode: $e");
      }
    }
  }

  Future<void> _fetchFrameXTVDynamicRecs() async {
    if (_isFetchingFrameXTVRecs) return;
    final tmdbId = _extractFrameXTVTmdbId();
    if (tmdbId == null) return;

    setState(() => _isFetchingFrameXTVRecs = true);

    try {
      final isTv =
          _currentLink.category.toLowerCase().contains('series') ||
          (_frameXtvItem?.isTv ?? false);
      final recs = await FrameXTVService.instance.fetchRecommendations(
        id: tmdbId,
        mediaType: isTv ? 'tv' : 'movie',
      );

      if (mounted) {
        final auth = context.read<AuthProvider>();
        final uid = auth.isAuthenticated ? auth.userModel.uid : 'guest';
        final links = recs.map((item) {
          return LinkModel(
            id: 'framextv_${item.id}',
            userId: uid,
            userName: 'FrameXTV',
            title: item.title,
            description: item.overview,
            originalUrl: item.isMovie
                ? 'https://framextv.cc/embed/movie/${item.id}'
                : 'https://framextv.cc/embed/tv/${item.id}/1/1',
            thumbnailUrl: item.posterUrl,
            category: item.isMovie ? 'Movies' : 'Series',
            isPortrait: false,
            createdAt: DateTime.now(),
          );
        }).toList();

        setState(() {
          _frameXtvFetchedRecs = links;
          _isFetchingFrameXTVRecs = false;
          _recommendationSessionKey = "";
        });
      }
    } catch (e) {
      debugPrint("FrameXTV dynamic recs error: $e");
      if (mounted) setState(() => _isFetchingFrameXTVRecs = false);
    }
  }

  void _handleDesktopKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return;
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.keyK) {
      if (_isYouTube && _youtubeController != null) {
        if (_youtubeController!.value.isPlaying) {
          _youtubeController!.pause();
        } else {
          _youtubeController!.play();
        }
      } else if (_videoPlayerController != null) {
        if (_videoPlayerController!.value.isPlaying) {
          _videoPlayerController!.pause();
        } else {
          _videoPlayerController!.play();
        }
      }
    } else if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.keyL) {
      _seekRelative(10);
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.keyJ) {
      _seekRelative(-10);
    } else if (key == LogicalKeyboardKey.keyM) {
      _toggleMute();
    } else if (key == LogicalKeyboardKey.escape) {
      _onBackButtonPressed();
    }
  }

  void _seekRelative(int seconds) {
    if (_isYouTube && _youtubeController != null) {
      final pos = _youtubeController!.value.position;
      _youtubeController!.seekTo(pos + Duration(seconds: seconds));
    } else if (_videoPlayerController != null) {
      final livePos = AppMediaKitVideoPlayer.getLivePosition(
        _videoPlayerController!,
      );
      final pos = (livePos != null && livePos > Duration.zero)
          ? livePos
          : _videoPlayerController!.value.position;
      final dur =
          _effectiveTotalDuration ?? _videoPlayerController!.value.duration;
      final target = pos + Duration(seconds: seconds);
      final clamped = target < Duration.zero
          ? Duration.zero
          : (dur > Duration.zero && target > dur ? dur : target);
      _safeSeekTo(clamped, dur);
    }
  }

  void _toggleMute() {
    if (_isYouTube && _youtubeController != null) {
      if (_youtubeController!.value.volume > 0) {
        _youtubeController!.mute();
      } else {
        _youtubeController!.unMute();
      }
    } else if (_videoPlayerController != null) {
      final currentVol = _videoPlayerController!.value.volume;
      _videoPlayerController!.setVolume(currentVol > 0 ? 0.0 : 1.0);
    }
  }

  void _prepareForControllerSwitch() {
    if (_isFullScreenActive) {
      _fullScreenNotifier.value++;
      return;
    }
    if (_chewieController != null && _chewieController!.isFullScreen) {
      _shouldRestoreFullScreen = true;
      try {
        _chewieController!.exitFullScreen();
      } catch (_) {}
    }
  }

  void _restoreFullScreenIfNeeded() {
    if (_isFullScreenActive) {
      _fullScreenNotifier.value++;
      return;
    }
    if (_shouldRestoreFullScreen && mounted && _chewieController != null) {
      _shouldRestoreFullScreen = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            _chewieController != null &&
            !_chewieController!.isFullScreen) {
          try {
            _chewieController!.enterFullScreen();
          } catch (_) {}
        }
      });
    }
  }

  void _healLinkWithWorkingUrl(String workingUrlOrPath) {
    if (!mounted) return;
    try {
      final cleanExtracted = DomainResolverService.isHotPicUrl(workingUrlOrPath)
          ? DomainResolverService.extractHotPicRelativePath(workingUrlOrPath)
          : workingUrlOrPath;

      final updatedLink = _currentLink.copyWith(
        extractedMp4Url: cleanExtracted,
        extractedAt: DateTime.now(),
      );
      setState(() => _currentLink = updatedLink);
      if (!widget.isTempPlayback && !_currentLink.isTemp) {
        context.read<LinkProvider>().updateLink(updatedLink);
        context.read<AlbumProvider>().updateCachedLinkInAlbums(updatedLink);
        CloudflareDbService.instance.updateLink(updatedLink);
      }
    } catch (e) {
      debugPrint("healLink error: $e");
    }
  }

  // Audio Track Selection
  String _selectedAudioTrack = "Auto / Default";
  final List<HlsAudioTrack> _parsedAudioTracks = [];
  String? _rawMasterM3u8Content;
  String? _rawMasterM3u8Url;
  StreamSubscription? _mpvTracksSubscription;

  // Download State & Cancellation
  bool _isDownloading = false;
  bool _isFetchingQualities = false;
  double _downloadProgress = 0.0;
  String _downloadStatusText = "Downloading video...";
  DownloadCancellationToken? _cancelToken;

  // Swipe Gesture Seeking HUD
  double _dragAccumulator = 0.0;
  Duration _dragStartPosition = Duration.zero;
  Duration _dragTargetPosition = Duration.zero;
  Duration _dragTotalDuration = Duration.zero;
  bool _showSwipeHUD = false;
  String _swipeHUDText = "";
  String _swipeHUDSubtext = "";
  IconData _swipeHUDIcon = Icons.fast_forward_rounded;
  Timer? _swipeHUDTimer;
  Timer? _doubleTapSeekDebounceTimer;

  // Vertical Drag Brightness & Volume HUD
  static const MethodChannel _nativeChannel = MethodChannel(
    'video.play.in.link_saver/media_scanner',
  );
  double _brightness = 0.5;
  double _volume = 0.5;
  bool _isDraggingLeft = true;
  bool _showBrightnessHUD = false;
  bool _showVolumeHUD = false;
  Timer? _verticalHUDTimer;

  // YouTube Style Double Tap Seeking State
  bool _showDoubleTapLeft = false;
  bool _showDoubleTapRight = false;
  Timer? _doubleTapTimer;
  int _doubleTapAccumulatedSeconds = 0;
  Duration? _doubleTapBasePosition;

  // 🚀 Playback Speed & 2X Long Press Boost
  double _currentPlaybackSpeed = 1.0;
  bool _isLongPressBoosting = false;
  bool _isDisliked = false;

  // Countdown cancellation no-op
  void _cancelCountdown() {}

  // Ã¢ÂÂ±Ã¯Â¸Â Watch History & Resume Prompt System
  DateTime? _lastSavedPosTime;
  int _savedResumePositionMs = 0;
  bool _showResumePrompt = false;
  bool _resumePromptActive = false;
  bool _resumePromptDismissedForSession = false;
  bool _resumePromptExplicitlyResolved = false;
  Timer? _resumePromptTimer;
  Duration? _pendingResumeSeekTarget;

  void _dismissResumePrompt({bool explicit = true}) {
    _ambientSampleTimer?.cancel();
    _resumePromptTimer?.cancel();
    _resumePromptTimer = null;
    _resumePromptDismissedForSession = true;
    if (explicit) {
      _resumePromptExplicitlyResolved = true;
    }
    if (!_isDisposed && mounted && _showResumePrompt) {
      setState(() {
        _showResumePrompt = false;
      });
    }
  }

  void _checkSavedWatchPosition() async {
    if (_resumePromptDismissedForSession) return;

    final savedMs = await WatchHistoryService.getSavedPositionMs(
      _currentLink.id,
      originalUrl: _currentLink.originalUrl,
    );
    if (!mounted || _isDisposed || _resumePromptDismissedForSession) return;

    _savedResumePositionMs = savedMs;
    _maybeShowResumePrompt();
  }

  void _maybeShowResumePrompt() {
    if (!mounted || _isDisposed || _resumePromptDismissedForSession) return;
    if (_showResumePrompt || _resumePromptActive) return;
    if (_savedResumePositionMs <= 3000) return; // Must have watched > 3 seconds

    // Video must be ready/initialized before displaying the floating prompt
    final bool isReady =
        (_isYouTube && _youtubeController != null) ||
        (_videoPlayerController != null &&
            _videoPlayerController!.value.isInitialized);
    if (!isReady || _isInitializing) return;

    int totalDur = 0;
    if (_videoPlayerController != null &&
        _videoPlayerController!.value.duration > Duration.zero) {
      totalDur = _videoPlayerController!.value.duration.inMilliseconds;
    }
    final effDur = _effectiveTotalDuration;
    if (totalDur == 0 && effDur != null && effDur > Duration.zero) {
      totalDur = effDur.inMilliseconds;
    }
    if (totalDur == 0) {
      final cached = WatchHistoryService.getCachedEntry(
        _currentLink.id,
        originalUrl: _currentLink.originalUrl,
      );
      totalDur = cached?.totalDurationMs ?? 0;
    }

    // Do not show prompt if user already watched within 5 seconds of the end
    if (totalDur > 0 && _savedResumePositionMs >= (totalDur - 5000)) {
      return;
    }

    setState(() {
      _savedResumePositionMs = _savedResumePositionMs;
      _resumePromptActive = true;
      _showResumePrompt = true;
    });

    _ambientSampleTimer?.cancel();
    _resumePromptTimer?.cancel();
    // Allow ample 10 seconds for user to see and tap Resume or Start 1st
    _resumePromptTimer = Timer(const Duration(seconds: 10), () {
      if (mounted && _showResumePrompt) {
        _dismissResumePrompt(explicit: false);
      }
    });
  }

  void _onResumePromptSelected(bool resume) {
    final savedMs = _savedResumePositionMs;
    _dismissResumePrompt(explicit: true);

    if (resume && savedMs > 0) {
      final target = Duration(milliseconds: savedMs);
      if (_isYouTube && _youtubeController != null) {
        _pendingResumeSeekTarget = null;
        _youtubeController?.seekTo(target);
        _youtubeController?.play();
      } else if (_videoPlayerController != null &&
          _videoPlayerController!.value.isInitialized) {
        _pendingResumeSeekTarget = null;
        _safeSeekTo(target);
        _videoPlayerController?.play();
      } else {
        _pendingResumeSeekTarget = target;
      }
      _lastSavedPosTime = DateTime.now();
      _showInPlayerToast("▶ Resumed from ${_formatDurationText(target)}");
    } else {
      _pendingResumeSeekTarget = null;
      if (_isYouTube && _youtubeController != null) {
        _youtubeController?.seekTo(Duration.zero);
        _youtubeController?.play();
      } else if (_videoPlayerController != null) {
        _safeSeekTo(Duration.zero);
        _videoPlayerController?.play();
      }
      _lastSavedPosTime = DateTime.now();
      final durMs = _isYouTube
          ? (_youtubeController?.metadata.duration.inMilliseconds ?? 0)
          : (_videoPlayerController?.value.duration.inMilliseconds ?? 0);
      WatchHistoryService.savePosition(
        _currentLink.id,
        0,
        totalDurationMs: durMs,
        link: _currentLink,
        isTemp: widget.isTempPlayback,
      );
      if (widget.isTempPlayback) {
        RecentStreamService.updatePlaybackPosition(
          _currentLink.originalUrl,
          0,
          durMs,
        );
      }
      _showInPlayerToast("⏮ Playing from start");
    }
  }

  String _formatDurationText(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    final seconds = d.inSeconds.remainder(60);
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  void _saveCurrentWatchPosition() {
    try {
      // If user had a saved position and exits early without choosing to resume/restart,
      // preserve their saved position rather than overwriting it with near-zero!
      if (_savedResumePositionMs > 3000 && !_resumePromptExplicitlyResolved) {
        return;
      }
      if (_isYouTube &&
          _youtubeController != null &&
          _youtubeController!.value.isReady) {
        final posMs = _youtubeController!.value.position.inMilliseconds;
        final durMs = _youtubeController!.metadata.duration.inMilliseconds;
        if (durMs > 0) {
          final targetPos = (posMs >= durMs - 3000) ? 0 : posMs;
          WatchHistoryService.savePosition(
            _currentLink.id,
            targetPos,
            totalDurationMs: durMs,
            link: _currentLink,
            isTemp: widget.isTempPlayback,
          );
          if (widget.isTempPlayback) {
            RecentStreamService.updatePlaybackPosition(
              _currentLink.originalUrl,
              targetPos,
              durMs,
            );
          }
        }
      } else if (_videoPlayerController != null &&
          _videoPlayerController!.value.isInitialized) {
        final val = _videoPlayerController!.value;
        final posMs = val.position.inMilliseconds;
        final durMs = val.duration.inMilliseconds;
        if (durMs > 0) {
          final targetPos = (posMs >= durMs - 3000) ? 0 : posMs;
          WatchHistoryService.savePosition(
            _currentLink.id,
            targetPos,
            totalDurationMs: durMs,
            link: _currentLink,
            isTemp: widget.isTempPlayback,
          );
          if (widget.isTempPlayback) {
            RecentStreamService.updatePlaybackPosition(
              _currentLink.originalUrl,
              targetPos,
              durMs,
            );
          }
        }
      }
      WatchHistoryService.flushPending();
      RecentStreamService.flushPending();
    } catch (_) {}
  }

  void _onLongPressStart(LongPressStartDetails details) {
    _dismissResumePrompt();
    if (_videoPlayerController == null ||
        !_videoPlayerController!.value.isInitialized)
      return;
    HapticFeedback.mediumImpact();
    setState(() {
      _isLongPressBoosting = true;
    });
    _videoPlayerController!.setPlaybackSpeed(2.0);
  }

  void _onLongPressEnd(LongPressEndDetails details) {
    if (!_isLongPressBoosting) return;
    setState(() {
      _isLongPressBoosting = false;
    });
    _videoPlayerController?.setPlaybackSpeed(_currentPlaybackSpeed);
  }

  Duration? get _effectiveTotalDuration {
    if (_isYouTube && _youtubeController != null) {
      final ytDur = _youtubeController!.value.metaData.duration;
      if (ytDur > Duration.zero) return ytDur;
    }
    if (_videoPlayerController != null) {
      if (_videoPlayerController!.value.isInitialized) {
        final ctrlDur = _videoPlayerController!.value.duration;
        if (ctrlDur > Duration.zero) return ctrlDur;
      }
      final liveDur = AppMediaKitVideoPlayer.getLiveDuration(
        _videoPlayerController,
      );
      if (liveDur != null && liveDur > Duration.zero) return liveDur;
    }
    if (_currentLink.parsedDuration != null &&
        _currentLink.parsedDuration! > Duration.zero) {
      return _currentLink.parsedDuration;
    }
    if (_frameXtvItem?.formattedRuntime != null &&
        _frameXtvItem!.formattedRuntime.isNotEmpty) {
      final parsed = LinkModel.parseDuration(_frameXtvItem!.formattedRuntime);
      if (parsed != null && parsed > Duration.zero) return parsed;
    }
    return null;
  }

  List<Widget> _buildMetadataRowItems() {
    final uploadDate = _getDisplayUploadDate();
    final views = _getDisplayViewsString(includeSuffix: true);
    final duration = _getDisplayDurationString();
    final items = <String>[
      if (uploadDate != "-----") uploadDate,
      if (views != "-----") views,
      if (duration != "--:--") duration,
      if (_currentLink.likes > 0)
        "${NumberFormat.compact().format(_currentLink.likes)} likes",
    ];
    final widgets = <Widget>[];
    for (int i = 0; i < items.length; i++) {
      if (i > 0) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Container(
              width: 3.5,
              height: 3.5,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.textMuted.withValues(alpha: 0.7),
              ),
            ),
          ),
        );
      }
      widgets.add(
        Text(
          items[i],
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
    }
    return widgets;
  }

  String _getDisplayDurationString() {
    final dur = _effectiveTotalDuration;
    if (dur != null && dur > Duration.zero) {
      final hours = dur.inHours;
      final minutes = dur.inMinutes.remainder(60);
      final seconds = dur.inSeconds.remainder(60);
      if (hours > 0) {
        return "${hours}h ${minutes}m";
      }
      return "${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}";
    }
    if (_currentLink.duration != null &&
        _currentLink.duration!.trim().isNotEmpty) {
      final d = _currentLink.displayDuration;
      if (d.isNotEmpty && d != "--:--" && d != "00:00" && d != "0:00") return d;
    }
    return "--:--";
  }

  String _getDisplayViewsString({bool includeSuffix = false}) {
    if (_currentLink.views > 0) {
      final formatted = NumberFormat.compact().format(_currentLink.views);
      return includeSuffix ? "$formatted views" : formatted;
    }
    return "-----";
  }

  String _getDisplayUploadDate() {
    final uploadDate = _currentLink.videoUploadDate?.trim();
    if (uploadDate != null &&
        uploadDate.isNotEmpty &&
        uploadDate != '-----' &&
        uploadDate.toLowerCase() != 'null') {
      return uploadDate;
    }
    return "-----";
  }

  bool _isPortraitVideo(VideoPlayerController? controller, [LinkModel? link]) {
    final current = link ?? _currentLink;
    if (controller != null && controller.value.isInitialized) {
      final size = controller.value.size;
      if (size.width > 0 && size.height > 0) {
        return size.height >= size.width;
      }
      final aspect = controller.value.aspectRatio;
      if (aspect > 0) {
        return aspect <= 1.01;
      }
    }
    // Controller not initialized yet, fallback to link hints
    final cat = current.category.trim().toLowerCase();
    if (cat == 'movies' ||
        cat == 'movie' ||
        cat == 'series' ||
        cat == 'tv' ||
        cat == 'hollywood' ||
        cat == 'bollywood') {
      return false;
    }
    final idLower = current.id.toLowerCase();
    if (idLower.startsWith('framextv_') ||
        idLower.startsWith('vega_') ||
        idLower.startsWith('hd_') ||
        idLower.startsWith('tmdb_')) {
      return false;
    }
    final urlLower = current.originalUrl.toLowerCase();
    if (urlLower.contains('framextv') ||
        urlLower.contains('vegamovies') ||
        urlLower.contains('themoviedb')) {
      return false;
    }
    return current.isPortrait;
  }

  double _getVideoAspectRatio(
    VideoPlayerController? controller, [
    LinkModel? link,
  ]) {
    final current = link ?? _currentLink;
    if (controller != null && controller.value.isInitialized) {
      final size = controller.value.size;
      if (size.width > 0 && size.height > 0) {
        return size.width / size.height;
      }
      final aspect = controller.value.aspectRatio;
      if (aspect > 0) {
        return aspect;
      }
    }
    try {
      final mpv = AppMediaKitVideoPlayer.getPlayer(controller);
      if (mpv != null) {
        final w =
            mpv.state.width ??
            mpv.state.videoParams.dw ??
            mpv.state.videoParams.w;
        final h =
            mpv.state.height ??
            mpv.state.videoParams.dh ??
            mpv.state.videoParams.h;
        if (w != null && h != null && w > 0 && h > 0) {
          return w.toDouble() / h.toDouble();
        }
      }
    } catch (_) {}

    if (_isPortraitVideo(controller, current)) {
      return 9 / 16;
    }
    return 16 / 9;
  }

  Widget _buildFullScreenRoute(
    BuildContext context,
    VideoPlayerController controller, {
    Animation<double>? animation,
  }) {
    final ratio = _getVideoAspectRatio(controller, _currentLink);
    final isPortrait = ratio <= 1.01;

    final nextIndex = _playlistIndex + 1;
    final hasNext = nextIndex < _playlist.length;
    final hasPrevious = _playlistIndex > 0;

    final content = PopScope(
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          _currentPlaybackSpeed =
              PlaybackSettingsService.preferredPlaybackSpeed;
          final currentOrientation = MediaQuery.maybeOf(context)?.orientation;
          if (currentOrientation == Orientation.landscape) {
            _userExitedFullscreenManually = true;
          }
          if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
            FullscreenSystemUiHelper.exitFullscreen();
          }
        }
      },
      child: Material(
        color: Colors.black,
        child: FullScreenVideoPlayer(
          controller: controller,
          ambientModeEnabled: _ambientModeEnabled,
          aspectRatio: ratio,
          isPortrait: isPortrait,
          title: _formatDisplayTitle(_currentLink.title),
          fallbackDuration: _effectiveTotalDuration,
          qualities: _parsedQualities,
          selectedQuality: _selectedQuality,
          onQualityChanged: (label, url) {
            _changeQuality(label, url);
          },
          subtitles: _parsedSubtitles,
          selectedSubtitle: _selectedSubtitle,
          onSubtitleChanged: (lang, url) {
            _loadSubtitleTrack(lang, url);
          },
          activeSubtitleText: _activeSubtitleText,
          audioTracks: _parsedAudioTracks.map((t) => t.displayName).toList(),
          selectedAudioTrack: _selectedAudioTrack,
          onAudioTrackChanged: (trackName) {
            final track = _parsedAudioTracks.firstWhere(
              (t) => t.displayName == trackName || t.rawName == trackName,
              orElse: () => _parsedAudioTracks.first,
            );
            _changeAudioTrack(track);
          },
          hasNext: hasNext,
          hasPrevious: hasPrevious,
          onNext: hasNext
              ? () {
                  Navigator.of(context).pop();
                  _playNext();
                }
              : null,
          onPrevious: hasPrevious
              ? () {
                  Navigator.of(context).pop();
                  _playAtIndex(_playlistIndex - 1);
                }
              : null,
        ),
      ),
    );

    if (animation != null) {
      return FadeTransition(
        opacity: CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        ),
        child: content,
      );
    }
    return content;
  }

  void _resetSeekAndRecoveryState({bool resetUserSeekTimestamp = true}) {
    _bufferingEventCount = 0;
    _lastBufferingEventTime = null;
    _hasAutoSwitchedLowQuality = false;
    _isRecoveringHdStream = false;
    _wasBuffering = false;
    _isSeeking = false;
    _seekSoftRecoveryAttempted = false;
    _isReopeningStalledStream = false;
    _seekTargetPosition = null;
    _seekAnchorPosition = null;
    if (resetUserSeekTimestamp) {
      _lastUserSeekAt = null;
    }
    _bufferingStallTimer?.cancel();
    _bufferingStallTimer = null;
    _seekStallWatchdog?.cancel();
    _seekStallWatchdog = null;
    _doubleTapSeekDebounceTimer?.cancel();
    _doubleTapSeekDebounceTimer = null;
  }

  void _cancelSeekStallWatchdog() {
    _seekStallWatchdog?.cancel();
    _seekStallWatchdog = null;
    _seekTargetPosition = null;
    _seekAnchorPosition = null;
    _seekSoftRecoveryAttempted = false;
    _isSeeking = false;
  }

  void _startSeekStallWatchdog(
    VideoPlayerController controller,
    Duration target,
  ) {
    _seekStallWatchdog?.cancel();
    _seekStallWatchdog = Timer(const Duration(seconds: 5), () async {
      if (!mounted ||
          _isDisposed ||
          _userPaused ||
          _videoPlayerController != controller ||
          _isReopeningStalledStream) {
        return;
      }
      final player = AppMediaKitVideoPlayer.getPlayer(controller);
      if (player == null) return;

      final currentPos = player.state.position;
      final anchor = _seekAnchorPosition;
      final bool hasAdvanced =
          !player.state.buffering &&
          player.state.playing &&
          anchor != null &&
          currentPos > anchor + const Duration(milliseconds: 350);

      if (hasAdvanced) {
        _cancelSeekStallWatchdog();
        return;
      }

      if (!_seekSoftRecoveryAttempted) {
        // Stage 1: clean soft recovery (re-seek & resume play)
        _seekSoftRecoveryAttempted = true;
        _seekAnchorPosition = currentPos;
        _lastUserSeekAt = DateTime.now();
        try {
          await AppMediaKitVideoPlayer.seek(controller, target);
          if (mounted &&
              !_isDisposed &&
              !_userPaused &&
              _videoPlayerController == controller &&
              !player.state.playing) {
            await player.play();
          }
        } catch (_) {}

        if (mounted &&
            !_isDisposed &&
            !_userPaused &&
            _videoPlayerController == controller) {
          _startSeekStallWatchdog(controller, target);
        }
      } else {
        // Stage 2: still stalled after another 5s -> cleanly reopen stream at target
        await _recoverStalledSeekByReopening(target);
      }
    });
  }

  Future<void> _recoverStalledSeekByReopening(Duration target) async {
    if (_isReopeningStalledStream || _isDisposed || !mounted || _userPaused) {
      return;
    }
    final reopenUrl =
        _activePlayingDirectUrl ??
        _currentLink.extractedMp4Url ??
        _currentLink.originalUrl;
    if (reopenUrl.isEmpty) return;

    _isReopeningStalledStream = true;
    _cancelSeekStallWatchdog();
    _bufferingStallTimer?.cancel();

    final savedAudioTrackName = _selectedAudioTrack;
    final currentMpvPlayer = AppMediaKitVideoPlayer.getPlayer(
      _videoPlayerController,
    );
    final savedMpvAudioTrack = currentMpvPlayer?.state.track.audio;
    final savedSubtitleLabel = _selectedSubtitle;
    final savedSubtitleUrl = _parsedSubtitles[_selectedSubtitle];
    final savedSubtitleCues = List<_SubtitleCue>.from(_loadedSubtitleCues);
    final savedMpvSubtitleTrack = currentMpvPlayer?.state.track.subtitle;

    try {
      _showInPlayerToast(
        "⚡ Reconnecting stream at ${_formatDuration(target)}...",
        duration: const Duration(seconds: 2),
      );
      _skipAutoAudioOnNextOpen = savedAudioTrackName != "Auto / Default";
      _prepareForControllerSwitch();
      final ok = await _tryPlay(reopenUrl, startAtPosition: target);
      if (!ok || !mounted || _isDisposed) return;

      if (savedSubtitleLabel != 'Off') {
        _selectedSubtitle = savedSubtitleLabel;
        if (savedSubtitleCues.isNotEmpty) {
          _loadedSubtitleCues = savedSubtitleCues;
          _lastActiveCue = null;
        } else if (savedSubtitleUrl != null && savedSubtitleUrl.isNotEmpty) {
          unawaited(_loadSubtitleTrack(savedSubtitleLabel, savedSubtitleUrl));
        }
      }

      final newMpvPlayer = AppMediaKitVideoPlayer.getPlayer(
        _videoPlayerController,
      );
      if (newMpvPlayer != null) {
        if (savedMpvSubtitleTrack != null &&
            savedMpvSubtitleTrack.id != 'auto' &&
            savedMpvSubtitleTrack.id != 'no') {
          unawaited(newMpvPlayer.setSubtitleTrack(savedMpvSubtitleTrack));
        }
        if (savedAudioTrackName != "Auto / Default") {
          _selectedAudioTrack = savedAudioTrackName;
          if (savedMpvAudioTrack != null &&
              savedMpvAudioTrack.id != 'auto' &&
              savedMpvAudioTrack.id != 'no') {
            unawaited(newMpvPlayer.setAudioTrack(savedMpvAudioTrack));
          } else {
            final matchedAudio = _parsedAudioTracks
                .where((t) => t.displayName == savedAudioTrackName)
                .firstOrNull;
            if (matchedAudio != null) {
              _selectedAudioTrack = "Auto / Default";
              unawaited(_changeAudioTrack(matchedAudio));
            }
          }
        }
      }

      _resetSeekAndRecoveryState(resetUserSeekTimestamp: false);
    } catch (e) {
      debugPrint("Seek stall reopen recovery error: $e");
    } finally {
      _skipAutoAudioOnNextOpen = false;
      _isReopeningStalledStream = false;
    }
  }

  void _safeSeekTo(Duration target, [Duration? knownDuration]) {
    if (_showResumePrompt) {
      _dismissResumePrompt();
    }
    final controller = _videoPlayerController;
    if (controller == null) return;
    _lastUserSeekAt = DateTime.now();

    final dur =
        knownDuration ?? _effectiveTotalDuration ?? controller.value.duration;
    var clamped = target < Duration.zero
        ? Duration.zero
        : (dur > Duration.zero && target > dur ? dur : target);
    if (dur > const Duration(seconds: 1) &&
        clamped >= dur - const Duration(milliseconds: 300)) {
      clamped = dur - const Duration(milliseconds: 300);
    }

    if (dur > Duration.zero && controller.value.duration <= Duration.zero) {
      try {
        controller.value = controller.value.copyWith(duration: dur);
      } catch (_) {}
    }
    // Never optimistically set position >= duration or near EOF during seek
    if (dur <= Duration.zero ||
        clamped < dur - const Duration(milliseconds: 700)) {
      try {
        controller.value = controller.value.copyWith(position: clamped);
      } catch (_) {}
    }

    _isSeeking = true;
    _seekTargetPosition = clamped;
    _seekAnchorPosition = null;
    _seekSoftRecoveryAttempted = false;
    _startSeekStallWatchdog(controller, clamped);

    AppMediaKitVideoPlayer.seek(controller, clamped).whenComplete(() {
      if (!mounted || _isDisposed || _videoPlayerController != controller) {
        return;
      }
      final livePos = AppMediaKitVideoPlayer.getLivePosition(controller);
      if (livePos != null && _seekTargetPosition == clamped) {
        _seekAnchorPosition ??= livePos;
      }
      _isSeeking = false;
    });
  }

  void _onDoubleTapDown(TapDownDetails details, double screenWidth) {
    _dismissResumePrompt();
    final dx = details.globalPosition.dx;
    final isLeft = dx < (screenWidth * 0.42);
    final isRight = dx > (screenWidth * 0.58);
    if (!isLeft && !isRight) return;

    if (_isYouTube && _youtubeController != null) {
      final pos = _youtubeController!.value.position;
      final dur =
          _effectiveTotalDuration ?? _youtubeController!.metadata.duration;
      final isSessionActive =
          _doubleTapTimer?.isActive == true && _doubleTapBasePosition != null;
      if (!isSessionActive) {
        _doubleTapBasePosition = pos;
        _doubleTapAccumulatedSeconds = 0;
      }
      _doubleTapTimer?.cancel();
      if (isLeft) {
        if (_doubleTapAccumulatedSeconds > 0) {
          _doubleTapBasePosition = pos;
          _doubleTapAccumulatedSeconds = -10;
        } else {
          _doubleTapAccumulatedSeconds -= 10;
        }
        final target =
            _doubleTapBasePosition! +
            Duration(seconds: _doubleTapAccumulatedSeconds);
        final clamped = target < Duration.zero ? Duration.zero : target;
        _youtubeController!.seekTo(clamped);
        setState(() {
          _showDoubleTapLeft = true;
          _showDoubleTapRight = false;
        });
      } else {
        if (_doubleTapAccumulatedSeconds < 0) {
          _doubleTapBasePosition = pos;
          _doubleTapAccumulatedSeconds = 10;
        } else {
          _doubleTapAccumulatedSeconds += 10;
        }
        final target =
            _doubleTapBasePosition! +
            Duration(seconds: _doubleTapAccumulatedSeconds);
        final clamped = dur > Duration.zero && target > dur ? dur : target;
        _youtubeController!.seekTo(clamped);
        setState(() {
          _showDoubleTapRight = true;
          _showDoubleTapLeft = false;
        });
      }
      _doubleTapTimer = Timer(const Duration(milliseconds: 650), () {
        if (mounted) {
          setState(() {
            _showDoubleTapLeft = false;
            _showDoubleTapRight = false;
            _doubleTapAccumulatedSeconds = 0;
            _doubleTapBasePosition = null;
          });
        }
      });
      return;
    }

    final controller = _videoPlayerController;
    if (controller == null || !controller.value.isInitialized) return;

    _lastUserSeekAt = DateTime.now();
    final duration = _effectiveTotalDuration ?? controller.value.duration;
    final isSessionActive =
        _doubleTapTimer?.isActive == true && _doubleTapBasePosition != null;

    if (!isSessionActive) {
      final livePos = AppMediaKitVideoPlayer.getLivePosition(controller);
      _doubleTapBasePosition = (livePos != null && livePos > Duration.zero)
          ? livePos
          : controller.value.position;
      _doubleTapAccumulatedSeconds = 0;
    }

    _doubleTapTimer?.cancel();

    if (isLeft) {
      if (_doubleTapAccumulatedSeconds > 0) {
        final livePos = AppMediaKitVideoPlayer.getLivePosition(controller);
        _doubleTapBasePosition = (livePos != null && livePos > Duration.zero)
            ? livePos
            : controller.value.position;
        _doubleTapAccumulatedSeconds = -10;
      } else {
        _doubleTapAccumulatedSeconds -= 10;
      }
      final target =
          _doubleTapBasePosition! +
          Duration(seconds: _doubleTapAccumulatedSeconds);
      final clamped = target < Duration.zero ? Duration.zero : target;
      if (duration <= Duration.zero ||
          clamped < duration - const Duration(milliseconds: 700)) {
        try {
          controller.value = controller.value.copyWith(position: clamped);
        } catch (_) {}
      }
      _doubleTapSeekDebounceTimer?.cancel();
      _doubleTapSeekDebounceTimer = Timer(
        const Duration(milliseconds: 220),
        () {
          if (mounted && _videoPlayerController == controller) {
            _safeSeekTo(clamped, duration);
          }
        },
      );

      setState(() {
        _showDoubleTapLeft = true;
        _showDoubleTapRight = false;
      });
    } else {
      if (_doubleTapAccumulatedSeconds < 0) {
        final livePos = AppMediaKitVideoPlayer.getLivePosition(controller);
        _doubleTapBasePosition = (livePos != null && livePos > Duration.zero)
            ? livePos
            : controller.value.position;
        _doubleTapAccumulatedSeconds = 10;
      } else {
        _doubleTapAccumulatedSeconds += 10;
      }
      final target =
          _doubleTapBasePosition! +
          Duration(seconds: _doubleTapAccumulatedSeconds);
      final clamped = duration > Duration.zero
          ? (target >= duration
                ? (duration > const Duration(seconds: 1)
                      ? duration - const Duration(milliseconds: 300)
                      : duration)
                : target)
          : target;
      if (duration <= Duration.zero ||
          clamped < duration - const Duration(milliseconds: 700)) {
        try {
          controller.value = controller.value.copyWith(position: clamped);
        } catch (_) {}
      }
      _doubleTapSeekDebounceTimer?.cancel();
      _doubleTapSeekDebounceTimer = Timer(
        const Duration(milliseconds: 220),
        () {
          if (mounted && _videoPlayerController == controller) {
            _safeSeekTo(clamped, duration);
          }
        },
      );

      setState(() {
        _showDoubleTapRight = true;
        _showDoubleTapLeft = false;
      });
    }

    _doubleTapTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) {
        setState(() {
          _showDoubleTapLeft = false;
          _showDoubleTapRight = false;
          _doubleTapAccumulatedSeconds = 0;
          _doubleTapBasePosition = null;
        });
      }
    });
  }

  double _lastSentBrightness = -1.0;
  double _lastSentVolume = -1.0;

  Future<void> _initSystemBrightnessAndVolume() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      final b = await _nativeChannel.invokeMethod<double>('getBrightness');
      if (b != null && b >= 0 && mounted) {
        _brightness = b.clamp(0.01, 1.0);
      }
    } catch (_) {}
    try {
      final v = await _nativeChannel.invokeMethod<double>('getVolume');
      if (v != null && v >= 0 && mounted) {
        _volume = v.clamp(0.0, 1.0);
      }
    } catch (_) {}
  }

  void _onVerticalDragStart(DragStartDetails details, double screenWidth) {
    _dismissResumePrompt();
    _verticalHUDTimer?.cancel();
    _isDraggingLeft = details.globalPosition.dx < (screenWidth / 2);
    _initSystemBrightnessAndVolume();
  }

  void _onVerticalDragUpdate(DragUpdateDetails details, double dragAreaHeight) {
    final primaryDelta = details.primaryDelta ?? 0.0;
    if (primaryDelta == 0.0) return;
    final effectiveHeight = dragAreaHeight > 80 ? dragAreaHeight : 220.0;
    final delta = -primaryDelta / (effectiveHeight * 0.85);
    _verticalHUDTimer?.cancel();
    setState(() {
      if (_isDraggingLeft) {
        _brightness = (_brightness + delta).clamp(0.01, 1.0);
        _showBrightnessHUD = true;
        _showVolumeHUD = false;
        if ((_brightness - _lastSentBrightness).abs() >= 0.01 ||
            _brightness <= 0.02 ||
            _brightness >= 0.99) {
          _lastSentBrightness = _brightness;
          _nativeChannel.invokeMethod('setBrightness', {
            'brightness': _brightness,
          });
        }
      } else {
        _volume = (_volume + delta).clamp(0.0, 1.0);
        _showVolumeHUD = true;
        _showBrightnessHUD = false;
        if ((_volume - _lastSentVolume).abs() >= 0.01 ||
            _volume <= 0.01 ||
            _volume >= 0.99) {
          _lastSentVolume = _volume;
          if (!kIsWeb && Platform.isAndroid) {
            _nativeChannel.invokeMethod('setVolume', {'volume': _volume});
          } else {
            _videoPlayerController?.setVolume(_volume);
          }
        }
      }
    });
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    _verticalHUDTimer?.cancel();
    _verticalHUDTimer = Timer(const Duration(milliseconds: 1000), () {
      if (mounted) {
        setState(() {
          _showBrightnessHUD = false;
          _showVolumeHUD = false;
        });
      }
    });
  }

  String _formatDuration(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes % 60;
    final seconds = d.inSeconds % 60;
    if (hours > 0) {
      return "$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}";
    }
    return "${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}";
  }

  /// Automatically monitors and syncs the exact, true video duration from active player to LinkProvider & Firestore
  void _checkAndSyncRealDuration(Duration d) {
    if (d <= Duration.zero || _isDisposed || !mounted) return;
    if (_lastSyncedDurationForLinkId == _currentLink.id &&
        _lastSyncedRawDuration == d) {
      return;
    }
    final formatted = _formatDuration(d);
    if (formatted.isEmpty || formatted == "00:00" || formatted == "0:00")
      return;

    // Check if already synchronized for this link in this session
    if (_lastSyncedDurationForLinkId == _currentLink.id &&
        _currentLink.duration == formatted) {
      _lastSyncedRawDuration = d;
      return;
    }

    if (_currentLink.duration != null &&
        _currentLink.duration!.trim() == formatted) {
      _lastSyncedDurationForLinkId = _currentLink.id;
      _lastSyncedRawDuration = d;
      return;
    }

    _lastSyncedDurationForLinkId = _currentLink.id;
    _lastSyncedRawDuration = d;

    if (mounted) {
      setState(() {
        _currentLink = _currentLink.copyWith(duration: formatted);
      });
    }

    try {
      if (mounted && _currentLink.id.isNotEmpty) {
        context.read<LinkProvider>().updateVideoDuration(
          _currentLink.id,
          formatted,
        );
      }
    } catch (e) {
      debugPrint("Failed to sync video duration: $e");
    }
  }

  void _onHorizontalDragStart(DragStartDetails details) {
    _dismissResumePrompt();
    _dragAccumulator = 0.0;
    _swipeHUDTimer?.cancel();
    final controller = _videoPlayerController;
    if (controller != null && controller.value.isInitialized) {
      final livePos = AppMediaKitVideoPlayer.getLivePosition(controller);
      _dragStartPosition = (livePos != null && livePos > Duration.zero)
          ? livePos
          : controller.value.position;
      _dragTargetPosition = _dragStartPosition;
      _dragTotalDuration = _effectiveTotalDuration ?? controller.value.duration;
    } else {
      _dragStartPosition = Duration.zero;
      _dragTargetPosition = Duration.zero;
      _dragTotalDuration = Duration.zero;
    }
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    _dragAccumulator += details.primaryDelta ?? 0;

    final controller = _videoPlayerController;
    if (controller == null || !controller.value.isInitialized) return;

    final duration = _dragTotalDuration > Duration.zero
        ? _dragTotalDuration
        : (_effectiveTotalDuration ?? controller.value.duration);
    if (duration <= Duration.zero) return;

    // Calculate skip seconds (10s per 65px drag) from fixed drag start position
    final secondsDelta = (_dragAccumulator / 65.0 * 10).round();
    final newPos = _dragStartPosition + Duration(seconds: secondsDelta);
    final clampedPos = newPos < Duration.zero
        ? Duration.zero
        : (newPos >= duration
              ? (duration > const Duration(seconds: 1)
                    ? duration - const Duration(milliseconds: 300)
                    : duration)
              : newPos);

    _dragTargetPosition = clampedPos;
    _dragTotalDuration = duration;

    _swipeHUDTimer?.cancel();
    setState(() {
      _showSwipeHUD = true;
      _swipeHUDIcon = secondsDelta >= 0
          ? Icons.fast_forward_rounded
          : Icons.fast_rewind_rounded;
      _swipeHUDText = secondsDelta == 0
          ? "0s"
          : "${secondsDelta > 0 ? '+' : ''}${secondsDelta}s";
      _swipeHUDSubtext =
          "${_formatDuration(clampedPos)} / ${_formatDuration(duration)}";
    });
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    if (_dragAccumulator.abs() < 20) {
      _dragAccumulator = 0.0;
      _swipeHUDTimer?.cancel();
      _swipeHUDTimer = Timer(const Duration(milliseconds: 500), () {
        if (mounted) {
          setState(() {
            _showSwipeHUD = false;
          });
        }
      });
      return;
    }

    final controller = _videoPlayerController;
    if (controller == null || !controller.value.isInitialized) return;

    final duration = _dragTotalDuration > Duration.zero
        ? _dragTotalDuration
        : (_effectiveTotalDuration ?? controller.value.duration);
    if (duration <= Duration.zero) return;

    final secondsDelta = (_dragAccumulator / 65.0 * 10).round();
    if (secondsDelta != 0) {
      _safeSeekTo(_dragTargetPosition, duration);
    }

    _swipeHUDTimer?.cancel();
    _swipeHUDTimer = Timer(const Duration(milliseconds: 850), () {
      if (mounted) {
        setState(() {
          _showSwipeHUD = false;
        });
      }
    });

    _dragAccumulator = 0.0;
  }

  void _cancelDownload() {
    if (_cancelToken != null) {
      _cancelToken!.cancel();
    }
    DownloadNotificationService.showCancelledNotification();
    if (mounted) {
      setState(() {
        _isDownloading = false;
        _downloadProgress = 0.0;
        _downloadStatusText = "Download cancelled";
      });
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("❌ Video download cancelled"),
          backgroundColor: AppColors.danger,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  bool _isInSystemPipMode = false;
  void Function()? _pipModeUnsubscribe;
  void Function()? _pipActionUnsubscribe;

  void _setupPipListener() {
    _pipModeUnsubscribe?.call();
    _pipActionUnsubscribe?.call();

    _pipModeUnsubscribe = PipService.listenPipMode((isPip) {
      if (mounted) {
        setState(() {
          _isInSystemPipMode = isPip;
        });
      }
    });

    _pipActionUnsubscribe = PipService.listenPipAction((action) {
      if (action == 'play_pause') {
        _toggleActivePlayPause();
      }
    });
  }

  void _toggleActivePlayPause() {
    if (_isYouTube && _youtubeController != null) {
      if (_youtubeController!.value.isPlaying) {
        _youtubeController!.pause();
      } else {
        _youtubeController!.play();
      }
    } else if (_videoPlayerController != null) {
      if (_videoPlayerController!.value.isPlaying) {
        _videoPlayerController!.pause();
        _chewieController?.pause();
      } else {
        _videoPlayerController!.play();
      }
    }
  }

  @override
  void initState() {
    super.initState();
    try {
      WakelockPlus.enable();
    } catch (_) {}
    try {
      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.portraitUp,
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
      }
    } catch (_) {}
    WidgetsBinding.instance.addObserver(this);
    PlaybackSettingsService.ambientModeNotifier.addListener(
      _onAmbientModeChanged,
    );
    PlaybackSettingsService.loadSettings().then((_) {
      if (mounted &&
          _ambientModeEnabled != PlaybackSettingsService.ambientMode) {
        setState(
          () => _ambientModeEnabled = PlaybackSettingsService.ambientMode,
        );
        if (_ambientModeEnabled) {
          _extractAmbientPalette();
          _startAmbientSampler();
        } else {
          _ambientSampleTimer?.cancel();
        }
      }
    });
    _initSystemBrightnessAndVolume();
    _setupPipListener();
    _currentLink = widget.link;
    if (_ambientModeEnabled) {
      _extractAmbientPalette();
      _startAmbientSampler();
    }
    _playbackSessionId = 'vps_${widget.link.id}_${identityHashCode(this)}';
    GlobalPlaybackManager.instance.requestPlaybackAuthority(
      sessionId: _playbackSessionId!,
      onStopRequested: () {
        if (mounted) _pausePlayerImmediately();
      },
    );

    // If opening full-screen player and NOT transferring controllers from mini-player, dismiss mini-player
    if (widget.existingVideoPlayerController == null &&
        widget.existingYoutubeController == null) {
      try {
        final miniPlayer = context.read<InAppMiniPlayerProvider>();
        if (miniPlayer.isVisible) {
          miniPlayer.dismissMiniPlayer();
        }
      } catch (_) {}
    }

    _currentHdMediaItem = widget.hdMediaItem;
    _currentHdEpisode = widget.currentHdEpisode;
    _playlist = widget.playlist ?? [widget.link];
    _playlistIndex = widget.playlistIndex;
    if (widget.initialQualities != null &&
        widget.initialQualities!.isNotEmpty) {
      _parsedQualities.addAll(widget.initialQualities!);
    }
    if (widget.initialSubtitles != null &&
        widget.initialSubtitles!.isNotEmpty) {
      _parsedSubtitles.addAll(widget.initialSubtitles!);
    }
    _frameXtvItem = widget.frameXtvItem;
    _frameXtvEpisodes = widget.frameXtvEpisodes != null
        ? List.from(widget.frameXtvEpisodes!)
        : [];
    _frameXtvSelectedSeason = widget.initialSeason ?? 1;
    if (widget.initialFrameXtvServer != null) {
      final matchedSrv = FrameXTVStreamExtractor.servers.firstWhere(
        (s) => s.id == widget.initialFrameXtvServer,
        orElse: () => FrameXTVStreamExtractor.defaultServer,
      );
      _frameXtvActiveServer = matchedSrv.name;
      _frameXtvActiveServerNotifier.value = matchedSrv.name;
    }
    _initHdMediaContext();
    _initFrameXTVContext();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _desktopKeyboardFocusNode.requestFocus();
    });

    if (widget.existingVideoPlayerController != null ||
        widget.existingYoutubeController != null) {
      _videoPlayerController = widget.existingVideoPlayerController;
      _chewieController = widget.existingChewieController;
      _youtubeController = widget.existingYoutubeController;
      _isYouTube = widget.existingIsYouTube ?? false;
      _isInitializing = false;

      if (_isYouTube && _youtubeController != null) {
        _youtubeController!.addListener(_onYouTubeUpdate);
      }

      if (_videoPlayerController != null) {
        _videoPlayerController!.addListener(_onVideoUpdate);
        if (_chewieController == null &&
            _videoPlayerController!.value.isInitialized) {
          _chewieController = _createChewieController(
            _videoPlayerController!,
            autoPlay: _videoPlayerController!.value.isPlaying,
          );
        }
      }
    } else {
      _initializePlayer();
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<LinkProvider>().recordVideoPlay(
          _currentLink.id,
          link: _currentLink,
        );
      }
    });
  }

  void _skipRelativeFromBackground(Duration delta) {
    if (_isYouTube && _youtubeController != null) {
      final pos = _youtubeController!.value.position;
      final dur =
          _effectiveTotalDuration ?? _youtubeController!.metadata.duration;
      var target = pos + delta;
      if (target < Duration.zero) target = Duration.zero;
      if (dur > Duration.zero && target > dur) target = dur;
      _youtubeController!.seekTo(target);
      return;
    }
    final controller = _videoPlayerController;
    if (controller == null || !controller.value.isInitialized) return;
    final dur = _effectiveTotalDuration ?? controller.value.duration;
    final livePos = AppMediaKitVideoPlayer.getLivePosition(controller);
    final currentPos = (livePos != null && livePos > Duration.zero)
        ? livePos
        : controller.value.position;
    var target = currentPos + delta;
    if (target < Duration.zero) target = Duration.zero;
    if (dur > Duration.zero && target > dur) {
      target = dur > const Duration(seconds: 1)
          ? dur - const Duration(milliseconds: 300)
          : dur;
    }
    _safeSeekTo(target, dur);
  }

  void _updateBackgroundMediaNotification() {
    if (!PlaybackSettingsService.backgroundPlay) return;
    final isPlaying = (_isYouTube && _youtubeController != null)
        ? _youtubeController!.value.isPlaying
        : (_videoPlayerController?.value.isPlaying ?? false);
    final pos = (_isYouTube && _youtubeController != null)
        ? _youtubeController!.value.position
        : (_videoPlayerController?.value.position ?? Duration.zero);
    final dur = (_isYouTube && _youtubeController != null)
        ? _youtubeController!.metadata.duration
        : (_videoPlayerController?.value.duration ?? Duration.zero);
    final subtitleText = _currentLink.userName.trim().isNotEmpty
        ? _currentLink.userName.trim()
        : (_currentLink.category.isNotEmpty && _currentLink.category != 'Other'
              ? _currentLink.category
              : (isPlaying ? "Playing in background" : "Paused"));

    MediaNotificationService.showMediaNotification(
      title: _currentLink.cleanTitle.isNotEmpty
          ? _currentLink.cleanTitle
          : "CNEVOZ Player",
      subtitle: subtitleText,
      isPlaying: isPlaying,
      thumbnailUrl: _currentLink.thumbnailUrl,
      position: pos,
      duration: dur,
      onRewind10: () {
        if (!mounted) return;
        _skipRelativeFromBackground(const Duration(seconds: -10));
        Future.delayed(const Duration(milliseconds: 120), () {
          if (mounted) _updateBackgroundMediaNotification();
        });
      },
      onPlayPause: () {
        if (!mounted) return;
        _toggleActivePlayPause();
        Future.delayed(const Duration(milliseconds: 120), () {
          if (mounted) _updateBackgroundMediaNotification();
        });
      },
      onForward10: () {
        if (!mounted) return;
        _skipRelativeFromBackground(const Duration(seconds: 10));
        Future.delayed(const Duration(milliseconds: 120), () {
          if (mounted) _updateBackgroundMediaNotification();
        });
      },
      onSeekTo: (target) {
        if (!mounted) return;
        _safeSeekTo(target, dur);
        Future.delayed(const Duration(milliseconds: 120), () {
          if (mounted) _updateBackgroundMediaNotification();
        });
      },
      onStop: () {
        if (!mounted) return;
        _pausePlayerImmediately();
        MediaNotificationService.dismissMediaNotification();
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    final bool isBackgroundPlay = PlaybackSettingsService.backgroundPlay;

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      final bool wasPlaying = (_isYouTube && _youtubeController != null)
          ? _youtubeController!.value.isPlaying
          : (_videoPlayerController != null &&
                _videoPlayerController!.value.isPlaying);

      if (isBackgroundPlay && wasPlaying) {
        // Keep video/audio stream playing smoothly in background ONLY if it was actively playing
        if (_videoPlayerController != null &&
            _videoPlayerController!.value.isInitialized) {
          _videoPlayerController!.play();
        }
        if (_youtubeController != null) {
          _youtubeController!.play();
        }
        if (state == AppLifecycleState.paused) {
          _updateBackgroundMediaNotification();
        }
      } else {
        // Explicitly pause playback if background play is disabled OR if video was paused
        try {
          _videoPlayerController?.pause();
          _chewieController?.pause();
          _youtubeController?.pause();
        } catch (_) {}
        PipService.setPipEnabled(enabled: false, isPlaying: false);
        MediaNotificationService.dismissMediaNotification();
      }
    } else if (state == AppLifecycleState.resumed) {
      MediaNotificationService.dismissMediaNotification();
      final isPlaying = (_isYouTube && _youtubeController != null)
          ? _youtubeController!.value.isPlaying
          : (_videoPlayerController != null &&
                _videoPlayerController!.value.isPlaying);
      PipService.setPipEnabled(
        enabled: PlaybackSettingsService.showMiniPlayer && isPlaying,
        isPlaying: isPlaying,
      );
    }
  }

  /// Extracts YouTube video ID from various YouTube URL formats
  static String? extractYouTubeId(String url) {
    return YoutubePlayer.convertUrlToId(url);
  }

  /// Checks if the URL is a YouTube URL
  static bool isYouTubeUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('youtube.com/watch') ||
        lower.contains('youtu.be/') ||
        lower.contains('youtube.com/shorts/') ||
        lower.contains('youtube.com/embed/');
  }

  static bool isDirectMediaUrl(String url) =>
      VideoPlayerScreen.isDirectMediaUrl(url);

  bool _isDisposed = false;

  void _stopAndDisposeImmediately() {
    _playerToastTimer?.cancel();
    _resetSeekAndRecoveryState();
    _ambientSampleTimer?.cancel();
    _resumePromptTimer?.cancel();
    _saveCurrentWatchPosition();
    try {
      _videoPlayerController?.pause();
      _chewieController?.pause();
      _youtubeController?.pause();
    } catch (_) {}
    _disposeControllers();
  }

  void _onAmbientModeChanged() {
    if (!mounted) return;
    final newVal = PlaybackSettingsService.ambientMode;
    if (_ambientModeEnabled != newVal) {
      setState(() => _ambientModeEnabled = newVal);
      if (newVal) {
        _extractAmbientPalette();
        _startAmbientSampler();
      } else {
        _ambientSampleTimer?.cancel();
      }
    }
  }

  @override
  void dispose() {
    PlaybackSettingsService.ambientModeNotifier.removeListener(
      _onAmbientModeChanged,
    );
    _ambientPaletteNotifier.dispose();
    _fullScreenNotifier.dispose();
    _desktopKeyboardFocusNode.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _pipModeUnsubscribe?.call();
    _pipActionUnsubscribe?.call();
    _ambientSampleTimer?.cancel();
    _resumePromptTimer?.cancel();
    _doubleTapTimer?.cancel();
    _cancelCountdown();
    _saveCurrentWatchPosition();
    _isDisposed = true;

    try {
      WakelockPlus.disable();
    } catch (_) {}
    // Reset window brightness back to system default normal brightness on closing player
    try {
      if (!kIsWeb && Platform.isAndroid) {
        _nativeChannel.invokeMethod('resetBrightness').catchError((_) => null);
      }
    } catch (_) {}
    try {
      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
        ]);
      }
    } catch (_) {}

    appRouteObserver.unsubscribe(this);
    GlobalPlaybackManager.instance.releasePlaybackAuthority(_playbackSessionId);
    _pausePlayerImmediately();

    // Only disable PipService and stop controllers if they weren't transferred to mini player
    if (_videoPlayerController != null || _youtubeController != null) {
      _videoPlayerController?.removeListener(_onVideoUpdate);
      _youtubeController?.removeListener(_onYouTubeUpdate);
      PipService.setPipEnabled(enabled: false, isPlaying: false);
      MediaNotificationService.dismissMediaNotification();
      _stopAndDisposeImmediately();
    }
    _frameXtvActiveServerNotifier.dispose();
    super.dispose();
  }

  void _disposeControllers() {
    _cancelCountdown();
    _cancelSeekStallWatchdog();
    _bufferingStallTimer?.cancel();
    _bufferingStallTimer = null;
    _doubleTapSeekDebounceTimer?.cancel();
    _doubleTapSeekDebounceTimer = null;
    _pausePlayerImmediately();
    _mpvTracksSubscription?.cancel();
    _mpvTracksSubscription = null;
    if (!_isFullScreenActive &&
        _chewieController != null &&
        _chewieController!.isFullScreen) {
      try {
        _chewieController!.exitFullScreen();
      } catch (_) {}
    }
    _videoPlayerController?.removeListener(_onVideoUpdate);
    _videoPlayerController?.dispose();
    _videoPlayerController = null;
    _chewieController?.dispose();
    _chewieController = null;
    _youtubeController?.removeListener(_onYouTubeUpdate);
    _youtubeController?.dispose();
    _youtubeController = null;
    _webViewController = null;
    _isWebPlayer = false;
    _lastWakelockState = null;
    _lastPipEnabledState = null;
    _lastPipIsPlayingState = null;
    _lastSyncedRawDuration = null;
    _lastActiveCue = null;
  }

  Future<void> _checkWebForDirectVideoUrl(
    WebViewController webController,
  ) async {
    for (int i = 0; i < 25; i++) {
      if (_isDisposed || !mounted || !_isWebPlayer) return;
      await Future.delayed(Duration(milliseconds: 500 * (i + 1)));
      if (_isDisposed || !mounted || !_isWebPlayer) return;

      try {
        final result = await webController.runJavaScriptReturningResult(r'''
          (function() {
            // 1. Check top-level <video> elements
            var videos = document.querySelectorAll('video');
            for (var v = 0; v < videos.length; v++) {
              var src = videos[v].currentSrc || videos[v].src;
              if (src && src.startsWith('http') && !src.startsWith('blob:')) {
                return src;
              }
            }
            // 2. Check <video source> elements
            var sources = document.querySelectorAll('video source');
            for (var i = 0; i < sources.length; i++) {
              if (sources[i].src && sources[i].src.startsWith('http')) {
                return sources[i].src;
              }
            }
            // 3. Check JWPlayer / VideoJS API instances
            try {
              if (window.jwplayer && typeof window.jwplayer === 'function') {
                var jw = window.jwplayer();
                if (jw && jw.getPlaylist) {
                  var pl = jw.getPlaylist();
                  if (pl && pl[0] && pl[0].file) return pl[0].file;
                }
              }
            } catch(e) {}
            // 3b. Check KVS flashvars (kt_player)
            try {
              if (window.flashvars && window.flashvars.video_url) {
                return window.flashvars.video_url;
              }
              var html = document.documentElement.innerHTML;
              var fvMatch = html.match(/var\s+flashvars\s*=\s*(\{.*?\});/);
              if (fvMatch && fvMatch[1]) {
                var vm = fvMatch[1].match(/video_url\s*:\s*['"]([^'"]+)['"]/);
                if (vm && vm[1]) return vm[1];
              }
            } catch(e) {}
            // 3c. Check VideoJS (e.g. Eporner EPvideo)
            try {
              if (window.videojs) {
                var vjs = window.videojs('EPvideo') || (typeof window.videojs.getAllPlayers === 'function' ? window.videojs.getAllPlayers()[0] : null);
                if (vjs && typeof vjs.currentSrc === 'function') {
                  var vSrc = vjs.currentSrc();
                  if (vSrc && vSrc.startsWith('http')) return vSrc;
                }
              }
            } catch(e) {}
            // 4. Check player-x.php?q= base64 payload in DOM
            try {
              var html = document.documentElement.innerHTML;
              var qm = html.match(/player-x\.php\?q=([A-Za-z0-9+/=]+)/i);
              if (qm && qm[1]) {
                var decoded = atob(qm[1]);
                var sm = decoded.match(/src=["']([^"']+\.mp4[^"']*)["']/i);
                if (sm && sm[1]) return sm[1];
              }
              var m = html.match(/(https?:\/\/[^\s"'<>]+\.(?:mp4|m3u8)[^\s"'<>]*)/i);
              if (m && m[1]) return m[1];
            } catch(e) {}
            // 5. Check inside nested iframes
            try {
              var frames = document.querySelectorAll('iframe');
              for (var f = 0; f < frames.length; f++) {
                try {
                  var iDoc = frames[f].contentDocument || frames[f].contentWindow.document;
                  var iVideos = iDoc.querySelectorAll('video');
                  for (var iv = 0; iv < iVideos.length; iv++) {
                    var isrc = iVideos[iv].currentSrc || iVideos[iv].src;
                    if (isrc && isrc.startsWith('http') && !isrc.startsWith('blob:')) {
                      return isrc;
                    }
                  }
                  var iSources = iDoc.querySelectorAll('video source');
                  for (var is = 0; is < iSources.length; is++) {
                    if (iSources[is].src && iSources[is].src.startsWith('http')) {
                      return iSources[is].src;
                    }
                  }
                } catch(e) {}
              }
            } catch(e) {}
            return '';
          })();
        ''');

        String directUrl = result
            .toString()
            .replaceAll('"', '')
            .replaceAll(r'\"', '')
            .trim();
        if (directUrl.isNotEmpty && directUrl.startsWith('http')) {
          debugPrint(
            "🚀 DIRECT STREAM EXTRACTED VIA BACKGROUND SNIFFER: $directUrl",
          );
          final success = await _tryPlay(directUrl);
          if (success && mounted) {
            setState(() {
              _isWebPlayer = false;
              _webViewController = null;
            });
            _showInPlayerToast("Direct HD stream active!");
            return;
          }
        }
      } catch (e) {
        debugPrint("JS extract error: $e");
      }
    }

    // Sniffer checks completed \u2014 keep interactive Web Player active so user can enjoy the video stream!
    if (mounted && _isWebPlayer) {
      debugPrint(
        "Web direct stream sniffer cycle completed. Continuing in interactive Web Player.",
      );
    }
  }

  void _initWebPlayer(String url) {
    _disposeControllers();
    String targetUrl = url;
    final lower = url.toLowerCase();

    if (!kIsWeb && Platform.isWindows) {
      // Windows Desktop: WebView is not supported natively in Flutter.
      // Extract direct playable stream through Go backend / yt-dlp
      BackendExtractorService.extract(url).then((res) {
        if (res.extractedMp4Url != null &&
            res.extractedMp4Url!.isNotEmpty &&
            mounted) {
          _tryPlay(res.extractedMp4Url!);
        } else {
          UrlExtractorService.extractMediaUrl(url).then((res2) {
            if (res2.extractedMp4Url != null &&
                res2.extractedMp4Url!.isNotEmpty &&
                mounted) {
              _tryPlay(res2.extractedMp4Url!);
            } else if (mounted) {
              setState(() {
                _isInitializing = false;
                _errorMessage =
                    "Web embeds require external browser playback on Windows.\nTap 'Open in Browser' below.";
              });
            }
          });
        }
      });
      return;
    }

    // Instagram: convert to clean responsive embed URL
    if (lower.contains('instagram.com') || lower.contains('instagr.am')) {
      final RegExp regExp = RegExp(
        r'instagram\.com/(?:[^/]+/)?(?:p|reels?|tv|share/(?:reel|p))/([a-zA-Z0-9_-]+)',
        caseSensitive: false,
      );
      final match = regExp.firstMatch(url);
      if (match != null) {
        final shortcode = match.group(1)!;
        final isReel = lower.contains('reel');
        targetUrl = isReel
            ? "https://www.instagram.com/reel/$shortcode/embed/"
            : "https://www.instagram.com/p/$shortcode/embed/";
      } else if (!targetUrl.contains('/embed')) {
        targetUrl = targetUrl.endsWith('/')
            ? '${targetUrl}embed/'
            : '$targetUrl/embed/';
      }
    }

    // Determine appropriate Referer for the target URL
    String referer = 'https://www.google.com/';
    if (lower.contains('instagram.com') || lower.contains('instagr.am')) {
      referer = 'https://www.instagram.com/';
    } else if (lower.contains('vidsrc.')) {
      referer = 'https://vidsrc.pm/';
    } else if (lower.contains('nextgencloudfabric')) {
      referer = 'https://vidsrc.pm/';
    } else if (lower.contains('hdmovieschannel') ||
        lower.contains('allmovieland')) {
      referer = 'https://hdmovieschannel.com/';
    } else if (lower.contains('kiwi') || lower.contains('hotpic')) {
      referer = 'https://hotpic2.cc/';
    } else if (lower.contains('mydesi')) {
      referer = 'https://mydesi.net/';
    } else if (lower.contains('pvtcdn') || lower.contains('desi49')) {
      referer = 'https://www.desi49.nl/';
    } else if (lower.contains('luluvido') || lower.contains('tnmr.org')) {
      referer = 'https://luluvido.com/';
    } else if (lower.contains('phncdn.com') || lower.contains('pornhub')) {
      referer = 'https://www.pornhub.com/';
    } else if (lower.contains('xhcdn.com') ||
        lower.contains('xhpingcdn') ||
        lower.contains('xhamster') ||
        lower.contains('xhwide')) {
      referer = 'https://xhwide.com/';
    } else if (lower.contains('pimpbunny')) {
      referer = 'https://pimpbunny.com/';
    }

    final Map<String, String> requestHeaders = {
      'User-Agent':
          'Mozilla/5.0 (Linux; Android 13; SM-S918B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
      'Referer': referer,
    };

    if (lower.contains('pwthor.live')) {
      referer = 'https://pwthor.live/study/batches';
      requestHeaders['Referer'] = referer;
      final activeToken =
          StudyKeyService.instance.keyInfoNotifier.value?.token ??
          StudyKeyService.defaultFallbackToken;
      requestHeaders['Cookie'] =
          'auth_token=$activeToken; key=$activeToken; token=$activeToken';
      try {
        final cookieManager = WebViewCookieManager();
        cookieManager.setCookie(
          WebViewCookie(
            name: 'auth_token',
            value: activeToken,
            domain: 'pwthor.live',
            path: '/',
          ),
        );
        cookieManager.setCookie(
          WebViewCookie(
            name: 'key',
            value: activeToken,
            domain: 'pwthor.live',
            path: '/',
          ),
        );
        cookieManager.setCookie(
          WebViewCookie(
            name: 'token',
            value: activeToken,
            domain: 'pwthor.live',
            path: '/',
          ),
        );
      } catch (_) {}
    }

    final controller = WebViewController();
    if (!kIsWeb && Platform.isAndroid) {
      try {
        (controller.platform as dynamic).setMediaPlaybackRequiresUserGesture(
          false,
        );
      } catch (_) {}
    }
    controller
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (String url) {},
          onPageFinished: (String url) {
            _checkWebForDirectVideoUrl(controller);
          },
          onWebResourceError: (WebResourceError error) {},
        ),
      )
      ..loadRequest(Uri.parse(targetUrl), headers: requestHeaders);

    if (mounted) {
      setState(() {
        _webViewController = controller;
        _isWebPlayer = true;
        _isYouTube = false;
        _isInitializing = false;
        _errorMessage = null;
        _statusMessage = "Connecting to stream server...";
      });

      // Show a toast so user knows what's happening with JS-protected embeds
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _isWebPlayer) {
          _showInPlayerToast(
            "ÃƒÂ°Ã…Â¸Ã¢â‚¬ÂÃ‚Â Extracting direct stream... this may take a few seconds",
            duration: const Duration(seconds: 6),
          );
        }
      });
    }
  }

  bool _isReExtracting = false;
  bool _wasBuffering = false;

  String? _playerToastMessage;
  IconData _playerToastIcon = Icons.hd_rounded;
  Color _playerToastColor = Colors.amberAccent;
  bool _showPlayerToast = false;
  Timer? _playerToastTimer;

  void _showInPlayerToast(
    String message, {
    Duration duration = const Duration(seconds: 3),
    IconData? icon,
    Color? accentColor,
  }) {
    _playerToastTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _playerToastMessage = message;
      _playerToastIcon = icon ?? Icons.hd_rounded;
      _playerToastColor = accentColor ?? Colors.amberAccent;
      _showPlayerToast = true;
    });
    _playerToastTimer = Timer(duration, () {
      if (mounted) {
        setState(() => _showPlayerToast = false);
      }
    });
  }

  int _bufferingEventCount = 0;
  DateTime? _lastBufferingEventTime;
  bool _hasAutoSwitchedLowQuality = false;
  bool _isRecoveringHdStream = false;
  Timer? _bufferingStallTimer;
  DateTime? _lastUserSeekAt;
  bool _isSeeking = false;
  Duration? _seekTargetPosition;
  Duration? _seekAnchorPosition;
  Timer? _seekStallWatchdog;
  bool _seekSoftRecoveryAttempted = false;
  bool _isReopeningStalledStream = false;
  bool _skipAutoAudioOnNextOpen = false;

  void _onVideoUpdate() {
    if (_videoPlayerController == null || !mounted) return;
    final value = _videoPlayerController!.value;

    final isPlaying = value.isPlaying;
    if (_lastWakelockState != isPlaying) {
      _lastWakelockState = isPlaying;
      try {
        if (isPlaying) {
          WakelockPlus.enable();
        } else {
          WakelockPlus.disable();
        }
      } catch (_) {}
    }

    final pipEnabled = PlaybackSettingsService.showMiniPlayer && isPlaying;
    if (_lastPipEnabledState != pipEnabled ||
        _lastPipIsPlayingState != isPlaying) {
      _lastPipEnabledState = pipEnabled;
      _lastPipIsPlayingState = isPlaying;
      PipService.setPipEnabled(enabled: pipEnabled, isPlaying: isPlaying);
    }

    if (value.isInitialized && value.position > Duration.zero) {
      _lastKnownPosition = value.position;
      _updateActiveSubtitle(value.position);
    }

    if (_pendingResumeSeekTarget != null && value.isInitialized) {
      final target = _pendingResumeSeekTarget!;
      _pendingResumeSeekTarget = null;
      _safeSeekTo(target);
      _videoPlayerController?.play();
    }

    if (!_resumePromptDismissedForSession &&
        _savedResumePositionMs > 3000 &&
        !_showResumePrompt &&
        value.isInitialized) {
      _maybeShowResumePrompt();
    }

    if (_showResumePrompt &&
        _savedResumePositionMs > 0 &&
        value.isInitialized) {
      final durMs = value.duration.inMilliseconds;
      if (durMs > 0 && _savedResumePositionMs >= (durMs - 5000)) {
        _dismissResumePrompt();
      }
    }

    // ÃƒÂ°Ã…Â¸Ã¢â‚¬Å“Ã‚Â Dynamically track true aspect ratio so video is never stretched or squished
    if (value.isInitialized && value.aspectRatio > 0) {
      if ((value.aspectRatio - _lastKnownAspectRatio).abs() > 0.02) {
        _lastKnownAspectRatio = value.aspectRatio;
        if (mounted) {
          setState(() {});
        }
      }
    }

    // ÃƒÂ¢Ã‚ÂÃ‚Â±ÃƒÂ¯Ã‚Â¸Ã‚Â Auto-monitor & sync 100% accurate video duration from player directly
    final effectiveDur = (value.duration > Duration.zero)
        ? value.duration
        : (_effectiveTotalDuration ?? Duration.zero);
    if (value.isInitialized && effectiveDur > Duration.zero) {
      if (value.duration <= Duration.zero && _videoPlayerController != null) {
        try {
          _videoPlayerController!.value = value.copyWith(
            duration: effectiveDur,
          );
        } catch (_) {}
      }
      _checkAndSyncRealDuration(effectiveDur);

      final livePos = AppMediaKitVideoPlayer.getLivePosition(
        _videoPlayerController,
      );
      final currentPos = (livePos != null && livePos > Duration.zero)
          ? livePos
          : value.position;
      final posMs = currentPos.inMilliseconds;
      final durMs = effectiveDur.inMilliseconds;
      if (_showResumePrompt ||
          (_savedResumePositionMs > 3000 &&
              posMs < 15000 &&
              !_resumePromptExplicitlyResolved)) {
        // Do NOT overwrite user's saved watch position with near-zero while waiting for resume decision!
      } else if (posMs >= durMs - 3000) {
        WatchHistoryService.savePosition(
          _currentLink.id,
          0,
          totalDurationMs: durMs,
          link: _currentLink,
          isTemp: widget.isTempPlayback,
        );
        if (widget.isTempPlayback) {
          RecentStreamService.updatePlaybackPosition(
            _currentLink.originalUrl,
            0,
            durMs,
          );
        }
      } else if (_lastSavedPosTime == null ||
          DateTime.now().difference(_lastSavedPosTime!).inSeconds >= 8) {
        _lastSavedPosTime = DateTime.now();
        WatchHistoryService.savePosition(
          _currentLink.id,
          posMs,
          totalDurationMs: durMs,
          link: _currentLink,
          isTemp: widget.isTempPlayback,
        );
        if (widget.isTempPlayback) {
          RecentStreamService.updatePlaybackPosition(
            _currentLink.originalUrl,
            posMs,
            durMs,
          );
        }
      }
    }

    if (value.hasError && !_isReExtracting) {
      debugPrint(
        "ExoPlayer playback error detected: ${value.errorDescription}",
      );
      _reExtractAndPlay();
      return;
    }

    // Video finished playing -> Trigger AutoPlay Next if enabled
    final livePos = AppMediaKitVideoPlayer.getLivePosition(
      _videoPlayerController,
    );
    final pos = (livePos != null && livePos > Duration.zero)
        ? livePos
        : value.position;

    if (_seekTargetPosition != null) {
      if (_userPaused || value.hasError || value.isCompleted) {
        _cancelSeekStallWatchdog();
      } else if ((_seekTargetPosition! - pos).abs() <=
          const Duration(seconds: 15)) {
        if (_seekAnchorPosition == null) {
          _seekAnchorPosition = pos;
        } else if (!value.isBuffering &&
            pos > _seekAnchorPosition! + const Duration(milliseconds: 350)) {
          if (_seekSoftRecoveryAttempted) {
            _bufferingEventCount = 0;
            _hasAutoSwitchedLowQuality = false;
          }
          _cancelSeekStallWatchdog();
        }
      }
    }

    final bool recentlySought =
        _isSeeking ||
        (_lastUserSeekAt != null &&
            DateTime.now().difference(_lastUserSeekAt!).inMilliseconds <= 1500);
    final bool isNearEnd =
        !recentlySought &&
        value.isInitialized &&
        (value.isCompleted ||
            (effectiveDur > Duration.zero &&
                (pos >= effectiveDur ||
                    (effectiveDur.inMilliseconds - pos.inMilliseconds).abs() <=
                        650)));

    if (isNearEnd &&
        (!value.isPlaying || value.isCompleted) &&
        !value.isBuffering &&
        !_userPaused &&
        !_isAutoNextPending) {
      if (PlaybackSettingsService.autoPlayNext && _hasNextVideo()) {
        _playNext();
      }
      return;
    }

    // Instant playback auto-resume once target seek byte range finishes buffering
    if (value.isInitialized &&
        _wasBuffering &&
        !value.isBuffering &&
        !_userPaused) {
      _wasBuffering = false;
      _bufferingStallTimer?.cancel();
      if (!_videoPlayerController!.value.isPlaying) {
        _videoPlayerController!.play();
      }
    } else if (value.isBuffering && value.isInitialized && !_userPaused) {
      if (!_wasBuffering) {
        _wasBuffering = true;
        _handleLowNetworkBuffering();
        final bool withinSeekGrace =
            _seekStallWatchdog?.isActive == true ||
            (_lastUserSeekAt != null &&
                DateTime.now().difference(_lastUserSeekAt!).inSeconds < 4);
        if (!withinSeekGrace) {
          _bufferingStallTimer?.cancel();
          _bufferingStallTimer = Timer(const Duration(seconds: 7), () {
            if (mounted &&
                _wasBuffering &&
                !_userPaused &&
                !_hasAutoSwitchedLowQuality) {
              _recoverHdStreamFromBuffering();
            }
          });
        }
      }
    } else if (!value.isBuffering) {
      _bufferingStallTimer?.cancel();
    }
  }

  void _handleLowNetworkBuffering() {
    final now = DateTime.now();
    // Never treat post-seek buffering within 4 seconds of a user seek as low-network stall
    if (_lastUserSeekAt != null &&
        now.difference(_lastUserSeekAt!).inSeconds < 4) {
      return;
    }
    if (_lastBufferingEventTime == null ||
        now.difference(_lastBufferingEventTime!).inSeconds > 30) {
      _bufferingEventCount = 1;
    } else {
      _bufferingEventCount++;
    }
    _lastBufferingEventTime = now;

    if (_bufferingEventCount >= 3 && !_hasAutoSwitchedLowQuality) {
      _recoverHdStreamFromBuffering();
    }
  }

  Future<void> _recoverHdStreamFromBuffering() async {
    if (_isRecoveringHdStream || _hasAutoSwitchedLowQuality || !mounted) return;
    final origLower = _currentLink.originalUrl.toLowerCase();
    final isHd =
        _currentHdMediaItem != null ||
        _currentLink.id.startsWith("hd_") ||
        _currentLink.id.contains("hdhub") ||
        origLower.contains("hubcloud") ||
        origLower.contains("hubdrive");

    if (!isHd) {
      _hasAutoSwitchedLowQuality = true;
      _showInPlayerToast(
        "⚡ Network buffer optimization active (Smoothing stream)",
        duration: const Duration(seconds: 3),
      );
      return;
    }

    _isRecoveringHdStream = true;
    _hasAutoSwitchedLowQuality = true;

    try {
      final resumePos =
          AppMediaKitVideoPlayer.getLivePosition(_videoPlayerController) ??
          _videoPlayerController?.value.position ??
          Duration.zero;
      final currentPlayingUrl = _currentLink.extractedMp4Url;

      final epLabel = _currentHdEpisode != null
          ? " - ${_currentHdEpisode!.title}"
          : "";
      final targetTitle =
          "${_currentHdMediaItem?.cleanTitle ?? _currentLink.title}$epLabel ($_selectedQuality)";

      final availableHd = _getAvailableHdQualities();
      final matchOpt = availableHd
          .where(
            (q) =>
                q.quality.toLowerCase() == _selectedQuality.toLowerCase() ||
                q.url == _currentLink.originalUrl,
          )
          .firstOrNull;
      final targetUrl = matchOpt?.url ?? _currentLink.originalUrl;

      // 1. Check pre-resolved backup CDNs (e.g. R2 / Google CDN / GPDL instead of PixelDrain)
      final backups = HdMoviesService.instance.getBackupStreams(
        targetUrl,
        title: targetTitle,
        excludeUrl: currentPlayingUrl,
      );

      String? nextStreamUrl = backups.isNotEmpty ? backups.first : null;

      // 2. If no cached backup, try resolving an alternative quality/server (preferring 720p/480p for smoother playback)
      if (nextStreamUrl == null && availableHd.isNotEmpty) {
        final altQualities = availableHd
            .where(
              (q) => q.quality.toLowerCase() != _selectedQuality.toLowerCase(),
            )
            .toList();
        if (altQualities.isNotEmpty) {
          // Prefer 720p or 480p to eliminate buffering
          final smootherOpt = altQualities.firstWhere(
            (q) => q.quality.contains('720') || q.quality.contains('480'),
            orElse: () => altQualities.first,
          );
          final resolvedAlt = await HdMoviesService.instance
              .resolvePlayableStreamUrl(
                smootherOpt.url,
                title:
                    "${_currentHdMediaItem?.cleanTitle ?? _currentLink.title}$epLabel (${smootherOpt.quality})",
                serverUrls: smootherOpt.serverUrls,
              );
          if (resolvedAlt != null &&
              resolvedAlt.isNotEmpty &&
              resolvedAlt != currentPlayingUrl) {
            nextStreamUrl = resolvedAlt;
            if (mounted) {
              setState(() => _selectedQuality = smootherOpt.quality);
            }
          }
        }
      }

      if (nextStreamUrl != null &&
          nextStreamUrl.isNotEmpty &&
          nextStreamUrl != currentPlayingUrl &&
          mounted) {
        _showInPlayerToast(
          "⚡ Buffering detected — switching to faster server",
          duration: const Duration(seconds: 3),
        );
        _healLinkWithWorkingUrl(nextStreamUrl);
        final recovered = await _tryPlay(
          nextStreamUrl,
          startAtPosition: resumePos,
        );
        if (recovered && mounted) {
          _resetSeekAndRecoveryState();
        }
      } else if (mounted) {
        _showInPlayerToast(
          "⚡ Network buffer optimization active (Smoothing stream)",
          duration: const Duration(seconds: 3),
        );
      }
    } catch (e) {
      debugPrint("HD buffering recovery error: $e");
    } finally {
      _isRecoveringHdStream = false;
    }
  }

  bool _isNonVideoImageLink(LinkModel l) {
    if (l.isImage) return true;
    final cat = l.category.trim().toLowerCase();
    if (cat == 'image' ||
        cat == 'images' ||
        cat == 'photo' ||
        cat == 'photos') {
      return true;
    }
    final url =
        (l.extractedMp4Url?.isNotEmpty == true
                ? l.extractedMp4Url!
                : l.originalUrl)
            .toLowerCase()
            .split('?')
            .first;
    return url.endsWith('.jpg') ||
        url.endsWith('.jpeg') ||
        url.endsWith('.png') ||
        url.endsWith('.webp') ||
        url.endsWith('.gif') ||
        url.endsWith('.bmp') ||
        url.endsWith('.heic') ||
        url.endsWith('.avif');
  }

  LinkModel? _getNextRecommendedLink() {
    final bool block18Plus =
        PlaybackSettingsService.hideAllApp18Plus ||
        PlaybackSettingsService.hidePlugins18Plus ||
        (!ContentFilterUtil.is18PlusLink(_currentLink) &&
            PlaybackSettingsService.filterPublicFeed18Plus);
    for (final r in _cachedRecommendations) {
      if (_isNonVideoImageLink(r)) continue;
      if (block18Plus && ContentFilterUtil.is18PlusLink(r)) continue;
      if (r.id != _currentLink.id &&
          r.originalUrl != _currentLink.originalUrl) {
        return r;
      }
    }
    return null;
  }

  bool _hasNextVideo() {
    return _getNextHdEpisode() != null ||
        _playlistIndex + 1 < _playlist.length ||
        _getNextRecommendedLink() != null;
  }

  /// Plays the next HD episode, playlist video, or top recommended video
  void _playNext() {
    _cancelCountdown();
    if (_isAutoNextPending) return;

    final nextHdEp = _getNextHdEpisode();
    if (nextHdEp != null) {
      _playHdEpisode(nextHdEp);
      return;
    }

    final nextIndex = _playlistIndex + 1;
    if (nextIndex >= _playlist.length) {
      final nextRec = _getNextRecommendedLink();
      if (nextRec != null) {
        _playRecommendedLink(nextRec);
      } else {
        _showInPlayerToast("No next video in queue");
      }
      return;
    }

    _pausePlayerImmediately();
    setState(() => _isAutoNextPending = true);
    _prepareForControllerSwitch();
    _fullScreenNotifier.value++;

    final nextLink = _playlist[nextIndex];
    // Ultra smooth transition delay
    Future.delayed(const Duration(milliseconds: 150), () {
      if (!mounted) return;
      _pausePlayerImmediately();
      _playbackSessionId = 'vps_${nextLink.id}_${identityHashCode(this)}';
      GlobalPlaybackManager.instance.requestPlaybackAuthority(
        sessionId: _playbackSessionId!,
        onStopRequested: () {
          if (mounted) _pausePlayerImmediately();
        },
      );
      _disposeControllers();
      setState(() {
        _playlistIndex = nextIndex;
        _currentLink = nextLink;
        _isInitializing = true;
        _isAutoNextPending = false;
        _isReExtracting = false;
        _lastKnownPosition = Duration.zero;
        _selectedQuality = "Auto (Adaptive)";
        _parsedQualities.clear();
        _errorMessage = null;
        _statusMessage = "Loading next video...";
      });
      _fullScreenNotifier.value++;
      _initializePlayer();
      context.read<LinkProvider>().recordVideoPlay(nextLink.id, link: nextLink);
    });
  }

  /// Plays a specific video from the playlist by index
  void _playAtIndex(int index) {
    _cancelCountdown();
    if (index < 0 || index >= _playlist.length || index == _playlistIndex)
      return;
    _pausePlayerImmediately();
    _playbackSessionId = 'vps_${_playlist[index].id}_${identityHashCode(this)}';
    GlobalPlaybackManager.instance.requestPlaybackAuthority(
      sessionId: _playbackSessionId!,
      onStopRequested: () {
        if (mounted) _pausePlayerImmediately();
      },
    );
    _prepareForControllerSwitch();
    _disposeControllers();
    setState(() {
      _playlistIndex = index;
      _currentLink = _playlist[index];
      _isInitializing = true;
      _isAutoNextPending = false;
      _isReExtracting = false;
      _lastKnownPosition = Duration.zero;
      _selectedQuality = "Auto (Adaptive)";
      _parsedQualities.clear();
      _errorMessage = null;
      _statusMessage = "Loading video...";
      // Only reset FrameXTV cache if switching to a completely different media item
      final newTmdbId = RegExp(
        r'framextv_(\d+)',
      ).firstMatch(_playlist[index].id)?.group(1);
      final currentTmdbId = _frameXtvItem?.id.toString();
      if (newTmdbId != null &&
          currentTmdbId != null &&
          newTmdbId != currentTmdbId) {
        _frameXtvItem = null;
        _frameXtvEpisodes.clear();
        _frameXtvFetchedRecs.clear();
      }
    });
    _fullScreenNotifier.value++;
    _initializePlayer();
    context.read<LinkProvider>().recordVideoPlay(
      _playlist[index].id,
      link: _playlist[index],
    );
  }

  /// Seamlessly switches playback to a recommended video
  void _playRecommendedLink(LinkModel link) {
    _cancelCountdown();
    if (_isAutoNextPending || link.id == _currentLink.id) return;
    _isAutoNextPending = true;
    _pausePlayerImmediately();
    _playbackSessionId = 'vps_${link.id}_${identityHashCode(this)}';
    GlobalPlaybackManager.instance.requestPlaybackAuthority(
      sessionId: _playbackSessionId!,
      onStopRequested: () {
        if (mounted) _pausePlayerImmediately();
      },
    );
    _prepareForControllerSwitch();
    _disposeControllers();
    setState(() {
      _currentLink = link;
      if (!_playlist.any((p) => p.id == link.id)) {
        _playlist.add(link);
        _playlistIndex = _playlist.length - 1;
      } else {
        _playlistIndex = _playlist.indexWhere((p) => p.id == link.id);
      }
      _isInitializing = true;
      _isAutoNextPending = false;
      _isReExtracting = false;
      _lastKnownPosition = Duration.zero;
      _selectedQuality = "Auto (Adaptive)";
      _parsedQualities.clear();
      _errorMessage = null;
      _statusMessage = "Loading video...";
      // Reset FrameXTV cached item so new recommendation extracts the exact clicked media
      _frameXtvItem = null;
      _frameXtvEpisodes.clear();
      _frameXtvFetchedRecs.clear();
    });
    _fullScreenNotifier.value++;
    _initializePlayer();
    context.read<LinkProvider>().recordVideoPlay(link.id, link: link);
  }

  Future<void> _reExtractAndPlay() async {
    if (_isReExtracting) return;
    _isReExtracting = true;

    // Save exact playback position BEFORE disposing current controllers
    final lastPos =
        (_videoPlayerController != null &&
            _videoPlayerController!.value.position > Duration.zero)
        ? _videoPlayerController!.value.position
        : _lastKnownPosition;

    _prepareForControllerSwitch();
    _disposeControllers();
    if (mounted) {
      setState(() {
        _isInitializing = true;
        _errorMessage = null;
        _statusMessage =
            "Stream link expired. Re-extracting fresh video stream...";
      });
      _showInPlayerToast("🔄 Stream expired \u2014 Auto re-extracting...");
    }

    ExtractionResult? result;
    try {
      result = await UrlExtractorService.extractMediaUrl(
        _currentLink.originalUrl,
        forceRefresh: true,
      );
      if (!mounted) return;

      if (result.headers != null && result.headers!.isNotEmpty) {
        _activeStreamHeaders = result.headers;
      }

      if (result.extractedMp4Url != null &&
          result.extractedMp4Url!.isNotEmpty) {
        // Don't save short-lived CDN URLs \u2014 Pornhub/phncdn tokens expire in minutes
        final isExpiringUrl =
            result.extractedMp4Url!.contains('phncdn.com') ||
            result.extractedMp4Url!.contains('workers.dev') ||
            result.extractedMp4Url!.contains('surify.online') ||
            result.extractedMp4Url!.contains('pornhub.com') ||
            result.extractedMp4Url!.contains('xhcdn.com') ||
            result.extractedMp4Url!.contains('xhpingcdn.com') ||
            result.extractedMp4Url!.contains('xhamster') ||
            result.extractedMp4Url!.contains('pimpbunny');

        final saveableUrl = isExpiringUrl
            ? _currentLink.extractedMp4Url
            : result.extractedMp4Url;

        final updatedLink = _currentLink.copyWith(
          extractedMp4Url: saveableUrl,
          thumbnailUrl:
              (result.thumbnailUrl != null &&
                  result.thumbnailUrl!.isNotEmpty &&
                  !_currentLink.hasCustomThumbnail)
              ? result.thumbnailUrl!
              : _currentLink.thumbnailUrl,
          title:
              (result.title != null &&
                  result.title!.isNotEmpty &&
                  !_currentLink.hasCustomTitle)
              ? result.title!
              : _currentLink.title,
          category:
              (result.category != null &&
                  result.category!.isNotEmpty &&
                  result.category != 'Other')
              ? result.category!
              : _currentLink.category,
          duration: (result.duration != null && result.duration!.isNotEmpty)
              ? result.duration
              : _currentLink.duration,
          videoUploadDate:
              (result.videoUploadDate != null &&
                  result.videoUploadDate!.isNotEmpty)
              ? result.videoUploadDate
              : _currentLink.videoUploadDate,
          extractedAt: DateTime.now(),
        );
        setState(() => _currentLink = updatedLink);
        if (!widget.isTempPlayback && !_currentLink.isTemp) {
          context.read<LinkProvider>().updateLink(updatedLink);
          context.read<AlbumProvider>().updateCachedLinkInAlbums(updatedLink);
        }

        String targetPlayUrl = result.extractedMp4Url!;
        if (result.needsProxy && !targetPlayUrl.contains('/api/proxy?url=')) {
          targetPlayUrl = BackendExtractorService.getProxiedStreamUrl(
            targetPlayUrl,
            referer: result.headers?['Referer'],
          );
        }

        final ok = await _tryPlay(targetPlayUrl, startAtPosition: lastPos);
        if (ok) {
          _isReExtracting = false;
          final mins = lastPos.inMinutes;
          final secs = (lastPos.inSeconds % 60).toString().padLeft(2, '0');
          _showInPlayerToast("✅ Auto-resumed from $mins:$secs");
          return;
        }
      }

      // Domain Fallback Probing on Re-extraction failure
      if (DomainResolverService.hasDomainFallbacks(_currentLink.originalUrl) ||
          (_currentLink.extractedMp4Url != null &&
              DomainResolverService.hasDomainFallbacks(
                _currentLink.extractedMp4Url!,
              ))) {
        final target =
            (_currentLink.extractedMp4Url != null &&
                _currentLink.extractedMp4Url!.isNotEmpty)
            ? _currentLink.extractedMp4Url!
            : _currentLink.originalUrl;
        final working = await DomainResolverService.findWorkingMediaUrl(target);
        if (working != null && working.isNotEmpty && mounted) {
          final ok = await _tryPlay(working, startAtPosition: lastPos);
          if (ok) {
            _isReExtracting = false;
            _healLinkWithWorkingUrl(working);
            final mins = lastPos.inMinutes;
            final secs = (lastPos.inSeconds % 60).toString().padLeft(2, '0');
            _showInPlayerToast(
              "⚡ Mirror resolved \u2014 Auto-resumed from $mins:$secs",
            );
            return;
          }
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _isInitializing = false;
        _errorMessage = (result?.message != null && result!.message.isNotEmpty)
            ? result.message
            : "Stream could not be loaded.\nTap \"Retry Playback\" to try again.";
      });
    }
    _isReExtracting = false;
  }

  // ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ Initialize YouTube Player ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬
  void _fetchYouTubeMetadata(String videoId) async {
    try {
      final yt = yt_exp.YoutubeExplode();
      final video = await yt.videos.get(videoId);
      if (!mounted) {
        yt.close();
        return;
      }
      final uploadDate = video.uploadDate != null
          ? DateFormat('MMM dd, yyyy').format(video.uploadDate!)
          : null;
      final views = video.engagement.viewCount;
      final description = video.description;
      final author = video.author;

      if (mounted) {
        setState(() {
          _currentLink = _currentLink.copyWith(
            userName:
                (_currentLink.userName.isEmpty ||
                        _currentLink.userName == 'User') &&
                    author.isNotEmpty
                ? author
                : _currentLink.userName,
            description:
                _currentLink.description.isEmpty && description.isNotEmpty
                ? description
                : _currentLink.description,
            videoUploadDate: uploadDate ?? _currentLink.videoUploadDate,
            views: views > 0 ? views : _currentLink.views,
          );
        });
      }
      yt.close();
    } catch (e) {
      debugPrint("YouTube metadata fetch error: $e");
    }
  }

  void _initYouTubePlayer(String videoId) {
    final fullYtUrl = "https://www.youtube.com/watch?v=$videoId";
    _fetchYouTubeMetadata(videoId);

    if (!kIsWeb && Platform.isWindows) {
      // Windows Desktop: bypass webview-based YoutubePlayer and use high-performance libmpv direct playback
      YoutubeDownloaderService.getDirectPlayableStream(fullYtUrl).then((
        stream,
      ) {
        if (stream != null && stream.isNotEmpty && mounted) {
          _tryPlay(stream);
        } else {
          UrlExtractorService.extractMediaUrl(fullYtUrl).then((res) {
            if (res.extractedMp4Url != null &&
                res.extractedMp4Url!.isNotEmpty &&
                mounted) {
              _tryPlay(res.extractedMp4Url!);
            }
          });
        }
      });
      return;
    }

    _youtubeController = YoutubePlayerController(
      initialVideoId: videoId,
      flags: const YoutubePlayerFlags(
        autoPlay: true,
        mute: false,
        enableCaption: true,
        forceHD: true,
      ),
    );

    _youtubeController!.addListener(_onYouTubeUpdate);

    if (mounted) {
      setState(() {
        _isYouTube = true;
        _activePlayingDirectUrl = fullYtUrl;
        _isInitializing = false;
        _errorMessage = null;
        _selectedQuality = "Auto (Adaptive)";
        _parsedQualities.clear();
        _parsedQualities["Auto (Adaptive)"] = fullYtUrl;
      });
    }
  }

  void _onYouTubeUpdate() {
    if (_youtubeController == null || !mounted || !_isYouTube) return;
    final value = _youtubeController!.value;

    final isPlaying = value.isPlaying;
    if (isPlaying) {
      try {
        WakelockPlus.enable();
      } catch (_) {}
    }
    PipService.setPipEnabled(
      enabled: PlaybackSettingsService.showMiniPlayer && isPlaying,
      isPlaying: isPlaying,
      aspectRatio: 16.0 / 9.0,
    );

    // Auto-monitor & sync YouTube duration
    if (_youtubeController != null &&
        _youtubeController!.metadata.duration > Duration.zero) {
      _checkAndSyncRealDuration(_youtubeController!.metadata.duration);

      final posMs = value.position.inMilliseconds;
      final durMs = _youtubeController!.metadata.duration.inMilliseconds;
      if (_showResumePrompt ||
          (_savedResumePositionMs > 3000 &&
              posMs < 15000 &&
              !_resumePromptExplicitlyResolved)) {
        // Do NOT overwrite user's saved watch position with near-zero while waiting for resume decision!
      } else if (posMs >= durMs - 3000) {
        WatchHistoryService.savePosition(
          _currentLink.id,
          0,
          totalDurationMs: durMs,
          link: _currentLink,
          isTemp: widget.isTempPlayback,
        );
        if (widget.isTempPlayback) {
          RecentStreamService.updatePlaybackPosition(
            _currentLink.originalUrl,
            0,
            durMs,
          );
        }
      } else if (_lastSavedPosTime == null ||
          DateTime.now().difference(_lastSavedPosTime!).inSeconds >= 2) {
        _lastSavedPosTime = DateTime.now();
        WatchHistoryService.savePosition(
          _currentLink.id,
          posMs,
          totalDurationMs: durMs,
          link: _currentLink,
          isTemp: widget.isTempPlayback,
        );
        if (widget.isTempPlayback) {
          RecentStreamService.updatePlaybackPosition(
            _currentLink.originalUrl,
            posMs,
            durMs,
          );
        }
      }
    }

    // YouTube video completion
    if (value.playerState == PlayerState.ended && !_isAutoNextPending) {
      // Finished playback
    }
  }

  Future<void> _fetchAndParseQualities(String masterUrl) async {
    _parsedQualities.clear();
    _parsedQualities["Auto (Adaptive)"] = masterUrl;

    if (!masterUrl.toLowerCase().contains('.m3u8')) {
      return;
    }

    try {
      final Map<String, String> headers = {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36',
        'Accept': '*/*',
      };
      final origUrl = _currentLink.originalUrl;
      if (origUrl.isNotEmpty) {
        headers['Referer'] = origUrl;
        try {
          final uri = Uri.parse(origUrl);
          headers['Origin'] = '${uri.scheme}://${uri.host}';
        } catch (_) {}
      }

      if (_activeStreamHeaders != null && _activeStreamHeaders!.isNotEmpty) {
        headers.addAll(_activeStreamHeaders!);
      }

      final response = await http
          .get(Uri.parse(masterUrl), headers: headers)
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final body = response.body;
        final lines = body.split('\n');
        final baseUri = Uri.parse(masterUrl);

        for (int i = 0; i < lines.length - 1; i++) {
          final line = lines[i].trim();
          if (line.startsWith('#EXT-X-STREAM-INF:')) {
            String? label;
            final resMatch = RegExp(
              r'RESOLUTION=(\d+)x(\d+)',
              caseSensitive: false,
            ).firstMatch(line);
            if (resMatch != null) {
              final h = int.tryParse(resMatch.group(2)!) ?? 0;
              if (h >= 1080) {
                label = "1080p (Full HD)";
              } else if (h >= 720) {
                label = "720p (HD)";
              } else if (h >= 480) {
                label = "480p (SD)";
              } else {
                label = "${h}p";
              }
            } else {
              final nameMatch = RegExp(
                r'NAME="?([^",]+)"?',
                caseSensitive: false,
              ).firstMatch(line);
              if (nameMatch != null) {
                label = nameMatch.group(1);
              } else {
                final bwMatch = RegExp(
                  r'BANDWIDTH=(\d+)',
                  caseSensitive: false,
                ).firstMatch(line);
                if (bwMatch != null) {
                  final bw = int.tryParse(bwMatch.group(1)!) ?? 0;
                  if (bw > 3000000) {
                    label = "1080p (Full HD)";
                  } else if (bw > 1500000) {
                    label = "720p (HD)";
                  } else if (bw > 800000) {
                    label = "480p (SD)";
                  } else {
                    label = "360p (Data Saver)";
                  }
                }
              }
            }

            if (label != null && label.isNotEmpty) {
              // Get sub-playlist stream URL on next line
              for (int j = i + 1; j < lines.length; j++) {
                final subUrlLine = lines[j].trim();
                if (subUrlLine.isNotEmpty && !subUrlLine.startsWith('#')) {
                  String absoluteSubUrl = subUrlLine;
                  if (!subUrlLine.startsWith('http')) {
                    if (masterUrl.contains('url=')) {
                      final uri = Uri.parse(masterUrl);
                      final inner = uri.queryParameters['url'];
                      if (inner != null) {
                        final innerResolved = Uri.parse(
                          inner,
                        ).resolve(subUrlLine).toString();
                        absoluteSubUrl = masterUrl.replaceFirst(
                          inner,
                          Uri.encodeComponent(innerResolved),
                        );
                      } else {
                        absoluteSubUrl = baseUri.resolve(subUrlLine).toString();
                      }
                    } else {
                      absoluteSubUrl = baseUri.resolve(subUrlLine).toString();
                    }
                  }
                  _parsedQualities[label] = absoluteSubUrl;
                  break;
                }
              }
            }
          }
        }
      }
    } catch (_) {}
  }

  bool _isDiscoveringQualities = false;

  /// Non-blocking background worker to discover extra video qualities (1080p, 720p, etc.)
  /// while video playback is already running.
  Future<void> _discoverQualitiesInBackground(String masterUrl) async {
    if (_isDiscoveringQualities) return;
    _isDiscoveringQualities = true;

    try {
      final initialCount = _parsedQualities.length;
      await _fetchAndParseQualities(masterUrl);

      if (!mounted) {
        _isDiscoveringQualities = false;
        return;
      }

      if (_parsedQualities.length > initialCount) {
        setState(() {}); // refresh UI for quality picker

        final newQualities = _parsedQualities.keys
            .where((k) => k != "Auto (Adaptive)")
            .join(", ");

        if (newQualities.isNotEmpty) {
          _showInPlayerToast("✨ Qualities found: $newQualities");
        }
      }
    } catch (_) {
    } finally {
      _isDiscoveringQualities = false;
    }
  }

  /// Non-blocking background worker to discover FrameXTV resolutions, audio languages & subtitles
  /// while video is already playing seamlessly.
  void _discoverFrameXTVExtrasInBackground() {
    Future.microtask(() async {
      try {
        final tmdbId = _extractFrameXTVTmdbId();
        final isTv = _isFrameXTVSeries;
        final s = _currentFrameXTVSeasonNumber;
        final ep = _currentFrameXTVEpisodeNumber;

        if (tmdbId != null) {
          final res = await FrameXTVStreamExtractor.instance.resolveStream(
            serverId: FrameXTVStreamExtractor.defaultServer.id,
            mediaType: isTv ? 'tv' : 'movie',
            tmdbId: tmdbId,
            season: s,
            episode: ep,
            expectedTitle: _frameXtvExpectedTitle,
          );
          if (mounted && res.isDirectMedia) {
            HlsAudioTrack? hindiTrackToSwitch;
            setState(() {
              if (res.qualities != null && res.qualities!.isNotEmpty) {
                for (final entry in res.qualities!.entries) {
                  if (!entry.key.toLowerCase().contains('auto') &&
                      !entry.key.toLowerCase().contains('royal') &&
                      !entry.key.toLowerCase().contains('bravo') &&
                      !entry.key.toLowerCase().contains('echo') &&
                      !entry.key.toLowerCase().contains('foxtrot') &&
                      !entry.key.toLowerCase().contains('worker') &&
                      !entry.key.toLowerCase().contains('vps')) {
                    _parsedQualities[entry.key] = entry.value;
                  }
                }
              }
              if (res.audioTracks != null && res.audioTracks!.isNotEmpty) {
                _parsedAudioTracks.clear();
                for (final at in res.audioTracks!) {
                  _parsedAudioTracks.add(
                    HlsAudioTrack(
                      rawName: at.trackId ?? at.label,
                      displayName: at.label,
                      language: at.language,
                      uri: at.url,
                      isDefault: at.isDefault,
                    ),
                  );
                }
                _parsedAudioTracks.sort((a, b) {
                  final aHindi =
                      a.language.toLowerCase().contains('hin') ||
                      a.displayName.toLowerCase().contains('hindi');
                  final bHindi =
                      b.language.toLowerCase().contains('hin') ||
                      b.displayName.toLowerCase().contains('hindi');
                  if (aHindi && !bHindi) return -1;
                  if (!aHindi && bHindi) return 1;
                  return 0;
                });
                final defaultTrack = _parsedAudioTracks.firstWhere(
                  (t) => t.isDefault,
                  orElse: () => _parsedAudioTracks.first,
                );
                _selectedAudioTrack = defaultTrack.displayName;
                final foundHindi = _parsedAudioTracks.where((t) {
                  return t.language.toLowerCase().contains('hin') ||
                      t.displayName.toLowerCase().contains('hindi');
                }).firstOrNull;
                if (foundHindi != null &&
                    _activePlayingDirectUrl != foundHindi.uri) {
                  hindiTrackToSwitch = foundHindi;
                }
              }
              if (res.subtitles != null && res.subtitles!.isNotEmpty) {
                _parsedSubtitles.clear();
                _parsedSubtitles.addAll(res.subtitles!);
              }
            });
            final trackToSwitch = hindiTrackToSwitch;
            if (trackToSwitch != null) {
              _changeAudioTrack(trackToSwitch);
            }
            final streamToParse = _activePlayingDirectUrl ?? res.url;
            if (streamToParse.toLowerCase().contains('.m3u8')) {
              _discoverQualitiesInBackground(streamToParse);
            }
          }
        }
      } catch (e) {
        debugPrint("FrameXTV background discovery error: $e");
      }
    });
  }

  /// Whether a URL is a Pornhub CDN stream (phncdn.com)
  bool _isPhnCdn(String url) {
    final lower = url.toLowerCase();
    return lower.contains('phncdn.com') ||
        lower.contains('pornhub.com') ||
        lower.contains('pornhub.org');
  }

  /// Whether a URL is an xHamster CDN stream (xhcdn.com / xhpingcdn.com)
  bool _isXhCdn(String url) {
    final lower = url.toLowerCase();
    return lower.contains('xhcdn.com') ||
        lower.contains('xhpingcdn.com') ||
        lower.contains('xhamster') ||
        lower.contains('xhwide.com');
  }

  VideoPlayerController _createVideoController(
    String url, {
    bool forceHls = false,
  }) {
    String cleanUrl = UrlExtractorService.cleanUrl(url);
    if (cleanUrl.startsWith('/') ||
        cleanUrl.contains('127.0.0.1') ||
        cleanUrl.contains('localhost')) {
      cleanUrl = BackendExtractorService.sanitizeBackendUrl(
        cleanUrl,
        AppConstants.telegramStreamerUrl,
      );
    }
    if (cleanUrl.contains('.av1.')) {
      cleanUrl = cleanUrl.replaceAll('.av1.', '.h264.');
    }
    if (cleanUrl.contains('hv-h.phncdn.com') || cleanUrl.contains('://hv-')) {
      cleanUrl = cleanUrl
          .replaceAll('hv-h.phncdn.com', 'ev-h.phncdn.com')
          .replaceAll('://hv-', '://ev-');
    }
    final lowerUrl = cleanUrl.toLowerCase();
    final isMkv =
        lowerUrl.contains('.mkv') ||
        cleanUrl.contains('filename%3d%22') && lowerUrl.contains('.mkv') ||
        cleanUrl.contains('filename=') && lowerUrl.contains('.mkv');

    VideoFormat? formatHint;
    if (forceHls ||
        lowerUrl.contains('.m3u8') ||
        lowerUrl.contains('hls') ||
        lowerUrl.contains('mpegurl') ||
        lowerUrl.contains('rousav.tech') ||
        lowerUrl.contains('/gaiaflix-hls') ||
        lowerUrl.contains('fcxmb') ||
        lowerUrl.contains('hscow') ||
        lowerUrl.contains('fastcloud')) {
      formatHint = VideoFormat.hls;
    } else if (lowerUrl.contains('media.bin') ||
        lowerUrl.contains('/umbrella/media/') ||
        lowerUrl.endsWith('.bin')) {
      formatHint = VideoFormat.other;
    } else if (isMkv ||
        lowerUrl.contains('.mp4') ||
        lowerUrl.contains('films365') ||
        lowerUrl.contains('xstreamx')) {
      formatHint = VideoFormat.other;
    }

    final isProxiedWorker =
        cleanUrl.contains('workers.dev') ||
        cleanUrl.contains('surify.online') ||
        cleanUrl.contains('/proxy?url=');

    final Map<String, String> headers = {};
    if (isProxiedWorker) {
      headers['User-Agent'] =
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';
    } else {
      headers.addAll({
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
        'Accept': lowerUrl.contains('.mkv')
            ? 'video/x-matroska,video/webm,video/*;q=0.9,*/*;q=0.8'
            : 'video/mp4,video/*;q=0.9,*/*;q=0.8',
        'Accept-Encoding': 'identity',
        'Accept-Language': 'en-US,en;q=0.9',
        'Connection': 'keep-alive',
      });

      final bool isSignedDirectMedia =
          lowerUrl.contains('.r2.cloudflarestorage.com') ||
          lowerUrl.contains('x-amz-signature') ||
          lowerUrl.contains('googleusercontent.com');

      // Determine origin page for Referer
      final origUrl = _currentLink.originalUrl;
      String referer = isSignedDirectMedia ? '' : origUrl;
      String origin = '';
      try {
        final origUri = Uri.parse(origUrl);
        origin = '${origUri.scheme}://${origUri.host}';
        // For Pornhub CDN: Referer must be canonical https://www.pornhub.com/
        if (cleanUrl.contains('pvtcdn') ||
            cleanUrl.contains('desi49') ||
            origUrl.contains('desi49')) {
          referer = 'https://www.desi49.nl/';
          origin = 'https://www.desi49.nl';
        } else if (cleanUrl.contains('tnmr.org') ||
            cleanUrl.contains('luluvdo') ||
            cleanUrl.contains('luluvido') ||
            cleanUrl.contains('lulustream')) {
          referer = 'https://luluvido.com/';
          origin = 'https://luluvido.com';
        } else if (_isPhnCdn(cleanUrl)) {
          referer = 'https://www.pornhub.com/';
          origin = 'https://www.pornhub.com';
        } else if (_isXhCdn(cleanUrl)) {
          referer = 'https://xhwide.com/';
          origin = 'https://xhwide.com';
        } else if (cleanUrl.contains('pimpbunny') ||
            origUrl.contains('pimpbunny')) {
          referer = 'https://pimpbunny.com/';
          origin = 'https://pimpbunny.com';
        } else if (cleanUrl.contains('kiwi') ||
            cleanUrl.contains('hotpic') ||
            origUrl.contains('hotpic')) {
          referer = 'https://hotpic2.cc/';
          origin = 'https://hotpic2.cc';
        } else if (cleanUrl.contains('indiansexstories')) {
          referer = 'https://www.indiansexstories3.com/';
          origin = 'https://www.indiansexstories3.com';
        } else if (cleanUrl.contains('eporner') ||
            cleanUrl.contains('gvideo')) {
          referer = 'https://www.eporner.com/';
          origin = 'https://www.eporner.com';
        } else if (cleanUrl.contains('gaiaflix') ||
            origUrl.contains('gaiaflix') ||
            cleanUrl.contains('rousav')) {
          referer = 'https://gaiaflix.live/';
          origin = 'https://gaiaflix.live';
        } else if (cleanUrl.contains('vidlink') ||
            origUrl.contains('vidlink')) {
          referer = 'https://vidlink.pro/';
          origin = 'https://vidlink.pro';
        } else if (cleanUrl.contains('vidsrc') || origUrl.contains('vidsrc')) {
          referer = 'https://vidsrc.cc/';
          origin = 'https://vidsrc.cc';
        } else if (cleanUrl.contains('acek-cdn.com') ||
            cleanUrl.contains('hdstream')) {
          referer = origUrl.contains('/file/')
              ? origUrl.replaceAll('/file/', '/embed/')
              : '$origin/';
        } else if (cleanUrl.contains('hdm2') || cleanUrl.contains('hdmovie2')) {
          referer = 'https://hdm2.ink/';
        } else if (cleanUrl.contains('ok.ru') ||
            cleanUrl.contains('okcdn.ru')) {
          referer = 'https://ok.ru/';
          origin = 'https://ok.ru';
        } else if (cleanUrl.contains('molop.art') ||
            cleanUrl.contains('streamembed')) {
          referer = 'https://molop.art/';
          origin = 'https://molop.art';
        } else if (cleanUrl.contains('hubstream') ||
            cleanUrl.contains('luminaryvision') ||
            cleanUrl.contains('riverstonecreativehub')) {
          referer = 'https://hubstream.art/';
          origin = 'https://hubstream.art';
        } else if (cleanUrl.contains('pwthor') ||
            origUrl.contains('pwthor') ||
            cleanUrl.contains('penpencil') ||
            cleanUrl.contains('pw.live')) {
          referer = 'https://pwthor.live/study/batches';
          origin = 'https://pwthor.live';
          final activeToken =
              StudyKeyService.instance.keyInfoNotifier.value?.token ??
              StudyKeyService.defaultFallbackToken;
          headers['Cookie'] =
              'auth_token=$activeToken; key=$activeToken; token=$activeToken';
          headers['authorization'] = 'Bearer $activeToken';
        }
      } catch (_) {}

      // For KVS engine sites (e.g. freepornvideo.sex) or get_file URLs
      try {
        final streamUri = Uri.parse(cleanUrl);
        if (cleanUrl.contains('indiansexstories') ||
            streamUri.host.contains('indiansexstories')) {
          String targetHost = 'www.indiansexstories3.com';
          try {
            if (cleanUrl.contains('/proxy?url=')) {
              final rawTarget = Uri.decodeComponent(
                cleanUrl.split('/proxy?url=')[1].split('&')[0],
              );
              targetHost = Uri.parse(rawTarget).host;
            } else {
              targetHost = streamUri.host;
            }
          } catch (_) {
            targetHost = streamUri.host;
          }
          origin = 'https://$targetHost';
          referer = 'https://$targetHost/';
        } else if (cleanUrl.contains('/get_file/') ||
            streamUri.host.contains('freepornvideo')) {
          origin = 'https://${streamUri.host}';
          final vidMatch = RegExp(r'/(\d+)/(?:\1\.mp4)?').firstMatch(cleanUrl);
          if (vidMatch != null) {
            referer = 'https://${streamUri.host}/embed/${vidMatch.group(1)}/';
          } else if (origUrl.isNotEmpty && origUrl.startsWith('http')) {
            referer = origUrl;
          } else {
            referer = '$origin/';
          }
        }
      } catch (_) {}

      final isCloudStorage =
          cleanUrl.contains('cloudflarestorage.com') ||
          cleanUrl.contains('amazonaws.com') ||
          cleanUrl.contains('storage.googleapis.com') ||
          cleanUrl.contains('googleusercontent.com') ||
          cleanUrl.contains('video-downloads') ||
          cleanUrl.contains('hubdrive') ||
          cleanUrl.contains('hubcloud');

      final isTelegramStream =
          cleanUrl.contains('/stream/') ||
          cleanUrl.contains('tg-streamer') ||
          cleanUrl.contains('onrender.com/stream');

      // Our own same-host relay (/api/pb-stream) applies the CDN headers itself;
      // sending Referer/Cookie there is pointless and can confuse caches.
      final isSameHostRelay = cleanUrl.contains('/api/pb-stream');

      final isInstagram =
          cleanUrl.contains('instagram.com') ||
          cleanUrl.contains('cdninstagram.com');
      final isAdult =
          _isPhnCdn(cleanUrl) ||
          cleanUrl.contains('pornhub') ||
          cleanUrl.contains('phncdn') ||
          cleanUrl.contains('xvideos') ||
          cleanUrl.contains('xnxx') ||
          cleanUrl.contains('eporner') ||
          cleanUrl.contains('pimpbunny') ||
          cleanUrl.contains('pussyspace');

      if (isTelegramStream || isSameHostRelay) {
        headers.remove('Cookie');
        headers.remove('Referer');
        headers.remove('Origin');
      } else if (isInstagram) {
        headers['Referer'] = 'https://www.instagram.com/';
        headers['Origin'] = 'https://www.instagram.com';
      } else if (isAdult && !isCloudStorage) {
        headers['Cookie'] =
            'platform=pc; ageVerified=1; hasVisited=1; cookiesBannerSeen=1; accessAgeDisclaimerPH=1; RTA=1; age_verified=1; disclaimer=1; IS_MOBILE=0';
        if (_isPhnCdn(cleanUrl)) {
          headers['Referer'] = 'https://www.pornhub.com/';
          headers['Origin'] = 'https://www.pornhub.com';
        } else if (cleanUrl.contains('pussyspace')) {
          headers['Referer'] = 'https://www.pussyspace.com/';
          headers['Origin'] = 'https://www.pussyspace.com';
        } else if (cleanUrl.contains('pimpbunny') ||
            origUrl.contains('pimpbunny')) {
          // PimpBunny CDN only accepts the site root as Referer. Embed/page
          // referers (e.g. /embed/<id>/, /videos/<slug>/) return 403.
          headers['Referer'] = 'https://pimpbunny.com/';
          headers['Origin'] = 'https://pimpbunny.com';
        } else if (referer.isNotEmpty) {
          headers['Referer'] = referer;
          if (origin.isNotEmpty) headers['Origin'] = origin;
        }
      } else if (referer.isNotEmpty) {
        headers['Referer'] = referer;
        if (origin.isNotEmpty) headers['Origin'] = origin;
      }
    }

    final Map<String, String> finalHeaders = Map.from(headers);

    // ⚡ HotPic & Kiwi CDN anti-hotlinking headers
    if (DomainResolverService.isHotPicUrl(cleanUrl) ||
        cleanUrl.contains('kiwi') ||
        cleanUrl.contains('hotpic') ||
        DomainResolverService.isHotPicUrl(_currentLink.originalUrl)) {
      finalHeaders['Referer'] = 'https://hotpic2.cc/';
      finalHeaders['Origin'] = 'https://hotpic2.cc';
    }

    // ⚡ FrameXTV CDN anti-hotlinking headers (Strictly requires Referer: https://framextv.cc/)
    final isFrameXStream =
        _isFrameXTVMedia ||
        cleanUrl.contains('dragonballzfans') ||
        cleanUrl.contains('fcxmb') ||
        cleanUrl.contains('films365') ||
        cleanUrl.contains('vdrk.site') ||
        cleanUrl.contains('framextv') ||
        cleanUrl.contains('hybrows') ||
        cleanUrl.contains('streamin.one');

    if (isFrameXStream) {
      if (!cleanUrl.contains('workers.dev') &&
          !cleanUrl.contains('origin=') &&
          !cleanUrl.contains('ref=')) {
        finalHeaders['Referer'] = 'https://framextv.cc/';
        finalHeaders['Origin'] = 'https://framextv.cc';
      }
      finalHeaders['User-Agent'] =
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';
    }

    // ⚡ Critical: Strip Referer/Origin/Cookie on Cloudflare R2 / S3 Presigned URLs & Google CDN
    // AWS SigV4 signed URLs & Google User Content reject or break HTTP Range seek requests if extra Referer headers are sent.
    final isR2orS3 =
        cleanUrl.contains('.r2.cloudflarestorage.com') ||
        cleanUrl.contains('X-Amz-Signature') ||
        cleanUrl.contains('amazonaws.com') ||
        cleanUrl.contains('storage.googleapis.com') ||
        cleanUrl.contains('googleusercontent.com') ||
        cleanUrl.contains('video-downloads');

    if (isR2orS3) {
      finalHeaders.remove('Referer');
      finalHeaders.remove('Origin');
      finalHeaders.remove('Cookie');
    }

    if (!cleanUrl.startsWith('http://') && !cleanUrl.startsWith('https://')) {
      final localFile = File(
        cleanUrl.startsWith('file://')
            ? Uri.parse(cleanUrl).toFilePath()
            : cleanUrl,
      );
      if (localFile.existsSync()) {
        return VideoPlayerController.file(
          localFile,
          videoPlayerOptions: VideoPlayerOptions(
            allowBackgroundPlayback: PlaybackSettingsService.backgroundPlay,
            mixWithOthers: true,
          ),
        );
      }
    }

    return VideoPlayerController.networkUrl(
      Uri.parse(cleanUrl),
      formatHint: formatHint,
      httpHeaders: finalHeaders.isNotEmpty ? finalHeaders : const {},
      videoPlayerOptions: VideoPlayerOptions(
        allowBackgroundPlayback: PlaybackSettingsService.backgroundPlay,
        mixWithOthers: true,
      ),
    );
  }

  Widget _buildAppChewieControls({ChewieController? chewieController}) {
    final hasPrev = _playlistIndex > 0;
    final hasNext =
        _hasNextVideo() ||
        _playlist.length > 1 ||
        _isFrameXTVMedia ||
        _isPimpbunnyLink ||
        _currentLink.id.contains('hotpic') ||
        _currentLink.id.startsWith('kb_');

    return AppChewieControls(
      chewieController: chewieController,
      hasPrevious: hasPrev,
      hasNext: hasNext,
      onPrevious: hasPrev ? () => _playAtIndex(_playlistIndex - 1) : null,
      onNext: hasNext ? _playNext : null,
      isAutoPlayNext: PlaybackSettingsService.autoPlayNext,
      onToggleAutoPlayNext: () {
        _showInPlayerToast(
          PlaybackSettingsService.autoPlayNext
              ? "AutoPlay Next: ON ⚡"
              : "AutoPlay Next: OFF",
        );
      },
      onOptionsPressed: () => _showPlayerSettingsModal(context),
      fallbackDuration: _effectiveTotalDuration,
      currentQuality: _selectedQuality,
      currentSpeed: _currentPlaybackSpeed,
      onSpeedPressed: () => _showSpeedSelector(context),
      onQualityPressed: _parsedQualities.isNotEmpty
          ? () => _showQualitySelector(context)
          : null,
      onSeekRequested: (target, totalDur) => _safeSeekTo(target, totalDur),
      onPipPressed: () async {
        final ok = await PipService.enterPip();
        if (!ok) {
          _showInPlayerToast("PiP mode not supported on this device");
        }
      },
      serverNotifier: _isFrameXTVMedia ? _frameXtvActiveServerNotifier : null,
      serverName: _isFrameXTVMedia
          ? (_frameXtvActiveServer ??
                FrameXTVStreamExtractor.defaultServer.name)
          : null,
      onServerPressed: _isFrameXTVMedia
          ? () => _showFrameXTVServerSelector(context)
          : null,
    );
  }

  /// Creates a unified ChewieController with systematic YouTube custom controls
  ChewieController _createChewieController(
    VideoPlayerController controller, {
    Duration? startAt,
    bool autoPlay = true,
  }) {
    return ChewieController(
      videoPlayerController: controller,
      aspectRatio: null,
      autoPlay: autoPlay,
      startAt: startAt,
      looping: false,
      allowFullScreen: true,
      allowedScreenSleep: false,
      allowPlaybackSpeedChanging: true,
      customControls: _buildAppChewieControls(),
      deviceOrientationsOnEnterFullScreen: null,
      deviceOrientationsAfterFullScreen: const [DeviceOrientation.portraitUp],
      routePageBuilder:
          (context, animation, secondaryAnimation, controllerProvider) {
            return _buildFullScreenRoute(
              context,
              controller,
              animation: animation,
            );
          },
      bufferingBuilder: (context) => Center(
        child: CircularProgressIndicator(
          strokeWidth: 3.0,
          valueColor: AlwaysStoppedAnimation<Color>(AppColors.primaryLight),
        ),
      ),
      materialProgressColors: ChewieProgressColors(
        playedColor: AppColors.primary,
        handleColor: AppColors.primaryLight,
        backgroundColor: Colors.white24,
        bufferedColor: AppColors.primaryLight.withValues(alpha: 0.4),
      ),
    );
  }

  /// Deep resolve HD quality and switch playback seamlessly from the current timestamp
  Future<void> _changeHdQuality(
    HdQualityOption option, {
    String? targetServerUrl,
  }) async {
    final currentPos = _videoPlayerController?.value.position ?? Duration.zero;

    setState(() {
      _selectedQuality = option.quality;
      _isInitializing = true;
      _errorMessage = null;
      _statusMessage =
          "Switching to ${option.quality}...\nResolving high-speed stream";
    });

    _prepareForControllerSwitch();
    _disposeControllers();

    try {
      final hdService = HdMoviesService.instance;
      final epLabel = _currentHdEpisode != null
          ? " - ${_currentHdEpisode!.title}"
          : "";
      final targetTitle =
          "${_currentHdMediaItem?.cleanTitle ?? _currentLink.title}$epLabel (${option.quality})";

      final targetUrl = (targetServerUrl != null && targetServerUrl.isNotEmpty)
          ? targetServerUrl
          : option.url;

      final resolvedUrl = await hdService.resolvePlayableStreamUrl(
        targetUrl,
        title: targetTitle,
        serverUrls: option.serverUrls,
      );

      if (resolvedUrl == null || resolvedUrl.isEmpty) {
        throw Exception(
          "Could not resolve streaming link for ${option.quality}",
        );
      }

      final isHlsStream =
          resolvedUrl.toLowerCase().contains('.m3u8') ||
          resolvedUrl.toLowerCase().contains('hls') ||
          resolvedUrl.toLowerCase().contains('mpegurl');

      final controller = _createVideoController(
        resolvedUrl,
        forceHls: isHlsStream,
      );
      controller.addListener(_onVideoUpdate);
      await controller.initialize();

      _currentPlaybackSpeed = PlaybackSettingsService.preferredPlaybackSpeed;
      if ((_currentPlaybackSpeed - 1.0).abs() > 0.01) {
        controller.setPlaybackSpeed(_currentPlaybackSpeed);
      }

      final chewie = _createChewieController(controller, startAt: currentPos);

      if (mounted) {
        setState(() {
          _isYouTube = false;
          _activePlayingDirectUrl = resolvedUrl;
          _videoPlayerController = controller;
          _chewieController = chewie;
          _isInitializing = false;
        });
        if (controller.value.isInitialized &&
            controller.value.duration > Duration.zero) {
          _checkAndSyncRealDuration(controller.value.duration);
        }
        _showInPlayerToast("🎬 Quality set to: ${option.quality}");
        _restoreFullScreenIfNeeded();
        if (_pendingResumeSeekTarget != null &&
            controller.value.isInitialized) {
          final target = _pendingResumeSeekTarget!;
          _pendingResumeSeekTarget = null;
          _safeSeekTo(target);
          controller.play();
        }
        _maybeShowResumePrompt();
      }
    } catch (e) {
      debugPrint("_changeHdQuality error: $e");
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _errorMessage = "Failed to switch quality to ${option.quality}.";
        });
        _showInPlayerToast(
          "ÃƒÂ¢Ã…Â¡Ã‚Â ÃƒÂ¯Ã‚Â¸Ã‚Â Failed to switch quality. Restoring playback.",
        );
      }
      _initializePlayer();
    }
  }

  Future<void> _changeVegaQuality(String label, String url) async {
    if (_selectedQuality == label) return;
    final currentPos = _isYouTube
        ? (_youtubeController?.value.position ?? Duration.zero)
        : (_videoPlayerController?.value.position ?? Duration.zero);

    setState(() {
      _selectedQuality = label;
      _isInitializing = true;
      _errorMessage = null;
      _statusMessage = "Switching to $label...\nResolving Fast 10Gbps Server";
    });

    _prepareForControllerSwitch();
    _disposeControllers();

    try {
      final targetUrl = _parsedQualities[label] ?? url;
      final resolvedUrl = await VegaMoviesService.instance
          .resolvePlayableStreamUrl(
            targetUrl,
            title: "${_currentLink.title} ($label)",
          );

      if (resolvedUrl == null || resolvedUrl.isEmpty) {
        throw Exception("Could not resolve streaming link for $label");
      }

      final isHlsStream =
          resolvedUrl.toLowerCase().contains('.m3u8') ||
          resolvedUrl.toLowerCase().contains('hls') ||
          resolvedUrl.toLowerCase().contains('mpegurl');

      final controller = _createVideoController(
        resolvedUrl,
        forceHls: isHlsStream,
      );
      controller.addListener(_onVideoUpdate);
      await controller.initialize();

      _currentPlaybackSpeed = PlaybackSettingsService.preferredPlaybackSpeed;
      if ((_currentPlaybackSpeed - 1.0).abs() > 0.01) {
        controller.setPlaybackSpeed(_currentPlaybackSpeed);
      }

      final chewie = _createChewieController(controller, startAt: currentPos);

      if (mounted) {
        setState(() {
          _isYouTube = false;
          _activePlayingDirectUrl = resolvedUrl;
          _videoPlayerController = controller;
          _chewieController = chewie;
          _isInitializing = false;
        });
        if (controller.value.isInitialized &&
            controller.value.duration > Duration.zero) {
          _checkAndSyncRealDuration(controller.value.duration);
        }
        _showInPlayerToast("🎬 Quality set to: $label");
        _restoreFullScreenIfNeeded();
        if (_pendingResumeSeekTarget != null &&
            controller.value.isInitialized) {
          final target = _pendingResumeSeekTarget!;
          _pendingResumeSeekTarget = null;
          _safeSeekTo(target);
          controller.play();
        }
        _maybeShowResumePrompt();
      }
    } catch (e) {
      debugPrint("_changeVegaQuality error: $e");
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _errorMessage = "Failed to switch quality to $label.";
        });
        _showInPlayerToast(
          "ÃƒÂ¢Ã…Â¡Ã‚Â ÃƒÂ¯Ã‚Â¸Ã‚Â Failed to switch quality. Restoring playback.",
        );
      }
      _initializePlayer();
    }
  }

  Future<void> _changeQuality(String label, String url) async {
    // Intercept HDHub quality switch
    if (_currentHdMediaItem != null || _currentLink.id.startsWith("hd_")) {
      final availableHd =
          _currentHdEpisode != null && _currentHdEpisode!.qualities.isNotEmpty
          ? _currentHdEpisode!.qualities
          : (_currentHdMediaItem != null
                ? _currentHdMediaItem!.qualities
                : <HdQualityOption>[]);
      final match = availableHd
          .where(
            (q) =>
                q.quality.toLowerCase() == label.toLowerCase() || q.url == url,
          )
          .firstOrNull;
      if (match != null) {
        await _changeHdQuality(match);
        return;
      }
    }

    // Intercept VegaMovies quality switch
    final isVegaLink =
        _currentLink.id.startsWith("vm_") ||
        _currentLink.category.toLowerCase().contains("vegamovie") ||
        _currentLink.originalUrl.contains("nexdrive") ||
        _currentLink.originalUrl.contains("fast-dl") ||
        _currentLink.originalUrl.contains("vegamoviess");
    if (isVegaLink) {
      await _changeVegaQuality(label, url);
      return;
    }
    if (_selectedQuality == label) return;

    final currentPosition = _isYouTube
        ? (_youtubeController?.value.position ?? Duration.zero)
        : (_videoPlayerController?.value.position ?? Duration.zero);

    setState(() {
      _selectedQuality = label;
      _isInitializing = true;
      _errorMessage = null;
      _statusMessage = "Switching quality to $label...";
    });

    // If switching back to YouTube Auto Adaptive player
    final ytId = YoutubePlayer.convertUrlToId(_currentLink.originalUrl);
    if (label == "Auto (Adaptive)" && ytId != null && ytId.isNotEmpty) {
      if (!kIsWeb && Platform.isWindows) {
        final stream = _parsedQualities.values.firstWhere(
          (u) => u.startsWith('http'),
          orElse: () => '',
        );
        if (stream.isNotEmpty) {
          _prepareForControllerSwitch();
          _disposeControllers();
          _tryPlay(stream);
          return;
        }
      } else {
        _prepareForControllerSwitch();
        _disposeControllers();
        _initYouTubePlayer(ytId);
        return;
      }
    }

    _prepareForControllerSwitch();
    _disposeControllers();

    // Intercept PimpBunny quality switch to ensure reliable same-host relay stream
    String effectiveQualityUrl = url;
    if (_isPimpbunnyLink && !effectiveQualityUrl.contains('/api/pb-stream')) {
      effectiveQualityUrl = BackendExtractorService.buildPimpBunnyRelayUrl(
        _currentLink.originalUrl,
        quality: label,
      );
    }

    try {
      final isHlsStream =
          effectiveQualityUrl.toLowerCase().contains('.m3u8') ||
          effectiveQualityUrl.toLowerCase().contains('hls') ||
          effectiveQualityUrl.toLowerCase().contains('mpegurl');
      final controller = _createVideoController(
        effectiveQualityUrl,
        forceHls: isHlsStream,
      );

      controller.addListener(_onVideoUpdate);
      await controller.initialize();

      _currentPlaybackSpeed = PlaybackSettingsService.preferredPlaybackSpeed;
      if ((_currentPlaybackSpeed - 1.0).abs() > 0.01) {
        controller.setPlaybackSpeed(_currentPlaybackSpeed);
      }

      final chewie = _createChewieController(
        controller,
        startAt: currentPosition,
      );

      if (mounted) {
        setState(() {
          _isYouTube = false;
          _activePlayingDirectUrl = effectiveQualityUrl;
          _videoPlayerController = controller;
          _chewieController = chewie;
          _isInitializing = false;
        });
        if (controller.value.isInitialized &&
            controller.value.duration > Duration.zero) {
          _checkAndSyncRealDuration(controller.value.duration);
        }
        _showInPlayerToast("🎬 Quality set to: $label");
        _restoreFullScreenIfNeeded();
        if (_pendingResumeSeekTarget != null &&
            controller.value.isInitialized) {
          final target = _pendingResumeSeekTarget!;
          _pendingResumeSeekTarget = null;
          _safeSeekTo(target);
          controller.play();
        }
        _maybeShowResumePrompt();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _errorMessage = "Failed to switch quality to $label. Falling back.";
        });
      }
      _initializePlayer();
    }
  }

  // ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ Try playing a direct URL with Chewie ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬
  /// Initializes a [VideoPlayerController] without leaking an unhandled
  /// platform exception.
  ///
  /// `initialize()` is raced against [timeout]. When the timeout wins, the
  /// original future still completes later with a `PlatformException`
  /// ("Failed to open `<url>`") that has no listener attached, which surfaces in
  /// logcat as an unhandled VM exception. Attaching an error handler to the raw
  /// future keeps that late failure swallowed while the timeout result is what
  /// the caller actually sees.
  Future<bool> _initializeSafely(
    VideoPlayerController controller,
    Duration timeout,
  ) async {
    final initFuture = controller.initialize();
    unawaited(initFuture.then<void>((_) {}, onError: (Object _) {}));
    try {
      await initFuture.timeout(timeout);
      return !controller.value.hasError;
    } catch (_) {
      return false;
    }
  }

  bool get _isPimpbunnyLink =>
      _currentLink.id.startsWith('pimpbunny_') ||
      _currentLink.category.toLowerCase().contains('pimpbunny') ||
      UrlExtractorService.isPimpbunnyUrl(_currentLink.originalUrl);

  /// Resolves (and caches) the same-host relay URL for the current PimpBunny
  /// page. Returns null when the backend is unreachable or has no relay route
  /// (e.g. an older deployment).
  ///
  /// PimpBunny's `v-acctoken` is bound to the IP that fetched the watch page,
  /// so the Go same-host relay is the *only* reliable fallback when direct
  /// CDN playback gets 403. Render free-tier backends spin down after
  /// inactivity, so we warm up the backend with a health check and retry once
  /// before giving up.
  Future<String?> _resolvePimpbunnyRelay({bool force = false}) async {
    final page = _currentLink.originalUrl;
    if (!force &&
        _pbRelayUrl != null &&
        _pbRelayUrl!.isNotEmpty &&
        _pbRelayPageUrl == page) {
      return _pbRelayUrl;
    }

    // Check PimpbunnyService cache
    final cached = PimpbunnyService.instance.cachedRelayUrl(page);
    if (!force && cached != null && cached.isNotEmpty) {
      _pbRelayUrl = cached;
      _pbRelayPageUrl = page;
      return cached;
    }

    // Warm up the Go backend non-blockingly in background
    unawaited(BackendExtractorService.checkHealth().catchError((_) => false));

    int attempts = 0;
    while (attempts < 2) {
      attempts++;
      try {
        final res = await BackendExtractorService.extractPimpBunnyRelay(
          page,
          forceRefresh: force || attempts > 1,
        ).timeout(const Duration(seconds: 15));
        final relay = res.relayUrl;
        if (res.success && relay != null && relay.isNotEmpty) {
          _pbRelayUrl = relay;
          _pbRelayPageUrl = page;
          if (res.relayQualities != null && res.relayQualities!.isNotEmpty) {
            _parsedQualities.clear();
            _parsedQualities.addAll(res.relayQualities!);
          }
          return relay;
        }
        debugPrint(
          'PimpBunny relay unavailable (attempt $attempts): ${res.message}',
        );
      } catch (e) {
        debugPrint('PimpBunny relay resolve failed (attempt $attempts): $e');
      }
      if (attempts < 2) {
        await Future.delayed(const Duration(milliseconds: 800));
      }
    }

    // Fallback: build relay URL directly so the player can always stream reliably
    final directRelay = BackendExtractorService.buildPimpBunnyRelayUrl(page);
    _pbRelayUrl = directRelay;
    _pbRelayPageUrl = page;
    return directRelay;
  }

  Future<bool> _tryPlay(
    String url, {
    Duration? startAtPosition,
    bool isCachedAttempt = false,
  }) async {
    _disposeControllers();
    String effectiveUrl = url.trim();

    // Unwrap recursive proxy wrappers only (do NOT strip deliberate proxies for IP/referer-bound CDNs)
    while (effectiveUrl.contains('/api/proxy?url=') &&
        (effectiveUrl.indexOf('/api/proxy?url=') !=
            effectiveUrl.lastIndexOf('/api/proxy?url='))) {
      try {
        final uri = Uri.parse(effectiveUrl);
        final inner = uri.queryParameters['url'];
        if (inner != null && inner.isNotEmpty && inner != effectiveUrl) {
          effectiveUrl = inner.trim();
        } else {
          break;
        }
      } catch (_) {
        break;
      }
    }
    if (effectiveUrl.contains('.av1.')) {
      effectiveUrl = effectiveUrl.replaceAll('.av1.', '.h264.');
    }

    // Unwrap PimpBunny streams that older builds saved wrapped in our own CF
    // Worker proxy. PimpBunny's CDN returns 403 to Cloudflare egress, so these
    // must always be requested directly (with the site Referer).
    if (effectiveUrl.contains('surify.online/proxy?url=')) {
      try {
        final inner = Uri.parse(effectiveUrl).queryParameters['url'];
        if (inner != null && inner.toLowerCase().contains('pimpbunny')) {
          effectiveUrl = inner.trim();
        }
      } catch (_) {}
    }
    if (effectiveUrl.contains('hv-h.phncdn.com') ||
        effectiveUrl.contains('://hv-')) {
      effectiveUrl = effectiveUrl
          .replaceAll('hv-h.phncdn.com', 'ev-h.phncdn.com')
          .replaceAll('://hv-', '://ev-');
    }

    // ÃƒÂ°Ã…Â¸Ã¢â‚¬ÂÃ¢â‚¬â„¢ Pornhub CF Worker Hard Gate \u2014 ALWAYS route phncdn/pornhub CDN streams
    // through the Cloudflare Worker proxy, regardless of how we got here.
    // This is the final safety net that guarantees 0 direct CDN exposure and avoids 470 IP blocks.
    final lowerEffectiveUrl = effectiveUrl.toLowerCase();
    if ((lowerEffectiveUrl.contains('phncdn.com') ||
            lowerEffectiveUrl.contains('pornhub.com')) &&
        !lowerEffectiveUrl.contains('workers.dev') &&
        !lowerEffectiveUrl.contains('surify.online')) {
      effectiveUrl =
          '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(effectiveUrl)}&referer=${Uri.encodeComponent('https://www.pornhub.com/')}';
      debugPrint(
        'ÃƒÂ°Ã…Â¸Ã¢â‚¬ÂÃ¢â‚¬â„¢ PH CF-Gate: Wrapped stream through Cloudflare Worker',
      );
    }

    // ÃƒÂ°Ã…Â¸Ã¢â‚¬ÂÃ¢â‚¬â„¢ IndianSexStories CF Worker Hard Gate
    if (lowerEffectiveUrl.contains('indiansexstories') &&
        !lowerEffectiveUrl.contains('workers.dev') &&
        !lowerEffectiveUrl.contains('surify.online')) {
      try {
        final host = Uri.parse(effectiveUrl).host;
        effectiveUrl =
            '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(effectiveUrl)}&referer=${Uri.encodeComponent('https://$host/')}';
        debugPrint(
          'ÃƒÂ°Ã…Â¸Ã¢â‚¬ÂÃ¢â‚¬â„¢ IndianSexStories CF-Gate: Wrapped stream through Cloudflare Worker',
        );
      } catch (_) {}
    }

    // ÃƒÂ°Ã…Â¸Ã¢â‚¬ÂÃ¢â‚¬â„¢ Eporner CF Worker Hard Gate \u2014 ALWAYS route eporner CDN streams
    // through Cloudflare Worker proxy to bypass ISP DNS sinkholing in India.
    if ((lowerEffectiveUrl.contains('eporner') ||
            lowerEffectiveUrl.contains('gvideo')) &&
        !lowerEffectiveUrl.contains('workers.dev') &&
        !lowerEffectiveUrl.contains('surify.online')) {
      effectiveUrl =
          '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(effectiveUrl)}&referer=${Uri.encodeComponent('https://www.eporner.com/')}';
      debugPrint(
        'ÃƒÂ°Ã…Â¸"Ã¢â‚¬â„¢ Eporner CF-Gate: Wrapped stream through Cloudflare Worker',
      );
    }

    // Ã¢Å¡Â Ã¯Â¸Â PimpBunny: DO NOT proxy /get_file/ streams through the Cloudflare Worker.
    // PimpBunny's CDN explicitly rejects Cloudflare egress IPs (HTTP 403 with an
    // empty body), so wrapping the URL guarantees a playback failure. The stream
    // works fine when requested directly with `Referer: https://pimpbunny.com/`
    // (verified: 206 Partial Content). `_createVideoController` already attaches
    // the correct Referer/Origin for pimpbunny URLs, so we play the URL as-is.
    // If the domain is DNS-blocked locally, the generic Cloudflare/Go proxy
    // retries further below still apply as a last resort.

    // Ã°Å¸â€â€™ xHamster CF Worker Hard Gate Ã¢â‚¬â€ ALWAYS route xhcdn/xhpingcdn streams
    // through Cloudflare Worker proxy to bypass ISP DNS sinkholing in India.
    if ((lowerEffectiveUrl.contains('xhcdn.com') ||
            lowerEffectiveUrl.contains('xhpingcdn.com') ||
            lowerEffectiveUrl.contains('xhamster') ||
            lowerEffectiveUrl.contains('xhwide')) &&
        !lowerEffectiveUrl.contains('workers.dev') &&
        !lowerEffectiveUrl.contains('surify.online')) {
      String rawTarget = effectiveUrl;
      while (rawTarget.contains('/api/proxy?url=') ||
          rawTarget.contains('/proxy?url=')) {
        try {
          final uri = Uri.parse(rawTarget);
          final inner = uri.queryParameters['url'];
          if (inner != null && inner.isNotEmpty && inner != rawTarget) {
            rawTarget = inner.trim();
          } else {
            break;
          }
        } catch (_) {
          break;
        }
      }
      if (rawTarget.contains('_TPL_.')) {
        rawTarget = rawTarget.replaceAll('_TPL_.', '720p.');
      }
      effectiveUrl =
          '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(rawTarget)}&referer=${Uri.encodeComponent("https://xhwide.com/")}';
      debugPrint(
        'Ã°Å¸â€â€™ xHamster CF-Gate: Wrapped stream through Cloudflare Worker',
      );
    }

    // Ã°Å¸â€â€™ HotPic & Kiwi CDN CF Worker Hard Gate Ã¢â‚¬â€ ALWAYS route kiwi/hotpic CDN media
    // streams through Cloudflare Worker proxy to eliminate severe ISP throttling,
    // connection stalls, and high latency routing in India.
    if ((lowerEffectiveUrl.contains('kiwi') ||
            lowerEffectiveUrl.contains('hotpic')) &&
        (lowerEffectiveUrl.contains('.space') ||
            lowerEffectiveUrl.contains('/uploads/') ||
            lowerEffectiveUrl.contains('/videos/')) &&
        !lowerEffectiveUrl.contains('workers.dev') &&
        !lowerEffectiveUrl.contains('surify.online') &&
        !lowerEffectiveUrl.contains('/proxy?url=')) {
      effectiveUrl =
          '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(effectiveUrl)}&referer=${Uri.encodeComponent('https://hotpic2.cc/')}';
      debugPrint(
        'Ã°Å¸â€â€™ HotPic/Kiwi CF-Gate: Wrapped stream through Cloudflare Worker',
      );
    }

    // Ã°Å¸â€â€™ Desi49 / Pvtcdn CF Worker Hard Gate Ã¢â‚¬â€ ALWAYS route pvtcdn/desi49 CDN media
    // streams through Cloudflare Worker proxy to eliminate severe ISP throttling,
    // 403 hotlink blocks, and enable instant byte-range buffering.
    if ((lowerEffectiveUrl.contains('pvtcdn') ||
            lowerEffectiveUrl.contains('desi49')) &&
        (lowerEffectiveUrl.contains('.mp4') ||
            lowerEffectiveUrl.contains('.m3u8')) &&
        !lowerEffectiveUrl.contains('workers.dev') &&
        !lowerEffectiveUrl.contains('surify.online') &&
        !lowerEffectiveUrl.contains('/proxy?url=')) {
      effectiveUrl =
          '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(effectiveUrl)}&referer=${Uri.encodeComponent('https://www.desi49.nl/')}';
      debugPrint(
        'Ã°Å¸â€â€™ Desi49/Pvtcdn CF-Gate: Wrapped stream through Cloudflare Worker',
      );
    }

    if (!_parsedQualities.containsKey("Auto (Adaptive)")) {
      _parsedQualities["Auto (Adaptive)"] = effectiveUrl;
    }

    final cleanUrl = UrlExtractorService.cleanUrl(effectiveUrl);

    try {
      bool isControllerBroken(VideoPlayerController c) =>
          !c.value.isInitialized || c.value.hasError;

      // 1. Direct Play - smart timeout based on stream source type
      // Desi49/pvtcdn are reliable direct CDN streams - use 8s to fail fast
      final bool isLargeMedia =
          lowerEffectiveUrl.contains('.r2.cloudflarestorage.com') ||
          lowerEffectiveUrl.contains('.mkv') ||
          lowerEffectiveUrl.contains('x-amz-signature');
      final bool isTubeProxiedStream =
          lowerEffectiveUrl.contains('phncdn') ||
          lowerEffectiveUrl.contains('pornhub') ||
          lowerEffectiveUrl.contains('xhcdn') ||
          lowerEffectiveUrl.contains('xhamster') ||
          lowerEffectiveUrl.contains('xhwide');
      final bool isFastCdnStream =
          !isTubeProxiedStream &&
          (lowerEffectiveUrl.contains('pb-stream') ||
              lowerEffectiveUrl.contains('pvtcdn') ||
              lowerEffectiveUrl.contains('desi49') ||
              lowerEffectiveUrl.contains('luluvido') ||
              lowerEffectiveUrl.contains('tnmr.org') ||
              lowerEffectiveUrl.contains('.mp4'));
      final directTimeout = isCachedAttempt
          ? const Duration(seconds: 4)
          : isLargeMedia
          ? const Duration(seconds: 18)
          : isTubeProxiedStream
          ? const Duration(seconds: 22)
          : isFastCdnStream
          ? const Duration(seconds: 8)
          : const Duration(seconds: 14);
      VideoPlayerController controller = _createVideoController(effectiveUrl);

      bool initFailed = false;
      try {
        initFailed = !await _initializeSafely(controller, directTimeout);
      } catch (_) {
        initFailed = true;
      }

      if (_isDisposed || !mounted) {
        try {
          controller.dispose();
        } catch (_) {}
        return false;
      }

      // If cached attempt failed on first try, fail fast so fresh URL extraction can run immediately
      if (isCachedAttempt && (initFailed || isControllerBroken(controller))) {
        try {
          controller.dispose();
        } catch (_) {}
        return false;
      }

      // 2. Retry with explicit HLS format hint ONLY if URL is an HLS stream (avoid delay on MP4/MKV)
      if ((initFailed || isControllerBroken(controller)) &&
          (effectiveUrl.contains('.m3u8') || effectiveUrl.contains('/hls/'))) {
        try {
          controller.dispose();
        } catch (_) {}
        controller = _createVideoController(effectiveUrl, forceHls: true);
        initFailed = false;
        try {
          initFailed = !await _initializeSafely(
            controller,
            const Duration(seconds: 8),
          );
        } catch (_) {
          initFailed = true;
        }

        if (_isDisposed || !mounted) {
          try {
            controller.dispose();
          } catch (_) {}
          return false;
        }
      }

      // 3. Auto-retry with Cloudflare Worker Streaming Proxy first (Universal CORS bypass, HLS token & referer propagation)
      //    Skipped for PimpBunny: its CDN always answers Cloudflare egress with 403,
      //    so we jump straight to the Go proxy / fresh re-extraction instead.
      if ((initFailed || isControllerBroken(controller)) &&
          !isLargeMedia &&
          !cleanUrl.contains('pimpbunny') &&
          !cleanUrl.contains('workers.dev') &&
          !cleanUrl.contains('surify.online') &&
          !cleanUrl.contains('/proxy?url=')) {
        try {
          controller.dispose();
        } catch (_) {}

        final String? ref =
            (cleanUrl.contains('kiwi') || cleanUrl.contains('hotpic'))
            ? 'https://hotpic2.cc/'
            : (_activeStreamHeaders?['Referer'] ??
                  (_currentLink.originalUrl.startsWith('http')
                      ? _currentLink.originalUrl
                      : null));

        final String cfProxyUrl;
        if (_isPhnCdn(cleanUrl)) {
          cfProxyUrl =
              '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(cleanUrl)}&referer=${Uri.encodeComponent('https://www.pornhub.com/')}';
        } else if (cleanUrl.contains('kiwi') || cleanUrl.contains('hotpic')) {
          cfProxyUrl =
              '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(cleanUrl)}&referer=${Uri.encodeComponent('https://hotpic2.cc/')}';
        } else if (ref != null && ref.isNotEmpty) {
          cfProxyUrl =
              '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(cleanUrl)}&referer=${Uri.encodeComponent(ref)}';
        } else {
          cfProxyUrl =
              '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(cleanUrl)}';
        }

        debugPrint(
          "⚡ Direct playback failed, retrying via Cloudflare Worker Proxy: $cfProxyUrl",
        );
        initFailed = false;
        try {
          controller = _createVideoController(cfProxyUrl);
          initFailed = !await _initializeSafely(
            controller,
            const Duration(seconds: 15),
          );
        } catch (_) {
          initFailed = true;
        }
        if (_isDisposed || !mounted) {
          try {
            controller.dispose();
          } catch (_) {}
          return false;
        }
      }

      // 4. Auto-retry with Go Server Streaming Proxy if Cloudflare Worker failed
      //    Skipped for PimpBunny: the Go proxy cannot reuse the device's
      //    IP-bound token, so it always answers 403. Step 5 (same-host relay)
      //    is the correct fallback and runs instead.
      if ((initFailed || isControllerBroken(controller)) &&
          !cleanUrl.contains('/api/proxy?url=') &&
          !cleanUrl.contains('pimpbunny')) {
        try {
          controller.dispose();
        } catch (_) {}

        final String? ref =
            (cleanUrl.contains('kiwi') || cleanUrl.contains('hotpic'))
            ? 'https://hotpic2.cc/'
            : (_activeStreamHeaders?['Referer'] ??
                  (_currentLink.originalUrl.startsWith('http')
                      ? _currentLink.originalUrl
                      : null));
        final fallbackProxyUrl = BackendExtractorService.getProxiedStreamUrl(
          cleanUrl,
          referer: ref,
        );

        debugPrint("⚡ Retrying via Go Streaming Proxy: $fallbackProxyUrl");
        initFailed = false;
        try {
          controller = _createVideoController(fallbackProxyUrl);
          initFailed = !await _initializeSafely(
            controller,
            const Duration(seconds: 15),
          );
        } catch (_) {
          initFailed = true;
        }
        if (_isDisposed || !mounted) {
          try {
            controller.dispose();
          } catch (_) {}
          return false;
        }
      }

      // 5. PimpBunny same-host relay (last resort).
      //    PimpBunny's `v-acctoken` is only honoured for the IP that fetched the
      //    watch page. When the device's own token is rejected, the Go server
      //    must extract AND stream the bytes, so the token and the request share
      //    one IP. Direct playback stays the primary path (free, no bandwidth).
      if ((initFailed || isControllerBroken(controller)) &&
          !isCachedAttempt &&
          !url.contains('/api/pb-stream') &&
          _isPimpbunnyLink) {
        try {
          controller.dispose();
        } catch (_) {}

        final relay = await _resolvePimpbunnyRelay();
        if (relay != null && relay.isNotEmpty) {
          debugPrint(
            "Ã°Å¸â€Â PimpBunny direct playback failed, switching to same-host relay",
          );
          initFailed = false;
          try {
            controller = _createVideoController(relay);
            initFailed = !await _initializeSafely(
              controller,
              const Duration(seconds: 22),
            );
          } catch (_) {
            initFailed = true;
          }
          if (_isDisposed || !mounted) {
            try {
              controller.dispose();
            } catch (_) {}
            return false;
          }
        }
      }

      if (initFailed ||
          isControllerBroken(controller) ||
          _isDisposed ||
          !mounted) {
        try {
          controller.dispose();
        } catch (_) {}
        return false;
      }

      // Attach listener only after successful initialization
      controller.addListener(_onVideoUpdate);

      _currentPlaybackSpeed = PlaybackSettingsService.preferredPlaybackSpeed;
      if ((_currentPlaybackSpeed - 1.0).abs() > 0.01) {
        controller.setPlaybackSpeed(_currentPlaybackSpeed);
      }

      final chewie = _createChewieController(
        controller,
        startAt: startAtPosition,
      );

      if (_isDisposed || !mounted) {
        try {
          chewie.dispose();
          controller.dispose();
        } catch (_) {}
        return false;
      }

      if (mounted) {
        setState(() {
          _isYouTube = false;
          _activePlayingDirectUrl = url;
          _videoPlayerController = controller;
          _chewieController = chewie;
          _isInitializing = false;
          _errorMessage = null;
        });
        if (controller.value.isInitialized &&
            controller.value.duration > Duration.zero) {
          _checkAndSyncRealDuration(controller.value.duration);
        }
        _restoreFullScreenIfNeeded();
        if (_pendingResumeSeekTarget != null &&
            controller.value.isInitialized) {
          final target = _pendingResumeSeekTarget!;
          _pendingResumeSeekTarget = null;
          _safeSeekTo(target);
          controller.play();
        }
        _maybeShowResumePrompt();
      }

      // Auto-save discovered live domain for HotPic URLs so all users get it
      if (DomainResolverService.isHotPicUrl(url)) {
        DomainResolverService.saveDiscoveredDomain(
          url,
          updatedBy: 'auto_discovery',
        );
      }

      // 🚀 Instant Playback active: Scan for extra qualities & audio tracks in non-blocking background task
      _discoverQualitiesInBackground(url);
      _fetchAndParseAudioTracks(url);

      return true;
    } catch (_) {
      _disposeControllers();
      return false;
    }
  }

  bool _isWebPlayerUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('tiktok.com') ||
        lower.contains('pinterest.com') ||
        lower.contains('pin.it') ||
        lower.contains('hanna427def.com') ||
        lower.contains('play.php') ||
        lower.contains('vidcloud.eu.org') ||
        lower.contains('vidsrc.pm') ||
        lower.contains('vidsrc.to') ||
        lower.contains('vidsrc.me') ||
        lower.contains('vidsrc.cc') ||
        lower.contains('vidsrc.net') ||
        lower.contains('nextgencloudfabric.com') ||
        lower.contains('embed.su') ||
        lower.contains('vidlink.pro') ||
        lower.contains('videasy.net') ||
        lower.contains('autoembed.co') ||
        lower.contains('player.autoembed.co') ||
        lower.contains('hdmovieschannel') ||
        lower.contains('allmovieland') ||
        lower.contains('streamtape.com/e/') ||
        lower.contains('dood') ||
        lower.contains('filelions') ||
        lower.contains('streamwish') ||
        lower.contains('streamembed') ||
        lower.contains('molop.art') ||
        lower.contains('superembed') ||
        lower.contains('2embed') ||
        (lower.contains('/embed/') &&
            !lower.contains('youtube.com') &&
            !lower.contains('youtu.be'));
  }

  // ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ Main Player Initialization ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬
  bool _isValidDirectMediaUrl(String? u, String originalUrl) {
    if (u == null || u.trim().isEmpty) return false;
    final clean = u.trim().toLowerCase();
    final orig = originalUrl.trim().toLowerCase();
    if (clean == orig) return false;
    if (clean.contains('desi49.nl') ||
        clean.contains('vegamovies') ||
        clean.contains('hotpic') ||
        clean.contains('pornhub')) {
      if (!clean.contains('.mp4') &&
          !clean.contains('.m3u8') &&
          !clean.contains('video.') &&
          !clean.contains('/video/')) {
        return false;
      }
    }
    return clean.contains('.mp4') ||
        clean.contains('.m3u8') ||
        clean.contains('tnmr.org') ||
        clean.contains('pvtcdn') ||
        clean.contains('kiwi') ||
        clean.contains('googlevideo') ||
        clean.contains('cloudfront');
  }

  Future<void> _initializePlayer() async {
    if (!mounted) return;
    _resetSeekAndRecoveryState();
    _ambientSampleTimer?.cancel();
    _resumePromptTimer?.cancel();
    _resumePromptTimer = null;
    _resumePromptDismissedForSession = false;
    _resumePromptExplicitlyResolved = false;
    _showResumePrompt = false;
    _resumePromptActive = false;
    _savedResumePositionMs = 0;
    _pendingResumeSeekTarget = null;
    _lastSavedPosTime = DateTime.now();
    setState(() {
      _isInitializing = true;
      _isYouTube = false;
      _errorMessage = null;
      _statusMessage = "Loading high-speed video player...";
    });

    _checkSavedWatchPosition();

    // Ensure FrameXTV context matches current link
    if (_isFrameXTVMedia) {
      _initFrameXTVContext();
    }

    final originalUrl = _currentLink.originalUrl;
    final startPosition = _lastKnownPosition;

    // 0b. Desi49 Dedicated Fast-Path (Instant 0ms launch & Direct 10Gbps Stream)
    final isDesi49Link =
        _currentLink.id.startsWith('desi49_') ||
        _currentLink.category.toLowerCase().contains('desi49') ||
        originalUrl.contains('desi49.nl');

    if (isDesi49Link) {
      // Pre-set headers upfront so every _tryPlay call has correct Referer
      _activeStreamHeaders = {
        'Referer': 'https://www.desi49.nl/',
        'Origin': 'https://www.desi49.nl',
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
      };

      var candidateStream = _currentLink.extractedMp4Url;
      if (_isValidDirectMediaUrl(candidateStream, originalUrl)) {
        if (!mounted) return;
        setState(() => _statusMessage = "Buffering Desi49 HD stream...");
        final ok = await _tryPlay(
          candidateStream!,
          startAtPosition: startPosition,
        );
        if (ok) return;
      }

      // Fast extraction via Parallel Race: Go backend engine vs Direct client edge resolver
      if (!mounted) return;
      setState(() {
        _isExtractingInBackground = true;
        _statusMessage = "⚡ Extracting Desi49 HD stream at light speed...";
      });

      final dummyItem = Desi49VideoItem(
        id: _currentLink.id,
        title: _currentLink.title,
        url: originalUrl,
        posterUrl: _currentLink.thumbnailUrl,
      );

      final Completer<String?> raceCompleter = Completer<String?>();
      int pending = 2;

      void onCandidate(String? cand) {
        if (!raceCompleter.isCompleted) {
          if (cand != null && cand.isNotEmpty) {
            raceCompleter.complete(cand);
          } else {
            pending--;
            if (pending <= 0) raceCompleter.complete(null);
          }
        }
      }

      // Candidate 1: Client Edge Resolver (Direct meta/source/pvtcdn)
      Desi49Service.instance
          .resolveStreamFast(dummyItem)
          .then(onCandidate)
          .catchError((_) => onCandidate(null));

      // Candidate 2: Go Backend Extractor
      BackendExtractorService.extract(originalUrl)
          .then(
            (res) => onCandidate(
              res.success &&
                      res.extractedMp4Url != null &&
                      res.extractedMp4Url!.isNotEmpty
                  ? res.extractedMp4Url
                  : null,
            ),
          )
          .catchError((_) => onCandidate(null));

      final resolvedUrl = await raceCompleter.future.timeout(
        const Duration(seconds: 8),
        onTimeout: () => null,
      );

      if (mounted) setState(() => _isExtractingInBackground = false);

      if (resolvedUrl != null && resolvedUrl.isNotEmpty) {
        _healLinkWithWorkingUrl(resolvedUrl);
        if (!mounted) return;
        setState(() => _statusMessage = "Buffering Desi49 HD stream...");
        bool ok = await _tryPlay(resolvedUrl, startAtPosition: startPosition);
        if (!ok &&
            !resolvedUrl.contains('workers.dev') &&
            !resolvedUrl.contains('surify.online')) {
          final proxied = BackendExtractorService.getProxiedStreamUrl(
            resolvedUrl,
            referer: 'https://www.desi49.nl/',
          );
          ok = await _tryPlay(proxied, startAtPosition: startPosition);
        }
        if (ok) return;
      }

      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _errorMessage =
            "Desi49 video stream could not be loaded. Please tap retry.";
      });
      return;
    }

    // 0c. Pornhub Dedicated Fast-Path (Instant 0ms launch & Zero-Block High Speed Playback)
    final isPornhubLink =
        _currentLink.id.startsWith('pornhub_') ||
        _currentLink.category.toLowerCase().contains('pornhub') ||
        UrlExtractorService.isPornhubUrl(originalUrl);

    if (isPornhubLink) {
      _activeStreamHeaders = {
        'Referer': 'https://www.pornhub.com/',
        'Origin': 'https://www.pornhub.com',
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        'Cookie':
            'platform=pc; ageVerified=1; age_verified=1; disclaimer=1; IS_MOBILE=0;',
      };

      var candidateStream = _currentLink.extractedMp4Url;
      if (_isValidDirectMediaUrl(candidateStream, originalUrl)) {
        if (!mounted) return;
        setState(() => _statusMessage = "Buffering Pornhub HD stream...");
        final ok = await _tryPlay(
          candidateStream!,
          startAtPosition: startPosition,
        );
        if (ok) return;
      }

      // Fast extraction via Parallel Race: Go backend engine vs Direct client extractor
      if (!mounted) return;
      setState(() {
        _isExtractingInBackground = true;
        _statusMessage = "⚡ Extracting Pornhub HD stream at light speed...";
      });

      final Completer<String?> raceCompleter = Completer<String?>();
      int pending = 2;

      void onCandidate(String? cand) {
        if (!raceCompleter.isCompleted) {
          if (cand != null && cand.isNotEmpty) {
            raceCompleter.complete(cand);
          } else {
            pending--;
            if (pending <= 0) raceCompleter.complete(null);
          }
        }
      }

      // Candidate 1: Direct UrlExtractor (with edge worker proxy fallback)
      UrlExtractorService.extractMediaUrl(originalUrl, forceRefresh: true)
          .then(
            (res) => onCandidate(
              res.success &&
                      res.extractedMp4Url != null &&
                      res.extractedMp4Url!.isNotEmpty
                  ? res.extractedMp4Url
                  : null,
            ),
          )
          .catchError((_) => onCandidate(null));

      // Candidate 2: Go Backend Extractor
      BackendExtractorService.extract(originalUrl, forceRefresh: true)
          .then(
            (res) => onCandidate(
              res.success &&
                      res.extractedMp4Url != null &&
                      res.extractedMp4Url!.isNotEmpty
                  ? res.extractedMp4Url
                  : null,
            ),
          )
          .catchError((_) => onCandidate(null));

      final resolvedUrl = await raceCompleter.future.timeout(
        const Duration(seconds: 8),
        onTimeout: () => null,
      );

      if (mounted) setState(() => _isExtractingInBackground = false);

      if (resolvedUrl != null && resolvedUrl.isNotEmpty) {
        _healLinkWithWorkingUrl(resolvedUrl);
        if (!mounted) return;
        setState(() => _statusMessage = "Buffering Pornhub HD stream...");
        bool ok = await _tryPlay(resolvedUrl, startAtPosition: startPosition);
        if (!ok &&
            !resolvedUrl.contains('workers.dev') &&
            !resolvedUrl.contains('surify.online')) {
          final proxied = BackendExtractorService.getProxiedStreamUrl(
            resolvedUrl,
            referer: 'https://www.pornhub.com/',
          );
          ok = await _tryPlay(proxied, startAtPosition: startPosition);
        }
        if (!ok) {
          final candidates = [
            _parsedQualities['HLS 720p'],
            _parsedQualities['720p'],
            _parsedQualities['HLS 480p'],
            _parsedQualities['480p'],
            _parsedQualities['HLS 1080p'],
            _parsedQualities['1080p'],
          ].whereType<String>().where((u) => u.isNotEmpty && u != resolvedUrl);
          for (final fb in candidates) {
            ok = await _tryPlay(fb, startAtPosition: startPosition);
            if (ok) {
              _healLinkWithWorkingUrl(fb);
              return;
            }
          }
        }
        if (ok) return;
      }

      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _errorMessage =
            "Pornhub video stream could not be loaded. Please tap retry.";
      });
      return;
    }

    // 0d. xHamster Dedicated Fast-Path (Instant 0ms launch & Zero-Block High Speed Playback)
    final isXHamsterLink =
        _currentLink.id.startsWith('xhamster_') ||
        _currentLink.category.toLowerCase().contains('xhamster') ||
        UrlExtractorService.isXHamsterUrl(originalUrl);

    if (isXHamsterLink) {
      _activeStreamHeaders = {
        'Referer': 'https://xhwide.com/',
        'Origin': 'https://xhwide.com',
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        'Cookie': 'platform=pc; ageVerified=1;',
      };

      var candidateStream = _currentLink.extractedMp4Url;
      if (candidateStream != null && candidateStream.contains('_TPL_.')) {
        candidateStream = candidateStream.replaceAll('_TPL_.', '720p.');
      }
      if (_isValidDirectMediaUrl(candidateStream, originalUrl)) {
        if (!mounted) return;
        setState(() => _statusMessage = "Buffering xHamster 4K stream...");
        final ok = await _tryPlay(
          candidateStream!,
          startAtPosition: startPosition,
        );
        if (ok) return;
      }

      // Fast extraction via Parallel Race: Go backend engine vs Direct client extractor
      if (!mounted) return;
      setState(() {
        _isExtractingInBackground = true;
        _statusMessage = "⚡ Extracting xHamster 4K stream at light speed...";
      });

      final Completer<String?> raceCompleter = Completer<String?>();
      int pending = 2;

      void onCandidate(String? cand) {
        if (!raceCompleter.isCompleted) {
          if (cand != null && cand.isNotEmpty) {
            raceCompleter.complete(cand);
          } else {
            pending--;
            if (pending <= 0) raceCompleter.complete(null);
          }
        }
      }

      // Candidate 1: Direct UrlExtractor (with mirror racing)
      UrlExtractorService.extractMediaUrl(originalUrl, forceRefresh: true)
          .then(
            (res) => onCandidate(
              res.success &&
                      res.extractedMp4Url != null &&
                      res.extractedMp4Url!.isNotEmpty
                  ? res.extractedMp4Url
                  : null,
            ),
          )
          .catchError((_) => onCandidate(null));

      // Candidate 2: Go Backend Extractor
      BackendExtractorService.extract(originalUrl, forceRefresh: true)
          .then(
            (res) => onCandidate(
              res.success &&
                      res.extractedMp4Url != null &&
                      res.extractedMp4Url!.isNotEmpty
                  ? res.extractedMp4Url
                  : null,
            ),
          )
          .catchError((_) => onCandidate(null));

      final resolvedUrl = await raceCompleter.future.timeout(
        const Duration(seconds: 8),
        onTimeout: () => null,
      );

      if (mounted) setState(() => _isExtractingInBackground = false);

      if (resolvedUrl != null && resolvedUrl.isNotEmpty) {
        _healLinkWithWorkingUrl(resolvedUrl);
        if (!mounted) return;
        setState(() => _statusMessage = "Buffering xHamster 4K stream...");
        String playUrl = resolvedUrl;
        if (playUrl.contains('_TPL_.')) {
          playUrl = playUrl.replaceAll('_TPL_.', '720p.');
        }
        bool ok = await _tryPlay(playUrl, startAtPosition: startPosition);
        if (!ok &&
            !resolvedUrl.contains('workers.dev') &&
            !resolvedUrl.contains('surify.online')) {
          final proxied = BackendExtractorService.getProxiedStreamUrl(
            resolvedUrl,
            referer: 'https://xhwide.com/',
          );
          ok = await _tryPlay(proxied, startAtPosition: startPosition);
        }
        if (!ok) {
          final candidates = [
            _parsedQualities['480p'],
            _parsedQualities['720p'],
            _parsedQualities['1080p'],
            _parsedQualities['240p'],
          ].whereType<String>().where((u) => u.isNotEmpty && u != playUrl);
          for (final fb in candidates) {
            String fbPlay = fb;
            if (fbPlay.contains('_TPL_.')) {
              fbPlay = fbPlay.replaceAll('_TPL_.', '480p.');
            }
            ok = await _tryPlay(fbPlay, startAtPosition: startPosition);
            if (ok) {
              _healLinkWithWorkingUrl(fbPlay);
              return;
            }
          }
        }
        if (ok) return;
      }

      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _errorMessage =
            "xHamster video stream could not be loaded. Please tap retry.";
      });
      return;
    }

    // 0e. PimpBunny Dedicated Fast-Path (Instant Launch & High Speed Playback)
    final isPimpbunnyLink =
        _currentLink.id.startsWith('pimpbunny_') ||
        _currentLink.category.toLowerCase().contains('pimpbunny') ||
        UrlExtractorService.isPimpbunnyUrl(originalUrl);

    if (isPimpbunnyLink) {
      _activeStreamHeaders = {
        'Referer': 'https://pimpbunny.com/',
        'Origin': 'https://pimpbunny.com',
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
      };

      final pbVideo = PimpbunnyVideoItem(
        id: _currentLink.id.replaceFirst(RegExp(r'^pimpbunny_'), ''),
        title: _currentLink.title,
        url: originalUrl,
        posterUrl: _currentLink.thumbnailUrl,
      );

      // Check cached detail first
      final cachedDetail = PimpbunnyService.instance.getCachedDetail(
        originalUrl,
      );
      if (cachedDetail != null && cachedDetail.qualities.isNotEmpty) {
        _parsedQualities.clear();
        _parsedQualities.addAll(cachedDetail.qualities);
      }

      var candidateStream = _currentLink.extractedMp4Url;
      if ((candidateStream == null || candidateStream.isEmpty) &&
          cachedDetail != null) {
        candidateStream = cachedDetail.streamUrl;
      }

      // 1. If candidateStream is already a direct playable media URL, try it first
      if (candidateStream != null &&
          candidateStream.isNotEmpty &&
          _isValidDirectMediaUrl(candidateStream, originalUrl)) {
        if (!mounted) return;
        setState(() => _statusMessage = "Buffering PimpBunny HD stream...");
        final ok = await _tryPlay(
          candidateStream,
          startAtPosition: startPosition,
        );
        if (ok) {
          _healLinkWithWorkingUrl(candidateStream);
          return;
        }
      }

      // 2. If candidate is a same-host relay URL, try relay
      if (candidateStream != null &&
          candidateStream.contains('/api/pb-stream')) {
        _pbRelayUrl = candidateStream;
        _pbRelayPageUrl = originalUrl;
        if (!mounted) return;
        setState(() => _statusMessage = "Buffering PimpBunny relay stream...");
        final ok = await _tryPlay(
          candidateStream,
          startAtPosition: startPosition,
        );
        if (ok) {
          _healLinkWithWorkingUrl(candidateStream);
          return;
        }
      }

      // 3. Resolve stream dynamically:
      // Primary: Client-side extraction via PimpbunnyService (mints device-bound IP token).
      // Fallback: Go backend relay extraction if client resolution was empty or failed.
      if (!mounted) return;
      setState(() {
        _isExtractingInBackground = true;
        _statusMessage = "⚡ Extracting PimpBunny HD stream...";
      });

      String? resolvedUrl;
      Map<String, String>? resolvedQualities;

      try {
        final detail = await PimpbunnyService.instance
            .fetchVideoDetail(pbVideo)
            .timeout(const Duration(seconds: 14));
        if (detail != null && detail.streamUrl.isNotEmpty) {
          resolvedUrl = detail.streamUrl;
          resolvedQualities = detail.qualities;
          if (detail.title.isNotEmpty && _currentLink.title.isEmpty) {
            _currentLink = _currentLink.copyWith(title: detail.title);
          }
        }
      } catch (e) {
        debugPrint("PimpBunny client detail resolution note: $e");
      }

      // If client resolution didn't yield a stream, fallback to Go backend relay
      if (resolvedUrl == null || resolvedUrl.isEmpty) {
        try {
          final res = await BackendExtractorService.extractPimpBunnyRelay(
            originalUrl,
            forceRefresh: true,
          ).timeout(const Duration(seconds: 15));
          if (res.success) {
            if (res.relayUrl != null && res.relayUrl!.isNotEmpty) {
              resolvedUrl = res.relayUrl;
              _pbRelayUrl = res.relayUrl;
              _pbRelayPageUrl = originalUrl;
            } else if (res.extractedMp4Url != null &&
                res.extractedMp4Url!.isNotEmpty) {
              resolvedUrl = res.extractedMp4Url;
            }
            if (res.relayQualities != null && res.relayQualities!.isNotEmpty) {
              resolvedQualities = res.relayQualities;
            }
          }
        } catch (_) {}
      }

      if (mounted) setState(() => _isExtractingInBackground = false);

      if (resolvedQualities != null && resolvedQualities.isNotEmpty) {
        _parsedQualities.clear();
        _parsedQualities.addAll(resolvedQualities);
      }

      if (resolvedUrl != null && resolvedUrl.isNotEmpty) {
        _healLinkWithWorkingUrl(resolvedUrl);
        if (!mounted) return;
        setState(() => _statusMessage = "Buffering PimpBunny HD stream...");
        bool ok = await _tryPlay(resolvedUrl, startAtPosition: startPosition);
        if (ok) return;

        // If direct stream failed, try the Go relay as fallback
        final relayFallback =
            _pbRelayUrl ??
            PimpbunnyService.instance.cachedRelayUrl(originalUrl) ??
            BackendExtractorService.buildPimpBunnyRelayUrl(originalUrl);
        if (relayFallback.isNotEmpty && relayFallback != resolvedUrl) {
          _pbRelayUrl = relayFallback;
          _pbRelayPageUrl = originalUrl;
          if (!mounted) return;
          setState(
            () => _statusMessage = "Buffering PimpBunny stream fallback...",
          );
          ok = await _tryPlay(relayFallback, startAtPosition: startPosition);
          if (ok) {
            _healLinkWithWorkingUrl(relayFallback);
            return;
          }
        }

        // Try any alternative qualities
        if (_parsedQualities.isNotEmpty) {
          for (final altUrl in _parsedQualities.values) {
            if (altUrl != resolvedUrl &&
                altUrl != relayFallback &&
                altUrl.isNotEmpty) {
              ok = await _tryPlay(altUrl, startAtPosition: startPosition);
              if (ok) {
                _healLinkWithWorkingUrl(altUrl);
                return;
              }
            }
          }
        }
      }

      // Final fallback: UrlExtractorService race
      try {
        final extResult = await UrlExtractorService.extractMediaUrl(
          originalUrl,
          forceRefresh: true,
        ).timeout(const Duration(seconds: 10));
        if (extResult.success && extResult.extractedMp4Url != null) {
          final stream = extResult.extractedMp4Url!;
          _healLinkWithWorkingUrl(stream);
          if (!mounted) return;
          setState(() => _statusMessage = "Buffering PimpBunny HD stream...");
          final ok = await _tryPlay(stream, startAtPosition: startPosition);
          if (ok) return;
        }
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _errorMessage =
            "PimpBunny video stream could not be loaded. Please tap retry.";
      });
      return;
    }

    // 1. HD Movies & HubStream Dedicated In-Player Fast-Path
    final isHdLink =
        _currentHdMediaItem != null ||
        _currentLink.id.startsWith("hd_") ||
        _currentLink.id.contains("hdhub") ||
        _currentLink.userId == "system_hd_movies" ||
        _currentLink.userName == "HD Hub Movies" ||
        _currentLink.category.toLowerCase().contains("hdhub") ||
        originalUrl.contains("hubdrive") ||
        originalUrl.contains("hubcloud") ||
        originalUrl.contains("hdhub4u") ||
        originalUrl.contains("4khdhub") ||
        originalUrl.contains("hubstream");

    if (isHdLink) {
      final candidate = _currentLink.extractedMp4Url;
      if (candidate != null &&
          candidate.isNotEmpty &&
          isDirectMediaUrl(candidate)) {
        if (!mounted) return;
        setState(
          () => _statusMessage =
              "Connecting to $_selectedQuality High-Speed Stream...",
        );
        final ok = await _tryPlay(candidate, startAtPosition: startPosition);
        if (ok) return;
      }

      // If candidate is not already a direct playable URL, resolve live inside the player
      if (!mounted) return;
      setState(() {
        _isExtractingInBackground = true;
        _statusMessage =
            "Connecting to $_selectedQuality Stream...\nBypassing HubCloud Cloudflare";
      });

      try {
        final hdService = HdMoviesService.instance;
        final epLabel = _currentHdEpisode != null
            ? " - ${_currentHdEpisode!.title}"
            : "";
        final targetTitle =
            "${_currentHdMediaItem?.cleanTitle ?? _currentLink.title}$epLabel ($_selectedQuality)";

        // Find matching quality option to get serverUrls
        final availableHd = _getAvailableHdQualities();
        final matchOpt = availableHd
            .where(
              (q) =>
                  q.quality.toLowerCase() == _selectedQuality.toLowerCase() ||
                  q.url == originalUrl,
            )
            .firstOrNull;

        final targetUrl = matchOpt?.url ?? originalUrl;
        final serverUrls = <String>{
          ...(matchOpt?.serverUrls ?? [targetUrl]),
          for (final q in availableHd) ...[
            if (q.url.isNotEmpty) q.url,
            ...q.serverUrls,
          ],
        }.toList();

        final resolvedUrl = await hdService.resolvePlayableStreamUrl(
          targetUrl,
          title: targetTitle,
          serverUrls: serverUrls,
        );

        if (!mounted) return;
        setState(() => _isExtractingInBackground = false);

        if (resolvedUrl != null && resolvedUrl.isNotEmpty) {
          _healLinkWithWorkingUrl(resolvedUrl);
          setState(
            () =>
                _statusMessage = "Buffering $_selectedQuality video stream...",
          );
          final ok = await _tryPlay(
            resolvedUrl,
            startAtPosition: startPosition,
          );
          if (ok) return;
        }
      } catch (e) {
        debugPrint("Player HD resolve error: $e");
        if (mounted) setState(() => _isExtractingInBackground = false);
      }
    }

    // 1b. VegaMovies Dedicated In-Player Fast-Path
    final isVegaLink =
        _currentLink.id.startsWith("vm_") ||
        _currentLink.category.toLowerCase().contains("vegamovie") ||
        originalUrl.contains("vegamovies") ||
        originalUrl.contains("nexdrive") ||
        originalUrl.contains("fast-dl") ||
        originalUrl.contains("vegamoviess");

    if (isVegaLink) {
      final candidate = _currentLink.extractedMp4Url;
      if (candidate != null &&
          candidate.isNotEmpty &&
          isDirectMediaUrl(candidate)) {
        if (!mounted) return;
        setState(
          () => _statusMessage =
              "Connecting to $_selectedQuality High-Speed Stream...",
        );
        final ok = await _tryPlay(candidate, startAtPosition: startPosition);
        if (ok) return;
      }

      if (!mounted) return;
      setState(() {
        _isExtractingInBackground = true;
        _statusMessage =
            "Connecting to $_selectedQuality Stream...\nResolving Fast 10Gbps Server";
      });

      try {
        final targetUrl = _parsedQualities[_selectedQuality] ?? originalUrl;
        final resolvedUrl = await VegaMoviesService.instance
            .resolvePlayableStreamUrl(
              targetUrl,
              title: "${_currentLink.title} ($_selectedQuality)",
            );

        if (!mounted) return;
        setState(() => _isExtractingInBackground = false);

        if (resolvedUrl != null && resolvedUrl.isNotEmpty) {
          _healLinkWithWorkingUrl(resolvedUrl);
          setState(
            () =>
                _statusMessage = "Buffering $_selectedQuality 10Gbps stream...",
          );
          final ok = await _tryPlay(
            resolvedUrl,
            startAtPosition: startPosition,
          );
          if (ok) return;
        }
      } catch (e) {
        debugPrint("Player VegaMovies resolve error: $e");
        if (mounted) setState(() => _isExtractingInBackground = false);
      }
    }

    // 1c. WowMovie Dedicated In-Player Fast-Path
    final isWowMovieLink =
        _currentLink.id.contains("wowmovie") ||
        _currentLink.category.toLowerCase().contains("wowmovie") ||
        originalUrl.contains("wowmovie") ||
        originalUrl.contains("ultrashow.club") ||
        originalUrl.contains("nxsha.space") ||
        originalUrl.contains("modiplay.xyz") ||
        originalUrl.contains("rozgarlelo.modiplay.xyz") ||
        originalUrl.contains("vidout.pages.dev") ||
        originalUrl.contains("fmov.my") ||
        originalUrl.contains("bingr.one") ||
        originalUrl.contains("vidbolt.xyz") ||
        originalUrl.contains("vidrift.net");

    if (isWowMovieLink) {
      final candidate = _currentLink.extractedMp4Url;
      if (candidate != null &&
          candidate.isNotEmpty &&
          isDirectMediaUrl(candidate)) {
        if (!mounted) return;
        setState(
          () => _statusMessage = "Connecting to WowMovie High-Speed Stream...",
        );
        final ok = await _tryPlay(candidate, startAtPosition: startPosition);
        if (ok) return;
      }

      if (!mounted) return;
      setState(() {
        _isExtractingInBackground = true;
        _statusMessage = "Resolving WowMovie Ultra Stream...";
      });

      try {
        final tmdbMatch = RegExp(
          r'(?:[?&](?:tmdb_id|id|tmdb)=|/(?:movie|tv|embed/movie|embed/tv)/|wowmovie_)(\d+)',
        ).firstMatch('${_currentLink.id} $originalUrl');
        if (tmdbMatch != null) {
          final tmdbId = int.tryParse(tmdbMatch.group(1)!);
          if (tmdbId != null && tmdbId > 0) {
            bool isTv =
                originalUrl.contains('/tv/') ||
                _currentLink.category.toLowerCase().contains('series');
            int season = 1;
            int episode = 1;
            final sMatch = RegExp(
              r'(?:[?&](?:season|s)=|/tv/\d+/)([0-9]+)',
            ).firstMatch('${_currentLink.id} $originalUrl');
            if (sMatch != null) season = int.tryParse(sMatch.group(1)!) ?? 1;
            final epMatch = RegExp(
              r'(?:[?&](?:episode|ep|e)=|/tv/\d+/\d+/)([0-9]+)',
            ).firstMatch('${_currentLink.id} $originalUrl');
            if (epMatch != null) episode = int.tryParse(epMatch.group(1)!) ?? 1;

            final item = WowMovieItem(
              id: tmdbId,
              title: _currentLink.title,
              mediaType: isTv ? 'tv' : 'movie',
              posterPath: _currentLink.thumbnailUrl,
            );

            final streamRes = await WowMovieService.instance.resolveStream(
              item: item,
              season: season,
              episode: episode,
            );

            if (!mounted) return;
            setState(() => _isExtractingInBackground = false);

            if (streamRes.success &&
                (streamRes.extractedMp4Url?.isNotEmpty ?? false)) {
              final streamUrl = streamRes.extractedMp4Url!;
              _healLinkWithWorkingUrl(streamUrl);
              _activeStreamHeaders = streamRes.headers ?? {};
              final ok = await _tryPlay(
                streamUrl,
                startAtPosition: startPosition,
              );
              if (ok) return;
            }
          }
        }
      } catch (e) {
        debugPrint("Player WowMovie resolve error: $e");
        if (mounted) setState(() => _isExtractingInBackground = false);
      }
    }

    // 1a. YouTube Direct Fast-Path
    if (isYouTubeUrl(originalUrl)) {
      final videoId = extractYouTubeId(originalUrl);
      if (videoId != null && videoId.isNotEmpty) {
        if (!kIsWeb && Platform.isWindows) {
          if (!mounted) return;
          setState(
            () => _statusMessage =
                "Connecting to YouTube stream on Windows PC...",
          );
          final directStream =
              await YoutubeDownloaderService.getDirectPlayableStream(
                originalUrl,
              );
          if (directStream != null && directStream.isNotEmpty) {
            YoutubeDownloaderService.getAvailableQualities(originalUrl)
                .then((options) {
                  if (mounted) {
                    setState(() {
                      for (final opt in options) {
                        if (!opt.isAudioOnly) {
                          String resLabel = opt.videoStream.qualityLabel;
                          if (resLabel.isEmpty) resLabel = opt.badgeText;
                          if (resLabel.isNotEmpty) {
                            _parsedQualities[resLabel] = opt.videoStream.url
                                .toString();
                          }
                        }
                      }
                    });
                  }
                })
                .catchError((_) {});

            final ok = await _tryPlay(
              directStream,
              startAtPosition: startPosition,
            );
            if (ok) return;
          }
        } else {
          if (!mounted) return;
          setState(() => _statusMessage = "Connecting to YouTube stream...");
          _initYouTubePlayer(videoId);
          return;
        }
      }
    }

    // 1b. HotPic / Kiwi CDN Fast-Path with Dynamic Active Domain & Instant Stream Extraction
    if (DomainResolverService.isHotPicUrl(originalUrl) ||
        (_currentLink.extractedMp4Url != null &&
            DomainResolverService.isHotPicUrl(_currentLink.extractedMp4Url!))) {
      final candidatePathOrUrl =
          (_currentLink.extractedMp4Url != null &&
              _currentLink.extractedMp4Url!.isNotEmpty &&
              !_currentLink.extractedMp4Url!.contains('/embed/'))
          ? _currentLink.extractedMp4Url!
          : originalUrl;

      // Check whether candidatePathOrUrl is already a direct playable media stream (.mp4 / /videos/ / /uploads/)
      final isDirectMedia =
          isDirectMediaUrl(candidatePathOrUrl) ||
          candidatePathOrUrl.toLowerCase().endsWith('.mp4') ||
          candidatePathOrUrl.toLowerCase().contains('.mp4?') ||
          candidatePathOrUrl.startsWith('/uploads/') ||
          candidatePathOrUrl.startsWith('/videos/');

      if (isDirectMedia) {
        final hotPicFullUrl = DomainResolverService.buildHotPicFullUrl(
          candidatePathOrUrl,
        );

        if (!mounted) return;
        setState(
          () => _statusMessage = "Buffering HotPic stream via active CDN...",
        );
        final ok = await _tryPlay(
          hotPicFullUrl,
          startAtPosition: startPosition,
        );
        if (ok) {
          if (candidatePathOrUrl.startsWith('http')) {
            DomainResolverService.saveDiscoveredDomain(
              candidatePathOrUrl,
              updatedBy: 'user_playback',
            );
          }
          return;
        }

        // Fast fallback: if direct CDN blocked by ISP in India, route immediately through Go server proxy
        if (mounted) {
          setState(
            () => _statusMessage =
                "Routing HotPic stream via Go High-Speed Proxy...",
          );
          final proxiedUrl = BackendExtractorService.getProxiedStreamUrl(
            hotPicFullUrl,
            referer: 'https://hotpic2.cc/',
          );
          final proxyOk = await _tryPlay(
            proxiedUrl,
            startAtPosition: startPosition,
          );
          if (proxyOk) {
            _showInPlayerToast("⚡ Playing via High-Speed Stream Proxy!");
            return;
          }
        }

        // If direct and proxy both failed, probe fallback mirrors
        if (mounted) {
          setState(() => _statusMessage = "Resolving active mirror domain...");
        }
        final workingUrl = await DomainResolverService.findWorkingMediaUrl(
          candidatePathOrUrl,
        );
        if (workingUrl != null && workingUrl.isNotEmpty && mounted) {
          final mirrorOk = await _tryPlay(
            workingUrl,
            startAtPosition: startPosition,
          );
          if (mirrorOk) {
            _healLinkWithWorkingUrl(
              DomainResolverService.extractHotPicRelativePath(workingUrl),
            );
            _showInPlayerToast("⚡ Auto-switched to active CDN mirror!");
            return;
          }
        }
      } else {
        // Candidate is a web page URL (e.g. https://hotpic2.cc/video/xxx)
        // Extract real video stream at light speed using Go server / Local fast extractor
        if (!mounted) return;
        setState(() {
          _isExtractingInBackground = true;
          _statusMessage =
              "⚡ Extracting HotPic original video at light speed...";
        });

        final result = await UrlExtractorService.extractMediaUrl(
          candidatePathOrUrl,
        );
        if (!mounted) return;
        setState(() => _isExtractingInBackground = false);

        if (result.success &&
            result.extractedMp4Url != null &&
            result.extractedMp4Url!.isNotEmpty) {
          if (result.headers != null && result.headers!.isNotEmpty) {
            _activeStreamHeaders = result.headers;
          }
          final resolvedStreamUrl = result.extractedMp4Url!;
          _healLinkWithWorkingUrl(resolvedStreamUrl);

          setState(() => _statusMessage = "Buffering HotPic video stream...");
          final ok = await _tryPlay(
            resolvedStreamUrl,
            startAtPosition: startPosition,
          );
          if (ok) return;

          // If direct failed (e.g. ISP DNS blocked), try via Go Streaming Proxy
          final proxiedUrl = BackendExtractorService.getProxiedStreamUrl(
            resolvedStreamUrl,
            referer: 'https://hotpic2.cc/',
          );
          final proxyOk = await _tryPlay(
            proxiedUrl,
            startAtPosition: startPosition,
          );
          if (proxyOk) {
            _showInPlayerToast("⚡ Playing via High-Speed Stream Proxy!");
            return;
          }
        }
      }
    }

    // 1c. KamaBaba Dedicated Fast-Path (Go Backend Microservice + Scraper Fallback)
    final isKamaBabaLink =
        _currentLink.id.startsWith('kb_') ||
        _currentLink.id.contains('kamababa') ||
        originalUrl.contains('kamababa') ||
        originalUrl.contains('kamareels') ||
        _currentLink.category.toLowerCase().contains('kamababa');

    // 1d. GaiaFlix Dedicated Fast-Path
    final isGaiaFlixLink =
        _currentLink.id.startsWith('gaia_') ||
        _currentLink.category.toLowerCase().contains('gaiaflix') ||
        originalUrl.contains('gaiaflix.live') ||
        originalUrl.contains('vidstuck.xyz') ||
        originalUrl.contains('vidnest.fun');

    if (isGaiaFlixLink) {
      final candidateStream = _currentLink.extractedMp4Url ?? originalUrl;
      if (isDirectMediaUrl(candidateStream)) {
        if (!mounted) return;
        setState(() => _statusMessage = "Buffering GaiaFlix HD stream...");
        final ok = await _tryPlay(
          candidateStream,
          startAtPosition: startPosition,
        );
        if (ok) return;

        // If direct playback blocked (e.g. 403 on raw media.bin or rousav HLS), route via proxy
        if (mounted) {
          setState(
            () => _statusMessage =
                "Routing GaiaFlix stream via High-Speed Proxy...",
          );
          final proxiedUrl = BackendExtractorService.getProxiedStreamUrl(
            candidateStream,
            referer: 'https://gaiaflix.live/',
          );
          final proxyOk = await _tryPlay(
            proxiedUrl,
            startAtPosition: startPosition,
          );
          if (proxyOk) {
            _showInPlayerToast("⚡ Playing via High-Speed Stream Proxy!");
            return;
          }
        }
      }

      // If candidateStream wasn't direct media or proxy failed, extract directly using Go backend
      if (!mounted) return;
      setState(() {
        _isExtractingInBackground = true;
        _statusMessage = "⚡ Extracting GaiaFlix HD stream via Go Engine...";
      });

      try {
        final extRes = await BackendExtractorService.extract(originalUrl);
        if (extRes.success &&
            extRes.extractedMp4Url != null &&
            extRes.extractedMp4Url!.isNotEmpty &&
            mounted) {
          setState(() => _isExtractingInBackground = false);
          if (extRes.headers != null && extRes.headers!.isNotEmpty) {
            _activeStreamHeaders = extRes.headers;
          }
          if (extRes.qualities != null && extRes.qualities!.isNotEmpty) {
            _parsedQualities.addAll(extRes.qualities!);
          }
          final stream = extRes.extractedMp4Url!;
          _healLinkWithWorkingUrl(stream);

          setState(() => _statusMessage = "Buffering GaiaFlix HD stream...");
          final ok = await _tryPlay(stream, startAtPosition: startPosition);
          if (ok) return;

          // If direct failed (CORS/Cloudflare block), route via proxy
          final proxied = BackendExtractorService.getProxiedStreamUrl(
            stream,
            referer: 'https://gaiaflix.live/',
          );
          final proxyOk = await _tryPlay(
            proxied,
            startAtPosition: startPosition,
          );
          if (proxyOk) {
            _showInPlayerToast("⚡ Playing via High-Speed Stream Proxy!");
            return;
          }
        }
      } catch (e) {
        debugPrint("GaiaFlix Go extractor in player error: $e");
      }
    }

    if (isKamaBabaLink) {
      final candidateStream = _currentLink.extractedMp4Url;
      if (candidateStream != null &&
          candidateStream.isNotEmpty &&
          isDirectMediaUrl(candidateStream)) {
        if (!mounted) return;
        setState(() => _statusMessage = "Buffering KamaBaba HD stream...");
        final ok = await _tryPlay(
          candidateStream,
          startAtPosition: startPosition,
        );
        if (ok) return;

        // If direct blocked by network/CORS, try via Go proxy
        if (mounted) {
          setState(
            () => _statusMessage = "Routing KamaBaba stream via Go Proxy...",
          );
          final proxiedUrl = BackendExtractorService.getProxiedStreamUrl(
            candidateStream,
            referer: 'https://www.mykamababa.com/',
          );
          final proxyOk = await _tryPlay(
            proxiedUrl,
            startAtPosition: startPosition,
          );
          if (proxyOk) {
            _showInPlayerToast("⚡ Playing via High-Speed Stream Proxy!");
            return;
          }
        }
      }

      // Extract fresh stream via Go backend
      if (!mounted) return;
      setState(() {
        _isExtractingInBackground = true;
        _statusMessage = "⚡ Extracting KamaBaba video via Go Engine...";
      });

      try {
        final extRes = await BackendExtractorService.extract(originalUrl);
        if (extRes.success &&
            extRes.extractedMp4Url != null &&
            extRes.extractedMp4Url!.isNotEmpty &&
            mounted) {
          setState(() => _isExtractingInBackground = false);
          if (extRes.headers != null && extRes.headers!.isNotEmpty) {
            _activeStreamHeaders = extRes.headers;
          }
          if (extRes.qualities != null && extRes.qualities!.isNotEmpty) {
            _parsedQualities.addAll(extRes.qualities!);
          }
          final stream = extRes.extractedMp4Url!;
          _healLinkWithWorkingUrl(stream);

          setState(() => _statusMessage = "Buffering KamaBaba HD stream...");
          final ok = await _tryPlay(stream, startAtPosition: startPosition);
          if (ok) return;

          final proxied = BackendExtractorService.getProxiedStreamUrl(
            stream,
            referer: 'https://www.mykamababa.com/',
          );
          final pOk = await _tryPlay(proxied, startAtPosition: startPosition);
          if (pOk) {
            _showInPlayerToast("⚡ Playing via High-Speed Stream Proxy!");
            return;
          }
        }
      } catch (e) {
        debugPrint("Player KamaBaba Go extraction error: $e");
      }

      // Fallback: KamaBabaService HTML scraper
      try {
        final detail = await KamaBabaService.instance.fetchVideoDetailByUrl(
          originalUrl,
        );
        if (detail != null && detail.hasDirectStream && mounted) {
          setState(() => _isExtractingInBackground = false);
          final stream = detail.streamUrl;
          _healLinkWithWorkingUrl(stream);
          setState(() => _statusMessage = "Buffering KamaBaba stream...");
          final ok = await _tryPlay(stream, startAtPosition: startPosition);
          if (ok) return;

          final proxied = BackendExtractorService.getProxiedStreamUrl(
            stream,
            referer: 'https://www.mykamababa.com/',
          );
          final pOk = await _tryPlay(proxied, startAtPosition: startPosition);
          if (pOk) {
            _showInPlayerToast("⚡ Playing via High-Speed Stream Proxy!");
            return;
          }
        }
      } catch (e) {
        debugPrint("Player KamaBaba local extraction error: $e");
      }
      if (mounted) setState(() => _isExtractingInBackground = false);
    }

    // 1e. FrameXTV Dedicated Fast-Path (Instant buffer & multi-server native playback)
    final isFrameXTVLink =
        _isFrameXTVMedia ||
        _currentLink.id.startsWith('framextv_') ||
        _currentLink.category.toLowerCase().contains('framextv') ||
        originalUrl.contains('framextv.cc') ||
        originalUrl.contains('framextv.xyz') ||
        originalUrl.contains('framextv.tech') ||
        originalUrl.contains('framextv.pro') ||
        originalUrl.contains('dragonballzfans.xyz') ||
        originalUrl.contains('workers.dev') ||
        originalUrl.contains('fcxmb.com') ||
        originalUrl.contains('films365.org');

    if (isFrameXTVLink) {
      if (_frameXtvActiveServer == null) {
        final linkServerId =
            _extractFrameXTVServerId() ?? widget.initialFrameXtvServer;
        if (linkServerId != null) {
          final matchedSrv = FrameXTVStreamExtractor.servers.firstWhere(
            (s) => s.id == linkServerId,
            orElse: () => FrameXTVStreamExtractor.defaultServer,
          );
          _frameXtvActiveServer = matchedSrv.name;
        }
      }
      _frameXtvActiveServer ??= FrameXTVStreamExtractor.defaultServer.name;
      _frameXtvActiveServerNotifier.value = _frameXtvActiveServer;

      final candidateStream =
          (_currentLink.extractedMp4Url != null &&
              _currentLink.extractedMp4Url!.isNotEmpty)
          ? _currentLink.extractedMp4Url!
          : originalUrl;

      if (!candidateStream.contains('/embed/')) {
        if (!mounted) return;
        setState(() => _statusMessage = "Buffering FrameXTV HD stream...");
        final ok = await _tryPlay(
          candidateStream,
          startAtPosition: startPosition,
        );
        if (ok) {
          _discoverFrameXTVExtrasInBackground();
          return;
        }
      }

      // If initial play failed or candidateStream was an embed URL, resolve fresh stream via FrameXTVStreamExtractor
      if (!mounted) return;
      setState(() {
        _isExtractingInBackground = true;
        _statusMessage =
            "⚡ Connecting to ${_frameXtvActiveServer ?? 'FrameXTV'} Stream Server...";
      });

      try {
        final tmdbId = _extractFrameXTVTmdbId();
        final isTv = _isFrameXTVSeries;
        final s = _currentFrameXTVSeasonNumber;
        final ep = _currentFrameXTVEpisodeNumber;

        if (tmdbId != null) {
          final targetServer = FrameXTVStreamExtractor.servers.firstWhere(
            (srv) => srv.name == _frameXtvActiveServer,
            orElse: () => FrameXTVStreamExtractor.getDefaultServer(
              mediaType: isTv ? 'tv' : 'movie',
            ),
          );
          final res = await FrameXTVStreamExtractor.instance.resolveStream(
            serverId: targetServer.id,
            mediaType: isTv ? 'tv' : 'movie',
            tmdbId: tmdbId,
            season: s,
            episode: ep,
            expectedTitle: _frameXtvExpectedTitle,
          );
          if (!mounted) return;

          if (res.isDirectMedia && res.url.isNotEmpty) {
            String streamToPlay = res.url;
            if (res.audioTracks != null && res.audioTracks!.isNotEmpty) {
              final hindiTrack = res.audioTracks!
                  .where((t) => t.isHindi)
                  .firstOrNull;
              if (hindiTrack != null && hindiTrack.url.isNotEmpty) {
                streamToPlay = hindiTrack.url;
              }
            }
            _healLinkWithWorkingUrl(streamToPlay);
            final resolvedServer = FrameXTVStreamExtractor.servers.firstWhere(
              (srv) => srv.id == res.serverId,
              orElse: () => targetServer,
            );
            setState(() {
              _isExtractingInBackground = false;
              _frameXtvActiveServer = resolvedServer.name;
              _frameXtvActiveServerNotifier.value = resolvedServer.name;
            });
            _parsedQualities.clear();
            _parsedQualities["Auto (Adaptive)"] = streamToPlay;
            if (res.qualities != null && res.qualities!.isNotEmpty) {
              for (final entry in res.qualities!.entries) {
                if (!entry.key.toLowerCase().contains('auto') &&
                    !entry.key.toLowerCase().contains('royal') &&
                    !entry.key.toLowerCase().contains('bravo') &&
                    !entry.key.toLowerCase().contains('echo') &&
                    !entry.key.toLowerCase().contains('foxtrot') &&
                    !entry.key.toLowerCase().contains('worker') &&
                    !entry.key.toLowerCase().contains('vps')) {
                  _parsedQualities[entry.key] = entry.value;
                }
              }
            }
            if (streamToPlay.toLowerCase().contains('.m3u8')) {
              _discoverQualitiesInBackground(streamToPlay);
            }
            if (res.audioTracks != null && res.audioTracks!.isNotEmpty) {
              _parsedAudioTracks.clear();
              for (final at in res.audioTracks!) {
                _parsedAudioTracks.add(
                  HlsAudioTrack(
                    rawName: at.trackId ?? at.label,
                    displayName: at.label,
                    language: at.language,
                    uri: at.url,
                    isDefault: at.isDefault,
                  ),
                );
              }
              _parsedAudioTracks.sort((a, b) {
                final aHindi =
                    a.language.toLowerCase().contains('hin') ||
                    a.displayName.toLowerCase().contains('hindi');
                final bHindi =
                    b.language.toLowerCase().contains('hin') ||
                    b.displayName.toLowerCase().contains('hindi');
                if (aHindi && !bHindi) return -1;
                if (!aHindi && bHindi) return 1;
                return 0;
              });
              final defaultTrack = _parsedAudioTracks.firstWhere(
                (t) => t.isDefault,
                orElse: () => _parsedAudioTracks.first,
              );
              _selectedAudioTrack = defaultTrack.displayName;
            }
            if (res.subtitles != null && res.subtitles!.isNotEmpty) {
              _parsedSubtitles.clear();
              _parsedSubtitles.addAll(res.subtitles!);
            }
            if (res.headers != null && res.headers!.isNotEmpty) {
              _activeStreamHeaders = res.headers;
            }
            final ok2 = await _tryPlay(
              streamToPlay,
              startAtPosition: startPosition,
            );
            if (ok2) return;
            if (streamToPlay != res.url) {
              final okOriginal = await _tryPlay(
                res.url,
                startAtPosition: startPosition,
              );
              if (okOriginal) return;
            }

            // Secondary fallback: Test alternate parsed resolutions/sources from FrameXTV result
            if (res.qualities != null && res.qualities!.isNotEmpty) {
              for (final alt in res.qualities!.values) {
                if (alt != res.url && alt.isNotEmpty) {
                  final okAlt = await _tryPlay(
                    alt,
                    startAtPosition: startPosition,
                  );
                  if (okAlt) {
                    _healLinkWithWorkingUrl(alt);
                    return;
                  }
                }
              }
            }
          } else if (!res.isDirectMedia && res.url.isNotEmpty) {
            setState(() {
              _isExtractingInBackground = false;
              _statusMessage = "Loading web stream player...";
            });
            _initWebPlayer(res.url);
            return;
          }
        }
      } catch (e) {
        debugPrint("Player FrameXTV extraction error: $e");
      }
      if (mounted) setState(() => _isExtractingInBackground = false);
    }

    // 2. Direct Media Fast-Path (.mp4, .m3u8, Bunny CDN, Cloudflare R2, S3 signed, etc.)
    if (isDirectMediaUrl(originalUrl)) {
      if (!mounted) return;
      setState(() => _statusMessage = "Buffering direct stream...");
      final ok = await _tryPlay(originalUrl, startAtPosition: startPosition);
      if (!mounted) return;
      if (ok) return;
    }

    // NOTE: Cached extractedMp4Url is intentionally NOT tried here.
    // Pornhub and many CDN URLs expire within minutes, causing stale-cache errors.
    // We always go straight to live extraction for reliable first-play.

    // 2c. Dynamic Domain Fallback & Self-Healing for CDN/Mirror Rotation (Kiwi/HotPic etc.)
    if (DomainResolverService.hasDomainFallbacks(originalUrl) ||
        (_currentLink.extractedMp4Url != null &&
            DomainResolverService.hasDomainFallbacks(
              _currentLink.extractedMp4Url!,
            ))) {
      final target =
          (_currentLink.extractedMp4Url != null &&
              _currentLink.extractedMp4Url!.isNotEmpty &&
              !_currentLink.extractedMp4Url!.contains('/embed/'))
          ? _currentLink.extractedMp4Url!
          : originalUrl;

      if (mounted) {
        setState(
          () => _statusMessage = "Resolving active CDN mirror domain...",
        );
      }
      final workingUrl = await DomainResolverService.findWorkingMediaUrl(
        target,
      );
      if (workingUrl != null && workingUrl.isNotEmpty && mounted) {
        final ok = await _tryPlay(workingUrl, startAtPosition: startPosition);
        if (ok) {
          _healLinkWithWorkingUrl(workingUrl);
          _showInPlayerToast("⚡ Auto-switched to active CDN mirror!");
          return;
        }
      }
    }

    // 4. ON-THE-FLY DIRECT CLIENT EXTRACTION (Always attempt to resolve direct stream first)
    if (!mounted) return;
    final isTelegramUrl =
        originalUrl.toLowerCase().contains('t.me/') ||
        originalUrl.toLowerCase().contains('telegram.me/') ||
        originalUrl.toLowerCase().contains('telegram.dog/') ||
        originalUrl.toLowerCase().contains('web.telegram.org/');
    setState(() {
      _isExtractingInBackground = true;
      _statusMessage = isTelegramUrl
          ? "ÃƒÂ°Ã…Â¸Ã¢â‚¬Å“Ã‚Â¡ Connecting to High-Speed Stream Engine..."
          : "Extracting high-speed video stream...";
    });

    final result = await UrlExtractorService.extractMediaUrl(originalUrl);

    if (!mounted) return;
    setState(() => _isExtractingInBackground = false);

    if (result.headers != null && result.headers!.isNotEmpty) {
      _activeStreamHeaders = result.headers;
    }

    if (result.extractedMp4Url != null &&
        isYouTubeUrl(result.extractedMp4Url!)) {
      final videoId = extractYouTubeId(result.extractedMp4Url!);
      if (videoId != null && videoId.isNotEmpty) {
        if (!kIsWeb && Platform.isWindows) {
          final directStream =
              await YoutubeDownloaderService.getDirectPlayableStream(
                result.extractedMp4Url!,
              );
          if (directStream != null && directStream.isNotEmpty) {
            final ok = await _tryPlay(
              directStream,
              startAtPosition: startPosition,
            );
            if (ok) return;
          }
        } else {
          _initYouTubePlayer(videoId);
          return;
        }
      }
    }

    if (result.qualities != null && result.qualities!.isNotEmpty) {
      _parsedQualities.addAll(result.qualities!);
    }
    if (result.subtitles != null && result.subtitles!.isNotEmpty) {
      _parsedSubtitles.addAll(result.subtitles!);
    }

    if ((result.extractedMp4Url != null &&
            result.extractedMp4Url!.isNotEmpty) ||
        (result.title != null && result.title!.isNotEmpty) ||
        (result.thumbnailUrl != null && result.thumbnailUrl!.isNotEmpty)) {
      final shouldUpdateTitle =
          !_currentLink.hasCustomTitle &&
          (result.title != null && result.title!.isNotEmpty);
      final shouldUpdateThumb =
          !_currentLink.hasCustomThumbnail &&
          (result.thumbnailUrl != null && result.thumbnailUrl!.isNotEmpty);

      // Don't save short-lived CDN URLs (Pornhub/phncdn tokens expire in minutes).
      // Saving them causes stale-cache playback failures on next open.
      final isExpiringUrl =
          result.extractedMp4Url != null &&
          (result.extractedMp4Url!.contains('phncdn.com') ||
              result.extractedMp4Url!.contains('workers.dev') ||
              result.extractedMp4Url!.contains('surify.online') ||
              result.extractedMp4Url!.contains('pornhub.com') ||
              result.extractedMp4Url!.contains('xhcdn.com') ||
              result.extractedMp4Url!.contains('xhpingcdn.com') ||
              result.extractedMp4Url!.contains('xhamster') ||
              result.extractedMp4Url!.contains('eporner') ||
              result.extractedMp4Url!.contains('indiansexstories') ||
              result.extractedMp4Url!.contains('pimpbunny'));

      final validExtractedMp4 =
          (!isExpiringUrl &&
              result.extractedMp4Url != null &&
              result.extractedMp4Url!.isNotEmpty &&
              UrlExtractorService.shouldSaveExtractedUrl(
                result.extractedMp4Url!,
              ))
          ? result.extractedMp4Url
          : _currentLink.extractedMp4Url; // keep old non-expiring value or null

      final updatedLink = _currentLink.copyWith(
        extractedMp4Url: validExtractedMp4,
        title: shouldUpdateTitle ? result.title! : _currentLink.title,
        thumbnailUrl: shouldUpdateThumb
            ? result.thumbnailUrl!
            : _currentLink.thumbnailUrl,
        extractedAt: DateTime.now(),
        duration: (result.duration != null && result.duration!.isNotEmpty)
            ? result.duration
            : _currentLink.duration,
        videoUploadDate:
            (result.videoUploadDate != null &&
                result.videoUploadDate!.isNotEmpty)
            ? result.videoUploadDate
            : _currentLink.videoUploadDate,
      );
      if (!mounted) return;
      setState(() => _currentLink = updatedLink);
      if (mounted && !widget.isTempPlayback && !_currentLink.isTemp) {
        context.read<LinkProvider>().updateLink(updatedLink);
        context.read<AlbumProvider>().updateCachedLinkInAlbums(updatedLink);
      }
    }

    // Attempt direct native playback if valid media stream was extracted
    if (result.extractedMp4Url != null &&
        result.extractedMp4Url!.isNotEmpty &&
        UrlExtractorService.shouldSaveExtractedUrl(result.extractedMp4Url!)) {
      if (_isWebPlayerUrl(result.extractedMp4Url!)) {
        _initWebPlayer(result.extractedMp4Url!);
        return;
      }

      String targetPlayUrl = result.extractedMp4Url!;
      if (result.needsProxy && !targetPlayUrl.contains('/api/proxy?url=')) {
        targetPlayUrl = BackendExtractorService.getProxiedStreamUrl(
          targetPlayUrl,
          referer: result.headers?['Referer'],
        );
      }

      if (!mounted) return;
      setState(() => _statusMessage = "Buffering video stream...");
      final ok = await _tryPlay(targetPlayUrl, startAtPosition: startPosition);
      if (!mounted) return;
      if (ok) return;

      // Retry with proxy if direct stream playback failed
      if (!targetPlayUrl.contains('/api/proxy?url=') &&
          !targetPlayUrl.contains('workers.dev') &&
          !targetPlayUrl.contains('surify.online')) {
        final String proxiedUrl;
        if (_isPhnCdn(targetPlayUrl)) {
          proxiedUrl =
              '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(targetPlayUrl)}&referer=${Uri.encodeComponent('https://www.pornhub.com/')}';
        } else if (_isXhCdn(targetPlayUrl)) {
          proxiedUrl =
              '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(targetPlayUrl)}&referer=${Uri.encodeComponent('https://xhwide.com/')}';
        } else {
          proxiedUrl = BackendExtractorService.getProxiedStreamUrl(
            targetPlayUrl,
            referer: result.headers?['Referer'],
          );
        }
        setState(
          () => _statusMessage = "Bypassing network restrictions via proxy...",
        );
        final proxyOk = await _tryPlay(
          proxiedUrl,
          startAtPosition: startPosition,
        );
        if (!mounted) return;
        if (proxyOk) return;
      }
    }

    // 5. Only use Web Player if extracted stream is explicitly an embed/web player URL
    if (result.extractedMp4Url != null &&
        result.extractedMp4Url!.isNotEmpty &&
        _isWebPlayerUrl(result.extractedMp4Url!)) {
      if (mounted) {
        setState(() => _statusMessage = "Loading web stream player...");
      }
      _initWebPlayer(result.extractedMp4Url!);
      return;
    }

    // Do NOT open raw website in WebView \u2014 report clear error and allow Retry!
    if (mounted) {
      final isMkv =
          originalUrl.toLowerCase().contains('.mkv') ||
          (_currentLink.extractedMp4Url?.toLowerCase().contains('.mkv') ??
              false);
      setState(() {
        _isInitializing = false;
        if (!kIsWeb && Platform.isWindows && isMkv) {
          _errorMessage =
              "Windows Media Player cannot decode this .mkv file format natively.\n\n"
              "ÃƒÂ°Ã…Â¸Ã¢â‚¬â„¢Ã‚Â¡ Tap 'Open in VLC Player' below to play instantly with full audio & video, "
              "or install K-Lite Codec Pack for in-app MKV playback.";
        } else {
          _errorMessage = (result.message.isNotEmpty && !result.success)
              ? result.message
              : "Could not play this video stream on this device.\nTap below to retry or open in VLC / external player.";
        }
      });
    }
  }

  Map<String, String> _getDownloadHeaders() {
    final Map<String, String> headers = {
      'User-Agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36',
      'Accept': '*/*',
      'Connection': 'keep-alive',
    };
    final origUrl = _currentLink.originalUrl;
    final streamUrl = _currentLink.extractedMp4Url ?? '';
    if (streamUrl.contains('ok.ru') ||
        streamUrl.contains('okcdn.ru') ||
        origUrl.contains('mkvfun')) {
      headers['Referer'] = 'https://ok.ru/';
      headers['Origin'] = 'https://ok.ru';
    } else if (origUrl.isNotEmpty) {
      headers['Referer'] = origUrl;
      try {
        final uri = Uri.parse(origUrl);
        headers['Origin'] = '${uri.scheme}://${uri.host}';
      } catch (_) {}
    }
    return headers;
  }

  // ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ Video Downloading Handler (Direct Gallery Save) ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬
  Future<void> _downloadVideo() async {
    if (_isDownloading) return;

    String? downloadUrl;
    if (_selectedQuality != "Auto (Adaptive)" &&
        _parsedQualities.containsKey(_selectedQuality)) {
      downloadUrl = _parsedQualities[_selectedQuality];
    }
    downloadUrl ??= _currentLink.extractedMp4Url;

    // ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ Check if YouTube URL ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬
    if (isYouTubeUrl(_currentLink.originalUrl) ||
        (downloadUrl != null && isYouTubeUrl(downloadUrl))) {
      final ytUrl = isYouTubeUrl(_currentLink.originalUrl)
          ? _currentLink.originalUrl
          : downloadUrl!;
      await _startYouTubeDownload(ytUrl);
      return;
    }

    // ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ In-App Stream URL Extractor ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬
    if (downloadUrl == null ||
        downloadUrl.isEmpty ||
        (!downloadUrl.toLowerCase().contains('.mp4') &&
            !downloadUrl.toLowerCase().contains('.m3u8'))) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              SizedBox(width: 10),
              Text("Extracting direct video stream..."),
            ],
          ),
          duration: Duration(seconds: 3),
          backgroundColor: AppColors.primary,
        ),
      );

      final result = await UrlExtractorService.extractMediaUrl(
        _currentLink.originalUrl,
      );
      if (!mounted) return;
      if (result.success &&
          result.extractedMp4Url != null &&
          result.extractedMp4Url!.isNotEmpty) {
        downloadUrl = result.extractedMp4Url;
      } else {
        downloadUrl = _currentLink.originalUrl;
      }
    }

    if (downloadUrl == null || downloadUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("❌ No direct downloadable video stream found."),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    _cancelToken = DownloadCancellationToken();
    DownloadNotificationService.setCancelCallback(_cancelDownload);
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
      _downloadStatusText = "Starting download...";
    });

    String fileName = "video_${DateTime.now().millisecondsSinceEpoch}.mp4";
    if (_currentLink.title.isNotEmpty) {
      final cleanTitle = _currentLink.title
          .replaceAll(RegExp(r'[^\w\s\.-]'), '')
          .replaceAll(' ', '_');
      if (cleanTitle.isNotEmpty) {
        fileName =
            "${cleanTitle.length > 25 ? cleanTitle.substring(0, 25) : cleanTitle}.mp4";
      }
    }

    // ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ Check if URL is an .m3u8 HLS Stream (With Quality Selector) ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬
    if (downloadUrl.toLowerCase().contains('.m3u8')) {
      await _startHlsDownload(downloadUrl, fileName);
      return;
    }

    // ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ Standard Direct MP4 Download ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬
    try {
      final uri = Uri.parse(downloadUrl);
      final request = http.Request('GET', uri);
      request.headers.addAll(_getDownloadHeaders());

      final client = http.Client();
      final response = await client.send(request);

      if (response.statusCode == 200) {
        final contentLength = response.contentLength ?? 0;
        final List<int> bytes = [];
        int downloaded = 0;

        await response.stream.listen((chunk) {
          if (_cancelToken?.isCancelled == true) return;
          bytes.addAll(chunk);
          downloaded += chunk.length;
          if (mounted) {
            final progress = contentLength > 0
                ? (downloaded / contentLength)
                : 0.5;
            final percent = (progress * 100).toInt();
            final mb = (downloaded / (1024 * 1024)).toStringAsFixed(1);
            final statusMsg = contentLength > 0
                ? "Downloading MP4: $percent% ($mb MB)"
                : "Downloading MP4: $mb MB";
            setState(() {
              _downloadProgress = progress;
              _downloadStatusText = statusMsg;
            });
            DownloadNotificationService.showProgressNotification(
              progressPercent: percent,
              statusText: statusMsg,
              title: _currentLink.title,
            );
          }
        }, cancelOnError: true).asFuture();

        if (_cancelToken?.isCancelled == true) {
          if (mounted) setState(() => _isDownloading = false);
          return;
        }

        final String savedPath = await _saveFileToGallery(bytes, fileName);

        if (mounted) {
          setState(() {
            _isDownloading = false;
            _downloadProgress = 1.0;
          });
          DownloadNotificationService.showCompletedNotification(
            title: _currentLink.title,
            savedPath: savedPath,
          );
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                "✅ Video saved to Gallery / Downloads!\nPath: $savedPath",
              ),
              backgroundColor: AppColors.success,
              duration: const Duration(seconds: 5),
            ),
          );
        }
      } else {
        DownloadNotificationService.dismissProgress();
        if (mounted) {
          setState(() => _isDownloading = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                "ÃƒÂ¢Ã‚ÂÃ…â€™ Video stream download failed (Server response error).",
              ),
              backgroundColor: AppColors.danger,
            ),
          );
        }
      }
    } catch (_) {
      DownloadNotificationService.dismissProgress();
      if (mounted) {
        setState(() => _isDownloading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "ÃƒÂ¢Ã‚ÂÃ…â€™ Direct video download failed. Please check connection.",
            ),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  Future<void> _startHlsDownload(String m3u8Url, String fileName) async {
    setState(() => _isFetchingQualities = true);

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            ),
            SizedBox(width: 10),
            Expanded(child: Text("Fetching fresh video stream URL...")),
          ],
        ),
        duration: Duration(days: 1),
        backgroundColor: AppColors.primary,
      ),
    );

    // ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ Step 1: Always fetch a fresh stream URL \u2014 m3u8 URLs expire quickly ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬
    String freshUrl = m3u8Url;
    try {
      final result = await UrlExtractorService.extractMediaUrl(
        _currentLink.originalUrl,
      );
      if (result.success &&
          result.extractedMp4Url != null &&
          result.extractedMp4Url!.isNotEmpty) {
        freshUrl = result.extractedMp4Url!;
        debugPrint('HLS download: Fresh URL obtained: $freshUrl');
      }
    } catch (e) {
      debugPrint('HLS download: Failed to refresh URL, using cached: $e');
    }

    if (!mounted) return;

    // ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ If fresh URL is a plain MP4, skip HLS segment logic \u2014 do direct download ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬
    final freshLower = freshUrl.toLowerCase();
    if (!freshLower.contains('.m3u8') && freshLower.contains('.mp4')) {
      setState(() => _isFetchingQualities = false);
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      debugPrint(
        'HLS download: extracted URL is MP4, switching to direct download',
      );
      _cancelToken = DownloadCancellationToken();
      DownloadNotificationService.setCancelCallback(_cancelDownload);
      setState(() {
        _isDownloading = true;
        _downloadProgress = 0.0;
        _downloadStatusText = "Starting MP4 download...";
      });
      await _runDirectMp4Download(freshUrl, fileName);
      return;
    }

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            ),
            SizedBox(width: 10),
            Expanded(
              child: Text("Fetching available HLS download qualities..."),
            ),
          ],
        ),
        duration: Duration(days: 1),
        backgroundColor: AppColors.primary,
      ),
    );

    // ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ Step 2: Parse qualities from the fresh URL ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬
    final dlHeaders = _getDownloadHeaders();
    final options = await HlsDownloaderService.parseHlsQualities(
      freshUrl,
      headers: dlHeaders,
    );
    if (!mounted) return;

    setState(() => _isFetchingQualities = false);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    String targetM3u8Url = freshUrl;

    if (options.length > 1) {
      final HlsQualityOption?
      selectedOption = await showModalBottomSheet<HlsQualityOption>(
        context: context,
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (ctx) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.glassBorder,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Icon(
                      Icons.stream_rounded,
                      color: AppColors.primaryLight,
                      size: 22,
                    ),
                    SizedBox(width: 8),
                    Text(
                      "Select HLS Video Download Quality",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ...options.map((opt) {
                  final is4K = opt.label.contains('4K');
                  final is2K = opt.label.contains('2K');
                  final is1080 =
                      opt.label.contains('Full HD') ||
                      opt.label.contains('1080');

                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    leading: Icon(
                      is4K || is2K
                          ? Icons.workspace_premium_rounded
                          : is1080
                          ? Icons.hd_rounded
                          : Icons.sd_rounded,
                      color: is4K
                          ? Colors.amber
                          : is2K
                          ? Colors.purpleAccent
                          : is1080
                          ? AppColors.primaryLight
                          : AppColors.textSecondary,
                    ),
                    title: Text(
                      opt.label,
                      style: TextStyle(
                        color: is4K ? Colors.amber : AppColors.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: is4K
                            ? Colors.amber.withValues(alpha: 0.15)
                            : AppColors.primary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: is4K ? Colors.amber : AppColors.primaryLight,
                        ),
                      ),
                      child: Text(
                        is4K
                            ? "4K ULTRA"
                            : is2K
                            ? "2K QHD"
                            : is1080
                            ? "1080p"
                            : "HLS",
                        style: TextStyle(
                          color: is4K ? Colors.amber : AppColors.primaryLight,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    onTap: () => Navigator.pop(ctx, opt),
                  );
                }),
              ],
            ),
          ),
        ),
      );

      if (selectedOption == null || !mounted) return;
      targetM3u8Url = selectedOption.streamUrl;
    }

    _cancelToken = DownloadCancellationToken();
    DownloadNotificationService.setCancelCallback(_cancelDownload);
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
      _downloadStatusText = "Starting download...";
    });

    // ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ Step 3: First download attempt ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬
    String? savedPath = await HlsDownloaderService.downloadHlsStream(
      m3u8Url: targetM3u8Url,
      fileName: fileName,
      cancelToken: _cancelToken,
      headers: dlHeaders,
      onProgress: (progress, statusText) {
        if (mounted && _cancelToken?.isCancelled != true) {
          setState(() {
            _downloadProgress = progress;
            _downloadStatusText = statusText;
          });
          DownloadNotificationService.showProgressNotification(
            progressPercent: (progress * 100).toInt(),
            statusText: statusText,
            title: _currentLink.title,
          );
        }
      },
    );

    // ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ Auto-retry: download returned null ÃƒÂ¢Ã¢â‚¬Â Ã¢â‚¬â„¢ URL expired mid-stream ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬
    // Re-extract a completely fresh URL from the original page and try once more.
    if (savedPath == null && mounted && _cancelToken?.isCancelled != true) {
      setState(() {
        _downloadProgress = 0.0;
        _downloadStatusText = "Stream URL expired \u2014 fetching fresh URL...";
      });
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "URL expired \u2014 fetching fresh stream & retrying...",
                  ),
                ),
              ],
            ),
            duration: Duration(days: 1),
            backgroundColor: AppColors.warning,
          ),
        );
      }

      String retryUrl = targetM3u8Url;
      try {
        final retryResult = await UrlExtractorService.extractMediaUrl(
          _currentLink.originalUrl,
        );
        if (retryResult.success &&
            retryResult.extractedMp4Url != null &&
            retryResult.extractedMp4Url!.isNotEmpty) {
          retryUrl = retryResult.extractedMp4Url!;
          debugPrint('HLS download retry: New URL = $retryUrl');
        }
      } catch (e) {
        debugPrint('HLS download retry: URL fetch error: $e');
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();

      // If retry URL is an MP4, switch to direct download
      final retryLower = retryUrl.toLowerCase();
      if (!retryLower.contains('.m3u8') && retryLower.contains('.mp4')) {
        debugPrint('HLS retry: got MP4, switching to direct download');
        setState(() {
          _downloadProgress = 0.0;
          _downloadStatusText = "Downloading MP4 directly...";
        });
        await _runDirectMp4Download(retryUrl, fileName);
        return;
      }

      setState(() {
        _downloadProgress = 0.0;
        _downloadStatusText = "Retrying with fresh HLS URL...";
      });

      savedPath = await HlsDownloaderService.downloadHlsStream(
        m3u8Url: retryUrl,
        fileName: fileName,
        cancelToken: _cancelToken,
        headers: dlHeaders,
        onProgress: (progress, statusText) {
          if (mounted && _cancelToken?.isCancelled != true) {
            setState(() {
              _downloadProgress = progress;
              _downloadStatusText = statusText;
            });
            DownloadNotificationService.showProgressNotification(
              progressPercent: (progress * 100).toInt(),
              statusText: statusText,
              title: _currentLink.title,
            );
          }
        },
      );
    }

    if (mounted) {
      setState(() => _isDownloading = false);
      if (_cancelToken?.isCancelled == true) {
        return;
      }
      if (savedPath != null && savedPath.isNotEmpty) {
        DownloadNotificationService.showCompletedNotification(
          title: _currentLink.title,
          savedPath: savedPath,
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("✅ Video saved to Gallery!\nPath: $savedPath"),
            backgroundColor: AppColors.success,
            duration: const Duration(seconds: 5),
          ),
        );
      } else {
        DownloadNotificationService.dismissProgress();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "ÃƒÂ¢Ã‚ÂÃ…â€™ HLS Video download failed. Stream URL could not be refreshed.",
            ),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  /// Direct HTTP byte-stream download for a plain MP4 URL ÃƒÂ¢Ã¢â‚¬Â Ã¢â‚¬â„¢ saved to Gallery.
  /// Called when the extracted URL turns out to be MP4 instead of HLS.
  Future<void> _runDirectMp4Download(String mp4Url, String fileName) async {
    try {
      final uri = Uri.parse(mp4Url);
      final request = http.Request('GET', uri);
      request.headers.addAll(_getDownloadHeaders());

      final client = http.Client();
      final response = await client.send(request);

      if (response.statusCode == 200) {
        final contentLength = response.contentLength ?? 0;
        final List<int> bytes = [];
        int downloaded = 0;

        await response.stream.listen((chunk) {
          if (_cancelToken?.isCancelled == true) return;
          bytes.addAll(chunk);
          downloaded += chunk.length;
          if (mounted) {
            final progress = contentLength > 0
                ? (downloaded / contentLength)
                : 0.5;
            final percent = (progress * 100).toInt();
            final mb = (downloaded / (1024 * 1024)).toStringAsFixed(1);
            final statusMsg = contentLength > 0
                ? "Downloading MP4: $percent% ($mb MB)"
                : "Downloading MP4: $mb MB";
            setState(() {
              _downloadProgress = progress;
              _downloadStatusText = statusMsg;
            });
            DownloadNotificationService.showProgressNotification(
              progressPercent: percent,
              statusText: statusMsg,
              title: _currentLink.title,
            );
          }
        }, cancelOnError: true).asFuture();

        if (_cancelToken?.isCancelled == true) {
          if (mounted) setState(() => _isDownloading = false);
          return;
        }

        final String savedPath = await _saveFileToGallery(bytes, fileName);

        if (mounted) {
          setState(() {
            _isDownloading = false;
            _downloadProgress = 1.0;
          });
          DownloadNotificationService.showCompletedNotification(
            title: _currentLink.title,
            savedPath: savedPath,
          );
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("✅ Video saved to Gallery!\nPath: $savedPath"),
              backgroundColor: AppColors.success,
              duration: const Duration(seconds: 5),
            ),
          );
        }
      } else {
        if (mounted) {
          setState(() => _isDownloading = false);
          DownloadNotificationService.dismissProgress();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                "ÃƒÂ¢Ã‚ÂÃ…â€™ MP4 download failed (${response.statusCode}).",
              ),
              backgroundColor: AppColors.danger,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isDownloading = false);
        DownloadNotificationService.dismissProgress();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("❌ MP4 download failed. Check your connection."),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  Future<void> _startYouTubeDownload(String ytUrl) async {
    try {
      await const MethodChannel(
        'video.play.in.link_saver/media_scanner',
      ).invokeMethod('requestStoragePermission');
    } catch (_) {}

    if (!mounted) return;

    setState(() => _isFetchingQualities = true);

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            ),
            SizedBox(width: 10),
            Expanded(
              child: Text("Fetching available YouTube download qualities..."),
            ),
          ],
        ),
        duration: Duration(days: 1),
        backgroundColor: AppColors.primary,
      ),
    );

    final options = await YoutubeDownloaderService.getAvailableQualities(ytUrl);
    if (!mounted) return;

    setState(() => _isFetchingQualities = false);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    if (options.isEmpty) {
      _showYouTubeDownloadNotice();
      return;
    }

    final YoutubeQualityOption?
    selectedOption = await showModalBottomSheet<YoutubeQualityOption>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.glassBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(
                    Icons.video_call_rounded,
                    color: AppColors.primaryLight,
                    size: 22,
                  ),
                  SizedBox(width: 8),
                  Text(
                    "Select YouTube Download Quality",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ...options.map((opt) {
                final isAudio = opt.isAudioOnly;
                final isMuxed = opt.isMuxed;
                final is4K =
                    opt.label.contains('2160') || opt.badgeText.contains('4K');
                final is2K =
                    opt.label.contains('1440') || opt.badgeText.contains('2K');
                final is1080 =
                    opt.label.contains('1080') ||
                    opt.badgeText.contains('1080');
                final is720 =
                    opt.label.contains('720') || opt.badgeText.contains('720');

                final badgeColor = isAudio
                    ? Colors.purpleAccent
                    : is4K
                    ? Colors.amber
                    : is2K
                    ? Colors.orangeAccent
                    : is1080
                    ? AppColors.primaryLight
                    : is720
                    ? Colors.cyanAccent
                    : isMuxed
                    ? Colors.lightGreenAccent
                    : Colors.blueAccent;

                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  leading: Icon(
                    isAudio
                        ? Icons.music_note_rounded
                        : is4K || is2K
                        ? Icons.workspace_premium_rounded
                        : is1080 || is720
                        ? Icons.hd_rounded
                        : isMuxed
                        ? Icons.flash_on_rounded
                        : Icons.movie_rounded,
                    color: badgeColor,
                  ),
                  title: Text(
                    opt.label,
                    style: TextStyle(
                      color: is4K
                          ? Colors.amber
                          : is2K
                          ? Colors.orangeAccent
                          : isAudio
                          ? Colors.purpleAccent
                          : AppColors.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: badgeColor),
                    ),
                    child: Text(
                      opt.badgeText,
                      style: TextStyle(
                        color: badgeColor,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  onTap: () => Navigator.pop(ctx, opt),
                );
              }),
            ],
          ),
        ),
      ),
    );

    if (selectedOption == null || !mounted) return;

    _cancelToken = DownloadCancellationToken();
    DownloadNotificationService.setCancelCallback(_cancelDownload);
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
      _downloadStatusText = "Starting download...";
    });

    final savedPath =
        await YoutubeDownloaderService.downloadYouTubeVideoWithOption(
          youtubeUrl: ytUrl,
          title: _currentLink.title,
          option: selectedOption,
          cancelToken: _cancelToken,
          onProgress: (progress, statusText) {
            if (mounted && _cancelToken?.isCancelled != true) {
              setState(() {
                _downloadProgress = progress;
                _downloadStatusText = statusText;
              });
              DownloadNotificationService.showProgressNotification(
                progressPercent: (progress * 100).toInt(),
                statusText: statusText,
                title: _currentLink.title,
              );
            }
          },
        );

    if (mounted) {
      setState(() => _isDownloading = false);
      if (_cancelToken?.isCancelled == true) {
        return;
      }
      if (savedPath != null && savedPath.isNotEmpty) {
        DownloadNotificationService.showCompletedNotification(
          title: _currentLink.title,
          savedPath: savedPath,
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              "✅ YouTube Video (${selectedOption.label}) saved to Gallery!\nPath: $savedPath",
            ),
            backgroundColor: AppColors.success,
            duration: const Duration(seconds: 5),
          ),
        );
      } else {
        DownloadNotificationService.dismissProgress();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "ÃƒÂ¢Ã‚ÂÃ…â€™ Could not download YouTube video. Please check connection and storage permissions.",
            ),
            backgroundColor: AppColors.danger,
            duration: Duration(seconds: 4),
          ),
        );
      }
    }
  }

  Future<String> _saveFileToGallery(List<int> bytes, String fileName) async {
    String finalSavedPath = '';

    // Candidate directories so video shows up under DCIM & Movies in Gallery
    final candidateDirs = [
      "/storage/emulated/0/DCIM/Camera",
      "/storage/emulated/0/DCIM/LinkSaver",
      "/storage/emulated/0/Movies/LinkSaver",
      "/storage/emulated/0/Download",
    ];

    for (final dirPath in candidateDirs) {
      try {
        final dir = Directory(dirPath);
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
        final filePath = "$dirPath/$fileName";
        final file = File(filePath);
        await file.writeAsBytes(bytes);
        finalSavedPath = filePath;

        // Trigger Android MediaScanner so file appears instantly in Phone Gallery
        _scanFileForGallery(filePath);

        // Save ONLY 1 single copy in Gallery
        break;
      } catch (_) {}
    }

    if (finalSavedPath.isNotEmpty) {
      return finalSavedPath;
    }

    // Last resort: save to app's private cache (always writable, no permission needed)
    final cacheDir = await getTemporaryDirectory();
    final fallbackFile = File('${cacheDir.path}/$fileName');
    await fallbackFile.writeAsBytes(bytes);
    _scanFileForGallery(fallbackFile.path);
    return fallbackFile.path;
  }

  void _scanFileForGallery(String path) {
    if (!Platform.isAndroid) return;
    try {
      const MethodChannel(
        'video.play.in.link_saver/media_scanner',
      ).invokeMethod('scanFile', {'path': path}).catchError((_) => null);
    } catch (_) {}
  }

  void _showYouTubeDownloadNotice() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.file_download_outlined, color: AppColors.primaryLight),
            SizedBox(width: 8),
            Text(
              "Download YouTube Video",
              style: TextStyle(color: AppColors.textPrimary, fontSize: 16),
            ),
          ],
        ),
        content: Text(
          "YouTube videos require direct external download via web browser.",
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text("Cancel", style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _openInBrowser();
            },
            icon: const Icon(Icons.open_in_browser, size: 16),
            label: const Text("Download in Browser"),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  void _shareLink() {
    DirectMediaShareSheet.showForLink(context, _currentLink);
  }

  void _copyOriginalUrl() {
    Clipboard.setData(ClipboardData(text: _currentLink.originalUrl));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("Original URL copied to clipboard!"),
        backgroundColor: AppColors.primary,
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _openInBrowser() async {
    final urlString = _currentLink.originalUrl;
    final Uri? uri = Uri.tryParse(urlString);
    if (uri != null) {
      try {
        final bool launched = await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
        if (!launched && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Could not open browser for this URL"),
              backgroundColor: AppColors.danger,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("Error opening browser: $e"),
              backgroundColor: AppColors.danger,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  /// Open active or direct stream URL in VLC Media Player on Windows desktop, or external player
  Future<void> _openInVlcOrExternalPlayer() async {
    final streamUrl =
        _activePlayingDirectUrl ??
        _currentLink.extractedMp4Url ??
        _currentLink.originalUrl;
    if (streamUrl.isEmpty) return;

    if (!kIsWeb && Platform.isWindows) {
      const vlcPaths = [
        r'C:\Program Files\VideoLAN\VLC\vlc.exe',
        r'C:\Program Files (x86)\VideoLAN\VLC\vlc.exe',
      ];
      for (final path in vlcPaths) {
        if (File(path).existsSync()) {
          try {
            await Process.start(path, [streamUrl]);
            _showInPlayerToast("🚀 Opened in VLC Media Player!");
            return;
          } catch (e) {
            debugPrint("VLC launch error: $e");
          }
        }
      }
    }

    try {
      final uri = Uri.parse(streamUrl);
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Could not open external player for this stream"),
            backgroundColor: AppColors.danger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error opening external player: $e"),
            backgroundColor: AppColors.danger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Widget _buildYouTubeLikeDislikePill(BuildContext context) {
    final authUser = context.read<AuthProvider>().userModel;
    return Consumer<LikedVideosProvider>(
      builder: (context, likedProv, _) {
        final isLiked = likedProv.isLiked(link: _currentLink);
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: isLiked
                ? const Color(0xFFEF4444).withValues(alpha: 0.14)
                : AppColors.cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isLiked
                  ? const Color(0xFFEF4444).withValues(alpha: 0.7)
                  : AppColors.glassBorder,
              width: isLiked ? 1.5 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: isLiked
                    ? const Color(0xFFEF4444).withValues(alpha: 0.25)
                    : AppColors.shadowColor,
                blurRadius: isLiked ? 6 : 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: () async {
                  final nowLiked = await context
                      .read<LikedVideosProvider>()
                      .toggleLike(authUser.uid, _currentLink);
                  if (mounted) {
                    setState(() {
                      if (nowLiked) _isDisliked = false;
                    });
                  }
                  if (nowLiked) {
                    _showInPlayerToast("Liked video 👍");
                  } else {
                    _showInPlayerToast("Removed from Liked videos");
                  }
                },
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(20),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isLiked
                            ? Icons.thumb_up_alt_rounded
                            : Icons.thumb_up_alt_outlined,
                        size: 15,
                        color: isLiked
                            ? const Color(0xFFEF4444)
                            : AppColors.textPrimary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _currentLink.likes > 0
                            ? "${isLiked ? 'Liked' : 'Like'} • ${NumberFormat.compact().format(_currentLink.likes)}"
                            : (isLiked ? "Liked" : "Like"),
                        style: TextStyle(
                          color: isLiked
                              ? const Color(0xFFEF4444)
                              : AppColors.textPrimary,
                          fontSize: 12,
                          fontWeight: isLiked
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                width: 1,
                height: 16,
                color: isLiked
                    ? const Color(0xFFEF4444).withValues(alpha: 0.35)
                    : AppColors.glassBorder,
              ),
              InkWell(
                onTap: () {
                  setState(() {
                    _isDisliked = !_isDisliked;
                  });
                  if (_isDisliked) {
                    if (isLiked) {
                      context.read<LikedVideosProvider>().toggleLike(
                        authUser.uid,
                        _currentLink,
                      );
                    }
                    _showInPlayerToast("Disliked video 👎");
                  } else {
                    _showInPlayerToast("Removed dislike");
                  }
                },
                borderRadius: const BorderRadius.horizontal(
                  right: Radius.circular(20),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 8,
                  ),
                  child: Icon(
                    _isDisliked
                        ? Icons.thumb_down_alt_rounded
                        : Icons.thumb_down_alt_outlined,
                    size: 15,
                    color: _isDisliked
                        ? AppColors.primary
                        : AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    Color? color,
    required VoidCallback onTap,
    Gradient? gradient,
    bool isActive = false,
  }) {
    final themeColor =
        color ?? (isActive ? AppColors.primary : AppColors.textPrimary);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        splashColor: themeColor.withValues(alpha: 0.2),
        highlightColor: themeColor.withValues(alpha: 0.1),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
          decoration: BoxDecoration(
            gradient: gradient,
            color: gradient == null
                ? (isActive
                      ? AppColors.primary.withValues(alpha: 0.16)
                      : AppColors.cardBg)
                : null,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: gradient == null
                  ? (isActive
                        ? AppColors.primary.withValues(alpha: 0.55)
                        : AppColors.glassBorder)
                  : Colors.transparent,
              width: isActive ? 1.5 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: gradient != null
                    ? AppColors.primary.withValues(alpha: 0.3)
                    : (isActive
                          ? AppColors.primary.withValues(alpha: 0.22)
                          : AppColors.shadowColor),
                blurRadius: gradient != null ? 6 : (isActive ? 5 : 3),
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                color: gradient != null ? Colors.white : themeColor,
                size: 15,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: gradient != null ? Colors.white : themeColor,
                  fontSize: 12,
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool get _isFrameXTVMedia {
    final orig = _currentLink.originalUrl.toLowerCase();
    final ext = (_currentLink.extractedMp4Url ?? '').toLowerCase();
    return _currentLink.id.startsWith('framextv_') ||
        _currentLink.category.toLowerCase().contains('framextv') ||
        orig.contains('framextv') ||
        ext.contains('dragonballzfans.xyz') ||
        ext.contains('workers.dev') ||
        ext.contains('fcxmb.com') ||
        ext.contains('films365.org');
  }

  /// Show FrameXTV Server Switcher Bottom Sheet (matching official FrameXTV UI from screenshot)
  void _showFrameXTVServerSelector(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final screenHeight = MediaQuery.of(ctx).size.height;
        final screenWidth = MediaQuery.of(ctx).size.width;
        final isDesktop = screenWidth > 600;

        return Center(
          child: Container(
            constraints: BoxConstraints(
              maxHeight: screenHeight * 0.85,
              maxWidth: isDesktop ? 500 : 420,
            ),
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.12),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.5),
                  blurRadius: 32,
                  spreadRadius: 4,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top Grabber & Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFF6366F1,
                              ).withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.dns_rounded,
                              color: Color(0xFF818CF8),
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Text(
                            "SELECT SERVER",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Colors.white54,
                          size: 20,
                        ),
                        onPressed: () => Navigator.pop(ctx),
                        splashRadius: 18,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ],
                  ),
                ),
                const Divider(color: Colors.white12, height: 1),
                const SizedBox(height: 8),

                // Server List
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    itemCount: FrameXTVStreamExtractor.servers.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, idx) {
                      final server = FrameXTVStreamExtractor.servers[idx];
                      final isConnected =
                          (_frameXtvActiveServer ??
                              FrameXTVStreamExtractor.defaultServer.name) ==
                          server.name;
                      final isAvailable = server.isAvailable;

                      return InkWell(
                        onTap: () {
                          if (!isAvailable) {
                            _showInPlayerToast(
                              "${server.name} is currently offline. Please choose an available server.",
                            );
                            return;
                          }
                          Navigator.pop(ctx);
                          _switchFrameXTVServer(server);
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: isConnected
                                ? const Color(
                                    0xFF6366F1,
                                  ).withValues(alpha: 0.15)
                                : const Color(
                                    0xFF1E293B,
                                  ).withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isConnected
                                  ? const Color(0xFF6366F1)
                                  : Colors.white.withValues(alpha: 0.06),
                              width: isConnected ? 1.4 : 1.0,
                            ),
                          ),
                          child: Row(
                            children: [
                              Text(
                                server.name,
                                style: TextStyle(
                                  color: isAvailable
                                      ? Colors.white
                                      : Colors.white38,
                                  fontSize: 13.5,
                                  fontWeight: isConnected
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 8),
                              // Pill Badges matching screenshot
                              if (server.providerKey == 'bowler') ...[
                                _buildServerTag("FHD", const Color(0xFF38BDF8)),
                                const SizedBox(width: 4),
                                _buildServerTag(
                                  "Multi-Lang",
                                  const Color(0xFFA855F7),
                                ),
                              ] else if (server.providerKey == 'titan') ...[
                                _buildServerTag(
                                  "Direct MP4",
                                  const Color(0xFF34D399),
                                ),
                              ] else if (server.providerKey == 'giant') ...[
                                _buildServerTag(
                                  "Multi-Audio",
                                  const Color(0xFFFBBF24),
                                ),
                              ] else if (server.providerKey ==
                                  'executioner') ...[
                                _buildServerTag("FHD", const Color(0xFF818CF8)),
                              ] else if (server.providerKey ==
                                  'super_barbarian') ...[
                                _buildServerTag("4K", const Color(0xFFF59E0B)),
                              ] else if (server.providerKey == 'root_rider' ||
                                  server.providerKey == 'battle_copter') ...[
                                _buildServerTag("FHD", Colors.grey),
                              ],
                              const Spacer(),
                              // Status Indicator matching screenshot
                              if (isConnected)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: const [
                                    Text(
                                      "Connected",
                                      style: TextStyle(
                                        color: Color(0xFF10B981),
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    SizedBox(width: 4),
                                    Icon(
                                      Icons.wifi_rounded,
                                      color: Color(0xFF10B981),
                                      size: 15,
                                    ),
                                  ],
                                )
                              else if (isAvailable)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFF10B981),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    const Text(
                                      "Available",
                                      style: TextStyle(
                                        color: Color(0xFF10B981),
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                )
                              else
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: const BoxDecoration(
                                        color: Colors.redAccent,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    const Text(
                                      "Offline",
                                      style: TextStyle(
                                        color: Colors.redAccent,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildServerTag(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 0.8),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 9.5,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  /// Switch video stream provider seamlessly at current playback position
  Future<void> _switchFrameXTVServer(FrameXTVServer server) async {
    if (_isSwitchingServer) return;
    _isSwitchingServer = true;

    _showInPlayerToast("Connecting to ${server.name}...");
    final currentPos = _videoPlayerController?.value.position ?? Duration.zero;

    // Centralized reliable TMDB & Series metadata resolution
    final tmdbId = _extractFrameXTVTmdbId();
    final isTv = _isFrameXTVSeries;
    final s = _currentFrameXTVSeasonNumber;
    final ep = _currentFrameXTVEpisodeNumber;

    if (tmdbId == null) {
      _isSwitchingServer = false;
      _showInPlayerToast("Unable to resolve title ID for server switch");
      return;
    }

    try {
      final res = await FrameXTVStreamExtractor.instance.fetchStreamForProvider(
        tmdbId: tmdbId,
        providerKey: server.providerKey,
        isTv: isTv,
        season: s,
        episode: ep,
        expectedTitle: _frameXtvExpectedTitle,
      );

      if (res != null && res.isDirectMedia && res.url.isNotEmpty) {
        String streamToPlay = res.url;
        if (res.audioTracks != null && res.audioTracks!.isNotEmpty) {
          final hindiTrack = res.audioTracks!
              .where((t) => t.isHindi)
              .firstOrNull;
          if (hindiTrack != null && hindiTrack.url.isNotEmpty) {
            streamToPlay = hindiTrack.url;
          }
        }
        _parsedQualities.clear();
        _parsedQualities["Auto (Adaptive)"] = streamToPlay;
        if (res.qualities != null && res.qualities!.isNotEmpty) {
          for (final entry in res.qualities!.entries) {
            final k = entry.key.toLowerCase();
            if (!k.contains('auto') &&
                !k.contains('royal') &&
                !k.contains('bravo') &&
                !k.contains('echo') &&
                !k.contains('foxtrot') &&
                !k.contains('worker') &&
                !k.contains('vps')) {
              _parsedQualities[entry.key] = entry.value;
            }
          }
        }
        if (streamToPlay.toLowerCase().contains('.m3u8')) {
          _discoverQualitiesInBackground(streamToPlay);
        }
        if (res.audioTracks != null && res.audioTracks!.isNotEmpty) {
          _parsedAudioTracks.clear();
          for (final at in res.audioTracks!) {
            _parsedAudioTracks.add(
              HlsAudioTrack(
                rawName: at.trackId ?? at.label,
                displayName: at.label,
                language: at.language,
                uri: at.url,
                isDefault: at.isDefault,
              ),
            );
          }
          _parsedAudioTracks.sort((a, b) {
            final aHindi =
                a.language.toLowerCase().contains('hin') ||
                a.displayName.toLowerCase().contains('hindi');
            final bHindi =
                b.language.toLowerCase().contains('hin') ||
                b.displayName.toLowerCase().contains('hindi');
            if (aHindi && !bHindi) return -1;
            if (!aHindi && bHindi) return 1;
            return 0;
          });
          final defaultTrack = _parsedAudioTracks.firstWhere(
            (t) => t.isDefault,
            orElse: () => _parsedAudioTracks.first,
          );
          _selectedAudioTrack = defaultTrack.displayName;
        }
        if (res.subtitles != null && res.subtitles!.isNotEmpty) {
          _parsedSubtitles.clear();
          _parsedSubtitles.addAll(res.subtitles!);
        }

        final actualServer = FrameXTVStreamExtractor.servers.firstWhere(
          (srv) => srv.id == res.serverId,
          orElse: () => server,
        );
        final usedFallback = actualServer.id != server.id;

        setState(() {
          _frameXtvActiveServer = actualServer.name;
          _frameXtvActiveServerNotifier.value = actualServer.name;
        });

        final ok = await _tryPlay(streamToPlay, startAtPosition: currentPos);
        if (ok) {
          _showInPlayerToast(
            usedFallback
                ? "${server.name} served a different title. Playing the verified ${actualServer.name} stream."
                : "Connected to ${server.name}!",
          );
        } else {
          _showInPlayerToast(
            "Stream from ${actualServer.name} could not buffer, retrying...",
          );
        }
      } else {
        _showInPlayerToast(
          "${server.name} has no available stream for this title. Try another server.",
        );
      }
    } catch (e) {
      debugPrint("FrameXTV switch server error: $e");
      _showInPlayerToast("Error switching to ${server.name}");
    } finally {
      _isSwitchingServer = false;
    }
  }

  void _showSpeedSelector(BuildContext context) {
    HapticFeedback.lightImpact();
    final speeds = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: const Color(0xFF14141E),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.speed_rounded,
                      color: AppColors.primaryLight,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    "Playback Speed",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Colors.white70,
                    ),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: speeds.map((speed) {
                  final isSelected =
                      (_currentPlaybackSpeed - speed).abs() < 0.05;
                  return InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _currentPlaybackSpeed = speed;
                      });
                      _videoPlayerController?.setPlaybackSpeed(speed);
                      _youtubeController?.setPlaybackRate(speed);
                      PlaybackSettingsService.preferredPlaybackSpeed = speed;
                      Navigator.of(ctx).pop();
                      _showInPlayerToast(
                        "Speed set to ${speed == 1.0 ? 'Normal (1.0x)' : '${speed}x'}",
                      );
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.primary.withValues(alpha: 0.25)
                            : Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected
                              ? AppColors.primaryLight
                              : Colors.white.withValues(alpha: 0.1),
                          width: isSelected ? 1.5 : 1,
                        ),
                      ),
                      child: Text(
                        speed == 1.0 ? "Normal (1.0x)" : "${speed}x",
                        style: TextStyle(
                          color: isSelected ? Colors.white : Colors.white70,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.w500,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }

  void _showPlayerSettingsModal(BuildContext context) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetCtx) {
        final hasAudioTracks = _parsedAudioTracks.isNotEmpty;
        final hasSubtitles = _parsedSubtitles.isNotEmpty;
        final isFrameX = _isFrameXTVMedia;

        return Container(
          decoration: BoxDecoration(
            color: const Color(0xFF161622),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.6),
                blurRadius: 24,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: Colors.white30,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Icon(
                    Icons.tune_rounded,
                    color: AppColors.primaryLight,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    "Playback Settings",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Colors.white54,
                      size: 20,
                    ),
                    onPressed: () => Navigator.of(sheetCtx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // 1. Quality Setting Tile
              _buildPlayerSettingTile(
                icon: Icons.high_quality_rounded,
                title: "Quality",
                value: _selectedQuality,
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _showQualitySelector(context);
                },
              ),

              // 2. Playback Speed Tile
              _buildPlayerSettingTile(
                icon: Icons.speed_rounded,
                title: "Playback Speed",
                value: _currentPlaybackSpeed == 1.0
                    ? "Normal (1.0x)"
                    : "${_currentPlaybackSpeed}x",
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _showSpeedSelector(context);
                },
              ),

              // 2b. Autoplay Next Video Tile
              _buildPlayerSettingTile(
                icon: Icons.playlist_play_rounded,
                title: "Autoplay Next",
                value: PlaybackSettingsService.autoPlayNext ? "On" : "Off",
                badgeColor: PlaybackSettingsService.autoPlayNext
                    ? const Color(0xFF10B981)
                    : Colors.white38,
                onTap: () {
                  setState(() {
                    PlaybackSettingsService.setAutoPlayNext(
                      !PlaybackSettingsService.autoPlayNext,
                    );
                  });
                  Navigator.of(sheetCtx).pop();
                  _showInPlayerToast(
                    PlaybackSettingsService.autoPlayNext
                        ? "AutoPlay Next: ON ⚡"
                        : "AutoPlay Next: OFF",
                  );
                },
              ),

              // 3. Audio Track Tile (If available)
              if (hasAudioTracks)
                _buildPlayerSettingTile(
                  icon: Icons.audiotrack_rounded,
                  title: "Audio Track",
                  value: _selectedAudioTrack,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _showAudioLanguageSelector(context);
                  },
                ),

              // 4. Subtitles Tile (If available)
              if (hasSubtitles)
                _buildPlayerSettingTile(
                  icon: Icons.subtitles_rounded,
                  title: "Captions / Subtitles",
                  value: _selectedSubtitle,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _showSubtitleSelector(context);
                  },
                ),

              // 5. Server Selector Tile (FrameXTV)
              if (isFrameX)
                _buildPlayerSettingTile(
                  icon: Icons.dns_rounded,
                  title: "Streaming Server",
                  value:
                      _frameXtvActiveServer ??
                      FrameXTVStreamExtractor.defaultServer.name,
                  badgeColor: const Color(0xFF10B981),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _showFrameXTVServerSelector(context);
                  },
                ),

              // 6. Picture-in-Picture Tile
              _buildPlayerSettingTile(
                icon: Icons.picture_in_picture_alt_rounded,
                title: "Picture-in-Picture (PiP)",
                value: "Open mini player",
                onTap: () async {
                  Navigator.of(sheetCtx).pop();
                  final ok = await PipService.enterPip();
                  if (!ok) {
                    _showInPlayerToast(
                      "PiP not supported or enabled on device",
                    );
                  }
                },
              ),

              // 7. Video Info & Description
              _buildPlayerSettingTile(
                icon: Icons.info_outline_rounded,
                title: "Video Details & Description",
                value: "View details",
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _showFullTitleAndDescriptionModal(context);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPlayerSettingTile({
    required IconData icon,
    required String title,
    required String value,
    required VoidCallback onTap,
    Color? badgeColor,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          child: Row(
            children: [
              Icon(icon, color: Colors.white70, size: 21),
              const SizedBox(width: 14),
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 3.5,
                ),
                decoration: BoxDecoration(
                  color: (badgeColor ?? Colors.white).withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: (badgeColor ?? Colors.white).withValues(alpha: 0.25),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  value,
                  style: TextStyle(
                    color: badgeColor ?? Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              const Icon(
                Icons.chevron_right_rounded,
                color: Colors.white38,
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Show Quality Selection Bottom Sheet (Supports HD Movies, Episodes & Standard Streams)
  void _showQualitySelector(BuildContext context) async {
    if (_isYouTube && _parsedQualities.length <= 1 && !_isFetchingQualities) {
      _isFetchingQualities = true;
      final videoId = extractYouTubeId(_currentLink.originalUrl);
      if (videoId != null && videoId.isNotEmpty) {
        final fullYtUrl = "https://www.youtube.com/watch?v=$videoId";
        final options = await YoutubeDownloaderService.getAvailableQualities(
          fullYtUrl,
        );
        if (mounted) {
          setState(() {
            for (final opt in options) {
              if (!opt.isAudioOnly) {
                String resLabel = opt.videoStream.qualityLabel;
                if (resLabel.isEmpty) resLabel = opt.badgeText;
                if (resLabel.isNotEmpty) {
                  _parsedQualities[resLabel] = opt.videoStream.url.toString();
                }
              }
            }
          });
        }
      }
      _isFetchingQualities = false;
    }

    if (!_isYouTube && _parsedQualities.length <= 1 && !_isFetchingQualities) {
      final direct =
          _parsedQualities["Auto (Adaptive)"] ??
          _currentLink.extractedMp4Url ??
          _currentLink.originalUrl;
      if (direct.isNotEmpty && direct.toLowerCase().contains('.m3u8')) {
        await _fetchAndParseQualities(direct);
      }
    }

    _parsedQualities.removeWhere((k, _) {
      final lk = k.toLowerCase();
      return (lk.contains("bravo") ||
              lk.contains("echo") ||
              lk.contains("foxtrot") ||
              lk.contains("worker") ||
              lk.contains("vps")) &&
          !lk.startsWith("1080") &&
          !lk.startsWith("720") &&
          !lk.startsWith("480") &&
          !lk.startsWith("360");
    });

    if (!mounted || !context.mounted) return;

    final availableHdQualities = _getAvailableHdQualities();
    final hasHdQualities = availableHdQualities.isNotEmpty;
    final hasStandardQualities = _parsedQualities.length > 1;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final screenHeight = MediaQuery.of(ctx).size.height;
        final screenWidth = MediaQuery.of(ctx).size.width;
        final isDesktop = screenWidth > 600;

        return Center(
          child: Container(
            constraints: BoxConstraints(
              maxHeight: screenHeight * 0.78,
              maxWidth: isDesktop ? 540 : 460,
            ),
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.glassBorder, width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: AppColors.shadowColor.withValues(alpha: 0.18),
                  blurRadius: 28,
                  spreadRadius: 4,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top Grabber
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 6),
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.textMuted.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                // Header Bar
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: AppColors.primary.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Icon(
                          hasHdQualities
                              ? Icons.high_quality_rounded
                              : Icons.hd_rounded,
                          color: AppColors.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              hasHdQualities
                                  ? "Select Video Stream Quality"
                                  : "Playback Quality",
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              hasHdQualities
                                  ? (_currentHdEpisode != null
                                        ? "Episode ${_currentHdEpisode!.episodeNumber} \u2022 ${_currentHdEpisode!.title}"
                                        : (_currentHdMediaItem?.cleanTitle ??
                                              _currentLink.title))
                                  : "Instant high-speed stream switcher",
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 11.5,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.close_rounded,
                          color: AppColors.textSecondary,
                          size: 20,
                        ),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                Divider(color: AppColors.glassBorder, height: 1),

                // Qualities Body
                if (hasHdQualities)
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      itemCount: availableHdQualities.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final option = availableHdQualities[index];
                        return _buildInPlayerHdQualityCard(ctx, option);
                      },
                    ),
                  )
                else if (!hasStandardQualities)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceLight,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.auto_awesome_rounded,
                            color: Colors.amberAccent,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "Auto (Original High Quality)",
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                "Playing at highest original stream quality provided by server.",
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      itemCount: _parsedQualities.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final label = _parsedQualities.keys.elementAt(index);
                        final url = _parsedQualities[label]!;
                        final isSelected = _selectedQuality == label;

                        String detail = "High Definition Stream";
                        Color badgeColor = AppColors.primary;
                        if (label.contains("Auto")) {
                          detail = "Adaptive bandwidth master playlist";
                          badgeColor = Colors.tealAccent;
                        } else if (label.contains("4K") ||
                            label.contains("2160p")) {
                          detail = "4K Ultra HD \u2022 Crystal Clear";
                          badgeColor = const Color(0xFFF59E0B);
                        } else if (label.contains("1080p")) {
                          detail = "Full HD stream \u2022 1080p";
                          badgeColor = AppColors.secondary;
                        } else if (label.contains("720p")) {
                          detail = "HD stream \u2022 High definition";
                          badgeColor = AppColors.primary;
                        } else if (label.contains("480p")) {
                          detail = "SD stream \u2022 Standard definition";
                          badgeColor = const Color(0xFF10B981);
                        } else if (label.contains("360p")) {
                          detail = "Medium quality \u2022 Data saver";
                          badgeColor = Colors.cyan;
                        } else if (label.contains("240p")) {
                          detail = "Low quality \u2022 Minimal data usage";
                          badgeColor = Colors.grey;
                        }

                        return InkWell(
                          onTap: () {
                            Navigator.pop(ctx);
                            _changeQuality(label, url);
                          },
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? badgeColor.withValues(alpha: 0.14)
                                  : AppColors.surfaceLight,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSelected
                                    ? badgeColor.withValues(alpha: 0.6)
                                    : AppColors.glassBorder,
                                width: isSelected ? 1.4 : 1.0,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: badgeColor.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: badgeColor.withValues(alpha: 0.4),
                                    ),
                                  ),
                                  child: Center(
                                    child: Text(
                                      label.split(" ").first,
                                      style: TextStyle(
                                        color: badgeColor,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        label,
                                        style: TextStyle(
                                          color: isSelected
                                              ? badgeColor
                                              : AppColors.textPrimary,
                                          fontWeight: isSelected
                                              ? FontWeight.bold
                                              : FontWeight.w600,
                                          fontSize: 14,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        detail,
                                        style: TextStyle(
                                          color: isSelected
                                              ? badgeColor.withValues(
                                                  alpha: 0.8,
                                                )
                                              : AppColors.textMuted,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (isSelected)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: badgeColor.withValues(alpha: 0.25),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: badgeColor.withValues(
                                          alpha: 0.5,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.check_circle_rounded,
                                          color: badgeColor,
                                          size: 12,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          "Active",
                                          style: TextStyle(
                                            color: badgeColor,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Builds a rich, systematic card for an HD Quality Option inside the player
  Widget _buildInPlayerHdQualityCard(
    BuildContext bottomSheetContext,
    HdQualityOption q,
  ) {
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

    // 2. Extra Feature Tags
    final List<String> extraTags = [];
    if (lower.contains("10bit") || lower.contains("10-bit")) {
      extraTags.add("10-Bit");
    }
    if (lower.contains("hevc") ||
        lower.contains("h.265") ||
        lower.contains("x265")) {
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

    Color qualityColor = const Color(
      0xFF10B981,
    ); // Emerald Green for 480p / standard
    if (is4K) {
      qualityColor = const Color(0xFFF59E0B); // Amber / Gold for 4K
    } else if (is1080) {
      qualityColor = AppColors.secondary; // Violet / Cyan for 1080p
    } else if (is720) {
      qualityColor = AppColors.primary; // Coral / Red for 720p
    }

    // Is this quality currently playing?
    final isSelected =
        _selectedQuality.toLowerCase().contains(primaryRes.toLowerCase()) ||
        _selectedQuality.toLowerCase() == raw.toLowerCase();

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.pop(bottomSheetContext);
          _changeHdQuality(q);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                qualityColor.withValues(alpha: isSelected ? 0.20 : 0.08),
                AppColors.surfaceLight.withValues(
                  alpha: isSelected ? 0.6 : 0.25,
                ),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: qualityColor.withValues(alpha: isSelected ? 0.75 : 0.28),
              width: isSelected ? 1.6 : 1.0,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: qualityColor.withValues(alpha: 0.22),
                      blurRadius: 10,
                      spreadRadius: 1,
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  // Resolution Pill Badge
                  Container(
                    width: is4K ? 64 : 52,
                    height: 44,
                    decoration: BoxDecoration(
                      color: qualityColor.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: qualityColor.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Center(
                      child: Text(
                        primaryRes,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: qualityColor,
                          fontWeight: FontWeight.w900,
                          fontSize: is4K ? 11.5 : 13,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Title, File Size & Playing State
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                "$primaryRes Stream",
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14.5,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (isSelected)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: qualityColor.withValues(alpha: 0.25),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: qualityColor.withValues(alpha: 0.6),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.play_circle_fill_rounded,
                                      color: qualityColor,
                                      size: 12,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      "Playing Now",
                                      style: TextStyle(
                                        color: qualityColor,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),

                        // Size & Audio Format Tags
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (q.size.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceLight,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: AppColors.glassBorder,
                                  ),
                                ),
                                child: Text(
                                  q.size,
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            if (q.audio.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.cyan.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: Colors.cyan.withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Text(
                                  q.audio,
                                  style: const TextStyle(
                                    color: Colors.cyanAccent,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            for (final tag in extraTags)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: qualityColor.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                    color: qualityColor.withValues(alpha: 0.4),
                                  ),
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
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              // Server Mirror Switcher Chips (if multiple server mirrors exist for this quality)
              if (q.serverUrls.isNotEmpty && q.serverUrls.length > 1) ...[
                const SizedBox(height: 8),
                Divider(color: AppColors.glassBorder, height: 1),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      Icons.cloud_queue_rounded,
                      size: 13,
                      color: AppColors.textMuted,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      "Server Mirrors:",
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: q.serverUrls.map((sUrl) {
                            String sName = "Mirror";
                            final sLower = sUrl.toLowerCase();
                            if (sLower.contains("drive") ||
                                sLower.contains("hubdrive")) {
                              sName = "⚡ HubDrive";
                            } else if (sLower.contains("instant") ||
                                sLower.contains("hubcdn")) {
                              sName = "🚀 Instant CDN";
                            } else if (sLower.contains("direct") ||
                                sLower.contains("hubcloud")) {
                              sName = "ÃƒÂ¢Ã‹Å“Ã‚ÂÃƒÂ¯Ã‚Â¸Ã‚Â Direct Fast";
                            } else {
                              sName =
                                  "Server ${q.serverUrls.indexOf(sUrl) + 1}";
                            }

                            return Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: InkWell(
                                onTap: () {
                                  Navigator.pop(bottomSheetContext);
                                  _changeHdQuality(q, targetServerUrl: sUrl);
                                },
                                borderRadius: BorderRadius.circular(6),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceLight,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: AppColors.glassBorder,
                                    ),
                                  ),
                                  child: Text(
                                    sName,
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showAudioLanguageSelector(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final screenHeight = MediaQuery.of(ctx).size.height;
        final screenWidth = MediaQuery.of(ctx).size.width;
        final isDesktop = screenWidth > 600;
        final hasTracks = _parsedAudioTracks.isNotEmpty;

        return Center(
          child: Container(
            constraints: BoxConstraints(
              maxHeight: screenHeight * 0.78,
              maxWidth: isDesktop ? 540 : 460,
            ),
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.glassBorder, width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: AppColors.shadowColor.withValues(alpha: 0.18),
                  blurRadius: 28,
                  spreadRadius: 4,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top Grabber
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 6),
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.textMuted.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                // Header Bar
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFFA855F7,
                          ).withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: const Color(
                              0xFFA855F7,
                            ).withValues(alpha: 0.35),
                          ),
                        ),
                        child: const Icon(
                          Icons.translate_rounded,
                          color: Color(0xFFA855F7),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Audio Language / Track",
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              hasTracks
                                  ? "${_parsedAudioTracks.length} audio tracks available"
                                  : "Single audio stream detected",
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.close_rounded,
                          color: AppColors.textSecondary,
                          size: 20,
                        ),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                Divider(color: AppColors.glassBorder, height: 1),

                // Body
                if (!hasTracks) ...[
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceLight,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.volume_up_rounded,
                                color: Colors.purpleAccent,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "Auto / Original Audio",
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    "Playing default master audio track for this video.",
                                    style: TextStyle(
                                      color: AppColors.textSecondary,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (_isFrameXTVMedia) ...[
                          const SizedBox(height: 16),
                          InkWell(
                            onTap: () {
                              Navigator.pop(ctx);
                              _showFrameXTVServerSelector(context);
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFF6366F1,
                                ).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(
                                    0xFF6366F1,
                                  ).withValues(alpha: 0.3),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.dns_rounded,
                                    color: Color(0xFF818CF8),
                                    size: 18,
                                  ),
                                  const SizedBox(width: 10),
                                  const Expanded(
                                    child: Text(
                                      "Looking for Hindi/Multi-Audio? Switch to Bowler XVIII or Giant XI",
                                      style: TextStyle(
                                        color: Color(0xFF818CF8),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const Icon(
                                    Icons.chevron_right_rounded,
                                    color: Color(0xFF818CF8),
                                    size: 18,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ] else ...[
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      itemCount: _parsedAudioTracks.length,
                      separatorBuilder: (_, ix) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final track = _parsedAudioTracks[index];
                        final isSelected =
                            _selectedAudioTrack == track.displayName ||
                            _selectedAudioTrack == track.rawName;
                        final String code =
                            (track.language.isNotEmpty
                                    ? track.language
                                    : track.displayName.split(" ").first)
                                .toUpperCase();
                        final String shortCode = code.length > 3
                            ? code.substring(0, 3)
                            : code;

                        return InkWell(
                          onTap: () {
                            Navigator.pop(ctx);
                            _changeAudioTrack(track);
                          },
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? const Color(
                                      0xFFA855F7,
                                    ).withValues(alpha: 0.14)
                                  : AppColors.surfaceLight,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSelected
                                    ? const Color(
                                        0xFFA855F7,
                                      ).withValues(alpha: 0.6)
                                    : AppColors.glassBorder,
                                width: isSelected ? 1.4 : 1.0,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: const Color(
                                      0xFFA855F7,
                                    ).withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: const Color(
                                        0xFFA855F7,
                                      ).withValues(alpha: 0.4),
                                    ),
                                  ),
                                  child: Center(
                                    child: Text(
                                      shortCode,
                                      style: const TextStyle(
                                        color: Color(0xFFA855F7),
                                        fontWeight: FontWeight.w900,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        track.displayName,
                                        style: TextStyle(
                                          color: isSelected
                                              ? const Color(0xFFA855F7)
                                              : AppColors.textPrimary,
                                          fontWeight: isSelected
                                              ? FontWeight.bold
                                              : FontWeight.w600,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        track.uri.isNotEmpty &&
                                                track.uri !=
                                                    _activePlayingDirectUrl
                                            ? "Direct Language Stream"
                                            : "High Quality Audio Stream",
                                        style: TextStyle(
                                          color: AppColors.textMuted,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (isSelected)
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    color: Color(0xFFA855F7),
                                    size: 20,
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  void _showSubtitleSelector(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final options = <String, String>{'Off': '', ..._parsedSubtitles};

        return Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(
              top: BorderSide(color: AppColors.glassBorder, width: 1.5),
            ),
          ),
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 14,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.textMuted.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Icon(
                    Icons.subtitles_rounded,
                    color: Colors.amberAccent,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    "Subtitles / Captions (CC)",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: options.length,
                separatorBuilder: (_, ix) =>
                    Divider(color: AppColors.glassBorder, height: 1),
                itemBuilder: (context, index) {
                  final label = options.keys.elementAt(index);
                  final url = options[label]!;
                  final isSelected = _selectedSubtitle == label;

                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 0,
                    ),
                    dense: true,
                    leading: Icon(
                      isSelected
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      color: isSelected
                          ? Colors.amberAccent
                          : AppColors.textMuted,
                      size: 18,
                    ),
                    title: Text(
                      label,
                      style: TextStyle(
                        color: isSelected
                            ? Colors.amberAccent
                            : AppColors.textPrimary,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.w500,
                        fontSize: 13.5,
                      ),
                    ),
                    subtitle: label == 'Off'
                        ? Text(
                            'Disable closed captions',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11,
                            ),
                          )
                        : Text(
                            'WebVTT / SRT Subtitle Track',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11,
                            ),
                          ),
                    onTap: () {
                      Navigator.pop(ctx);
                      _loadSubtitleTrack(label, url);
                    },
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _loadSubtitleTrack(String label, String url) async {
    if (label == 'Off' || url.isEmpty) {
      if (mounted) {
        setState(() {
          _selectedSubtitle = 'Off';
          _loadedSubtitleCues = [];
          _lastActiveCue = null;
          _activeSubtitleText = '';
        });
        _showInPlayerToast('Subtitles turned off');
      }
      return;
    }

    if (mounted) {
      setState(() {
        _selectedSubtitle = label;
      });
      _showInPlayerToast('Loading $label subtitles...');
    }

    try {
      final res = await http
          .get(
            Uri.parse(url),
            headers: {
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
              'Accept': '*/*',
            },
          )
          .timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        final content = utf8.decode(res.bodyBytes, allowMalformed: true);
        final cues = _parseSubtitleContent(content);
        if (mounted) {
          setState(() {
            _loadedSubtitleCues = cues;
            _lastActiveCue = null;
          });
          _showInPlayerToast('CC: $label enabled (${cues.length} lines)');
        }
      } else {
        if (mounted) {
          _showInPlayerToast('Failed to load subtitle track ($label)');
        }
      }
    } catch (e) {
      debugPrint('Subtitle load error: $e');
      if (mounted) {
        _showInPlayerToast('Error loading subtitle ($label)');
      }
    }
  }

  List<_SubtitleCue> _parseSubtitleContent(String content) {
    final List<_SubtitleCue> cues = [];
    final lines = content
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');
    final timeRegex = RegExp(
      r'((?:\d{1,2}:)?\d{2}:\d{2}[\.,]\d{3})\s*-->\s*((?:\d{1,2}:)?\d{2}:\d{2}[\.,]\d{3})',
    );

    Duration? currentStart;
    Duration? currentEnd;
    final List<String> currentTextLines = [];

    for (var line in lines) {
      final trimmed = line.trim();
      final match = timeRegex.firstMatch(trimmed);

      if (match != null) {
        if (currentStart != null &&
            currentEnd != null &&
            currentTextLines.isNotEmpty) {
          cues.add(
            _SubtitleCue(
              start: currentStart,
              end: currentEnd,
              text: currentTextLines
                  .join('\n')
                  .replaceAll(RegExp(r'<[^>]*>'), '')
                  .trim(),
            ),
          );
          currentTextLines.clear();
        }
        currentStart = _parseSubtitleTimestamp(match.group(1)!);
        currentEnd = _parseSubtitleTimestamp(match.group(2)!);
      } else if (trimmed.isNotEmpty && currentStart != null) {
        if (!RegExp(r'^\d+$').hasMatch(trimmed) &&
            !trimmed.startsWith('WEBVTT') &&
            !trimmed.startsWith('NOTE')) {
          currentTextLines.add(trimmed);
        }
      } else if (trimmed.isEmpty &&
          currentStart != null &&
          currentEnd != null) {
        if (currentTextLines.isNotEmpty) {
          cues.add(
            _SubtitleCue(
              start: currentStart,
              end: currentEnd,
              text: currentTextLines
                  .join('\n')
                  .replaceAll(RegExp(r'<[^>]*>'), '')
                  .trim(),
            ),
          );
          currentTextLines.clear();
        }
        currentStart = null;
        currentEnd = null;
      }
    }

    if (currentStart != null &&
        currentEnd != null &&
        currentTextLines.isNotEmpty) {
      cues.add(
        _SubtitleCue(
          start: currentStart,
          end: currentEnd,
          text: currentTextLines
              .join('\n')
              .replaceAll(RegExp(r'<[^>]*>'), '')
              .trim(),
        ),
      );
    }

    return cues;
  }

  Duration _parseSubtitleTimestamp(String ts) {
    try {
      final clean = ts.replaceAll(',', '.').trim();
      final parts = clean.split(':');
      if (parts.length == 3) {
        final hours = int.parse(parts[0]);
        final mins = int.parse(parts[1]);
        final secParts = parts[2].split('.');
        final secs = int.parse(secParts[0]);
        final millis = secParts.length > 1
            ? int.parse(secParts[1].padRight(3, '0').substring(0, 3))
            : 0;
        return Duration(
          hours: hours,
          minutes: mins,
          seconds: secs,
          milliseconds: millis,
        );
      } else if (parts.length == 2) {
        final mins = int.parse(parts[0]);
        final secParts = parts[1].split('.');
        final secs = int.parse(secParts[0]);
        final millis = secParts.length > 1
            ? int.parse(secParts[1].padRight(3, '0').substring(0, 3))
            : 0;
        return Duration(minutes: mins, seconds: secs, milliseconds: millis);
      }
    } catch (_) {}
    return Duration.zero;
  }

  void _updateActiveSubtitle(Duration position) {
    if (_selectedSubtitle == 'Off' || _loadedSubtitleCues.isEmpty) {
      if (_activeSubtitleText.isNotEmpty && mounted) {
        _lastActiveCue = null;
        setState(() => _activeSubtitleText = '');
      }
      return;
    }

    // Ultra-fast O(1) cache check: if position is within currently cached cue, skip list scan
    if (_lastActiveCue != null &&
        position >= _lastActiveCue!.start &&
        position <= _lastActiveCue!.end) {
      return;
    }

    final activeCue = _loadedSubtitleCues.firstWhere(
      (c) => position >= c.start && position <= c.end,
      orElse: () =>
          _SubtitleCue(start: Duration.zero, end: Duration.zero, text: ''),
    );

    _lastActiveCue = activeCue.text.isNotEmpty ? activeCue : null;

    if (_activeSubtitleText != activeCue.text && mounted) {
      setState(() {
        _activeSubtitleText = activeCue.text;
      });
    }
  }

  // ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ High-Accuracy Language Dictionary & Watermark Filter ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬
  static final Map<String, String> _languageCodeMap = {
    // 2-letter ISO 639-1
    'hi': 'Hindi',
    'en': 'English',
    'te': 'Telugu',
    'ta': 'Tamil',
    'kn': 'Kannada',
    'ml': 'Malayalam',
    'bn': 'Bengali',
    'mr': 'Marathi',
    'gu': 'Gujarati',
    'pa': 'Punjabi',
    'ur': 'Urdu',
    'or': 'Odia',
    'as': 'Assamese',
    'ne': 'Nepali',
    'si': 'Sinhala',
    'es': 'Spanish',
    'fr': 'French',
    'de': 'German',
    'ru': 'Russian',
    'ko': 'Korean',
    'ja': 'Japanese',
    'zh': 'Chinese',
    'ar': 'Arabic',
    'it': 'Italian',
    'pt': 'Portuguese',
    'th': 'Thai',
    'vi': 'Vietnamese',
    'id': 'Indonesian',
    'tr': 'Turkish',
    'fa': 'Persian',
    'pl': 'Polish',
    'uk': 'Ukrainian',
    'nl': 'Dutch',
    'sv': 'Swedish',
    'da': 'Danish',
    'fi': 'Finnish',
    'no': 'Norwegian',
    'cs': 'Czech',
    'el': 'Greek',
    'he': 'Hebrew',
    'ro': 'Romanian',
    'hu': 'Hungarian',

    // 3-letter ISO 639-2
    'hin': 'Hindi',
    'eng': 'English',
    'tel': 'Telugu',
    'tam': 'Tamil',
    'kan': 'Kannada',
    'mal': 'Malayalam',
    'ben': 'Bengali',
    'ban': 'Bengali',
    'mar': 'Marathi',
    'guj': 'Gujarati',
    'pan': 'Punjabi',
    'pun': 'Punjabi',
    'urd': 'Urdu',
    'ori': 'Odia',
    'asm': 'Assamese',
    'bho': 'Bhojpuri',
    'nep': 'Nepali',
    'sin': 'Sinhala',
    'spa': 'Spanish',
    'fre': 'French',
    'fra': 'French',
    'ger': 'German',
    'deu': 'German',
    'rus': 'Russian',
    'kor': 'Korean',
    'jpn': 'Japanese',
    'chi': 'Chinese',
    'zho': 'Chinese',
    'ara': 'Arabic',
    'ita': 'Italian',
    'por': 'Portuguese',
    'tha': 'Thai',
    'vie': 'Vietnamese',
    'ind': 'Indonesian',
    'tur': 'Turkish',
    'fas': 'Persian',
    'per': 'Persian',
    'pol': 'Polish',
    'ukr': 'Ukrainian',
    'dut': 'Dutch',
    'nld': 'Dutch',
    'swe': 'Swedish',
    'dan': 'Danish',
    'fin': 'Finnish',
    'nor': 'Norwegian',
    'ces': 'Czech',
    'cze': 'Czech',
    'ell': 'Greek',
    'gre': 'Greek',
    'heb': 'Hebrew',
    'ron': 'Romanian',
    'rum': 'Romanian',
    'hun': 'Hungarian',
  };

  static bool _isJunkTitle(String title) {
    final t = title.trim().toLowerCase();
    if (t.isEmpty || t == 'und' || t == 'null' || t == 'unknown') return true;

    final realLanguages = [
      'hindi',
      'english',
      'telugu',
      'tamil',
      'kannada',
      'malayalam',
      'bengali',
      'marathi',
      'gujarati',
      'punjabi',
      'urdu',
      'korean',
      'japanese',
      'spanish',
      'french',
      'german',
      'russian',
      'bhojpuri',
    ];
    if (realLanguages.any((lang) => t.contains(lang))) {
      return false;
    }

    final junkPatterns = [
      r'hdhub4u',
      r'vegamovies',
      r'1tamilmv',
      r'cinevood',
      r'bolly4u',
      r'katmoviehd',
      r'moviesmod',
      r'tamilblasters',
      r'pikashow',
      r'filmyzilla',
      r'extramovies',
      r'mkvcinemas',
      r'skymovies',
      r'worldfree4u',
      r'desiremovies',
      r'yts',
      r'yify',
      r'rarbg',
      r'psa',
      r'galaxyrg',
      r'pahe',
      r'uhdmovies',
      r'moviesdrive',
      r'cinemalover',
      r'luxmovies',
      r'dotmovies',
      r'topmovies',
      r'\.ag\b',
      r'\.ms\b',
      r'\.org\b',
      r'\.cc\b',
      r'\.to\b',
      r'\.click\b',
      r'\.top\b',
      r'\.in\b',
      r'\.vip\b',
      r'\.site\b',
      r'\.me\b',
      r'\.co\b',
      r'\.net\b',
      r'\.com\b',
      r'ds4k',
      r'web-dl',
      r'bluray',
      r'hevc',
      r'x264',
      r'x265',
      r'1080p',
      r'720p',
      r'480p',
      r'2160p',
      r'4k',
    ];

    for (final pattern in junkPatterns) {
      if (RegExp(pattern).hasMatch(t)) {
        return true;
      }
    }
    return false;
  }

  static List<String> _extractOrderedLanguagesFromMetadata(String text) {
    if (text.isEmpty) return [];
    final pattern = RegExp(
      r'\b(Hindi|Telugu|Tamil|Kannada|Malayalam|Bengali|Bangla|Marathi|Gujarati|Punjabi|Urdu|Bhojpuri|English|Spanish|French|German|Russian|Korean|Japanese|Chinese|Arabic|Italian|Portuguese|Thai|Vietnamese|Indonesian|Turkish|Hin|Tel|Tam|Kan|Mal|Ben|Mar|Guj|Pan|Pun|Urd|Bho|Eng|Spa|Fra|Fre|Ger|Deu|Rus|Kor|Jap|Jpn|Chi|Zho|Ara|Ita|Por|Tha|Vie|Ind|Tur)\b',
      caseSensitive: false,
    );

    final matches = pattern.allMatches(text).toList();
    final List<String> orderedLanguages = [];

    for (final m in matches) {
      final token = m.group(0)!.toLowerCase();
      String? langName;
      if (_languageCodeMap.containsKey(token)) {
        langName = _languageCodeMap[token];
      } else {
        if (token.contains('hin')) {
          langName = 'Hindi';
        } else if (token.contains('tel')) {
          langName = 'Telugu';
        } else if (token.contains('tam')) {
          langName = 'Tamil';
        } else if (token.contains('kan')) {
          langName = 'Kannada';
        } else if (token.contains('mal')) {
          langName = 'Malayalam';
        } else if (token.contains('ben') || token.contains('bangla')) {
          langName = 'Bengali';
        } else if (token.contains('mar')) {
          langName = 'Marathi';
        } else if (token.contains('guj')) {
          langName = 'Gujarati';
        } else if (token.contains('pan') || token.contains('pun')) {
          langName = 'Punjabi';
        } else if (token.contains('urd')) {
          langName = 'Urdu';
        } else if (token.contains('bho')) {
          langName = 'Bhojpuri';
        } else if (token.contains('eng')) {
          langName = 'English';
        } else if (token.contains('spa')) {
          langName = 'Spanish';
        } else if (token.contains('fre') || token.contains('fra')) {
          langName = 'French';
        } else if (token.contains('ger') || token.contains('deu')) {
          langName = 'German';
        } else if (token.contains('rus')) {
          langName = 'Russian';
        } else if (token.contains('kor')) {
          langName = 'Korean';
        } else if (token.contains('jap') || token.contains('jpn')) {
          langName = 'Japanese';
        } else if (token.contains('chi') || token.contains('zho')) {
          langName = 'Chinese';
        }
      }

      if (langName != null && !orderedLanguages.contains(langName)) {
        orderedLanguages.add(langName);
      }
    }
    return orderedLanguages;
  }

  // ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ HLS Audio Track Fetching & Parsing ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬
  static String _formatLanguageName(
    String rawName,
    String langCode, {
    String? fallbackLanguage,
  }) {
    final lang = langCode.toLowerCase().trim();
    if (_languageCodeMap.containsKey(lang)) {
      return _languageCodeMap[lang]!;
    }

    final nameLower = rawName.toLowerCase();
    if (lang == 'hi' ||
        nameLower.contains('hindi') ||
        rawName.contains('ÃƒÆ’Ã‚Â Ãƒâ€šÃ‚Â¤'))
      return 'Hindi';
    if (lang == 'en' || nameLower.contains('english')) return 'English';
    if (lang == 'te' ||
        nameLower.contains('telugu') ||
        rawName.contains('ÃƒÆ’Ã‚Â Ãƒâ€šÃ‚Â°'))
      return 'Telugu';
    if (lang == 'ta' ||
        nameLower.contains('tamil') ||
        rawName.contains('ÃƒÆ’Ã‚Â Ãƒâ€šÃ‚Â®'))
      return 'Tamil';
    if (lang == 'kn' ||
        nameLower.contains('kannada') ||
        rawName.contains('ÃƒÆ’Ã‚Â Ãƒâ€šÃ‚Â²'))
      return 'Kannada';
    if (lang == 'ml' ||
        nameLower.contains('malayalam') ||
        rawName.contains('ÃƒÆ’Ã‚Â Ãƒâ€šÃ‚Â´'))
      return 'Malayalam';
    if (lang == 'bn' ||
        nameLower.contains('bengali') ||
        nameLower.contains('bangla') ||
        rawName.contains('ÃƒÆ’Ã‚Â Ãƒâ€šÃ‚Â¬'))
      return 'Bengali';
    if (lang == 'mr' || nameLower.contains('marathi')) return 'Marathi';
    if (lang == 'gu' ||
        nameLower.contains('gujarati') ||
        rawName.contains('ÃƒÆ’Ã‚Â Ãƒâ€šÃ‚Âª'))
      return 'Gujarati';
    if (lang == 'pa' ||
        nameLower.contains('punjabi') ||
        rawName.contains('ÃƒÆ’Ã‚Â Ãƒâ€šÃ‚Â¨'))
      return 'Punjabi';
    if (lang == 'ur' || nameLower.contains('urdu')) return 'Urdu';
    if (lang == 'ko' || nameLower.contains('korean')) return 'Korean';
    if (lang == 'ja' || nameLower.contains('japanese')) return 'Japanese';
    if (lang == 'es' || nameLower.contains('spanish')) return 'Spanish';
    if (lang == 'fr' || nameLower.contains('french')) return 'French';
    if (lang == 'de' || nameLower.contains('german')) return 'German';
    if (lang == 'ru' || nameLower.contains('russian')) return 'Russian';

    if (fallbackLanguage != null && fallbackLanguage.isNotEmpty) {
      return fallbackLanguage;
    }

    if (rawName.trim().isNotEmpty &&
        !_isJunkTitle(rawName) &&
        !rawName.contains('ÃƒÆ’Ã‚Â ')) {
      return rawName.trim();
    }

    if (lang.isNotEmpty && lang != 'und' && lang != 'null') {
      return lang.toUpperCase();
    }
    return 'Audio Track';
  }

  Future<void> _fetchAndParseAudioTracks(String url) async {
    if (url.isEmpty) return;
    final lower = url.toLowerCase();

    // 1. Direct High-Speed MPV / MediaKit Audio Tracks Extraction & Live Stream Listener
    final mpvPlayer = AppMediaKitVideoPlayer.getPlayer(_videoPlayerController);
    if (mpvPlayer != null) {
      void updateFromMpv(mk.Tracks tracks) {
        final audioTracks = tracks.audio;
        if (audioTracks.isNotEmpty) {
          final combinedMeta =
              "${_currentLink.title} ${_currentHdMediaItem?.cleanTitle ?? ''} ${_currentLink.originalUrl} $url";
          final inferredLanguages = _extractOrderedLanguagesFromMetadata(
            combinedMeta,
          );

          final List<HlsAudioTrack> mediaKitAudioTracks = [];
          int nonAutoIndex = 0;

          for (final at in audioTracks) {
            if (at.id == 'no') continue;
            if (at.id == 'auto') {
              mediaKitAudioTracks.add(
                HlsAudioTrack(
                  rawName: 'auto',
                  displayName: 'Auto / Default',
                  language: '',
                  uri: url,
                  isDefault: true,
                ),
              );
              continue;
            }

            final rawTitle = at.title ?? '';
            final rawLang = at.language ?? '';
            final codec = at.codec?.toUpperCase() ?? '';
            final channels = at.channels;

            String channelLabel = '';
            final chStr = channels?.toString();
            if (chStr == '6') {
              channelLabel = ' (5.1 Surround)';
            } else if (chStr == '2') {
              channelLabel = ' (Stereo)';
            } else if (chStr == '8') {
              channelLabel = ' (7.1 Atmos)';
            } else if (chStr == '1') {
              channelLabel = ' (Mono)';
            }

            final fallbackLang = nonAutoIndex < inferredLanguages.length
                ? inferredLanguages[nonAutoIndex]
                : null;
            String langFormatted = _formatLanguageName(
              rawTitle,
              rawLang,
              fallbackLanguage: fallbackLang,
            );
            if (langFormatted == 'Audio Track') {
              langFormatted = 'Audio Track ${at.id}';
            }

            final fullLabel =
                "$langFormatted$channelLabel${codec.isNotEmpty ? ' [$codec]' : ''}";
            mediaKitAudioTracks.add(
              HlsAudioTrack(
                rawName: at.id,
                displayName: fullLabel,
                language: rawLang.isNotEmpty ? rawLang : (fallbackLang ?? ''),
                uri: url,
                isDefault: at.isDefault ?? (nonAutoIndex == 0),
                trackIndex: int.tryParse(at.id) ?? (nonAutoIndex + 1),
                codec: codec,
              ),
            );
            nonAutoIndex++;
          }

          // Ensure strictly unique display names across all tracks
          final nameCounts = <String, int>{};
          for (final t in mediaKitAudioTracks) {
            nameCounts[t.displayName] = (nameCounts[t.displayName] ?? 0) + 1;
          }
          for (int i = 0; i < mediaKitAudioTracks.length; i++) {
            final t = mediaKitAudioTracks[i];
            if ((nameCounts[t.displayName] ?? 0) > 1 && t.rawName != 'auto') {
              final uniqueLabel = "${t.displayName} (Track ${t.rawName})";
              mediaKitAudioTracks[i] = HlsAudioTrack(
                rawName: t.rawName,
                displayName: uniqueLabel,
                language: t.language,
                uri: t.uri,
                isDefault: t.isDefault,
                trackIndex: t.trackIndex,
                codec: t.codec,
              );
            }
          }

          final bool hasMeaningfulMpvNames = mediaKitAudioTracks.any(
            (t) =>
                t.rawName != 'auto' &&
                (t.language.isNotEmpty ||
                    !RegExp(
                      r'^Audio Track(\s+\d+)?(\s*\([^)]*\))?(\s*\[[^\]]*\])?$',
                    ).hasMatch(t.displayName.trim())),
          );

          final bool existingHasMeaningfulNames = _parsedAudioTracks.any(
            (t) =>
                t.rawName != 'auto' &&
                (t.language.isNotEmpty ||
                    !RegExp(
                      r'^Audio Track(\s+\d+)?(\s*\([^)]*\))?(\s*\[[^\]]*\])?$',
                    ).hasMatch(t.displayName.trim())),
          );

          final bool existingHasDistinctUrls = _parsedAudioTracks.any(
            (t) =>
                t.uri.isNotEmpty &&
                t.uri != url &&
                t.uri != _activePlayingDirectUrl,
          );

          // Never wipe out real language names (from FrameXTV or HLS #EXT-X-MEDIA)
          // with unnamed MPV tracks like "Audio Track 1 [AAC]".
          final bool shouldSkipOverwrite =
              existingHasDistinctUrls ||
              (existingHasMeaningfulNames && !hasMeaningfulMpvNames);

          if (!shouldSkipOverwrite &&
              mediaKitAudioTracks.isNotEmpty &&
              mounted) {
            setState(() {
              _parsedAudioTracks.clear();
              _parsedAudioTracks.addAll(mediaKitAudioTracks);
            });
          } else if (shouldSkipOverwrite && mounted) {
            final mpvNonAuto = mediaKitAudioTracks
                .where((t) => t.rawName != 'auto')
                .toList();
            if (mpvNonAuto.isNotEmpty) {
              bool updated = false;
              for (int i = 0; i < _parsedAudioTracks.length; i++) {
                final existing = _parsedAudioTracks[i];
                if (existing.rawName == 'auto') continue;
                final exLang = _normalizeAudioLang(existing.language);
                final exNameLang = _normalizeAudioLang(existing.displayName);
                HlsAudioTrack? matchedMpv;
                for (final m in mpvNonAuto) {
                  final mLang = _normalizeAudioLang(m.language);
                  final mNameLang = _normalizeAudioLang(m.displayName);
                  if ((exLang.isNotEmpty &&
                          (mLang == exLang || mNameLang == exLang)) ||
                      (exNameLang.isNotEmpty &&
                          (mLang == exNameLang || mNameLang == exNameLang))) {
                    matchedMpv = m;
                    break;
                  }
                }
                if (matchedMpv == null && i < mpvNonAuto.length) {
                  matchedMpv = mpvNonAuto[i];
                }
                if (matchedMpv != null &&
                    (existing.trackIndex != matchedMpv.trackIndex ||
                        existing.rawName != matchedMpv.rawName)) {
                  _parsedAudioTracks[i] = HlsAudioTrack(
                    rawName: matchedMpv.rawName,
                    displayName: existing.displayName,
                    language: existing.language.isNotEmpty
                        ? existing.language
                        : matchedMpv.language,
                    uri: existing.uri,
                    isDefault: existing.isDefault,
                    trackIndex: matchedMpv.trackIndex,
                    codec: existing.codec ?? matchedMpv.codec,
                  );
                  updated = true;
                }
              }
              if (updated && mounted) {
                setState(() {});
              }
            }
          }
        }
      }

      updateFromMpv(mpvPlayer.state.tracks);
      _mpvTracksSubscription?.cancel();
      _mpvTracksSubscription = mpvPlayer.stream.tracks.listen((tracks) {
        if (mounted) {
          updateFromMpv(tracks);
        }
      });
    }

    // 2. If HLS stream (.m3u8), parse HLS playlist tags
    if (lower.contains('.m3u8') ||
        lower.contains('hls') ||
        lower.contains('mpegurl')) {
      await _fetchAndParseHlsAudioTracks(url);
      return;
    }

    // 3. For Direct Video Streams (MKV, MP4, HubDrive, HubCloud, GDFlix, etc.) Heuristic + Probing Fallback
    if (_parsedAudioTracks.isEmpty) {
      final combinedMeta =
          "${_currentLink.title} ${_currentHdMediaItem?.cleanTitle ?? ''} ${_currentLink.originalUrl} $url"
              .toLowerCase();
      final List<HlsAudioTrack> heuristicTracks = [];

      void checkAndAdd(String label, String code, List<String> triggers) {
        if (triggers.any((t) => combinedMeta.contains(t.toLowerCase()))) {
          heuristicTracks.add(
            HlsAudioTrack(
              rawName: label,
              displayName: label,
              language: code,
              uri: url,
              isDefault: heuristicTracks.isEmpty,
            ),
          );
        }
      }

      checkAndAdd('Hindi [Org Audio]', 'hi', [
        'hindi',
        'hin',
        'dual audio',
        'multi audio',
        'org audio',
      ]);
      checkAndAdd('English [Main]', 'en', [
        'english',
        'eng',
        'dual audio',
        'multi audio',
        'esub',
      ]);
      checkAndAdd('Tamil', 'ta', ['tamil', 'tam', 'multi audio']);
      checkAndAdd('Telugu', 'te', ['telugu', 'tel', 'multi audio']);
      checkAndAdd('Kannada', 'kn', ['kannada', 'kan']);
      checkAndAdd('Malayalam', 'ml', ['malayalam', 'mal']);
      checkAndAdd('Bengali', 'bn', ['bengali', 'bangla']);
      checkAndAdd('Marathi', 'mr', ['marathi']);
      checkAndAdd('Punjabi', 'pa', ['punjabi']);

      if (heuristicTracks.isNotEmpty && mounted) {
        setState(() {
          _parsedAudioTracks.addAll(heuristicTracks);
        });
      }

      // FFprobe probing fallback
      if (!kIsWeb &&
          (Platform.isAndroid ||
              Platform.isIOS ||
              Platform.isMacOS ||
              Platform.isWindows)) {
        try {
          final mediaInfo = await FFprobeKit.getMediaInformation(
            url,
          ).timeout(const Duration(seconds: 7));
          final info = mediaInfo.getMediaInformation();
          if (info != null) {
            final streams = info.getStreams();
            final audioStreams = streams
                .where((s) => s.getType() == 'audio')
                .toList();

            if (audioStreams.isNotEmpty) {
              final inferredLanguages = _extractOrderedLanguagesFromMetadata(
                combinedMeta,
              );
              final List<HlsAudioTrack> probedTracks = [];
              for (int i = 0; i < audioStreams.length; i++) {
                final s = audioStreams[i];
                final rawLang =
                    s.getProperty('language')?.toString() ??
                    s.getTags()?['language']?.toString() ??
                    '';
                final rawTitle =
                    s.getProperty('title')?.toString() ??
                    s.getTags()?['title']?.toString() ??
                    '';
                final codec = s.getCodec()?.toString().toUpperCase() ?? '';
                final channels = s.getProperty('channels')?.toString() ?? '';

                String channelLabel = '';
                if (channels == '6') {
                  channelLabel = ' (5.1 Surround)';
                } else if (channels == '2') {
                  channelLabel = ' (Stereo)';
                } else if (channels == '8') {
                  channelLabel = ' (7.1 Atmos)';
                } else if (channels == '1') {
                  channelLabel = ' (Mono)';
                }

                final fallbackLang = i < inferredLanguages.length
                    ? inferredLanguages[i]
                    : null;
                String langFormatted = _formatLanguageName(
                  rawTitle,
                  rawLang,
                  fallbackLanguage: fallbackLang,
                );
                if (langFormatted == 'Audio Track') {
                  langFormatted = 'Audio Track ${i + 1}';
                }

                final fullLabel =
                    "$langFormatted$channelLabel${codec.isNotEmpty ? ' [$codec]' : ''}";
                probedTracks.add(
                  HlsAudioTrack(
                    rawName: rawTitle.isNotEmpty ? rawTitle : "Track ${i + 1}",
                    displayName: fullLabel,
                    language: rawLang.isNotEmpty
                        ? rawLang
                        : (fallbackLang ?? ''),
                    uri: url,
                    isDefault: i == 0,
                    trackIndex: s.getIndex() ?? (i + 1),
                    codec: codec,
                  ),
                );
              }

              if (probedTracks.isNotEmpty && mounted) {
                setState(() {
                  _parsedAudioTracks.clear();
                  _parsedAudioTracks.addAll(probedTracks);
                });
              }
            }
          }
        } catch (probeErr) {
          debugPrint("FFprobe media audio extraction note: $probeErr");
        }
      }
    }

    // Auto-apply Default Audio Language setting if matching track exists (FrameXTV prioritizes Hindi)
    if (_skipAutoAudioOnNextOpen) {
      _skipAutoAudioOnNextOpen = false;
      return;
    }
    if (mounted && _parsedAudioTracks.isNotEmpty) {
      if (_isFrameXTVMedia) {
        final hindiTrack = _parsedAudioTracks.where((t) {
          final d = t.displayName.toLowerCase();
          final l = t.language.toLowerCase();
          return d.contains("hindi") || l.contains("hin") || l == "hi";
        }).firstOrNull;
        if (hindiTrack != null &&
            _selectedAudioTrack != hindiTrack.displayName) {
          _changeAudioTrack(hindiTrack);
        }
      } else {
        await PlaybackSettingsService.loadSettings();
        final prefLang = PlaybackSettingsService.defaultAudioLanguage
            .toLowerCase();
        if (prefLang != "default / auto") {
          for (final track in _parsedAudioTracks) {
            if (track.displayName.toLowerCase().contains(prefLang) ||
                track.language.toLowerCase() == prefLang ||
                (prefLang.contains("hindi") &&
                    (track.displayName.toLowerCase().contains("hindi") ||
                        track.language == "hi" ||
                        track.language == "hin")) ||
                (prefLang.contains("telugu") &&
                    (track.displayName.toLowerCase().contains("telugu") ||
                        track.language == "te" ||
                        track.language == "tel")) ||
                (prefLang.contains("tamil") &&
                    (track.displayName.toLowerCase().contains("tamil") ||
                        track.language == "ta" ||
                        track.language == "tam")) ||
                (prefLang.contains("english") &&
                    (track.displayName.toLowerCase().contains("english") ||
                        track.language == "en" ||
                        track.language == "eng"))) {
              _changeAudioTrack(track);
              break;
            }
          }
        }
      }
    }
  }

  Future<void> _fetchAndParseHlsAudioTracks(String m3u8Url) async {
    if (!m3u8Url.toLowerCase().contains('.m3u8')) return;
    try {
      final res = await http
          .get(Uri.parse(m3u8Url), headers: _getDownloadHeaders())
          .timeout(const Duration(seconds: 6));

      if (res.statusCode == 200) {
        String bodyText;
        try {
          bodyText = utf8.decode(res.bodyBytes, allowMalformed: true);
        } catch (_) {
          bodyText = res.body;
        }

        _rawMasterM3u8Content = bodyText;
        _rawMasterM3u8Url = m3u8Url;
        final List<HlsAudioTrack> hlsAudioTracks = [];

        final lines = bodyText.split('\n');
        for (final line in lines) {
          if (line.contains('#EXT-X-MEDIA') && line.contains('TYPE=AUDIO')) {
            final nameMatch = RegExp(
              r'NAME="([^"]+)"',
              caseSensitive: false,
            ).firstMatch(line);
            final langMatch = RegExp(
              r'LANGUAGE="([^"]+)"',
              caseSensitive: false,
            ).firstMatch(line);
            final uriMatch = RegExp(
              r'URI="([^"]+)"',
              caseSensitive: false,
            ).firstMatch(line);
            final isDef = line.contains('DEFAULT=YES');

            String trackUri = uriMatch?.group(1) ?? m3u8Url;
            if (trackUri.isNotEmpty &&
                !trackUri.startsWith('http://') &&
                !trackUri.startsWith('https://')) {
              final masterUri = Uri.parse(m3u8Url);
              final pathSegments = List<String>.from(masterUri.pathSegments);
              if (pathSegments.isNotEmpty) pathSegments.removeLast();
              pathSegments.add(trackUri);
              trackUri = masterUri
                  .replace(pathSegments: pathSegments)
                  .toString();
            }
            final rawName = nameMatch?.group(1) ?? '';
            final lang = langMatch?.group(1) ?? '';
            final displayName = _formatLanguageName(rawName, lang);

            hlsAudioTracks.add(
              HlsAudioTrack(
                rawName: rawName,
                displayName: displayName,
                language: lang,
                uri: trackUri,
                isDefault: isDef,
                trackIndex: hlsAudioTracks.length + 1,
              ),
            );
          } else if (line.contains('#EXT-X-MEDIA') &&
              line.contains('TYPE=SUBTITLES')) {
            final nameMatch = RegExp(
              r'NAME="([^"]+)"',
              caseSensitive: false,
            ).firstMatch(line);
            final langMatch = RegExp(
              r'LANGUAGE="([^"]+)"',
              caseSensitive: false,
            ).firstMatch(line);
            final uriMatch = RegExp(
              r'URI="([^"]+)"',
              caseSensitive: false,
            ).firstMatch(line);

            if (uriMatch != null) {
              String trackUri = uriMatch.group(1)!;
              if (!trackUri.startsWith('http://') &&
                  !trackUri.startsWith('https://')) {
                final masterUri = Uri.parse(m3u8Url);
                final pathSegments = List<String>.from(masterUri.pathSegments);
                if (pathSegments.isNotEmpty) pathSegments.removeLast();
                pathSegments.add(trackUri);
                trackUri = masterUri
                    .replace(pathSegments: pathSegments)
                    .toString();
              }
              final rawName = nameMatch?.group(1) ?? '';
              final lang = langMatch?.group(1) ?? '';
              final displayName = _formatLanguageName(rawName, lang);
              _parsedSubtitles[displayName] = trackUri;
            }
          }
        }

        if (hlsAudioTracks.isNotEmpty) {
          _parsedAudioTracks
            ..clear()
            ..addAll(hlsAudioTracks);
        }

        if (mounted && _parsedAudioTracks.isNotEmpty) {
          setState(() {});

          if (_isFrameXTVMedia) {
            final hindiTrack = _parsedAudioTracks.where((t) {
              final d = t.displayName.toLowerCase();
              final l = t.language.toLowerCase();
              return d.contains("hindi") || l.contains("hin") || l == "hi";
            }).firstOrNull;
            if (hindiTrack != null &&
                _selectedAudioTrack != hindiTrack.displayName) {
              _changeAudioTrack(hindiTrack);
            }
          } else {
            // Auto-apply Default Audio Language setting if matching track exists
            await PlaybackSettingsService.loadSettings();
            final prefLang = PlaybackSettingsService.defaultAudioLanguage
                .toLowerCase();
            if (prefLang != "default / auto") {
              for (final track in _parsedAudioTracks) {
                if (track.displayName.toLowerCase().contains(prefLang) ||
                    track.language.toLowerCase() == prefLang ||
                    (prefLang.contains("hindi") &&
                        (track.displayName == "Hindi" ||
                            track.language == "hi" ||
                            track.language == "hin")) ||
                    (prefLang.contains("telugu") &&
                        (track.displayName == "Telugu" ||
                            track.language == "te" ||
                            track.language == "tel")) ||
                    (prefLang.contains("tamil") &&
                        (track.displayName == "Tamil" ||
                            track.language == "ta" ||
                            track.language == "tam")) ||
                    (prefLang.contains("english") &&
                        (track.displayName == "English" ||
                            track.language == "en" ||
                            track.language == "eng"))) {
                  _changeAudioTrack(track);
                  break;
                }
              }
            }
          }
        }
      }
    } catch (_) {}
  }

  static String _makeM3u8UrlsAbsolute(String m3u8Content, String masterUrl) {
    final masterUri = Uri.parse(masterUrl);
    final lines = m3u8Content.split('\n');
    final newLines = <String>[];

    for (var line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        newLines.add(line);
        continue;
      }

      if (trimmed.startsWith('#')) {
        var modifiedLine = trimmed;
        if (trimmed.contains('URI="')) {
          modifiedLine = trimmed.replaceAllMapped(
            RegExp(r'URI="([^"]+)"', caseSensitive: false),
            (match) {
              final uriStr = match.group(1)!;
              if (uriStr.startsWith('http://') ||
                  uriStr.startsWith('https://')) {
                return match.group(0)!;
              }
              final resolved = masterUri.resolve(uriStr).toString();
              return 'URI="$resolved"';
            },
          );
        }
        newLines.add(modifiedLine);
      } else {
        if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
          newLines.add(line);
        } else {
          final resolved = masterUri.resolve(trimmed).toString();
          newLines.add(resolved);
        }
      }
    }
    return newLines.join('\n');
  }

  String _normalizeAudioLang(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '';
    final s = raw.trim().toLowerCase();
    if (s == 'hi' || s == 'hin' || s.contains('hindi')) return 'hi';
    if (s == 'en' || s == 'eng' || s.contains('english')) return 'en';
    if (s == 'ta' || s == 'tam' || s.contains('tamil')) return 'ta';
    if (s == 'te' || s == 'tel' || s.contains('telugu')) return 'te';
    if (s == 'kn' || s == 'kan' || s.contains('kannada')) return 'kn';
    if (s == 'ml' || s == 'mal' || s.contains('malayalam')) return 'ml';
    if (s == 'bn' ||
        s == 'ben' ||
        s.contains('bengali') ||
        s.contains('bangla'))
      return 'bn';
    if (s == 'mr' || s == 'mar' || s.contains('marathi')) return 'mr';
    if (s == 'pa' || s == 'pan' || s.contains('punjabi')) return 'pa';
    if (s == 'ja' || s == 'jpn' || s.contains('japanese')) return 'ja';
    if (s == 'ko' || s == 'kor' || s.contains('korean')) return 'ko';
    if (s == 'es' || s == 'spa' || s.contains('spanish')) return 'es';
    if (s == 'fr' || s == 'fre' || s == 'fra' || s.contains('french'))
      return 'fr';
    if (s == 'de' || s == 'ger' || s == 'deu' || s.contains('german'))
      return 'de';
    if (s == 'zh' || s == 'chi' || s == 'zho' || s.contains('chinese'))
      return 'zh';
    if (s == 'ar' || s == 'ara' || s.contains('arabic')) return 'ar';
    return s;
  }

  Future<void> _changeAudioTrack(HlsAudioTrack selectedTrack) async {
    if (_selectedAudioTrack == selectedTrack.displayName) return;

    final mpvPlayer = AppMediaKitVideoPlayer.getPlayer(_videoPlayerController);
    if (mpvPlayer != null) {
      mk.AudioTrack? targetTrack;
      final currentAudioTracks = mpvPlayer.state.tracks.audio;
      final nonAuto = currentAudioTracks
          .where((t) => t.id != 'auto' && t.id != 'no')
          .toList();

      if (selectedTrack.rawName == "auto" ||
          selectedTrack.displayName.contains("Auto")) {
        targetTrack = mk.AudioTrack.auto();
      } else {
        // 1. Exact match by MPV track ID
        for (final t in nonAuto) {
          if (t.id == selectedTrack.rawName) {
            targetTrack = t;
            break;
          }
        }

        // 2. Normalized language / title match (handles hi vs hin vs Hindi, en vs eng vs English)
        if (targetTrack == null) {
          final selLang = _normalizeAudioLang(selectedTrack.language);
          final selNameLang = _normalizeAudioLang(selectedTrack.displayName);
          final selRawLang = _normalizeAudioLang(selectedTrack.rawName);
          for (final t in nonAuto) {
            final tLang = _normalizeAudioLang(t.language);
            final tTitleLang = _normalizeAudioLang(t.title);
            final langMatch =
                (selLang.isNotEmpty &&
                    (tLang == selLang || tTitleLang == selLang)) ||
                (selNameLang.isNotEmpty &&
                    (tLang == selNameLang || tTitleLang == selNameLang)) ||
                (selRawLang.isNotEmpty &&
                    (tLang == selRawLang || tTitleLang == selRawLang));
            final titleMatch =
                t.title != null &&
                t.title!.isNotEmpty &&
                (t.title!.toLowerCase() ==
                        selectedTrack.rawName.toLowerCase() ||
                    t.title!.toLowerCase() ==
                        selectedTrack.displayName.toLowerCase());
            if (langMatch || titleMatch) {
              targetTrack = t;
              break;
            }
          }
        }

        // 3. Match by trackIndex or position in _parsedAudioTracks
        if (targetTrack == null && nonAuto.length >= 2) {
          final parsedIdx = selectedTrack.trackIndex;
          if (parsedIdx != null) {
            final matchIdx = parsedIdx - 1;
            if (matchIdx >= 0 && matchIdx < nonAuto.length) {
              targetTrack = nonAuto[matchIdx];
            } else if (parsedIdx >= 0 && parsedIdx < nonAuto.length) {
              targetTrack = nonAuto[parsedIdx];
            }
          }
          if (targetTrack == null) {
            final nonAutoParsed = _parsedAudioTracks
                .where((t) => t.rawName != 'auto')
                .toList();
            final listIdx = nonAutoParsed.indexWhere(
              (t) => t.displayName == selectedTrack.displayName,
            );
            if (listIdx >= 0 && listIdx < nonAuto.length) {
              targetTrack = nonAuto[listIdx];
            }
          }
        }
      }

      final hasDistinctFullStreamUrl =
          selectedTrack.uri.isNotEmpty &&
          selectedTrack.uri.startsWith('http') &&
          selectedTrack.uri != _activePlayingDirectUrl;

      // Instant 0ms native MPV track switch when MPV actually has multiple tracks and matched one
      if (targetTrack != null &&
          (nonAuto.length >= 2 || !hasDistinctFullStreamUrl)) {
        await mpvPlayer.setAudioTrack(targetTrack);
        if (mounted) {
          setState(() {
            _selectedAudioTrack = selectedTrack.displayName;
          });
          _showInPlayerToast(
            "🎧 Audio switched to: ${selectedTrack.displayName}",
          );
        }
        return;
      }

      // If this stream has a distinct URL (e.g. separate per-language FrameXTV stream), reload it
      if (hasDistinctFullStreamUrl) {
        final currentPosition = _isYouTube
            ? (_youtubeController?.value.position ?? Duration.zero)
            : (_videoPlayerController?.value.position ?? Duration.zero);

        setState(() {
          _selectedAudioTrack = selectedTrack.displayName;
          _isInitializing = true;
          _statusMessage =
              "Switching audio language to ${selectedTrack.displayName}...";
        });

        _prepareForControllerSwitch();
        _disposeControllers();

        final ok = await _tryPlay(
          selectedTrack.uri,
          startAtPosition: currentPosition,
        );
        if (ok && mounted) {
          setState(() {
            _selectedAudioTrack = selectedTrack.displayName;
            _isInitializing = false;
          });
          _showInPlayerToast(
            "🎧 Audio language set to: ${selectedTrack.displayName}",
          );
        }
        return;
      }

      // Stream genuinely only has 1 audio track in MPV and no alternate URL
      if (nonAuto.length <= 1) {
        _showInPlayerToast(
          "⚠️ Current server stream has only 1 audio track — switch Server for multi-audio",
        );
        return;
      }
    }

    // Fallback when mpvPlayer is null but track has a distinct stream URL
    if (selectedTrack.uri.isNotEmpty &&
        selectedTrack.uri.startsWith('http') &&
        selectedTrack.uri != _activePlayingDirectUrl) {
      final currentPosition = _isYouTube
          ? (_youtubeController?.value.position ?? Duration.zero)
          : (_videoPlayerController?.value.position ?? Duration.zero);

      setState(() {
        _selectedAudioTrack = selectedTrack.displayName;
        _isInitializing = true;
        _statusMessage =
            "Switching audio language to ${selectedTrack.displayName}...";
      });

      _prepareForControllerSwitch();
      _disposeControllers();

      final ok = await _tryPlay(
        selectedTrack.uri,
        startAtPosition: currentPosition,
      );
      if (ok && mounted) {
        setState(() {
          _selectedAudioTrack = selectedTrack.displayName;
          _isInitializing = false;
        });
        _showInPlayerToast(
          "🎧 Audio language set to: ${selectedTrack.displayName}",
        );
      }
      return;
    }
    // ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ 2. Fallback Controller Reinitialization (For Non-MediaKit controllers) ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬
    final currentPosition = _isYouTube
        ? (_youtubeController?.value.position ?? Duration.zero)
        : (_videoPlayerController?.value.position ?? Duration.zero);

    setState(() {
      _selectedAudioTrack = selectedTrack.displayName;
      _isInitializing = true;
      _statusMessage =
          "Switching audio track to ${selectedTrack.displayName}...";
    });

    _prepareForControllerSwitch();
    _disposeControllers();

    try {
      if (_rawMasterM3u8Content != null && _rawMasterM3u8Url != null) {
        String modifiedM3u8;
        if (selectedTrack.displayName == "Auto / Default") {
          modifiedM3u8 = _rawMasterM3u8Content!;
        } else {
          final lines = _rawMasterM3u8Content!.split('\n');
          final newLines = <String>[];
          for (var line in lines) {
            if (line.contains('#EXT-X-MEDIA') && line.contains('TYPE=AUDIO')) {
              bool isTarget = false;
              if (selectedTrack.rawName.isNotEmpty &&
                  line.contains('NAME="${selectedTrack.rawName}"')) {
                isTarget = true;
              } else if (selectedTrack.language.isNotEmpty &&
                  line.contains('LANGUAGE="${selectedTrack.language}"')) {
                isTarget = true;
              } else if (selectedTrack.uri.isNotEmpty) {
                final uriMatch = RegExp(
                  r'URI="([^"]+)"',
                  caseSensitive: false,
                ).firstMatch(line);
                if (uriMatch != null &&
                    selectedTrack.uri.contains(uriMatch.group(1)!)) {
                  isTarget = true;
                }
              }

              if (isTarget) {
                line = line
                    .replaceAll('DEFAULT=NO', 'DEFAULT=YES')
                    .replaceAll('AUTOSELECT=NO', 'AUTOSELECT=YES');
              } else {
                line = line
                    .replaceAll('DEFAULT=YES', 'DEFAULT=NO')
                    .replaceAll('AUTOSELECT=YES', 'AUTOSELECT=NO');
              }
            }
            newLines.add(line);
          }
          modifiedM3u8 = newLines.join('\n');
        }

        final absoluteM3u8 = _makeM3u8UrlsAbsolute(
          modifiedM3u8,
          _rawMasterM3u8Url!,
        );
        final tempDir = await getTemporaryDirectory();
        final file = File(
          '${tempDir.path}/audio_${DateTime.now().millisecondsSinceEpoch}.m3u8',
        );
        await file.writeAsString(absoluteM3u8);

        final controller = VideoPlayerController.file(
          file,
          httpHeaders: _getDownloadHeaders(),
        );
        controller.addListener(_onVideoUpdate);
        await controller.initialize();

        final chewie = _createChewieController(
          controller,
          startAt: currentPosition,
        );

        if (mounted) {
          setState(() {
            _isYouTube = false;
            _videoPlayerController = controller;
            _chewieController = chewie;
            _isInitializing = false;
          });
          _showInPlayerToast("🎧 Audio set to: ${selectedTrack.displayName}");
          _restoreFullScreenIfNeeded();
          if (_pendingResumeSeekTarget != null &&
              controller.value.isInitialized) {
            final target = _pendingResumeSeekTarget!;
            _pendingResumeSeekTarget = null;
            _safeSeekTo(target);
            controller.play();
          }
          _maybeShowResumePrompt();
        }
      } else {
        final String rawTargetStream = selectedTrack.uri.isNotEmpty
            ? selectedTrack.uri
            : (_activePlayingDirectUrl ?? _currentLink.originalUrl);
        final trackIndex = selectedTrack.trackIndex ?? 1;
        final trackParam =
            "&audio_track=$trackIndex&lang=${selectedTrack.language}";

        final String audioStreamUrl;
        if (rawTargetStream.contains('/api/proxy?url=')) {
          audioStreamUrl = "$rawTargetStream$trackParam";
        } else {
          final ref =
              _activeStreamHeaders?['Referer'] ??
              (_currentLink.originalUrl.startsWith('http')
                  ? _currentLink.originalUrl
                  : null);
          audioStreamUrl =
              "${BackendExtractorService.getProxiedStreamUrl(rawTargetStream, referer: ref)}$trackParam";
        }

        final controller = _createVideoController(audioStreamUrl);
        controller.addListener(_onVideoUpdate);
        await controller.initialize();

        final chewie = _createChewieController(
          controller,
          startAt: currentPosition,
        );

        if (mounted) {
          setState(() {
            _isYouTube = false;
            _activePlayingDirectUrl = audioStreamUrl;
            _videoPlayerController = controller;
            _chewieController = chewie;
            _isInitializing = false;
          });
          _showInPlayerToast("🎧 Audio set to: ${selectedTrack.displayName}");
          _restoreFullScreenIfNeeded();
          if (_pendingResumeSeekTarget != null &&
              controller.value.isInitialized) {
            final target = _pendingResumeSeekTarget!;
            _pendingResumeSeekTarget = null;
            _safeSeekTo(target);
            controller.play();
          }
          _maybeShowResumePrompt();
        }
      }
    } catch (e) {
      debugPrint("_changeAudioTrack error: $e");
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _errorMessage =
              "Failed to switch audio track to ${selectedTrack.displayName}.";
        });
        _showInPlayerToast(
          "ÃƒÂ¢Ã…Â¡Ã‚Â ÃƒÂ¯Ã‚Â¸Ã‚Â Failed to switch audio track. Restoring playback.",
        );
      }
      _initializePlayer();
    }
  }

  void _startAmbientSampler() {
    _ambientSampleTimer?.cancel();
    if (!_ambientModeEnabled) return;
    _ambientSampleTimer = Timer.periodic(const Duration(milliseconds: 1400), (
      _,
    ) {
      _sampleLiveVideoFrameColors();
    });
  }

  Color _boostAmbientColor(
    int rSum,
    int gSum,
    int bSum,
    int count,
    Color fallback,
  ) {
    if (count <= 0) return fallback;
    final base = Color.fromARGB(
      255,
      rSum ~/ count,
      gSum ~/ count,
      bSum ~/ count,
    );
    final hsl = HSLColor.fromColor(base);
    return hsl
        .withSaturation((hsl.saturation * 1.45).clamp(0.48, 0.96))
        .withLightness(hsl.lightness.clamp(0.40, 0.64))
        .toColor();
  }

  void _apply4ZonePaletteFromRgba(ByteData byteData, int w, int h) {
    Color sampleZone(int x0, int x1, int y0, int y1, Color fallback) {
      int rSum = 0, gSum = 0, bSum = 0, count = 0;
      for (int y = y0; y < y1; y++) {
        for (int x = x0; x < x1; x++) {
          final idx = (y * w + x) * 4;
          if (idx + 3 >= byteData.lengthInBytes) continue;
          final r = byteData.getUint8(idx);
          final g = byteData.getUint8(idx + 1);
          final b = byteData.getUint8(idx + 2);
          final a = byteData.getUint8(idx + 3);
          if (a < 40 || (r + g + b) < 34) continue;
          rSum += r;
          gSum += g;
          bSum += b;
          count++;
        }
      }
      return _boostAmbientColor(rSum, gSum, bSum, count, fallback);
    }

    final cur = _ambientPaletteNotifier.value;
    final left = sampleZone(
      0,
      (w * 0.34).round().clamp(1, w),
      1,
      (h - 1).clamp(2, h),
      cur.left,
    );
    final right = sampleZone(
      (w * 0.66).round().clamp(0, w - 1),
      w,
      1,
      (h - 1).clamp(2, h),
      cur.right,
    );
    final top = sampleZone(
      (w * 0.2).round(),
      (w * 0.8).round().clamp(1, w),
      0,
      (h * 0.35).round().clamp(1, h),
      cur.top,
    );
    final bottom = sampleZone(
      (w * 0.2).round(),
      (w * 0.8).round().clamp(1, w),
      (h * 0.65).round().clamp(0, h - 1),
      h,
      cur.bottom,
    );
    final center = sampleZone(
      (w * 0.3).round(),
      (w * 0.7).round().clamp(1, w),
      (h * 0.25).round(),
      (h * 0.75).round().clamp(1, h),
      cur.accent,
    );

    if (mounted) {
      _ambientPaletteNotifier.value = (
        left: left,
        right: right,
        top: top,
        bottom: bottom,
        accent: center,
      );
    }
  }

  Future<void> _sampleLiveVideoFrameColors() async {
    if (!_ambientModeEnabled || _isSamplingAmbientFrame || !mounted) return;
    final ctrl = _videoPlayerController;
    if (ctrl == null ||
        !ctrl.value.isInitialized ||
        !ctrl.value.isPlaying ||
        ctrl.value.isBuffering) {
      return;
    }
    final ro = _videoFrameBoundaryKey.currentContext?.findRenderObject();
    if (ro is! RenderRepaintBoundary) return;

    _isSamplingAmbientFrame = true;
    try {
      final image = await ro.toImage(pixelRatio: 0.05);
      final w = image.width;
      final h = image.height;
      final byteData = await image.toByteData(format: ImageByteFormat.rawRgba);
      image.dispose();
      if (byteData == null || w < 4 || h < 4) return;

      // Verify frame has real non-transparent pixels (SurfaceView textures may return 0 alpha)
      int valid = 0;
      for (int i = 0; i + 3 < byteData.lengthInBytes; i += 16) {
        if (byteData.getUint8(i + 3) > 40 &&
            (byteData.getUint8(i) +
                    byteData.getUint8(i + 1) +
                    byteData.getUint8(i + 2)) >
                36) {
          valid++;
          if (valid >= 6) break;
        }
      }
      if (valid >= 6) {
        _apply4ZonePaletteFromRgba(byteData, w, h);
      }
    } catch (_) {
    } finally {
      _isSamplingAmbientFrame = false;
    }
  }

  Future<void> _extractAmbientPalette() async {
    if (!_ambientModeEnabled) return;
    final rawThumb = _currentLink.thumbnailUrl.trim();
    if (rawThumb.isEmpty) return;
    final resolvedThumb = DomainResolverService.isHotPicUrl(rawThumb)
        ? DomainResolverService.buildHotPicFullUrl(rawThumb)
        : rawThumb;
    if (_lastAmbientThumbUrl == resolvedThumb) return;
    _lastAmbientThumbUrl = resolvedThumb;

    try {
      final headers = Map<String, String>.from(AppConstants.imageHeaders);
      if (DomainResolverService.isHotPicUrl(resolvedThumb) ||
          resolvedThumb.contains('kiwi')) {
        headers['Referer'] = 'https://hotpic2.cc/';
        headers['Origin'] = 'https://hotpic2.cc';
      }
      var resp = await http
          .get(Uri.parse(resolvedThumb), headers: headers)
          .timeout(const Duration(seconds: 5));
      if (resp.statusCode != 200 || resp.bodyBytes.isEmpty) {
        final proxied = '&referer=';
        resp = await http
            .get(Uri.parse(proxied))
            .timeout(const Duration(seconds: 5));
      }
      if (resp.statusCode != 200 || resp.bodyBytes.isEmpty) return;

      final codec = await instantiateImageCodec(
        resp.bodyBytes,
        targetWidth: 24,
        targetHeight: 24,
      );
      final frame = await codec.getNextFrame();
      final byteData = await frame.image.toByteData(
        format: ImageByteFormat.rawRgba,
      );
      frame.image.dispose();
      codec.dispose();
      if (byteData != null) {
        _apply4ZonePaletteFromRgba(byteData, 24, 24);
      }
    } catch (_) {}
  }

  /// Builds a live, saturated, GPU-blurred layer of the currently playing video
  /// (works identically to YouTube Ambient Mode — reacts 100% live to every frame's colors).
  Widget _buildLiveBlurredVideoLayer({
    double blurSigma = 24.0,
    double opacity = 0.85,
  }) {
    final ctrl = _videoPlayerController;
    if (ctrl == null || !ctrl.value.isInitialized) {
      return const SizedBox.shrink();
    }
    final ratio = _getVideoAspectRatio(ctrl, _currentLink);
    return Opacity(
      opacity: opacity,
      child: ColorFiltered(
        // Boost color vibrance slightly so ambient light pops cleanly
        colorFilter: const ColorFilter.matrix(<double>[
          1.25,
          -0.12,
          -0.12,
          0,
          8,
          -0.12,
          1.25,
          -0.12,
          0,
          8,
          -0.12,
          -0.12,
          1.25,
          0,
          8,
          0,
          0,
          0,
          1,
          0,
        ]),
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(
            sigmaX: blurSigma,
            sigmaY: blurSigma,
            tileMode: TileMode.clamp,
          ),
          child: FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: 320 * ratio,
              height: 320,
              child: VideoPlayer(ctrl),
            ),
          ),
        ),
      ),
    );
  }

  /// YouTube-Style Outer Ambient Mode: live blurred video spilling smoothly outside the player
  Widget _buildOuterAmbientBackdrop({required double height}) {
    if (!_ambientModeEnabled) return const SizedBox.shrink();
    final ctrl = _videoPlayerController;
    final hasLiveVideo = ctrl != null && ctrl.value.isInitialized;

    return IgnorePointer(
      child: RepaintBoundary(
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: ClipRect(
            child: ShaderMask(
              shaderCallback: (rect) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white, Colors.white, Colors.transparent],
                stops: [0.0, 0.48, 1.0],
              ).createShader(rect),
              blendMode: BlendMode.dstIn,
              child: hasLiveVideo
                  ? _buildLiveBlurredVideoLayer(blurSigma: 36.0, opacity: 0.62)
                  : ValueListenableBuilder<
                      ({
                        Color left,
                        Color right,
                        Color top,
                        Color bottom,
                        Color accent,
                      })
                    >(
                      valueListenable: _ambientPaletteNotifier,
                      builder: (context, palette, _) => Stack(
                        fit: StackFit.expand,
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 950),
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                center: const Alignment(-0.45, -0.15),
                                radius: 1.05,
                                colors: [
                                  palette.left.withValues(alpha: 0.36),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 950),
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                center: const Alignment(0.45, -0.15),
                                radius: 1.05,
                                colors: [
                                  palette.right.withValues(alpha: 0.36),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlayerWithOuterAmbient(Widget player) {
    if (!_ambientModeEnabled) return player;
    return player;
  }

  Widget _buildPlayerViewport() {
    if (_isWebPlayer && _webViewController != null) {
      final isInstagram =
          _currentLink.originalUrl.contains('instagram.com') ||
          _currentLink.originalUrl.contains('instagr.am');
      final double playerHeight = isInstagram ? 540 : 250;

      return Container(
        color: Colors.black,
        height: playerHeight,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: WebViewWidget(controller: _webViewController!),
        ),
      );
    }

    if (_isYouTube && _youtubeController != null) {
      if (!kIsWeb && Platform.isWindows) {
        return Container(
          color: Colors.black,
          width: double.infinity,
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          ),
        );
      }
      return Container(
        color: Colors.black,
        width: double.infinity,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: YoutubePlayer(
            controller: _youtubeController!,
            showVideoProgressIndicator: true,
            progressIndicatorColor: AppColors.primary,
            progressColors: ProgressBarColors(
              playedColor: AppColors.primary,
              handleColor: AppColors.primaryLight,
              bufferedColor: Colors.white38,
              backgroundColor: Colors.white12,
            ),
            onReady: () => _youtubeController!.play(),
          ),
        ),
      );
    }

    if (_isInitializing) {
      return Container(
        color: Colors.black,
        width: double.infinity,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (_currentLink.thumbnailUrl.isNotEmpty)
                Positioned.fill(
                  child: Opacity(
                    opacity: 0.35,
                    child: Builder(
                      builder: (context) {
                        final thumbUrl = _sanitizeThumbnailUrl(
                          _currentLink.thumbnailUrl,
                        );
                        return FastNetworkImage(
                          imageUrl: thumbUrl,
                          fit: BoxFit.cover,
                          placeholderColor: Colors.black,
                        );
                      },
                    ),
                  ),
                ),
              Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(
                      color: _isExtractingInBackground
                          ? AppColors.warning
                          : AppColors.primary,
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(
                        _statusMessage,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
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

    if (_errorMessage != null) {
      return Container(
        color: Colors.black,
        width: double.infinity,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            children: [
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16.0,
                    vertical: 8.0,
                  ),
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.broken_image_outlined,
                          color: AppColors.danger,
                          size: 28,
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          "Video Playback Failed!\nPlease Retry.",
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            if (!kIsWeb && Platform.isWindows)
                              ElevatedButton.icon(
                                onPressed: _openInVlcOrExternalPlayer,
                                icon: const Icon(
                                  Icons.play_circle_filled_rounded,
                                  size: 16,
                                ),
                                label: const Text("Open in VLC Player"),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFFF8800),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                ),
                              ),
                            ElevatedButton.icon(
                              onPressed: _initializePlayer,
                              icon: const Icon(Icons.refresh_rounded, size: 16),
                              label: const Text("Retry Playback"),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                              ),
                            ),

                            if (!kIsWeb && Platform.isWindows)
                              OutlinedButton.icon(
                                onPressed: () {
                                  launchUrl(
                                    Uri.parse(
                                      "https://codecguide.com/download_k-lite_codec_pack_basic.htm",
                                    ),
                                    mode: LaunchMode.externalApplication,
                                  );
                                },
                                icon: const Icon(
                                  Icons.download_for_offline_rounded,
                                  size: 16,
                                  color: Colors.orangeAccent,
                                ),
                                label: const Text(
                                  "Get K-Lite Codecs",
                                  style: TextStyle(
                                    color: Colors.orangeAccent,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  side: const BorderSide(
                                    color: Colors.orangeAccent,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_chewieController == null) {
      return Container(
        color: Colors.black,
        width: double.infinity,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            children: [
              Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(color: AppColors.primary),
                    const SizedBox(height: 12),
                    Text(
                      _statusMessage.isNotEmpty
                          ? _statusMessage
                          : "Initializing video player...",
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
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

    final isChewieFullscreen =
        _isFullScreenActive || _chewieController?.isFullScreen == true;
    if (isChewieFullscreen) {
      return Container(
        color: Colors.black,
        width: double.infinity,
        child: const AspectRatio(aspectRatio: 16 / 9, child: SizedBox.shrink()),
      );
    }

    final screenSize = MediaQuery.of(context).size;

    final playerWidget = GestureDetector(
      behavior: HitTestBehavior.translucent,
      onDoubleTap: () {},
      onLongPressStart: _onLongPressStart,
      onLongPressEnd: _onLongPressEnd,
      onDoubleTapDown: (details) => _onDoubleTapDown(details, screenSize.width),
      onHorizontalDragStart: _onHorizontalDragStart,
      onHorizontalDragUpdate: _onHorizontalDragUpdate,
      onHorizontalDragEnd: _onHorizontalDragEnd,
      onVerticalDragStart: (details) =>
          _onVerticalDragStart(details, screenSize.width),
      onVerticalDragUpdate: (details) =>
          _onVerticalDragUpdate(details, screenSize.width * (9.0 / 16.0)),
      onVerticalDragEnd: _onVerticalDragEnd,
      child: Container(
        color: Colors.black,
        width: double.infinity,
        height: double.infinity,
        child:
            (_videoPlayerController != null &&
                _videoPlayerController!.value.isInitialized)
            ? Stack(
                fit: StackFit.expand,
                children: [
                  // Layer 1: Full-bleed Live Blurred Video Ambient Light (zero black borders)
                  if (_ambientModeEnabled)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: RepaintBoundary(
                          child: ClipRect(
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                _buildLiveBlurredVideoLayer(
                                  blurSigma: 28.0,
                                  opacity: 0.94,
                                ),
                                Container(
                                  color: Colors.black.withValues(alpha: 0.16),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  // Layer 2: Crisp Sharp Video Frame at exact Aspect Ratio
                  Center(
                    child: AspectRatio(
                      aspectRatio: _getVideoAspectRatio(
                        _videoPlayerController,
                        _currentLink,
                      ),
                      child: RepaintBoundary(
                        key: _videoFrameBoundaryKey,
                        child: VideoPlayer(_videoPlayerController!),
                      ),
                    ),
                  ),
                  // Keep ChewieState mounted offstage so chewie.enterFullScreen() & routePageBuilder work
                  if (_chewieController != null)
                    Offstage(
                      offstage: true,
                      child: SizedBox(
                        width: 1,
                        height: 1,
                        child: Chewie(controller: _chewieController!),
                      ),
                    ),
                  // Layer 3: Unblurred, Crisp Player Controls & Duration Timeline on top
                  Positioned.fill(
                    child: _buildAppChewieControls(
                      chewieController: _chewieController,
                    ),
                  ),
                ],
              )
            : RepaintBoundary(
                key: _videoFrameBoundaryKey,
                child: Chewie(controller: _chewieController!),
              ),
      ),
    );

    final playerWithToast = Container(
      color: Colors.black,
      width: double.infinity,
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(
          alignment: Alignment.center,
          children: [
            playerWidget,
            if (_activeSubtitleText.isNotEmpty)
              Positioned(
                bottom: 36,
                left: 16,
                right: 16,
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.78),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _activeSubtitleText,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          shadows: [
                            Shadow(
                              offset: Offset(0, 1),
                              blurRadius: 4,
                              color: Colors.black,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (_isLongPressBoosting)
              Positioned(
                top: 14,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xE614141E),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.25),
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.35),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.fast_forward_rounded,
                          color: Colors.white.withValues(alpha: 0.95),
                          size: 15,
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          "2X Speed",
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (_showDoubleTapLeft)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: screenSize.width * 0.4,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: _showDoubleTapLeft ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 150),
                    child: Container(
                      decoration: const BoxDecoration(
                        color: Colors.transparent,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.fast_rewind_rounded,
                            color: Colors.white,
                            size: 38,
                            shadows: [
                              Shadow(color: Colors.black54, blurRadius: 10),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "-${_doubleTapAccumulatedSeconds != 0 ? _doubleTapAccumulatedSeconds.abs() : 10}s",
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              shadows: [
                                Shadow(color: Colors.black87, blurRadius: 8),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (_showDoubleTapRight)
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: screenSize.width * 0.4,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: _showDoubleTapRight ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 150),
                    child: Container(
                      decoration: const BoxDecoration(
                        color: Colors.transparent,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.fast_forward_rounded,
                            color: Colors.white,
                            size: 38,
                            shadows: [
                              Shadow(color: Colors.black54, blurRadius: 10),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "+${_doubleTapAccumulatedSeconds != 0 ? _doubleTapAccumulatedSeconds.abs() : 10}s",
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              shadows: [
                                Shadow(color: Colors.black87, blurRadius: 8),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (_showBrightnessHUD)
              Positioned(
                left: 20,
                top: 0,
                bottom: 0,
                child: Center(
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: _showBrightnessHUD ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 180),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                          child: Container(
                            width: 44,
                            height: 160,
                            padding: const EdgeInsets.symmetric(
                              vertical: 12,
                              horizontal: 8,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xE012131C),
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.16),
                                width: 1.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.45),
                                  blurRadius: 18,
                                  spreadRadius: 2,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Icon(
                                  _brightness > 0.6
                                      ? Icons.brightness_7_rounded
                                      : (_brightness > 0.3
                                            ? Icons.brightness_6_rounded
                                            : Icons.brightness_4_rounded),
                                  color: const Color(0xFFFFB300),
                                  size: 20,
                                  shadows: const [
                                    Shadow(
                                      color: Colors.black45,
                                      blurRadius: 6,
                                    ),
                                  ],
                                ),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                    ),
                                    child: Stack(
                                      alignment: Alignment.bottomCenter,
                                      children: [
                                        Container(
                                          width: 7,
                                          decoration: BoxDecoration(
                                            color: Colors.white.withValues(
                                              alpha: 0.15,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                        ),
                                        FractionallySizedBox(
                                          heightFactor: _brightness.clamp(
                                            0.01,
                                            1.0,
                                          ),
                                          child: Container(
                                            width: 7,
                                            decoration: BoxDecoration(
                                              gradient: const LinearGradient(
                                                begin: Alignment.bottomCenter,
                                                end: Alignment.topCenter,
                                                colors: [
                                                  Color(0xFFFF8F00),
                                                  Color(0xFFFFE082),
                                                ],
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: const Color(
                                                    0xFFFFB300,
                                                  ).withValues(alpha: 0.4),
                                                  blurRadius: 6,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                Text(
                                  "${(_brightness * 100).toInt()}%",
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.3,
                                    shadows: [
                                      Shadow(
                                        color: Colors.black87,
                                        blurRadius: 6,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (_showVolumeHUD)
              Positioned(
                right: 20,
                top: 0,
                bottom: 0,
                child: Center(
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: _showVolumeHUD ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 180),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                          child: Container(
                            width: 44,
                            height: 160,
                            padding: const EdgeInsets.symmetric(
                              vertical: 12,
                              horizontal: 8,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xE012131C),
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.16),
                                width: 1.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.45),
                                  blurRadius: 18,
                                  spreadRadius: 2,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Icon(
                                  _volume == 0
                                      ? Icons.volume_off_rounded
                                      : (_volume < 0.35
                                            ? Icons.volume_mute_rounded
                                            : (_volume < 0.7
                                                  ? Icons.volume_down_rounded
                                                  : Icons.volume_up_rounded)),
                                  color: const Color(0xFF29B6F6),
                                  size: 20,
                                  shadows: const [
                                    Shadow(
                                      color: Colors.black45,
                                      blurRadius: 6,
                                    ),
                                  ],
                                ),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                    ),
                                    child: Stack(
                                      alignment: Alignment.bottomCenter,
                                      children: [
                                        Container(
                                          width: 7,
                                          decoration: BoxDecoration(
                                            color: Colors.white.withValues(
                                              alpha: 0.15,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                        ),
                                        FractionallySizedBox(
                                          heightFactor: _volume.clamp(0.0, 1.0),
                                          child: Container(
                                            width: 7,
                                            decoration: BoxDecoration(
                                              gradient: const LinearGradient(
                                                begin: Alignment.bottomCenter,
                                                end: Alignment.topCenter,
                                                colors: [
                                                  Color(0xFF0288D1),
                                                  Color(0xFF81D4FA),
                                                ],
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: const Color(
                                                    0xFF29B6F6,
                                                  ).withValues(alpha: 0.4),
                                                  blurRadius: 6,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                Text(
                                  "${(_volume * 100).toInt()}%",
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.3,
                                    shadows: [
                                      Shadow(
                                        color: Colors.black87,
                                        blurRadius: 6,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (_showSwipeHUD)
              IgnorePointer(
                child: AnimatedOpacity(
                  opacity: _showSwipeHUD ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 140),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.24),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.18),
                            width: 1.0,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _swipeHUDIcon,
                                  color: Colors.white,
                                  size: 20,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _swipeHUDText,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                    shadows: [
                                      Shadow(
                                        color: Colors.black54,
                                        blurRadius: 6,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (_swipeHUDSubtext.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                _swipeHUDSubtext,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.9),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  shadows: const [
                                    Shadow(
                                      color: Colors.black54,
                                      blurRadius: 4,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            if (_dragTotalDuration > Duration.zero) ...[
                              const SizedBox(height: 6),
                              SizedBox(
                                width: 130,
                                height: 3,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(2),
                                  child: LinearProgressIndicator(
                                    value:
                                        (_dragTargetPosition.inMilliseconds /
                                                _dragTotalDuration
                                                    .inMilliseconds)
                                            .clamp(0.0, 1.0),
                                    backgroundColor: Colors.white.withValues(
                                      alpha: 0.2,
                                    ),
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      AppColors.primaryLight,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (_playerToastMessage != null)
              Positioned(
                top: 12,
                right: 12,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: _showPlayerToast ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 240),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.86),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: _playerToastColor.withValues(alpha: 0.75),
                          width: 1.0,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: _playerToastColor.withValues(alpha: 0.18),
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                          const BoxShadow(
                            color: Colors.black54,
                            blurRadius: 6,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _playerToastIcon,
                            color: _playerToastColor,
                            size: 16,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _playerToastMessage!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 11.5,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            // Ã¢â€â‚¬Ã¢â€â‚¬ Ã¢ÂÂ±Ã¯Â¸Â Resume / Start from 1st Prompt Pill Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬
            _buildResumePromptOverlay(),
          ],
        ),
      ),
    );

    return playerWithToast;
  }

  Widget _buildResumePromptOverlay() {
    if (!_resumePromptActive || _savedResumePositionMs <= 0) {
      return const SizedBox.shrink();
    }

    return Positioned(
      bottom: 12,
      left: 10,
      right: 10,
      child: Center(
        child: AnimatedSlide(
          offset: _showResumePrompt ? Offset.zero : const Offset(0.0, 0.4),
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: _showResumePrompt ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            onEnd: () {
              if (!_showResumePrompt && mounted && _resumePromptActive) {
                setState(() {
                  _resumePromptActive = false;
                });
              }
            },
            child: IgnorePointer(
              ignoring: !_showResumePrompt,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xE6101018),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                          width: 1.0,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.55),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // Left: Clock/History icon + compact time "Resume 0:16"
                          const Icon(
                            Icons.history_rounded,
                            color: Colors.amberAccent,
                            size: 15,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            "Resume ${_formatDurationText(Duration(milliseconds: _savedResumePositionMs))}",
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.1,
                            ),
                          ),
                          const SizedBox(width: 8),

                          // Middle: Secondary button "Start 1st"
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () => _onResumePromptSelected(false),
                              borderRadius: BorderRadius.circular(14),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.25),
                                    width: 0.8,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.replay_rounded,
                                      color: Colors.white.withValues(
                                        alpha: 0.9,
                                      ),
                                      size: 12.5,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      "Start 1st",
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: 0.95,
                                        ),
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),

                          // Right: Primary button "Resume" in red with play icon
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () => _onResumePromptSelected(true),
                              borderRadius: BorderRadius.circular(14),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFFE50914),
                                      Color(0xFFFF3B30),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(14),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(
                                        0xFFE50914,
                                      ).withValues(alpha: 0.45),
                                      blurRadius: 8,
                                      offset: const Offset(0, 1),
                                    ),
                                  ],
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.play_arrow_rounded,
                                      color: Colors.white,
                                      size: 14,
                                    ),
                                    SizedBox(width: 2),
                                    Text(
                                      "Resume",
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),

                          // Close 'X' button to dismiss prompt
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () => _dismissResumePrompt(explicit: true),
                              borderRadius: BorderRadius.circular(12),
                              child: Padding(
                                padding: const EdgeInsets.all(3),
                                child: Icon(
                                  Icons.close_rounded,
                                  color: Colors.white.withValues(alpha: 0.65),
                                  size: 14,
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
            ),
          ),
        ),
      ),
    );
  }

  void _onBackButtonPressed() {
    _saveCurrentWatchPosition();
    final bool enableMiniPlayer = PlaybackSettingsService.showMiniPlayer;
    final miniPlayer = context.read<InAppMiniPlayerProvider>();

    if (enableMiniPlayer) {
      // 1. Unhook VideoPlayerScreen's internal listeners before handoff
      _videoPlayerController?.removeListener(_onVideoUpdate);
      _youtubeController?.removeListener(_onYouTubeUpdate);

      // 2. Activate mini player with active video controllers
      miniPlayer.activateMiniPlayer(
        link: _currentLink,
        playlist: _playlist,
        playlistIndex: _playlistIndex,
        isTempPlayback: widget.isTempPlayback,
        videoPlayerController: _videoPlayerController,
        chewieController: _chewieController,
        youtubeController: _youtubeController,
        isYouTube: _isYouTube,
      );

      // 3. Detach local references so dispose() won't pause or kill them
      _videoPlayerController = null;
      _chewieController = null;
      _youtubeController = null;
    } else {
      miniPlayer.dismissMiniPlayer();
      _stopAndDisposeImmediately();
    }

    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    if (_isInSystemPipMode) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: (_isYouTube && _youtubeController != null)
              ? YoutubePlayer(
                  controller: _youtubeController!,
                  showVideoProgressIndicator: false,
                )
              : _buildPlayerViewport(),
        ),
      );
    }

    final authUser = context.read<AuthProvider>().userModel;
    final currentUid = authUser.uid;
    final linkProvider = context.watch<LinkProvider>();
    final isSaved = linkProvider.isLinkSaved(currentUid, _currentLink);

    final isDesktop = ResponsiveUtil.isDesktop(context);

    // YouTube-style auto-fullscreen on rotating phone to landscape / returning to portrait
    if (!isDesktop) {
      final orientation = MediaQuery.of(context).orientation;
      if (orientation == Orientation.landscape &&
          _lastOrientation == Orientation.portrait) {
        if (_chewieController != null &&
            !_chewieController!.isFullScreen &&
            !_userExitedFullscreenManually) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted &&
                _chewieController != null &&
                !_chewieController!.isFullScreen &&
                !_userExitedFullscreenManually) {
              final isPortraitVideo = FullscreenSystemUiHelper.isPortraitVideo(
                _videoPlayerController,
                title: _currentLink.title,
              );
              // Do not auto-force fullscreen on landscape rotation for portrait videos
              // because portrait fullscreen locks to portraitUp and would immediately bounce back.
              if (!isPortraitVideo) {
                FullscreenSystemUiHelper.enterFullscreen(isPortrait: false);
                _chewieController!.enterFullScreen();
              }
            }
          });
        }
      } else if (orientation == Orientation.portrait &&
          _lastOrientation == Orientation.landscape) {
        _userExitedFullscreenManually = false;
        if (_chewieController != null && _chewieController!.isFullScreen) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted &&
                _chewieController != null &&
                _chewieController!.isFullScreen) {
              FullscreenSystemUiHelper.exitFullscreen();
              _chewieController!.exitFullScreen();
            }
          });
        }
      }
      _lastOrientation = orientation;
    }

    Widget buildTheaterContent({
      required Widget playerWidget,
      required Widget metaSection,
    }) {
      if (isDesktop) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Left main theater (~68% width): Big Video Player + Info + Actions
            Expanded(
              flex: 68,
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    playerWidget,
                    metaSection,
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),

            // Divider
            Container(width: 1, color: AppColors.glassBorder),

            // Right Sidebar (~32% width): Recommendations
            Expanded(
              flex: 32,
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.video_library_rounded,
                          color: AppColors.primary,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          "Recommendations",
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildRecommendedVideosSection(context, linkProvider),
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),
          ],
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          playerWidget,
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [metaSection, const SizedBox(height: 30)],
              ),
            ),
          ),
        ],
      );
    }

    final playerContent = (_isYouTube && _youtubeController != null)
        ? YoutubePlayerBuilder(
            player: YoutubePlayer(
              controller: _youtubeController!,
              showVideoProgressIndicator: true,
              progressIndicatorColor: AppColors.primary,
              progressColors: ProgressBarColors(
                playedColor: AppColors.primary,
                handleColor: AppColors.primaryLight,
                bufferedColor: Colors.white38,
                backgroundColor: Colors.white12,
              ),
            ),
            builder: (context, player) {
              return buildTheaterContent(
                playerWidget: Container(
                  color: Colors.black,
                  width: double.infinity,
                  child: AspectRatio(aspectRatio: 16 / 9, child: player),
                ),
                metaSection: _buildMetaSection(
                  context,
                  authUser.uid,
                  linkProvider,
                  isSaved,
                ),
              );
            },
          )
        : buildTheaterContent(
            playerWidget: _buildPlayerViewport(),
            metaSection: _buildMetaSection(
              context,
              authUser.uid,
              linkProvider,
              isSaved,
            ),
          );

    return KeyboardListener(
      focusNode: _desktopKeyboardFocusNode,
      onKeyEvent: _handleDesktopKeyEvent,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) {
            _onBackButtonPressed();
          }
        },
        child: Scaffold(
          backgroundColor: AppColors.background,
          appBar: isDesktop
              ? AppBar(
                  leading: IconButton(
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 20,
                    ),
                    onPressed: _onBackButtonPressed,
                  ),
                  title: Text(
                    _currentLink.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16),
                  ),
                  actions: [
                    IconButton(
                      icon: const Icon(Icons.share_rounded, size: 20),
                      tooltip: "Share Video Link",
                      onPressed: _shareLink,
                    ),
                    const SizedBox(width: 6),
                  ],
                )
              : null,
          body: SafeArea(
            top: true,
            bottom: false,
            child: Stack(
              children: [
                GestureDetector(
                  onVerticalDragEnd: (details) {
                    if (details.primaryVelocity != null &&
                        details.primaryVelocity! > 350) {
                      _onBackButtonPressed();
                    }
                  },
                  child: playerContent,
                ),

                // ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ Floating Live Download Progress & Cancel Notification Banner ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬ÃƒÂ¢Ã¢â‚¬ÂÃ¢â€šÂ¬
                if (_isDownloading)
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: Material(
                      elevation: 10,
                      borderRadius: BorderRadius.circular(16),
                      color: AppColors.surface,
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: AppColors.primaryLight,
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.45),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary.withValues(
                                      alpha: 0.2,
                                    ),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.file_download_rounded,
                                    color: AppColors.primaryLight,
                                    size: 18,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _downloadStatusText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                // Cancel Download Button
                                InkWell(
                                  onTap: _cancelDownload,
                                  borderRadius: BorderRadius.circular(14),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.danger.withValues(
                                        alpha: 0.15,
                                      ),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: AppColors.danger.withValues(
                                          alpha: 0.4,
                                        ),
                                      ),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.close_rounded,
                                          color: AppColors.danger,
                                          size: 14,
                                        ),
                                        SizedBox(width: 4),
                                        Text(
                                          "Cancel",
                                          style: TextStyle(
                                            color: AppColors.danger,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: _downloadProgress > 0
                                    ? _downloadProgress
                                    : null,
                                backgroundColor: AppColors.glassBorder,
                                color: AppColors.primaryLight,
                                minHeight: 6,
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
        ),
      ),
    );
  }

  Future<void> _saveCurrentLinkToPrivateLibrary() async {
    final user = context.read<AuthProvider>().userModel;
    final linkProvider = context.read<LinkProvider>();

    try {
      final savedLink = LinkModel(
        id: 'saved_play_${DateTime.now().millisecondsSinceEpoch}',
        userId: user.uid,
        userName: user.displayName,
        userAvatar: user.photoUrl,
        title: _currentLink.title.isNotEmpty
            ? _currentLink.title
            : UrlExtractorService.cleanUrl(_currentLink.originalUrl),
        originalUrl: _currentLink.originalUrl,
        extractedMp4Url: _currentLink.extractedMp4Url,
        thumbnailUrl: _currentLink.thumbnailUrl,
        category: _currentLink.category.isNotEmpty
            ? _currentLink.category
            : UrlExtractorService.detectCategory(
                _currentLink.originalUrl,
                _currentLink.title,
              ),
        isPublic: false, // Default: ALWAYS Private
        createdAt: DateTime.now(),
      );

      final success = await linkProvider.addLink(savedLink);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              success
                  ? "ÃƒÂ°Ã…Â¸Ã¢â‚¬ÂÃ¢â‚¬â„¢ Saved to your Private Library!"
                  : "ÃƒÂ¢Ã‚ÂÃ…â€™ Failed to save link to library.",
            ),
            backgroundColor: success ? AppColors.success : AppColors.danger,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
        setState(() {});
      }
    } catch (_) {}
  }

  Future<void> _handleToggleRecentAdded(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final linkProv = context.read<LinkProvider>();
    final currentUserId = auth.userModel.uid;

    if (currentUserId.isEmpty) {
      _showInPlayerToast("Please sign in to save videos");
      return;
    }

    final isAlreadyAdded = linkProv.isLinkInRecentAdded(
      currentUserId,
      _currentLink,
    );

    if (isAlreadyAdded) {
      final matched = linkProv.findUserRecentLink(currentUserId, _currentLink);
      if (matched != null) {
        await linkProv.deleteLink(matched.id);
        _showInPlayerToast("Removed from My Recent Added 🗑️");
      } else {
        _showInPlayerToast("Already in My Recent Added ✓");
      }
    } else {
      HapticFeedback.lightImpact();
      final cleanUrl = _currentLink.originalUrl.isNotEmpty
          ? _currentLink.originalUrl
          : (_currentLink.extractedMp4Url ?? '');
      final streamUrl =
          _currentLink.extractedMp4Url ??
          (_currentLink.originalUrl.isNotEmpty
              ? _currentLink.originalUrl
              : null);

      final newLink = LinkModel(
        id: 'saved_recent_${DateTime.now().millisecondsSinceEpoch}',
        userId: currentUserId,
        userName: auth.userModel.displayName,
        userAvatar: auth.userModel.photoUrl,
        title: _currentLink.title.isNotEmpty
            ? _currentLink.title
            : UrlExtractorService.cleanUrl(_currentLink.originalUrl),
        description: _currentLink.description.isNotEmpty
            ? _currentLink.description
            : "Saved from Video Player to Recent Added",
        originalUrl: cleanUrl,
        extractedMp4Url: streamUrl,
        thumbnailUrl: _currentLink.thumbnailUrl,
        duration: _currentLink.duration,
        category: _currentLink.category.isNotEmpty
            ? _currentLink.category
            : UrlExtractorService.detectCategory(
                _currentLink.originalUrl,
                _currentLink.title,
              ),
        isPublic: false,
        createdAt: DateTime.now(),
      );

      final success = await linkProv.addLink(newLink);
      if (mounted) {
        if (success) {
          _showInPlayerToast("Added to My Recent Added ✨");
        } else {
          _showInPlayerToast("Failed to save to Recent Added");
        }
      }
    }
  }

  void _showFullTitleAndDescriptionModal(BuildContext context) {
    final formattedUploadDate = _getDisplayUploadDate();

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.85,
          ),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            border: Border(
              top: BorderSide(color: AppColors.glassBorder, width: 1.2),
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.shadowColor,
                blurRadius: 24,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag Handle
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(top: 10, bottom: 6),
                  decoration: BoxDecoration(
                    color: AppColors.textMuted.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              // Header Row: "Description" + Close Button
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: Row(
                  children: [
                    Text(
                      "Description",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        color: AppColors.textSecondary,
                        size: 22,
                      ),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Divider(color: AppColors.glassBorder, height: 1),

              // Scrollable Content
              Flexible(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. Full Selectable Title
                      SelectableText(
                        _formatDisplayTitle(_currentLink.title),
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 16.5,
                          fontWeight: FontWeight.bold,
                          height: 1.35,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 2. YouTube Stats Row Card (Likes, Views, Upload Date, Duration)
                      AnimatedBuilder(
                        animation: Listenable.merge([
                          ?_videoPlayerController,
                          ?_youtubeController,
                        ]),
                        builder: (context, _) {
                          return Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              vertical: 12,
                              horizontal: 16,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceLight,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.glassBorder),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                // Likes Stat
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.thumb_up_alt_rounded,
                                          size: 14,
                                          color: AppColors.textSecondary,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          _currentLink.likes > 0
                                              ? NumberFormat.compact().format(
                                                  _currentLink.likes,
                                                )
                                              : "Like",
                                          style: TextStyle(
                                            color: AppColors.textPrimary,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      "Likes",
                                      style: TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                                Container(
                                  width: 1,
                                  height: 26,
                                  color: AppColors.glassBorder,
                                ),
                                // Views Stat
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.remove_red_eye_outlined,
                                          size: 14,
                                          color: AppColors.textSecondary,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          _getDisplayViewsString(),
                                          style: TextStyle(
                                            color: AppColors.textPrimary,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      "Views",
                                      style: TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                                Container(
                                  width: 1,
                                  height: 26,
                                  color: AppColors.glassBorder,
                                ),
                                // Upload Date
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.calendar_today_rounded,
                                          size: 12,
                                          color: AppColors.textSecondary,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          formattedUploadDate,
                                          style: TextStyle(
                                            color: AppColors.textPrimary,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      "Upload Date",
                                      style: TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                                Container(
                                  width: 1,
                                  height: 26,
                                  color: AppColors.glassBorder,
                                ),
                                // Duration Stat
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.timer_outlined,
                                          size: 14,
                                          color: AppColors.primaryLight,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          _getDisplayDurationString(),
                                          style: TextStyle(
                                            color: AppColors.textPrimary,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      "Duration",
                                      style: TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 14),

                      // 3. Channel / Creator Info Card (Structured Fixed-Size UI)
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            _openCreatorProfile();
                          },
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 56),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceLight,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.glassBorder),
                            ),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 19,
                                  backgroundColor: AppColors.primary.withValues(
                                    alpha: 0.2,
                                  ),
                                  backgroundImage:
                                      _currentLink.userAvatar.isNotEmpty
                                      ? CachedNetworkImageProvider(
                                          _currentLink.userAvatar,
                                        )
                                      : null,
                                  onBackgroundImageError:
                                      _currentLink.userAvatar.isNotEmpty
                                      ? (_, _) {}
                                      : null,
                                  child: _currentLink.userAvatar.isEmpty
                                      ? Text(
                                          _getEffectiveCreatorName().isNotEmpty
                                              ? _getEffectiveCreatorName()[0]
                                                    .toUpperCase()
                                              : "V",
                                          style: TextStyle(
                                            color: AppColors.primaryLight,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                          ),
                                        )
                                      : null,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              _getEffectiveCreatorName(),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: AppColors.textPrimary,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 14,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 5),
                                          Icon(
                                            Icons.check_circle_rounded,
                                            size: 14,
                                            color: AppColors.primaryLight,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        "${_currentLink.category.isNotEmpty ? _currentLink.category : 'Public'} \u2022 $formattedUploadDate",
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: AppColors.textSecondary,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary.withValues(
                                      alpha: 0.14,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: AppColors.primary.withValues(
                                        alpha: 0.25,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    _currentLink.category.isNotEmpty
                                        ? _currentLink.category
                                        : "Public",
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: AppColors.primaryLight,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: AppColors.textMuted.withValues(
                                    alpha: 0.6,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      // 4. Video Description
                      if (_currentLink.description.trim().isNotEmpty) ...[
                        Text(
                          "About Video",
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceLight,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.glassBorder),
                          ),
                          child: SelectableText(
                            _currentLink.description.trim(),
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                              height: 1.45,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // 5. Original Source & Link Card (Clean & Systematic)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceLight,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.glassBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.link_rounded,
                                  size: 16,
                                  color: AppColors.primaryLight,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  "Source & Stream Details",
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                                const Spacer(),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _isYouTube
                                        ? Colors.red.withValues(alpha: 0.2)
                                        : AppColors.primary.withValues(
                                            alpha: 0.2,
                                          ),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    _isYouTube
                                        ? "YouTube"
                                        : (_currentLink.isExtracted
                                              ? "Stream HD"
                                              : "Web Stream"),
                                    style: TextStyle(
                                      color: _isYouTube
                                          ? Colors.redAccent
                                          : AppColors.primaryLight,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              "Original URL:",
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: ThemeProvider.isCurrentLight
                                    ? AppColors.surface
                                    : Colors.black.withValues(alpha: 0.4),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: AppColors.glassBorder,
                                ),
                              ),
                              child: SelectableText(
                                _currentLink.originalUrl,
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  color: AppColors.primary,
                                  fontSize: 11.5,
                                  height: 1.35,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            // Action buttons row
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: _copyOriginalUrl,
                                  icon: const Icon(
                                    Icons.content_copy_rounded,
                                    size: 13,
                                  ),
                                  label: const Text(
                                    "Copy URL",
                                    style: TextStyle(fontSize: 11.5),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.textPrimary,
                                    side: BorderSide(
                                      color: AppColors.glassBorder,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ),
                                OutlinedButton.icon(
                                  onPressed: _openInBrowser,
                                  icon: Icon(
                                    Icons.open_in_browser_rounded,
                                    size: 15,
                                    color: AppColors.primary,
                                  ),
                                  label: Text(
                                    "Open in Browser",
                                    style: TextStyle(
                                      color: AppColors.primary,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    side: BorderSide(
                                      color: AppColors.primary.withValues(
                                        alpha: 0.4,
                                      ),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ),
                                if (_currentLink.isExtracted &&
                                    _currentLink.extractedMp4Url != null)
                                  OutlinedButton.icon(
                                    onPressed: () {
                                      Clipboard.setData(
                                        ClipboardData(
                                          text: _currentLink.extractedMp4Url!,
                                        ),
                                      );
                                      _showInPlayerToast("Stream URL copied!");
                                    },
                                    icon: const Icon(
                                      Icons.movie_outlined,
                                      size: 14,
                                      color: Colors.orangeAccent,
                                    ),
                                    label: const Text(
                                      "Direct Stream Link",
                                      style: TextStyle(
                                        color: Colors.orangeAccent,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      side: BorderSide(
                                        color: Colors.orangeAccent.withValues(
                                          alpha: 0.4,
                                        ),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 6,
                                      ),
                                      visualDensity: VisualDensity.compact,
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
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMetaSection(
    BuildContext context,
    String userId,
    LinkProvider linkProvider,
    bool isSaved,
  ) {
    final formattedDate = DateFormat(
      'MMM dd, yyyy',
    ).format(_currentLink.createdAt);
    // Show "Save Private" ONLY when playing via Instant Play (not from saved library)
    final bool showSavePrivateOption = widget.isTempPlayback;
    final creatorDisplayName = _getEffectiveCreatorName();
    final channelSubtitle = _getChannelSubtitle();
    final bool isAddedToRecent = linkProvider.isLinkInRecentAdded(
      userId,
      _currentLink,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Video Title (YouTube bold headline with inline dropdown toggle)
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _isDescriptionExpanded = !_isDescriptionExpanded;
              });
            },
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: AnimatedCrossFade(
                    duration: const Duration(milliseconds: 260),
                    crossFadeState: _isDescriptionExpanded
                        ? CrossFadeState.showSecond
                        : CrossFadeState.showFirst,
                    firstChild: Text(
                      _formatDisplayTitle(_currentLink.title),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                        letterSpacing: -0.2,
                      ),
                    ),
                    secondChild: Text(
                      _formatDisplayTitle(_currentLink.title),
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: AnimatedRotation(
                    turns: _isDescriptionExpanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: _isDescriptionExpanded
                            ? AppColors.primary.withValues(alpha: 0.15)
                            : Colors.transparent,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: _isDescriptionExpanded
                            ? AppColors.primary
                            : AppColors.textSecondary,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),

          // 2. Views, Upload Date & Badges (YouTube style inline subtitle)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                Text(
                  _getDisplayUploadDate(),
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Container(
                    width: 3.5,
                    height: 3.5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.textMuted.withValues(alpha: 0.7),
                    ),
                  ),
                ),
                Text(
                  _getDisplayViewsString(includeSuffix: true),
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Container(
                    width: 3.5,
                    height: 3.5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.textMuted.withValues(alpha: 0.7),
                    ),
                  ),
                ),
                Text(
                  _getDisplayDurationString(),
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Text(
                    _isYouTube
                        ? "YouTube"
                        : (_currentLink.isExtracted
                              ? "Stream HD"
                              : "Web Stream"),
                    style: TextStyle(
                      color: _isYouTube ? Colors.redAccent : AppColors.primary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.cardBg,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: Text(
                    _selectedQuality.replaceAll("Auto (Adaptive)", "Auto"),
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (_isFrameXTVMedia) ...[
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: () => _showFrameXTVServerSelector(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color: const Color(0xFF6366F1).withValues(alpha: 0.5),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.dns_rounded,
                            size: 11,
                            color: Color(0xFF818CF8),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _frameXtvActiveServer ??
                                FrameXTVStreamExtractor.defaultServer.name,
                            style: const TextStyle(
                              color: Color(0xFF818CF8),
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                // Quick '...more' pill button to expand description downward
                if (!_isDescriptionExpanded) ...[
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _isDescriptionExpanded = true);
                    },
                    borderRadius: BorderRadius.circular(5),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2.5,
                      ),
                      child: Text(
                        '...more',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),

          // 2b. Smooth Inline Accordion Description (Expands Downwards directly below Title/Views like YouTube!)
          AnimatedSize(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _isDescriptionExpanded
                ? Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 8),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.cardBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.45),
                          width: 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.shadowColor,
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: _buildExpandedDescriptionContent(
                        context,
                        formattedDate,
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(height: 6),

          // 3. Channel / Uploader Row (YouTube style) - Interactive Profile Navigation
          Container(
            constraints: const BoxConstraints(minHeight: 52),
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.glassBorder),
              boxShadow: [
                BoxShadow(
                  color: AppColors.shadowColor,
                  blurRadius: 6,
                  offset: const Offset(0, 1.5),
                ),
              ],
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: _openCreatorProfile,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 17,
                            backgroundColor: AppColors.primary.withValues(
                              alpha: 0.15,
                            ),
                            backgroundImage: _currentLink.userAvatar.isNotEmpty
                                ? CachedNetworkImageProvider(
                                    _currentLink.userAvatar,
                                  )
                                : null,
                            onBackgroundImageError:
                                _currentLink.userAvatar.isNotEmpty
                                ? (_, _) {}
                                : null,
                            child: _currentLink.userAvatar.isEmpty
                                ? Text(
                                    creatorDisplayName.isNotEmpty
                                        ? creatorDisplayName[0].toUpperCase()
                                        : "V",
                                    style: TextStyle(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  )
                                : null,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        creatorDisplayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: AppColors.textPrimary,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.check_circle_rounded,
                                      size: 14,
                                      color: AppColors.primary,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  channelSubtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 11,
                            color: AppColors.textMuted.withValues(alpha: 0.6),
                          ),
                          const SizedBox(width: 4),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                // YouTube Subscribe/Save Pill Button
                GestureDetector(
                  onTap: () {
                    linkProvider.toggleBookmarkLink(userId, _currentLink);
                    if (isSaved) {
                      _showInPlayerToast("Removed from Bookmarks");
                    } else {
                      _showInPlayerToast("Saved to Bookmarks 📌");
                    }
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isSaved
                          ? const Color(0xFFFFB800).withValues(alpha: 0.18)
                          : AppColors.cardBg,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: isSaved
                            ? const Color(0xFFFFB800)
                            : AppColors.glassBorder,
                        width: isSaved ? 1.5 : 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: isSaved
                              ? const Color(0xFFFFB800).withValues(alpha: 0.25)
                              : AppColors.shadowColor,
                          blurRadius: isSaved ? 6 : 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isSaved
                              ? Icons.bookmark_rounded
                              : Icons.bookmark_add_rounded,
                          size: 15,
                          color: isSaved
                              ? const Color(0xFFFFB800)
                              : AppColors.textPrimary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          isSaved ? "Saved 📌" : "Save",
                          style: TextStyle(
                            color: isSaved
                                ? const Color(0xFFFFB800)
                                : AppColors.textPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 4. Action Pills (Horizontal scrollable, YouTube style)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                _buildYouTubeLikeDislikePill(context),
                const SizedBox(width: 8),
                _buildActionButton(
                  icon: Icons.groups_rounded,
                  label: "Watch Party",
                  gradient: AppColors.primaryGradient,
                  onTap: () => _openWatchParty(context),
                ),
                const SizedBox(width: 8),
                _buildActionButton(
                  icon: isAddedToRecent
                      ? Icons.playlist_add_check_rounded
                      : Icons.playlist_add_rounded,
                  label: isAddedToRecent ? "In Recent" : "Add to Recent",
                  isActive: isAddedToRecent,
                  color: isAddedToRecent
                      ? AppColors.primary
                      : AppColors.textPrimary,
                  onTap: () => _handleToggleRecentAdded(context),
                ),
                const SizedBox(width: 8),
                _buildActionButton(
                  icon: isSaved
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_add_outlined,
                  label: isSaved ? "Saved" : "Save",
                  isActive: isSaved,
                  color: isSaved
                      ? const Color(0xFFFFB800)
                      : AppColors.textPrimary,
                  onTap: () {
                    linkProvider.toggleBookmarkLink(userId, _currentLink);
                    if (isSaved) {
                      _showInPlayerToast("Removed from Bookmarks");
                    } else {
                      _showInPlayerToast("Saved to Bookmarks 📌");
                    }
                  },
                ),
                const SizedBox(width: 8),
                _buildActionButton(
                  icon: Icons.file_download_rounded,
                  label: "Download",
                  onTap: _downloadVideo,
                ),
                if (!kIsWeb && Platform.isWindows) ...[
                  const SizedBox(width: 8),
                  _buildActionButton(
                    icon: Icons.play_circle_filled_rounded,
                    label: "VLC Player",
                    onTap: _openInVlcOrExternalPlayer,
                  ),
                ],
                const SizedBox(width: 8),
                _buildActionButton(
                  icon: Icons.hd_rounded,
                  label: _selectedQuality.replaceAll(
                    "Auto (Adaptive)",
                    "Quality",
                  ),
                  onTap: () => _showQualitySelector(context),
                ),
                if (_isFrameXTVMedia) ...[
                  const SizedBox(width: 8),
                  _buildActionButton(
                    icon: Icons.dns_rounded,
                    label: _frameXtvActiveServer ?? "Server",
                    gradient: const LinearGradient(
                      colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                    ),
                    onTap: () => _showFrameXTVServerSelector(context),
                  ),
                ],
                const SizedBox(width: 8),
                _buildActionButton(
                  icon: Icons.share_rounded,
                  label: "Share",
                  onTap: _shareLink,
                ),
                const SizedBox(width: 8),
                _buildActionButton(
                  icon: Icons.translate_rounded,
                  label: _selectedAudioTrack,
                  onTap: () => _showAudioLanguageSelector(context),
                ),
                const SizedBox(width: 8),
                _buildActionButton(
                  icon: Icons.subtitles_rounded,
                  label: _selectedSubtitle == "Off"
                      ? "Subtitles (CC)"
                      : "CC: $_selectedSubtitle",
                  onTap: () => _showSubtitleSelector(context),
                ),

                const SizedBox(width: 8),
                if (_currentLink.userId == userId)
                  _buildActionButton(
                    icon: Icons.edit_note_rounded,
                    label: "Edit",
                    onTap: () => showEditLinkDialog(context, _currentLink),
                  )
                else if (showSavePrivateOption)
                  _buildActionButton(
                    icon: Icons.lock_outline_rounded,
                    label: "Private",
                    onTap: _saveCurrentLinkToPrivateLibrary,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          const SizedBox(height: 6),

          // 6. Recommended Videos Section (Only rendered on mobile here; on desktop it lives in right sidebar)
          if (!ResponsiveUtil.isDesktop(context))
            _buildRecommendedVideosSection(context, linkProvider),
        ],
      ),
    );
  }

  Widget _buildExpandedDescriptionContent(
    BuildContext context, [
    String? formattedDate,
  ]) {
    final uploadDate = _getDisplayUploadDate();
    final viewsCompact = _getDisplayViewsString();
    final durationFormatted = _getDisplayDurationString();
    final hasValidUrl = _currentLink.originalUrl.trim().isNotEmpty;
    final isDirectExtracted =
        _currentLink.isExtracted &&
        _currentLink.extractedMp4Url != null &&
        _currentLink.extractedMp4Url!.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. Header with Title & "Show less"
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.info_outline_rounded,
                size: 16,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              "Description & Details",
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _isDescriptionExpanded = false);
              },
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      "Show less",
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.keyboard_arrow_up_rounded,
                      size: 18,
                      color: AppColors.primary,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 12),

        // 2. Metadata Stats Row (Views, Upload Date, Likes, Duration)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(
            color: AppColors.surfaceLight,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.glassBorder),
          ),
          child: Row(
            children: [
              // Views Stat
              Expanded(
                child: _buildMetaStatItem(
                  icon: Icons.remove_red_eye_outlined,
                  value: viewsCompact,
                  label: "Views",
                ),
              ),
              Container(width: 1, height: 26, color: AppColors.glassBorder),
              // Date Stat
              Expanded(
                child: _buildMetaStatItem(
                  icon: Icons.calendar_today_outlined,
                  value: uploadDate,
                  label: "Upload Date",
                ),
              ),
              Container(width: 1, height: 26, color: AppColors.glassBorder),
              // Likes Stat
              Expanded(
                child: _buildMetaStatItem(
                  icon: Icons.thumb_up_alt_outlined,
                  value: _currentLink.likes > 0
                      ? NumberFormat.compact().format(_currentLink.likes)
                      : "-----",
                  label: "Likes",
                ),
              ),
              Container(width: 1, height: 26, color: AppColors.glassBorder),
              // Duration Stat
              Expanded(
                child: _buildMetaStatItem(
                  icon: Icons.timer_outlined,
                  value: durationFormatted.isNotEmpty
                      ? durationFormatted
                      : "-----",
                  label: "Duration",
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 10),

        // 3. Badges Row (Category, Quality, Platform / Stream Mode)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(
            children: [
              _buildBadgePill(
                icon: Icons.category_outlined,
                text: _currentLink.category.isNotEmpty
                    ? _currentLink.category
                    : "Public",
                color: AppColors.primary,
                bgColor: AppColors.primary.withValues(alpha: 0.12),
              ),
              const SizedBox(width: 6),
              _buildBadgePill(
                icon: _isYouTube
                    ? Icons.play_arrow_rounded
                    : Icons.stream_rounded,
                text: _isYouTube
                    ? "YouTube"
                    : (_currentLink.isExtracted ? "Stream HD" : "Web Stream"),
                color: _isYouTube ? Colors.redAccent : AppColors.primary,
                bgColor: _isYouTube
                    ? Colors.red.withValues(alpha: 0.12)
                    : AppColors.primary.withValues(alpha: 0.12),
              ),
              if (_selectedQuality.isNotEmpty &&
                  _selectedQuality != "Auto (Adaptive)") ...[
                const SizedBox(width: 6),
                _buildBadgePill(
                  icon: Icons.high_quality_rounded,
                  text: _selectedQuality,
                  color: Colors.amberAccent,
                  bgColor: Colors.amber.withValues(alpha: 0.12),
                ),
              ],
              if (_currentLink.userName.isNotEmpty &&
                  _currentLink.userName != "User") ...[
                const SizedBox(width: 6),
                _buildBadgePill(
                  icon: Icons.person_outline_rounded,
                  text: _currentLink.userName,
                  color: AppColors.textSecondary,
                  bgColor: AppColors.surfaceLight,
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 4. About Video / Description Box
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surfaceLight,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.glassBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.subject_rounded,
                    size: 15,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    "About Video",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_currentLink.description.trim().isNotEmpty)
                SelectableText(
                  _currentLink.description.trim(),
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                    height: 1.45,
                  ),
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SelectableText(
                      _formatDisplayTitle(_currentLink.title),
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "(No description provided)",
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 5. Original Source URL & Browser Actions Card
        if (hasValidUrl)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.35),
                width: 1.1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.language_rounded,
                      size: 16,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      "Original Video URL",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        "Source Link",
                        style: TextStyle(
                          color: AppColors.primary,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // URL Monospace Container
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: ThemeProvider.isCurrentLight
                        ? AppColors.surface
                        : Colors.black.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: SelectableText(
                    _currentLink.originalUrl,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      color: AppColors.primary,
                      fontSize: 11.5,
                      height: 1.35,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                // Action Buttons: Open in Browser + Copy URL
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    // Open in Browser Button
                    ElevatedButton.icon(
                      onPressed: _openInBrowser,
                      icon: const Icon(Icons.open_in_browser_rounded, size: 16),
                      label: const Text(
                        "Open in Browser",
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    // Copy URL Button
                    OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(
                          ClipboardData(text: _currentLink.originalUrl),
                        );
                        _showInPlayerToast("URL copied to clipboard 📋");
                      },
                      icon: const Icon(Icons.copy_rounded, size: 14),
                      label: const Text(
                        "Copy URL",
                        style: TextStyle(fontSize: 12),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textPrimary,
                        side: BorderSide(color: AppColors.glassBorder),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    // Direct Stream Link (if available)
                    if (isDirectExtracted)
                      OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: _currentLink.extractedMp4Url!),
                          );
                          _showInPlayerToast("Stream URL copied! 🎬");
                        },
                        icon: const Icon(
                          Icons.movie_outlined,
                          size: 14,
                          color: Colors.orangeAccent,
                        ),
                        label: const Text(
                          "Direct Stream Link",
                          style: TextStyle(
                            color: Colors.orangeAccent,
                            fontSize: 12,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(
                            color: Colors.orangeAccent.withValues(alpha: 0.4),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),

        const SizedBox(height: 10),

        // 6. Bottom "Show less" Bar
        Align(
          alignment: Alignment.centerRight,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _isDescriptionExpanded = false);
            },
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    "Show less",
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.keyboard_arrow_up_rounded,
                    size: 16,
                    color: AppColors.primary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMetaStatItem({
    required IconData icon,
    required String value,
    required String label,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: AppColors.textSecondary),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: AppColors.textMuted, fontSize: 10.5),
        ),
      ],
    );
  }

  Widget _buildBadgePill({
    required IconData icon,
    required String text,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  /// ðŸŽ¬ Modern YouTube-Style Recommendation System:
  /// - Dynamic recommendation fetching for KamaBaba / HotPic / Vega / Local streams
  /// - YouTube horizontal filter pills (All, Related, Channel/Plugin, Recent, Popular)
  /// - Structured 16:9 cards with duration, channel avatar, verified badge, views, relative time
  /// - YouTube 3-dots actions bottom sheet (Play Next, Add to Queue, Save, Share)
  Widget _buildRecommendedVideosSection(
    BuildContext context,
    LinkProvider linkProvider,
  ) {
    final hdProvider = context.read<HdMoviesProvider>();

    if (_currentHdMediaItem != null) {
      final isHdSeries =
          _currentHdMediaItem!.isSeries ||
          _currentHdMediaItem!.episodes.isNotEmpty ||
          _currentHdMediaItem!.category.toLowerCase().contains('series');

      if (isHdSeries) {
        return _buildHdSeriesRecommendations(context, hdProvider);
      } else {
        return _buildHdMovieRecommendations(context, hdProvider);
      }
    }

    final isHotPic =
        _currentLink.id.contains('hotpic') ||
        _currentLink.originalUrl.contains('hotpic') ||
        _currentLink.originalUrl.contains('kiwi') ||
        _currentLink.category.toLowerCase().contains('hotpic');

    final isKamaBaba =
        _currentLink.id.startsWith('kb_') ||
        _currentLink.id.contains('kamababa') ||
        _currentLink.originalUrl.contains('kamababa') ||
        _currentLink.originalUrl.contains('mykamababa') ||
        _currentLink.category.toLowerCase().contains('kamababa');

    final isVega =
        _currentLink.id.startsWith('vega_') ||
        _currentLink.originalUrl.contains('vegamovies') ||
        _currentLink.category.toLowerCase().contains('vegamovie');

    final isFrameXTV = _isFrameXTVMedia;
    final isPimpBunny = _isPimpbunnyLink;
    final bool isCurrent18Plus = ContentFilterUtil.is18PlusLink(_currentLink);
    final bool block18PlusRecs =
        PlaybackSettingsService.hideAllApp18Plus ||
        PlaybackSettingsService.hidePlugins18Plus ||
        (!isCurrent18Plus && PlaybackSettingsService.filterPublicFeed18Plus);

    // Trigger dynamic PimpBunny recommendation fetch if playing a PimpBunny video
    if (!block18PlusRecs &&
        isPimpBunny &&
        _lastPimpBunnyRecVideoId != _currentLink.id &&
        !_isFetchingPimpBunnyRecs) {
      _lastPimpBunnyRecVideoId = _currentLink.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _fetchPimpBunnyDynamicRecs();
      });
    }

    // Trigger dynamic FrameXTV recommendation fetch if playing FrameXTV media
    if (isFrameXTV &&
        _lastFrameXTVRecVideoId != _currentLink.id &&
        !_isFetchingFrameXTVRecs) {
      _lastFrameXTVRecVideoId = _currentLink.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _fetchFrameXTVDynamicRecs();
      });
    }

    // Trigger dynamic KamaBaba recommendation fetch if playing a KamaBaba video
    if (!block18PlusRecs &&
        isKamaBaba &&
        _lastKamaBabaRecVideoId != _currentLink.id &&
        !_isFetchingKamaBabaRecs) {
      _lastKamaBabaRecVideoId = _currentLink.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _fetchKamaBabaDynamicRecs();
      });
    }

    // Trigger dynamic HotPic recommendation fetch if playing a HotPic video
    if (!block18PlusRecs &&
        isHotPic &&
        _lastHotPicRecVideoId != _currentLink.id &&
        !_isFetchingHotPicRecs) {
      _lastHotPicRecVideoId = _currentLink.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _fetchHotPicDynamicRecs();
      });
    }

    final sessionKey =
        '${_currentLink.id}_${_playlist.length}_${_kamaBabaFetchedRecs.length}_${_hotPicFetchedRecs.length}_${_pimpBunnyFetchedRecs.length}_${_frameXtvFetchedRecs.length}_$block18PlusRecs';
    if (_cachedRecommendations.isEmpty ||
        _recommendationSessionKey != sessionKey) {
      _recommendationSessionKey = sessionKey;

      final currentCat = _currentLink.category.trim();
      final allOtherVideos = linkProvider.allRawLinks
          .where(
            (l) =>
                l.id != _currentLink.id &&
                !_isNonVideoImageLink(l) &&
                !_playlist.any((p) => p.id == l.id) &&
                (!block18PlusRecs || !ContentFilterUtil.is18PlusLink(l)),
          )
          .fold<List<LinkModel>>([], (list, item) {
            if (!list.any((x) => x.id == item.id)) list.add(item);
            return list;
          });

      List<LinkModel> recList = [];

      // Add dynamic FrameXTV recommendations first if available (More Like This)
      if (isFrameXTV && _frameXtvFetchedRecs.isNotEmpty) {
        for (final fxItem in _frameXtvFetchedRecs) {
          if (fxItem.id != _currentLink.id &&
              !recList.any((r) => r.id == fxItem.id)) {
            recList.add(fxItem);
          }
        }
      }

      // Add dynamic KamaBaba recommendations if available
      if (isKamaBaba && _kamaBabaFetchedRecs.isNotEmpty) {
        for (final kbItem in _kamaBabaFetchedRecs) {
          if (kbItem.id != _currentLink.id &&
              kbItem.originalUrl != _currentLink.originalUrl &&
              !recList.any(
                (r) => r.id == kbItem.id || r.originalUrl == kbItem.originalUrl,
              )) {
            recList.add(kbItem);
          }
        }
      }

      // Add dynamic PimpBunny recommendations if available
      if (isPimpBunny && _pimpBunnyFetchedRecs.isNotEmpty) {
        for (final pbItem in _pimpBunnyFetchedRecs) {
          if (pbItem.id != _currentLink.id &&
              pbItem.originalUrl != _currentLink.originalUrl &&
              !recList.any(
                (r) => r.id == pbItem.id || r.originalUrl == pbItem.originalUrl,
              )) {
            recList.add(pbItem);
          }
        }
      }

      // Add dynamic HotPic recommendations if available
      if (isHotPic && _hotPicFetchedRecs.isNotEmpty) {
        for (final hpItem in _hotPicFetchedRecs) {
          if (hpItem.id != _currentLink.id &&
              hpItem.originalUrl != _currentLink.originalUrl &&
              !recList.any(
                (r) => r.id == hpItem.id || r.originalUrl == hpItem.originalUrl,
              )) {
            recList.add(hpItem);
          }
        }
      }

      // Filter local links matching plugin / category
      final pluginMatched = allOtherVideos.where((l) {
        if (isFrameXTV) {
          return l.id.startsWith('framextv_') ||
              l.category.toLowerCase().contains('framextv');
        }
        if (isHotPic) {
          return l.id.contains('hotpic') ||
              l.originalUrl.contains('hotpic') ||
              l.originalUrl.contains('kiwi') ||
              l.category.toLowerCase().contains('hotpic') ||
              l.category.contains('18+');
        }
        if (isKamaBaba) {
          return l.id.startsWith('kb_') ||
              l.id.contains('kamababa') ||
              l.originalUrl.contains('kamababa') ||
              l.category.toLowerCase().contains('kamababa') ||
              l.category.toLowerCase().contains('desi');
        }
        if (isPimpBunny) {
          return l.id.startsWith('pimpbunny_') ||
              l.originalUrl.contains('pimpbunny') ||
              l.category.toLowerCase().contains('pimpbunny');
        }
        if (isVega) {
          return l.id.startsWith('vega_') ||
              l.originalUrl.contains('vegamovies') ||
              l.category.toLowerCase().contains('vegamovie');
        }
        if (currentCat.isNotEmpty && currentCat.toLowerCase() != 'all') {
          return l.category.trim().toLowerCase() == currentCat.toLowerCase();
        }
        return false;
      }).toList();

      final otherVideos =
          allOtherVideos
              .where((l) => !pluginMatched.contains(l) && !recList.contains(l))
              .toList()
            ..shuffle();

      recList.addAll(pluginMatched);
      if ((!isHotPic && !isPimpBunny) || recList.isEmpty) {
        recList.addAll(otherVideos);
      }

      _cachedRecommendations = recList
          .where(
            (l) =>
                !_isNonVideoImageLink(l) &&
                (!block18PlusRecs || !ContentFilterUtil.is18PlusLink(l)),
          )
          .take(30)
          .toList();
    }

    // Apply Filter Pills Selection
    List<LinkModel> filteredVideos = _cachedRecommendations
        .where(
          (l) =>
              !_isNonVideoImageLink(l) &&
              (!block18PlusRecs || !ContentFilterUtil.is18PlusLink(l)),
        )
        .toList();
    final filter = _activeRecommendationFilter;
    if (filter == 'More Like This') {
      if (_frameXtvFetchedRecs.isNotEmpty) {
        filteredVideos = List.from(_frameXtvFetchedRecs);
      }
    } else if (filter == 'Related') {
      filteredVideos = filteredVideos.where((v) {
        return v.category.toLowerCase() ==
                _currentLink.category.toLowerCase() ||
            (isFrameXTV && v.id.startsWith('framextv_')) ||
            (isKamaBaba &&
                (v.id.startsWith('kb_') || v.id.contains('kamababa'))) ||
            (isHotPic && v.id.contains('hotpic')) ||
            (isPimpBunny &&
                (v.id.startsWith('pimpbunny_') ||
                    v.originalUrl.contains('pimpbunny')));
      }).toList();
    } else if (filter == 'KamaBaba' ||
        filter == 'HotPic' ||
        filter == 'Vega' ||
        filter == 'FrameXTV') {
      filteredVideos = filteredVideos.where((v) {
        if (filter == 'FrameXTV') return v.id.startsWith('framextv_');
        if (filter == 'KamaBaba')
          return v.id.startsWith('kb_') ||
              v.id.contains('kamababa') ||
              v.originalUrl.contains('kamababa');
        if (filter == 'HotPic')
          return v.id.contains('hotpic') || v.originalUrl.contains('kiwi');
        if (filter == 'Vega')
          return v.id.startsWith('vega_') ||
              v.originalUrl.contains('vegamovie');
        return true;
      }).toList();
    } else if (filter == 'Recently Added') {
      filteredVideos = List.from(filteredVideos.reversed);
    }

    final hasPlaylist = _playlist.length > 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // â”€â”€ 0. FrameXTV Series Season & Episodes Section â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
        if (_isFrameXTVSeries) ...[
          const SizedBox(height: 14),
          _buildFrameXTVSeriesSection(context),
        ] else if (hasPlaylist) ...[
          const SizedBox(height: 14),
          _buildYouTubePlaylistPanel(
            context,
            isHotPic: isHotPic,
            isKamaBaba: isKamaBaba,
          ),
        ],

        // â”€â”€ 2. YouTube-style Category / Filter Pills Bar â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
        const SizedBox(height: 16),
        _buildYouTubeFilterPillsBar(
          isHotPic: isHotPic,
          isKamaBaba: isKamaBaba,
          isVega: isVega,
          isFrameXTV: isFrameXTV,
        ),

        const SizedBox(height: 14),

        // â”€â”€ 3. YouTube-style Video Feed List â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
        if ((_isFetchingKamaBabaRecs ||
                _isFetchingHotPicRecs ||
                _isFetchingPimpBunnyRecs ||
                _isFetchingFrameXTVRecs) &&
            filteredVideos.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 36),
            child: Center(
              child: Column(
                children: [
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: isFrameXTV
                          ? const Color(0xFF6366F1)
                          : (isHotPic || isPimpBunny
                                ? const Color(0xFFFF1744)
                                : const Color(0xFFFF3D00)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    isFrameXTV
                        ? "Loading More Like This..."
                        : (isPimpBunny
                              ? "Loading PimpBunny Recommendations..."
                              : (isHotPic
                                    ? "Loading HotPic Recommendations..."
                                    : "Loading KamaBaba Recommendations...")),
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
          )
        else if (filteredVideos.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.glassBorder),
              boxShadow: [
                BoxShadow(
                  color: AppColors.shadowColor,
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: Row(
              children: [
                Icon(
                  Icons.video_library_outlined,
                  color: AppColors.textMuted,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    "No more videos found for this filter.",
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filteredVideos.length,
            separatorBuilder: (ctx, ix) => const SizedBox(height: 14),
            itemBuilder: (context, index) {
              final video = filteredVideos[index];
              final isPlaying = video.id == _currentLink.id;
              return _buildYouTubeVideoCard(
                context,
                video,
                isPlaying: isPlaying,
              );
            },
          ),
      ],
    );
  }

  /// ðŸŽ¬ Structured FrameXTV Series Season & Episode Browser:
  /// Smooth switching of Seasons and Episodes right inside the player
  Widget _buildFrameXTVSeriesSection(BuildContext context) {
    final currentEpNum = _currentFrameXTVEpisodeNumber;
    final seasons = (_frameXtvItem?.seasons ?? [])
        .where((s) => s.seasonNumber > 0)
        .toList();

    // Find next episode in the current season
    final nextEpIndex = _frameXtvEpisodes.indexWhere(
      (e) => e.episodeNumber == currentEpNum,
    );
    final FrameXTVEpisode? nextEp =
        (nextEpIndex != -1 && nextEpIndex + 1 < _frameXtvEpisodes.length)
        ? _frameXtvEpisodes[nextEpIndex + 1]
        : null;

    final themeColor = const Color(0xFF6366F1);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.glassBorder),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: themeColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.playlist_play_rounded,
                  color: Color(0xFF818CF8),
                  size: 20,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                "Series Episodes",
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              if (_isFetchingFrameXTVEpisodes)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Color(0xFF6366F1),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceLight,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: Text(
                    "Season $_frameXtvSelectedSeason \u2022 ${_frameXtvEpisodes.length} eps",
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),

          // Next Episode Shortcut Banner (if available)
          if (nextEp != null) ...[
            const SizedBox(height: 10),
            InkWell(
              onTap: () => _playFrameXTVEpisode(nextEp),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      themeColor.withValues(alpha: 0.18),
                      AppColors.surfaceLight,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: themeColor.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: themeColor,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(
                        Icons.skip_next_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "UP NEXT",
                            style: TextStyle(
                              color: Color(0xFF818CF8),
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5,
                            ),
                          ),
                          Text(
                            "E${nextEp.episodeNumber} \u2022 ${nextEp.name}",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white70,
                      size: 22,
                    ),
                  ],
                ),
              ),
            ),
          ],

          const SizedBox(height: 12),

          // Season Chips Selector
          if (seasons.length > 1) ...[
            SizedBox(
              height: 34,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: seasons.length,
                separatorBuilder: (context, index) => const SizedBox(width: 6),
                itemBuilder: (context, idx) {
                  final s = seasons[idx];
                  final isSelected = s.seasonNumber == _frameXtvSelectedSeason;

                  return InkWell(
                    onTap: () {
                      if (_frameXtvSelectedSeason != s.seasonNumber) {
                        HapticFeedback.selectionClick();
                        _switchFrameXTVSeason(s.seasonNumber);
                      }
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected ? themeColor : AppColors.surfaceLight,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isSelected
                              ? const Color(0xFF818CF8)
                              : AppColors.glassBorder,
                        ),
                      ),
                      child: Text(
                        s.name.isNotEmpty ? s.name : "Season ${s.seasonNumber}",
                        style: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : AppColors.textSecondary,
                          fontSize: 11.5,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
          ] else if ((_frameXtvItem?.numberOfSeasons ?? 1) > 1) ...[
            SizedBox(
              height: 34,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: _frameXtvItem!.numberOfSeasons!,
                separatorBuilder: (context, index) => const SizedBox(width: 6),
                itemBuilder: (context, idx) {
                  final sNum = idx + 1;
                  final isSelected = sNum == _frameXtvSelectedSeason;

                  return InkWell(
                    onTap: () {
                      if (_frameXtvSelectedSeason != sNum) {
                        HapticFeedback.selectionClick();
                        _switchFrameXTVSeason(sNum);
                      }
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected ? themeColor : AppColors.surfaceLight,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isSelected
                              ? const Color(0xFF818CF8)
                              : AppColors.glassBorder,
                        ),
                      ),
                      child: Text(
                        "Season $sNum",
                        style: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : AppColors.textSecondary,
                          fontSize: 11.5,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
          ],

          // Episodes List
          if (_isFetchingFrameXTVEpisodes)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24.0),
              child: Center(
                child: CircularProgressIndicator(
                  color: Color(0xFF6366F1),
                  strokeWidth: 2,
                ),
              ),
            )
          else if (_frameXtvEpisodes.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16.0),
              child: Center(
                child: Text(
                  "No episodes available for Season $_frameXtvSelectedSeason.",
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: ListView.separated(
                shrinkWrap: true,
                physics: const BouncingScrollPhysics(),
                itemCount: _frameXtvEpisodes.length,
                separatorBuilder: (context, index) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final ep = _frameXtvEpisodes[index];
                  final isPlaying =
                      (ep.episodeNumber == currentEpNum &&
                      ep.seasonNumber == _frameXtvSelectedSeason);

                  return RepaintBoundary(
                    child: InkWell(
                      onTap: () => _playFrameXTVEpisode(ep),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: isPlaying
                              ? themeColor.withValues(alpha: 0.16)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isPlaying
                                ? themeColor.withValues(alpha: 0.5)
                                : Colors.white10,
                            width: isPlaying ? 1.4 : 1.0,
                          ),
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  CachedNetworkImage(
                                    imageUrl: ep.stillUrl,
                                    width: 80,
                                    height: 48,
                                    fit: BoxFit.cover,
                                    memCacheWidth: 160,
                                    memCacheHeight: 96,
                                    filterQuality: FilterQuality.low,
                                    placeholder: (context, url) => Container(
                                      width: 80,
                                      height: 48,
                                      color: AppColors.surfaceLight,
                                    ),
                                    errorWidget: (context, url, error) =>
                                        Container(
                                          width: 80,
                                          height: 48,
                                          color: AppColors.surfaceLight,
                                          child: const Icon(
                                            Icons.movie_rounded,
                                            color: Colors.white24,
                                            size: 18,
                                          ),
                                        ),
                                  ),
                                  if (isPlaying)
                                    Container(
                                      width: 24,
                                      height: 24,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFF6366F1),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.equalizer_rounded,
                                        color: Colors.white,
                                        size: 14,
                                      ),
                                    )
                                  else
                                    Container(
                                      width: 22,
                                      height: 22,
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(
                                          alpha: 0.65,
                                        ),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.play_arrow_rounded,
                                        color: Colors.white,
                                        size: 14,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),

                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: 1.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(
                                            0xFF6366F1,
                                          ).withValues(alpha: 0.2),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: Text(
                                          "E${ep.episodeNumber}",
                                          style: const TextStyle(
                                            color: Color(0xFF818CF8),
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          ep.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: isPlaying
                                                ? const Color(0xFF818CF8)
                                                : AppColors.textPrimary,
                                            fontSize: 12,
                                            fontWeight: isPlaying
                                                ? FontWeight.bold
                                                : FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (ep.overview.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      ep.overview,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 10.5,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),

                            if (isPlaying)
                              Padding(
                                padding: const EdgeInsets.only(left: 4.0),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: themeColor,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    "PLAYING",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  /// ðŸ·ï¸ YouTube-style Horizontal Filter Chips with Right-aligned Compact Autoplay Toggle
  Widget _buildYouTubeFilterPillsBar({
    required bool isHotPic,
    required bool isKamaBaba,
    required bool isVega,
    bool isFrameXTV = false,
  }) {
    final List<String> filters = ['All', 'Related'];
    if (isFrameXTV) {
      filters.insert(1, 'More Like This');
    } else if (isKamaBaba) {
      filters.add('KamaBaba');
    } else if (isHotPic) {
      filters.add('HotPic');
    } else if (isVega) {
      filters.add('Vega');
    }
    filters.addAll(['Recently Added', 'Popular']);

    final isLight = ThemeProvider.isCurrentLight;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: filters.map((pill) {
                final isSelected = _activeRecommendationFilter == pill;
                final pillBg = isSelected
                    ? (isLight ? AppColors.textPrimary : Colors.white)
                    : AppColors.cardBg;
                final pillTextColor = isSelected
                    ? (isLight ? Colors.white : const Color(0xFF101820))
                    : AppColors.textPrimary;
                final pillBorder = isSelected
                    ? Border.all(
                        color: isLight ? AppColors.textPrimary : Colors.white,
                        width: 1,
                      )
                    : Border.all(color: AppColors.glassBorder, width: 1);

                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _activeRecommendationFilter = pill;
                      });
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 6.5,
                      ),
                      decoration: BoxDecoration(
                        color: pillBg,
                        borderRadius: BorderRadius.circular(8),
                        border: pillBorder,
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.shadowColor,
                            blurRadius: 3,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (pill == 'KamaBaba' || pill == 'HotPic') ...[
                            Icon(
                              Icons.local_fire_department_rounded,
                              size: 13,
                              color: isSelected
                                  ? const Color(0xFFFF3D00)
                                  : const Color(0xFFFF6D00),
                            ),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            pill,
                            style: TextStyle(
                              color: pillTextColor,
                              fontSize: 12,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              letterSpacing: 0.1,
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
        const SizedBox(width: 8),
        _buildAutoPlayNextCompactToggle(),
      ],
    );
  }

  /// ⚡ Dynamic Island Frosted Glass Autoplay Next Pill Toggle
  Widget _buildAutoPlayNextCompactToggle() {
    return const _AnimatedAutoPlayToggle();
  }

  /// ðŸ“‘ YouTube-style Collapsible Playlist / Queue Panel
  Widget _buildYouTubePlaylistPanel(
    BuildContext context, {
    required bool isHotPic,
    required bool isKamaBaba,
  }) {
    final themeColor = isKamaBaba
        ? const Color(0xFFFF6D00)
        : (isHotPic ? const Color(0xFFFF1744) : AppColors.primary);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.glassBorder),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadowColor,
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          // Header Bar
          InkWell(
            onTap: () {
              setState(() {
                _isPlaylistQueueExpanded = !_isPlaylistQueueExpanded;
              });
            },
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: themeColor.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.playlist_play_rounded,
                      color: themeColor,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              isKamaBaba
                                  ? "KamaBaba Playlist"
                                  : (isHotPic
                                        ? "HotPic Album"
                                        : "Playlist Queue"),
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: themeColor.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: themeColor.withValues(alpha: 0.35),
                                  width: 0.8,
                                ),
                              ),
                              child: Text(
                                "${_playlistIndex + 1}/${_playlist.length}",
                                style: TextStyle(
                                  color: themeColor,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          "Now Playing: ${_formatDisplayTitle(_currentLink.title.isNotEmpty ? _currentLink.title : 'Video #${_playlistIndex + 1}', link: _currentLink, fallbackIndex: _playlistIndex)}",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _isPlaylistQueueExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: AppColors.textSecondary,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),

          // Expanded Queue Items
          if (_isPlaylistQueueExpanded) ...[
            Divider(height: 1, color: AppColors.glassBorder),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: ListView.separated(
                shrinkWrap: true,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                itemCount: _playlist.length,
                separatorBuilder: (ctx, ix) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final item = _playlist[index];
                  final isCurrentPlaying =
                      (index == _playlistIndex) || (item.id == _currentLink.id);
                  final itemTitle = _formatPlaylistItemTitle(
                    item,
                    index,
                    isHotPic: isHotPic,
                    isKamaBaba: isKamaBaba,
                  );

                  return InkWell(
                    onTap: () => _playAtIndex(index),
                    borderRadius: BorderRadius.circular(10),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: isCurrentPlaying
                            ? themeColor.withValues(alpha: 0.14)
                            : AppColors.surfaceLight.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isCurrentPlaying
                              ? themeColor.withValues(alpha: 0.5)
                              : AppColors.glassBorder.withValues(alpha: 0.4),
                          width: isCurrentPlaying ? 1.2 : 0.8,
                        ),
                      ),
                      child: Row(
                        children: [
                          // Index Number or Equalizer
                          SizedBox(
                            width: 22,
                            child: isCurrentPlaying
                                ? Icon(
                                    Icons.equalizer_rounded,
                                    color: themeColor,
                                    size: 18,
                                  )
                                : Text(
                                    "${index + 1}",
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                          ),
                          const SizedBox(width: 8),

                          // Thumbnail (structured, enlarged, 16:9 widescreen with badges)
                          Builder(
                            builder: (context) {
                              String rawThumb = item.thumbnailUrl.trim();
                              if (rawThumb.isEmpty &&
                                  _currentLink.thumbnailUrl.isNotEmpty) {
                                rawThumb = _currentLink.thumbnailUrl;
                              }
                              final sanitizedThumb = _sanitizeThumbnailUrl(
                                rawThumb,
                              );
                              final isItemPoster = _isPosterMedia(item);
                              final itemThumbWidth = isItemPoster
                                  ? 58.0
                                  : 120.0;
                              final itemThumbHeight = isItemPoster
                                  ? 84.0
                                  : 68.0;

                              return ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  width: itemThumbWidth,
                                  height: itemThumbHeight,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF181B20),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: isCurrentPlaying
                                          ? themeColor.withValues(alpha: 0.7)
                                          : Colors.white.withValues(
                                              alpha: 0.08,
                                            ),
                                      width: 1,
                                    ),
                                  ),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      if (sanitizedThumb.isNotEmpty)
                                        FastNetworkImage(
                                          imageUrl: sanitizedThumb,
                                          fit: BoxFit.cover,
                                          memCacheWidth: isItemPoster
                                              ? 160
                                              : 360,
                                          placeholderColor: const Color(
                                            0xFF1E1E24,
                                          ),
                                        )
                                      else
                                        Container(
                                          color: const Color(0xFF20232A),
                                          child: const Icon(
                                            Icons.movie_rounded,
                                            color: Colors.white24,
                                            size: 22,
                                          ),
                                        ),

                                      // Playing dark tint
                                      if (isCurrentPlaying)
                                        Container(
                                          color: Colors.black.withValues(
                                            alpha: 0.25,
                                          ),
                                        ),

                                      // Playing pill at top-left
                                      if (isCurrentPlaying)
                                        Positioned(
                                          top: 3.5,
                                          left: 3.5,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 4.5,
                                              vertical: 1.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: themeColor,
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: themeColor.withValues(
                                                    alpha: 0.5,
                                                  ),
                                                  blurRadius: 4,
                                                  offset: const Offset(0, 1),
                                                ),
                                              ],
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: const [
                                                Icon(
                                                  Icons.play_arrow_rounded,
                                                  color: Colors.white,
                                                  size: 9,
                                                ),
                                                SizedBox(width: 1),
                                                Text(
                                                  "PLAYING",
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 8,
                                                    fontWeight: FontWeight.w900,
                                                    letterSpacing: 0.4,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),

                                      // Bottom-right Part badge
                                      Positioned(
                                        bottom: 3.5,
                                        right: 3.5,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 5,
                                            vertical: 1.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(
                                              alpha: 0.8,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                            border: Border.all(
                                              color: Colors.white.withValues(
                                                alpha: 0.12,
                                              ),
                                              width: 0.5,
                                            ),
                                          ),
                                          child: Text(
                                            "Part ${index + 1}",
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 9,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 0.2,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 10),

                          // Systematic Title & Structured Subtitle
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  itemTitle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: isCurrentPlaying
                                        ? themeColor
                                        : AppColors.textPrimary,
                                    fontSize: 13,
                                    fontWeight: isCurrentPlaying
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    height: 1.25,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Row(
                                  children: [
                                    if (isCurrentPlaying) ...[
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: 1.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: themeColor.withValues(
                                            alpha: 0.18,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                          border: Border.all(
                                            color: themeColor.withValues(
                                              alpha: 0.35,
                                            ),
                                            width: 0.7,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              width: 5,
                                              height: 5,
                                              decoration: BoxDecoration(
                                                color: themeColor,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              "Now Playing",
                                              style: TextStyle(
                                                color: themeColor,
                                                fontSize: 9,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                    ],
                                    Expanded(
                                      child: Text(
                                        _extractChannelName(item),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: isCurrentPlaying
                                              ? AppColors.textPrimary
                                              : AppColors.textSecondary,
                                          fontSize: 11,
                                          fontWeight: isCurrentPlaying
                                              ? FontWeight.w600
                                              : FontWeight.normal,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      "•",
                                      style: TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 10,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      "Video ${index + 1}/${_playlist.length}",
                                      style: TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w500,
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
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Determine whether a media item uses portrait poster artwork (e.g. Movies / Series / TMDB / Vega)
  bool _isPosterMedia(LinkModel video) {
    if (video.isPortrait) return true;
    final idLower = video.id.toLowerCase();
    if (idLower.startsWith('framextv_') ||
        idLower.startsWith('vega_') ||
        idLower.startsWith('hd_') ||
        idLower.startsWith('gaia_') ||
        idLower.startsWith('tmdb_')) {
      return true;
    }
    final urlLower = video.originalUrl.toLowerCase();
    if (urlLower.contains('framextv') ||
        urlLower.contains('vegamovies') ||
        urlLower.contains('themoviedb')) {
      return true;
    }
    final catLower = video.category.trim().toLowerCase();
    if (catLower == 'movies' ||
        catLower == 'movie' ||
        catLower == 'series' ||
        catLower == 'tv' ||
        catLower == 'hollywood' ||
        catLower == 'bollywood') {
      return true;
    }
    final thumbLower = video.thumbnailUrl.toLowerCase();
    if (thumbLower.contains('tmdb.org') && !thumbLower.contains('backdrop')) {
      return true;
    }
    return false;
  }

  /// ðŸŽ¬ YouTube-style Structured Video / Poster Card
  Widget _buildYouTubeVideoCard(
    BuildContext context,
    LinkModel video, {
    required bool isPlaying,
  }) {
    final channelName = _extractChannelName(video);
    final relativeTime = _formatRelativeTime(video);
    final viewCount = _formatVideoViews(video);
    final isKb =
        video.id.startsWith('kb_') ||
        video.id.contains('kamababa') ||
        video.originalUrl.contains('kamababa');
    final isHp =
        video.id.contains('hotpic') ||
        video.originalUrl.contains('hotpic') ||
        video.originalUrl.contains('kiwi');
    final isPoster = _isPosterMedia(video);
    final sanitizedThumb = _sanitizeThumbnailUrl(video.thumbnailUrl);
    final displayTitle = _formatDisplayTitle(
      video.title.isNotEmpty ? video.title : "Untitled Stream",
      link: video,
    );

    // Dynamic sizing: Movie posters are ~2:3 portrait (76x112), standard videos are 16:9 landscape (144x82)
    final double thumbWidth = isPoster ? 76.0 : 144.0;
    final double thumbHeight = isPoster ? 112.0 : 82.0;

    return InkWell(
      onTap: () => _playRecommendedLink(video),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // â”€â”€ Left: Thumbnail / Poster (Aspect ratio preserved, NEVER squashed/chapta) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
            ClipRRect(
              borderRadius: BorderRadius.circular(isPoster ? 8 : 10),
              child: Container(
                width: thumbWidth,
                height: thumbHeight,
                color: const Color(0xFF202020),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (sanitizedThumb.isNotEmpty)
                      FastNetworkImage(
                        imageUrl: sanitizedThumb,
                        fit: BoxFit.cover,
                        memCacheWidth: isPoster ? 220 : 360,
                        placeholderColor: const Color(0xFF1E1E24),
                      )
                    else
                      Container(
                        color: const Color(0xFF242424),
                        child: Center(
                          child: Icon(
                            isPoster
                                ? Icons.movie_rounded
                                : Icons.play_circle_outline_rounded,
                            color: Colors.white24,
                            size: isPoster ? 26 : 32,
                          ),
                        ),
                      ),

                    // Top-Left Plugin / Category Pill (HotPic / KB)
                    if (isKb || isHp)
                      Positioned(
                        top: 5,
                        left: 5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: isHp
                                  ? const [Color(0xFFFF1744), Color(0xFFFF8C00)]
                                  : const [
                                      Color(0xFFFF3D00),
                                      Color(0xFFFF6D00),
                                    ],
                            ),
                            borderRadius: BorderRadius.circular(4),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.4),
                                blurRadius: 4,
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.local_fire_department_rounded,
                                color: Colors.white,
                                size: 10,
                              ),
                              const SizedBox(width: 2.5),
                              Text(
                                isHp ? "HOTPIC" : "KB",
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                    // Bottom-Right Duration or HD Pill (Only if duration exists or for 16:9 videos)
                    if (!isPlaying &&
                        ((video.duration != null &&
                                video.duration!.isNotEmpty) ||
                            !isPoster))
                      Positioned(
                        bottom: 5,
                        right: 5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5.5,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            (video.duration != null &&
                                    video.duration!.isNotEmpty)
                                ? video.duration!
                                : (video.category.isNotEmpty &&
                                          !video.category.contains('http')
                                      ? (video.category.length > 10
                                            ? 'HD'
                                            : video.category)
                                      : "HD"),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ),

                    // Currently Playing Overlay
                    if (isPlaying)
                      Positioned.fill(
                        child: Container(
                          color: Colors.black.withValues(alpha: 0.65),
                          child: Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.equalizer_rounded,
                                  color: isHp
                                      ? const Color(0xFFFF1744)
                                      : (isPoster
                                            ? const Color(0xFF6366F1)
                                            : const Color(0xFFFF3D00)),
                                  size: isPoster ? 22 : 24,
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  "PLAYING",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.5,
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
            ),
            const SizedBox(width: 12),

            // â”€â”€ Right: Structured Meta info (Title, Category Badge, Provider, Views & Time, 3-dots) â”€â”€
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          displayTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isPlaying
                                ? (isHp
                                      ? const Color(0xFFFF1744)
                                      : (isPoster
                                            ? const Color(0xFF6366F1)
                                            : AppColors.primary))
                                : AppColors.textPrimary,
                            fontSize: 13,
                            fontWeight: isPlaying
                                ? FontWeight.w700
                                : FontWeight.w600,
                            height: 1.25,
                            letterSpacing: 0.1,
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () =>
                            _showYouTubeVideoOptionsSheet(context, video),
                        borderRadius: BorderRadius.circular(16),
                        child: Padding(
                          padding: const EdgeInsets.only(
                            left: 4,
                            top: 1,
                            bottom: 4,
                            right: 2,
                          ),
                          child: Icon(
                            Icons.more_vert_rounded,
                            size: 16,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),

                  // For Movie / Series posters: Show stylish category pill (Movies / Series)
                  if (isPoster && video.category.isNotEmpty) ...[
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color:
                                (video.category.toLowerCase().contains(
                                      'series',
                                    ) ||
                                    video.category.toLowerCase().contains('tv'))
                                ? const Color(
                                    0xFF6366F1,
                                  ).withValues(alpha: 0.18)
                                : AppColors.primary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color:
                                  (video.category.toLowerCase().contains(
                                        'series',
                                      ) ||
                                      video.category.toLowerCase().contains(
                                        'tv',
                                      ))
                                  ? const Color(
                                      0xFF6366F1,
                                    ).withValues(alpha: 0.35)
                                  : AppColors.primary.withValues(alpha: 0.3),
                              width: 0.6,
                            ),
                          ),
                          child: Text(
                            video.category,
                            style: TextStyle(
                              color:
                                  (video.category.toLowerCase().contains(
                                        'series',
                                      ) ||
                                      video.category.toLowerCase().contains(
                                        'tv',
                                      ))
                                  ? const Color(0xFF818CF8)
                                  : AppColors.primary,
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                        if (video.duration != null &&
                            video.duration!.isNotEmpty) ...[
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceLight,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              video.duration!,
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                  ],

                  // Channel / Provider Name + Verified Badge
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          channelName,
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
                      Icon(
                        Icons.check_circle_rounded,
                        size: 11,
                        color: AppColors.textSecondary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),

                  // Views & Relative Time
                  Text(
                    "$viewCount \u2022 $relativeTime",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.normal,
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

  /// âš™ï¸ YouTube-style 3-dots Video Options Bottom Sheet
  void _showYouTubeVideoOptionsSheet(BuildContext context, LinkModel video) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) {
        final isKb =
            video.id.startsWith('kb_') ||
            video.id.contains('kamababa') ||
            video.originalUrl.contains('kamababa');
        final isHp =
            video.id.contains('hotpic') ||
            video.originalUrl.contains('hotpic') ||
            video.originalUrl.contains('kiwi');
        final sheetThumb = _sanitizeThumbnailUrl(video.thumbnailUrl);
        final isPoster = _isPosterMedia(video);
        final sheetTitle = _formatDisplayTitle(
          video.title.isNotEmpty ? video.title : "Video Stream",
        );

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Drag handle
                Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppColors.textMuted.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),

                // Video Mini Header
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(isPoster ? 4 : 6),
                        child: SizedBox(
                          width: isPoster ? 30 : 52,
                          height: isPoster ? 44 : 30,
                          child: sheetThumb.isNotEmpty
                              ? FastNetworkImage(
                                  imageUrl: sheetThumb,
                                  fit: BoxFit.cover,
                                  memCacheWidth: isPoster ? 100 : 160,
                                  placeholderColor: AppColors.surfaceLight,
                                )
                              : Container(color: AppColors.surfaceLight),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          sheetTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(color: AppColors.glassBorder, height: 16),

                ListTile(
                  leading: Icon(
                    Icons.playlist_play_rounded,
                    color: AppColors.textPrimary,
                  ),
                  title: Text(
                    "Play next in queue",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13.5,
                    ),
                  ),
                  dense: true,
                  onTap: () {
                    Navigator.pop(sheetContext);
                    if (!_playlist.any((p) => p.id == video.id)) {
                      setState(() {
                        _playlist.insert(_playlistIndex + 1, video);
                      });
                      _showInPlayerToast("Added to play next");
                    }
                  },
                ),
                ListTile(
                  leading: Icon(
                    Icons.queue_music_rounded,
                    color: AppColors.textPrimary,
                  ),
                  title: Text(
                    "Save to playlist / queue",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13.5,
                    ),
                  ),
                  dense: true,
                  onTap: () {
                    Navigator.pop(sheetContext);
                    if (!_playlist.any((p) => p.id == video.id)) {
                      setState(() {
                        _playlist.add(video);
                      });
                      _showInPlayerToast("Added to queue");
                    }
                  },
                ),
                ListTile(
                  leading: Icon(
                    Icons.bookmark_border_rounded,
                    color: AppColors.textPrimary,
                  ),
                  title: Text(
                    "Save to Library",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13.5,
                    ),
                  ),
                  dense: true,
                  onTap: () {
                    Navigator.pop(sheetContext);
                    final user = context.read<AuthProvider>().userModel;
                    context.read<LinkProvider>().toggleBookmarkLink(
                      user.uid,
                      video,
                    );
                    _showInPlayerToast("Saved to Bookmarks 📌");
                  },
                ),
                ListTile(
                  leading: Icon(
                    Icons.share_outlined,
                    color: AppColors.textPrimary,
                  ),
                  title: Text(
                    "Share video",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13.5,
                    ),
                  ),
                  dense: true,
                  onTap: () {
                    Navigator.pop(sheetContext);
                    DirectMediaShareSheet.showForLink(context, video);
                  },
                ),
                ListTile(
                  leading: Icon(
                    Icons.link_rounded,
                    color: AppColors.textPrimary,
                  ),
                  title: Text(
                    "Copy stream link",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13.5,
                    ),
                  ),
                  dense: true,
                  onTap: () {
                    Navigator.pop(sheetContext);
                    Clipboard.setData(ClipboardData(text: video.originalUrl));
                    _showInPlayerToast("Stream URL copied to clipboard");
                  },
                ),
                if (isKb)
                  ListTile(
                    leading: const Icon(
                      Icons.local_fire_department_rounded,
                      color: Color(0xFFFF3D00),
                    ),
                    title: const Text(
                      "View on KamaBaba Plugin",
                      style: TextStyle(
                        color: Color(0xFFFF6D00),
                        fontSize: 13.5,
                      ),
                    ),
                    dense: true,
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _showInPlayerToast("KamaBaba Video: ${video.title}");
                    },
                  ),
                if (isHp)
                  ListTile(
                    leading: const Icon(
                      Icons.local_fire_department_rounded,
                      color: Color(0xFFFF1744),
                    ),
                    title: const Text(
                      "View on HotPic Plugin",
                      style: TextStyle(
                        color: Color(0xFFFF5252),
                        fontSize: 13.5,
                      ),
                    ),
                    dense: true,
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _showInPlayerToast(
                        "HotPic Album / Video: ${video.title}",
                      );
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// ðŸ”„ Dynamic fetcher for KamaBaba recommendations
  Future<void> _fetchKamaBabaDynamicRecs() async {
    if (_isFetchingKamaBabaRecs) return;
    setState(() {
      _isFetchingKamaBabaRecs = true;
    });

    try {
      final recs = await KamaBabaService.instance.fetchRecommendedVideos(
        limit: 24,
        pageUrl: _currentLink.originalUrl,
        category: _currentLink.category,
      );
      if (mounted) {
        setState(() {
          _kamaBabaFetchedRecs = recs;
          _isFetchingKamaBabaRecs = false;
          // Invalidate recommendation cache to rebuild with new KamaBaba items
          _recommendationSessionKey = "";
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isFetchingKamaBabaRecs = false;
        });
      }
    }
  }

  /// Dynamic fetcher for PimpBunny recommendations
  Future<void> _fetchPimpBunnyDynamicRecs() async {
    if (_isFetchingPimpBunnyRecs) return;
    setState(() {
      _isFetchingPimpBunnyRecs = true;
    });

    try {
      final recs = await PimpbunnyService.instance.fetchRecommendedVideos(
        limit: 24,
        pageUrl: _currentLink.originalUrl,
        category: _currentLink.category,
      );
      if (mounted) {
        setState(() {
          _pimpBunnyFetchedRecs = recs;
          _isFetchingPimpBunnyRecs = false;
          _recommendationSessionKey = "";
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isFetchingPimpBunnyRecs = false;
        });
      }
    }
  }

  /// 🔄 Dynamic fetcher for HotPic recommendations
  Future<void> _fetchHotPicDynamicRecs() async {
    if (_isFetchingHotPicRecs) return;
    setState(() {
      _isFetchingHotPicRecs = true;
    });

    try {
      final recs = await HotPicService.instance.fetchRecommendedVideos(
        limit: 24,
        category: 'Videos',
        uploader: _currentLink.userName,
        title: _currentLink.title,
        excludeId: _currentLink.id,
        excludeUrl: _currentLink.originalUrl,
      );
      if (mounted) {
        setState(() {
          _hotPicFetchedRecs = recs;
          _isFetchingHotPicRecs = false;
          // Invalidate recommendation cache to rebuild with new HotPic items
          _recommendationSessionKey = "";
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isFetchingHotPicRecs = false;
        });
      }
    }
  }

  /// Format view counts like YouTube (e.g. 142K views, 1.2M views)
  String _formatVideoViews(LinkModel video) {
    // Generate consistent view count from video id hash if not present
    final hash = video.id.hashCode.abs();
    final views = 5000 + (hash % 850000);
    if (views >= 1000000) {
      return "${(views / 1000000).toStringAsFixed(1)}M views";
    } else if (views >= 1000) {
      return "${(views / 1000).toStringAsFixed(0)}K views";
    }
    return "$views views";
  }

  /// Format relative timestamp like YouTube (e.g. 2 days ago, 3 weeks ago)
  String _formatRelativeTime(LinkModel video) {
    final now = DateTime.now();
    final created = video.createdAt;
    final diff = now.difference(created);

    if (diff.inDays > 365) {
      final yrs = (diff.inDays / 365).floor();
      return "$yrs ${yrs == 1 ? 'year' : 'years'} ago";
    } else if (diff.inDays > 30) {
      final months = (diff.inDays / 30).floor();
      return "$months ${months == 1 ? 'month' : 'months'} ago";
    } else if (diff.inDays > 0) {
      return "${diff.inDays} ${diff.inDays == 1 ? 'day' : 'days'} ago";
    } else if (diff.inHours > 0) {
      return "${diff.inHours} ${diff.inHours == 1 ? 'hour' : 'hours'} ago";
    } else if (diff.inMinutes > 0) {
      return "${diff.inMinutes} ${diff.inMinutes == 1 ? 'minute' : 'minutes'} ago";
    }
    return "Just now";
  }

  /// Extract clean channel or provider name
  String _extractChannelName(LinkModel video) {
    if (video.id.startsWith('kb_') ||
        video.id.contains('kamababa') ||
        video.originalUrl.contains('kamababa')) {
      return "KamaBaba Desi";
    }
    if (video.id.startsWith('pimpbunny_') ||
        video.originalUrl.contains('pimpbunny')) {
      return video.userName.isNotEmpty ? video.userName : "PimpBunny";
    }
    if (video.id.contains('hotpic') || video.originalUrl.contains('kiwi')) {
      return "HotPic Studio";
    }
    if (video.id.startsWith('vega_') ||
        video.originalUrl.contains('vegamovies')) {
      return "Vega HD";
    }
    if (video.id.startsWith('gaia_') ||
        video.originalUrl.contains('gaiaflix')) {
      return "GaiaFlix";
    }
    if (video.id.startsWith('framextv_') ||
        video.originalUrl.contains('framextv') ||
        video.id.startsWith('tmdb_')) {
      return "FrameXTV";
    }
    if (video.userName.isNotEmpty && video.userName != "Unknown") {
      return video.userName;
    }
    if (video.category.isNotEmpty && video.category != "General") {
      return video.category;
    }
    return "Stream Hub";
  }

  /// Returns the most accurate and attractive creator name
  String _getEffectiveCreatorName() {
    if (_currentLink.userName.isNotEmpty &&
        _currentLink.userName.toLowerCase() != "anonymous" &&
        _currentLink.userName.toLowerCase() != "unknown") {
      return _currentLink.userName;
    }
    final extracted = _extractChannelName(_currentLink);
    if (extracted.isNotEmpty &&
        extracted != "Stream Hub" &&
        extracted.toLowerCase() != "anonymous") {
      return extracted;
    }
    if (_currentLink.userName.isNotEmpty) {
      return _currentLink.userName;
    }
    return "Verified Creator";
  }

  /// Returns clean concise subtitle tag (prevents overflowing raw scraped text)
  String _getChannelSubtitle() {
    if (_currentLink.category.isNotEmpty) {
      final rawCat = _currentLink.category.trim();
      if (rawCat.contains('/')) {
        final prefix = rawCat.split('/').first.trim();
        if (prefix.isNotEmpty && prefix.length <= 25) {
          return "$prefix \u2022 Verified Stream";
        }
      } else if (rawCat.length <= 25 && !rawCat.contains('http')) {
        return "$rawCat \u2022 Public Video";
      }
    }
    final extracted = _extractChannelName(_currentLink);
    if (extracted.isNotEmpty && extracted != "Stream Hub") {
      return "$extracted \u2022 Video Stream";
    }
    return "Public Creator \u2022 Video Stream";
  }

  /// Opens the structured Creator / User Profile screen
  void _openCreatorProfile() {
    final creatorDisplayName = _getEffectiveCreatorName();
    final candidateLinks = _playlist.isNotEmpty
        ? _playlist
        : (widget.playlist ?? [_currentLink]);

    PublicProfileScreen.open(
      context,
      userId: _currentLink.userId,
      userName: creatorDisplayName,
      userAvatar: _currentLink.userAvatar,
      initialLinks: candidateLinks,
    );
  }

  /// Format video title cleanly to hide raw file names (e.g. torrent tags, codecs, rips, specs)
  /// Systematic Title Formatter for Album / Playlist queue items
  String _formatPlaylistItemTitle(
    LinkModel item,
    int index, {
    required bool isHotPic,
    required bool isKamaBaba,
  }) {
    if (isHotPic) {
      String albumName = '';
      if (item.category.isNotEmpty &&
          item.category.toLowerCase().contains('hotpic')) {
        albumName = item.category
            .replaceAll(RegExp(r'^HotPic\s*/\s*', caseSensitive: false), '')
            .trim();
      }
      if (albumName.isEmpty &&
          _currentLink.category.isNotEmpty &&
          _currentLink.category.toLowerCase().contains('hotpic')) {
        albumName = _currentLink.category
            .replaceAll(RegExp(r'^HotPic\s*/\s*', caseSensitive: false), '')
            .trim();
      }
      if (albumName.isEmpty &&
          item.albumName != null &&
          item.albumName!.isNotEmpty) {
        albumName = item.albumName!.trim();
      }
      if (albumName.isEmpty &&
          _currentLink.albumName != null &&
          _currentLink.albumName!.isNotEmpty) {
        albumName = _currentLink.albumName!.trim();
      }

      int? partNum;
      final explicitMatch = RegExp(
        r'(?:part|video|episode|ep|photo)\s*[-_#]?\s*(\d+)',
        caseSensitive: false,
      ).firstMatch(item.title);
      if (explicitMatch != null) {
        partNum = int.tryParse(explicitMatch.group(1)!);
      } else {
        final zeroMatch = RegExp(
          r'(?:^|/)(\d+)[-_]video',
          caseSensitive: false,
        ).firstMatch(item.title);
        if (zeroMatch != null) {
          partNum = (int.tryParse(zeroMatch.group(1)!) ?? 0) + 1;
        } else if (item.originalUrl.isNotEmpty) {
          final urlZeroMatch = RegExp(
            r'/(\d+)[-_]video',
            caseSensitive: false,
          ).firstMatch(item.originalUrl);
          if (urlZeroMatch != null) {
            partNum = (int.tryParse(urlZeroMatch.group(1)!) ?? 0) + 1;
          }
        }
      }
      partNum ??= (index + 1);

      if (albumName.isNotEmpty && albumName.toLowerCase() != 'hotpic') {
        return "$albumName \u2022 Part $partNum";
      }
      return "Part $partNum";
    }

    if (isKamaBaba) {
      final clean = StringUtils.cleanMediaTitle(item.title);
      if (clean.isNotEmpty) {
        return clean;
      }
      return "Video #${index + 1}";
    }

    if (item.title.isNotEmpty) {
      return _formatDisplayTitle(item.title, link: item, fallbackIndex: index);
    }
    return "Video #${index + 1}";
  }

  /// Format video title cleanly to hide raw file names (e.g. torrent tags, codecs, rips, specs)
  String _formatDisplayTitle(
    String rawTitle, {
    LinkModel? link,
    int? fallbackIndex,
  }) {
    if (rawTitle.isEmpty) return "Streaming Video";
    String title = rawTitle.trim();

    final target = link ?? _currentLink;
    final cat = target.category.trim();
    final isHp =
        cat.toLowerCase().contains('hotpic') ||
        target.id.toLowerCase().contains('hotpic') ||
        target.originalUrl.toLowerCase().contains('hotpic') ||
        target.originalUrl.toLowerCase().contains('kiwi');

    if (isHp) {
      final bool isGenericOrFilename =
          title.isEmpty ||
          title.toLowerCase().endsWith('.mp4') ||
          title.toLowerCase() == 'hotpic video' ||
          title.toLowerCase() == 'streaming video' ||
          RegExp(r'^\d+[-_]video[-_]', caseSensitive: false).hasMatch(title) ||
          RegExp(
            r'^Video\s+[a-zA-Z0-9_-]+$',
            caseSensitive: false,
          ).hasMatch(title);

      if (!isGenericOrFilename) {
        return StringUtils.cleanMediaTitle(title);
      }

      String albumName = '';
      if (cat.isNotEmpty && cat.toLowerCase().contains('hotpic')) {
        albumName = cat
            .replaceAll(RegExp(r'^HotPic\s*/\s*', caseSensitive: false), '')
            .trim();
      }
      if (albumName.isEmpty &&
          target.albumName != null &&
          target.albumName!.isNotEmpty) {
        albumName = target.albumName!.trim();
      }
      if (albumName.isEmpty &&
          _currentLink.category.isNotEmpty &&
          _currentLink.category.toLowerCase().contains('hotpic')) {
        albumName = _currentLink.category
            .replaceAll(RegExp(r'^HotPic\s*/\s*', caseSensitive: false), '')
            .trim();
      }

      int? partNum;
      final explicitMatch = RegExp(
        r'(?:part|video|episode|ep|photo)\s*[-_#]?\s*(\d+)',
        caseSensitive: false,
      ).firstMatch(title);
      if (explicitMatch != null) {
        partNum = int.tryParse(explicitMatch.group(1)!);
      } else {
        final zeroMatch = RegExp(
          r'(?:^|/)(\d+)[-_]video',
          caseSensitive: false,
        ).firstMatch(title);
        if (zeroMatch != null) {
          partNum = (int.tryParse(zeroMatch.group(1)!) ?? 0) + 1;
        } else if (target.originalUrl.isNotEmpty) {
          final urlZeroMatch = RegExp(
            r'/(\d+)[-_]video',
            caseSensitive: false,
          ).firstMatch(target.originalUrl);
          if (urlZeroMatch != null) {
            partNum = (int.tryParse(urlZeroMatch.group(1)!) ?? 0) + 1;
          }
        }
      }

      if (partNum == null && fallbackIndex != null) {
        partNum = fallbackIndex + 1;
      }
      if (partNum == null &&
          target.id == _currentLink.id &&
          _playlistIndex >= 0 &&
          _playlist.isNotEmpty) {
        partNum = _playlistIndex + 1;
      }

      if (albumName.isNotEmpty && albumName.toLowerCase() != 'hotpic') {
        if (partNum != null) {
          return "$albumName \u2022 Part $partNum";
        }
        return albumName;
      } else if (partNum != null) {
        return "Part $partNum";
      }
    }

    return StringUtils.cleanMediaTitle(title);
  }

  /// Sanitizes thumbnail URL and converts video mp4 covers to webp thumbnails
  String _sanitizeThumbnailUrl(String url) {
    String u = url.trim();
    if (u.isEmpty) return u;
    if (u.startsWith('//')) u = 'https:$u';
    if (u.startsWith('/videos/')) u = 'https://videos.kiwi99.space$u';
    if (u.startsWith('/uploads/')) u = 'https://cdn3.kiwi99.space$u';

    if (u.endsWith('.mp4') && u.contains('/videos/')) {
      final uploaderMatch = RegExp(r'/videos/([^/]+)/').firstMatch(u);
      final lastSlash = u.lastIndexOf('/');
      final fileName = lastSlash != -1 ? u.substring(lastSlash + 1) : u;
      final jid = fileName.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
      final uploader = uploaderMatch?.group(1) ?? '';
      if (uploader.isNotEmpty && jid.isNotEmpty) {
        return 'https://videos.kiwi99.space/videos/$uploader/thumb/$jid.webp';
      }
    }

    if (u.contains('pimpbunny') ||
        u.startsWith('/contents/') ||
        u.startsWith('/videos_screenshots/')) {
      return PimpbunnyService.sanitizePimpbunnyImageUrl(u);
    }
    return u;
  }

  /// ðŸŽ¬ Web Series Recommendation Widget:
  /// Displays Episode Playlist, "Up Next" Episode shortcut, and other recommended Web Series
  Future<void> _showHdEpisodeQualityPickerSheet(HdEpisodeItem episode) async {
    HdEpisodeItem resolvedEp = episode;
    if (resolvedEp.qualities.isEmpty) {
      _showInPlayerToast("Fetching qualities for ${episode.title}...");
      resolvedEp = await HdMoviesService.instance
          .fetchEpisodeQualitiesViaHubLinks(episode);
      if (!mounted) return;
      if (_currentHdMediaItem != null && resolvedEp.qualities.isNotEmpty) {
        final updatedEpisodes = _currentHdMediaItem!.episodes
            .map(
              (e) =>
                  e.episodeNumber == resolvedEp.episodeNumber ? resolvedEp : e,
            )
            .toList();
        setState(() {
          _currentHdMediaItem = _currentHdMediaItem!.copyWith(
            episodes: updatedEpisodes,
          );
        });
      }
    }

    if (!mounted) return;
    if (resolvedEp.qualities.isEmpty) {
      _showInPlayerToast("No qualities found for ${resolvedEp.title}");
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141824),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "EP ${resolvedEp.episodeNumber} • ${resolvedEp.title}",
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: resolvedEp.qualities.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final q = resolvedEp.qualities[idx];
                    return ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.1),
                        ),
                      ),
                      tileColor: const Color(0xFF1C2233),
                      leading: Icon(
                        Icons.hd_rounded,
                        color: AppColors.primaryLight,
                      ),
                      title: Text(
                        q.quality,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                        ),
                      ),
                      subtitle: Text(
                        "${q.size} • ${q.sourceName}",
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 11.5,
                        ),
                      ),
                      trailing: Icon(
                        Icons.play_arrow_rounded,
                        color: AppColors.primaryLight,
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        _playHdEpisode(resolvedEp, preferredQuality: q);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHdSeriesRecommendations(
    BuildContext context,
    HdMoviesProvider hdProvider,
  ) {
    final episodes = _currentHdMediaItem!.episodes;
    final currentEpNum = _currentHdEpisode?.episodeNumber ?? 1;

    // Find next episode
    final nextEpIndex = episodes.indexWhere(
      (e) => e.episodeNumber == currentEpNum,
    );
    final HdEpisodeItem? nextEp =
        (nextEpIndex != -1 && nextEpIndex + 1 < episodes.length)
        ? episodes[nextEpIndex + 1]
        : null;

    final otherSeries = hdProvider.catalog
        .where(
          (m) =>
              m.id != _currentHdMediaItem!.id &&
              (m.isSeries || m.category.toLowerCase().contains('series')),
        )
        .take(8)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 18),

        // 1. Header: Episodes Playlist
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.playlist_play_rounded,
                color: AppColors.primaryLight,
                size: 18,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              "Series Episodes",
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Spacer(),
            _buildAutoPlayNextCompactToggle(),
            const SizedBox(width: 8),
            if (_isLoadingHdDetails)
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.cyanAccent,
                ),
              )
            else if (episodes.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.surfaceLight,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.glassBorder),
                ),
                child: Text(
                  "${episodes.length} Episodes",
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),

        // 2. Up Next Banner (if next episode exists) — 1-tap in-place switch
        if (nextEp != null) ...[
          InkWell(
            onTap: () => _playHdEpisode(nextEp),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.primary.withValues(
                      alpha: ThemeProvider.isCurrentLight ? 0.12 : 0.25,
                    ),
                    ThemeProvider.isCurrentLight
                        ? AppColors.surfaceLight
                        : const Color(0xFF1E293B),
                  ],
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.primary.withValues(
                    alpha: ThemeProvider.isCurrentLight ? 0.35 : 0.4,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.skip_next_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              "UP NEXT",
                              style: TextStyle(
                                color: AppColors.primary,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              "\u2022 Episode ${nextEp.episodeNumber}",
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 10.5,
                              ),
                            ),
                            if (nextEp.qualities.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.greenAccent.withValues(
                                    alpha: 0.16,
                                  ),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  "READY ⚡",
                                  style: TextStyle(
                                    color: Colors.greenAccent,
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          nextEp.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(
                        alpha: ThemeProvider.isCurrentLight ? 0.12 : 0.20,
                      ),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      "Play Next",
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // 3. Episodes List
        if (episodes.isEmpty && _isLoadingHdDetails)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: CircularProgressIndicator(color: Colors.cyanAccent),
            ),
          )
        else if (episodes.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: Text(
              "No episodes found for this series.",
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
              textAlign: TextAlign.center,
            ),
          )
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const BouncingScrollPhysics(),
              itemCount: episodes.length,
              separatorBuilder: (ctx, ix) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final ep = episodes[index];
                final isCurrentPlaying = (ep.episodeNumber == currentEpNum);
                final isPrewarmed =
                    !isCurrentPlaying && ep.qualities.isNotEmpty;

                return RepaintBoundary(
                  child: InkWell(
                    onTap: () {
                      if (!isCurrentPlaying) {
                        _playHdEpisode(ep);
                      }
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: isCurrentPlaying
                            ? AppColors.primary.withValues(
                                alpha: ThemeProvider.isCurrentLight
                                    ? 0.12
                                    : 0.18,
                              )
                            : (ThemeProvider.isCurrentLight
                                  ? AppColors.surface
                                  : AppColors.cardBg),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isCurrentPlaying
                              ? AppColors.primary
                              : AppColors.glassBorder,
                          width: isCurrentPlaying ? 1.5 : 1.0,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.shadowColor,
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 38,
                            decoration: BoxDecoration(
                              color: isCurrentPlaying
                                  ? AppColors.primary
                                  : AppColors.surfaceLight,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isCurrentPlaying
                                    ? AppColors.primary
                                    : AppColors.glassBorder.withValues(
                                        alpha: 0.6,
                                      ),
                              ),
                            ),
                            child: Center(
                              child: Text(
                                "EP ${ep.episodeNumber}",
                                style: TextStyle(
                                  color: isCurrentPlaying
                                      ? Colors.white
                                      : AppColors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  ep.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: isCurrentPlaying
                                        ? AppColors.primary
                                        : AppColors.textPrimary,
                                    fontWeight: isCurrentPlaying
                                        ? FontWeight.bold
                                        : FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  isCurrentPlaying
                                      ? "Currently Playing • $_selectedQuality"
                                      : (isPrewarmed
                                            ? "${ep.qualities.map((q) => q.quality.split(' ').first).toSet().take(3).join(' • ')} • Instant Play"
                                            : "Tap to play instantly"),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: isCurrentPlaying
                                        ? AppColors.primary
                                        : (isPrewarmed
                                              ? Colors.greenAccent
                                              : AppColors.textMuted),
                                    fontSize: 11,
                                    fontWeight: isCurrentPlaying
                                        ? FontWeight.w600
                                        : FontWeight.normal,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (isCurrentPlaying)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(
                                  alpha: 0.16,
                                ),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: AppColors.primary.withValues(
                                    alpha: 0.4,
                                  ),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.equalizer_rounded,
                                    size: 14,
                                    color: AppColors.primary,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    "PLAYING",
                                    style: TextStyle(
                                      color: AppColors.primary,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else ...[
                            IconButton(
                              tooltip: "Choose quality",
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              icon: Icon(
                                Icons.tune_rounded,
                                size: 18,
                                color: AppColors.textMuted,
                              ),
                              onPressed: () =>
                                  _showHdEpisodeQualityPickerSheet(ep),
                            ),
                            Icon(
                              Icons.play_circle_filled_rounded,
                              size: 24,
                              color: AppColors.primaryLight,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

        const SizedBox(height: 24),

        // 4. More Web Series Section
        if (otherSeries.isNotEmpty) ...[
          Row(
            children: [
              const Icon(
                Icons.tv_rounded,
                color: Colors.purpleAccent,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(
                "More Web Series",
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: otherSeries.length,
            separatorBuilder: (ctx, ix) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final series = otherSeries[index];
              return _buildHdMediaCard(context, series);
            },
          ),
        ],
      ],
    );
  }

  /// ðŸ¿ Movie Recommendation Widget:
  /// Displays Related Movies & Category filter recommendations from HDHub
  Widget _buildHdMovieRecommendations(
    BuildContext context,
    HdMoviesProvider hdProvider,
  ) {
    final relatedMedia = hdProvider.getRelatedMedia(_currentHdMediaItem!);
    final category = _currentHdMediaItem!.category;

    List<HdMediaItem> filteredMedia = relatedMedia;
    if (_hdRelatedCategoryFilter != 'All') {
      if (_hdRelatedCategoryFilter == 'Same Category') {
        filteredMedia = relatedMedia
            .where(
              (m) =>
                  m.category.trim().toLowerCase() ==
                  category.trim().toLowerCase(),
            )
            .toList();
      } else if (_hdRelatedCategoryFilter == '4K UHD') {
        filteredMedia = relatedMedia
            .where(
              (m) =>
                  m.category.toLowerCase().contains('4k') ||
                  m.title.toLowerCase().contains('4k'),
            )
            .toList();
      }
      if (filteredMedia.isEmpty) filteredMedia = relatedMedia;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 18),

        // 1. Header Row
        Row(
          children: [
            const Icon(
              Icons.movie_filter_rounded,
              color: Colors.amberAccent,
              size: 18,
            ),
            const SizedBox(width: 8),
            Text(
              "Related Movies",
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Spacer(),
            _buildAutoPlayNextCompactToggle(),
          ],
        ),
        const SizedBox(height: 10),

        // 2. Filter chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(
            children: [
              _buildHdFilterChip("All", _hdRelatedCategoryFilter == 'All', () {
                setState(() => _hdRelatedCategoryFilter = 'All');
              }),
              const SizedBox(width: 8),
              if (category.isNotEmpty && category != 'General') ...[
                _buildHdFilterChip(
                  "Same Category",
                  _hdRelatedCategoryFilter == 'Same Category',
                  () {
                    setState(() => _hdRelatedCategoryFilter = 'Same Category');
                  },
                ),
                const SizedBox(width: 8),
              ],
              _buildHdFilterChip(
                "4K UHD",
                _hdRelatedCategoryFilter == '4K UHD',
                () {
                  setState(() => _hdRelatedCategoryFilter = '4K UHD');
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. Movies List
        if (filteredMedia.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: Text(
              "No related movies found.",
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
              textAlign: TextAlign.center,
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filteredMedia.length,
            separatorBuilder: (ctx, ix) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final movie = filteredMedia[index];
              return _buildHdMediaCard(context, movie);
            },
          ),
      ],
    );
  }

  Widget _buildHdFilterChip(String label, bool isSelected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : AppColors.cardBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.glassBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : AppColors.textSecondary,
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildHdMediaCard(BuildContext context, HdMediaItem item) {
    return InkWell(
      onTap: () {
        _pausePlayerImmediately();
        HdEpisodeQualitySheet.show(context, item);
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.glassBorder),
          boxShadow: [
            BoxShadow(
              color: AppColors.shadowColor,
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Poster thumbnail
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 80,
                height: 105,
                child: item.posterUrl.isNotEmpty
                    ? Image.network(
                        item.posterUrl,
                        fit: BoxFit.cover,
                        cacheWidth: 160,
                        cacheHeight: 210,
                        filterQuality: FilterQuality.low,
                        errorBuilder: (ctx, err, stack) => Container(
                          color: AppColors.surface,
                          child: Icon(
                            Icons.movie_creation_outlined,
                            color: AppColors.textMuted,
                            size: 28,
                          ),
                        ),
                      )
                    : Container(
                        color: AppColors.surface,
                        child: Icon(
                          Icons.movie_creation_outlined,
                          color: AppColors.textMuted,
                          size: 28,
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 12),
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
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      // Rating badge
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              color: Colors.amber,
                              size: 12,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              item.rating.isNotEmpty ? item.rating : "8.5",
                              style: const TextStyle(
                                color: Colors.amber,
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      // Year
                      Text(
                        item.year.isNotEmpty ? item.year : "2026",
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 6),
                      // Category tag
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceLight,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            item.category,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Audio / Watch button
                  Row(
                    children: [
                      if (item.audioLanguage.isNotEmpty)
                        Text(
                          item.audioLanguage,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.primaryLight,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: AppColors.primary.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.play_arrow_rounded,
                              size: 13,
                              color: AppColors.primaryLight,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              item.isSeries ? "Episodes" : "Watch",
                              style: TextStyle(
                                color: AppColors.primaryLight,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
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

  Future<void> _openWatchParty(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final partyProvider = context.read<WatchPartyProvider>();

    // Use original source link so party mode extracts a fresh, shareable universal stream URL
    String partySourceUrl = _currentLink.originalUrl.isNotEmpty
        ? _currentLink.originalUrl
        : (_activePlayingDirectUrl ?? _currentLink.extractedMp4Url ?? '');

    // Show lightweight party start toast
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF8B5CF6),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(milliseconds: 1500),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: const Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            ),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                "Creating Watch Party with Fresh Stream (0:00) 🎬...",
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );

    // 2. Automatically create room in background starting fresh from 0.0s with new extracted stream
    final success = await partyProvider.createRoom(
      hostUser: auth.userModel,
      rawUrl: partySourceUrl,
      customTitle: _currentLink.title,
      initialPositionSeconds: 0.0, // Starts from beginning (1st se)
      initialIsPlaying: true,
    );

    if (success && context.mounted) {
      // 3. Smoothly crossfade replace with WatchPartyRoomScreen
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) =>
              const WatchPartyRoomScreen(),
          transitionsBuilder: (context, animation, secondaryAnimation, child) =>
              FadeTransition(opacity: animation, child: child),
          transitionDuration: const Duration(milliseconds: 250),
        ),
      );
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Text(
            'Failed to start Watch Party room. Please check connection.',
          ),
        ),
      );
    }
  }
}

class HlsAudioTrack {
  final String rawName;
  final String displayName;
  final String language;
  final String uri;
  final bool isDefault;
  final int? trackIndex;
  final String? codec;

  HlsAudioTrack({
    required this.rawName,
    required this.displayName,
    required this.language,
    required this.uri,
    this.isDefault = false,
    this.trackIndex,
    this.codec,
  });
}

class _SubtitleCue {
  final Duration start;
  final Duration end;
  final String text;

  _SubtitleCue({required this.start, required this.end, required this.text});
}

/// ⚡ YouTube-style compact switch that dynamically slides "Autoplay on/off" out from the button on toggle and then collapses back into it
class _AnimatedAutoPlayToggle extends StatefulWidget {
  const _AnimatedAutoPlayToggle();

  @override
  State<_AnimatedAutoPlayToggle> createState() =>
      _AnimatedAutoPlayToggleState();
}

class _AnimatedAutoPlayToggleState extends State<_AnimatedAutoPlayToggle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;
  late final Animation<double> _expandAnimation;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
      reverseDuration: const Duration(milliseconds: 260),
    );
    _expandAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInOutCubic,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _animController,
      curve: const Interval(0.2, 1.0, curve: Curves.easeOut),
      reverseCurve: const Interval(0.0, 0.5, curve: Curves.easeIn),
    );
    // Slides out directly from inside the switch button to the left, and retreats back into it
    _slideAnimation =
        Tween<Offset>(begin: const Offset(0.7, 0.0), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _animController,
            curve: Curves.easeOutBack,
            reverseCurve: Curves.easeInCubic,
          ),
        );
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _animController.dispose();
    super.dispose();
  }

  void _triggerToggle(bool currentVal) {
    HapticFeedback.selectionClick();
    final newVal = !currentVal;
    PlaybackSettingsService.setAutoPlayNext(newVal);

    _hideTimer?.cancel();
    _animController.forward(from: _animController.value > 0 ? 0.5 : 0.0);

    _hideTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) {
        _animController.reverse();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: PlaybackSettingsService.autoPlayNextNotifier,
      builder: (context, isAutoPlay, _) {
        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _triggerToggle(isAutoPlay),
            borderRadius: BorderRadius.circular(16),
            splashColor: AppColors.primary.withValues(alpha: 0.15),
            highlightColor: Colors.transparent,
            child: AnimatedBuilder(
              animation: _animController,
              builder: (context, _) {
                final bool isExpanded = _animController.value > 0.01;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  padding: EdgeInsets.symmetric(
                    horizontal: isExpanded ? 5 : 0,
                    vertical: isExpanded ? 3 : 0,
                  ),
                  decoration: BoxDecoration(
                    color: isExpanded
                        ? (isAutoPlay
                              ? AppColors.primary.withValues(alpha: 0.14)
                              : AppColors.cardBg)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                    border: isExpanded
                        ? Border.all(
                            color: isAutoPlay
                                ? AppColors.primary.withValues(alpha: 0.55)
                                : AppColors.glassBorder,
                            width: 1,
                          )
                        : null,
                    boxShadow: isExpanded
                        ? [
                            BoxShadow(
                              color: isAutoPlay
                                  ? AppColors.primary.withValues(alpha: 0.22)
                                  : AppColors.shadowColor,
                              blurRadius: 6,
                              offset: const Offset(0, 1),
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Animated Text emerging from and returning to the switch button
                      ClipRect(
                        child: SizeTransition(
                          sizeFactor: _expandAnimation,
                          axis: Axis.horizontal,
                          alignment: Alignment.centerRight,
                          child: FadeTransition(
                            opacity: _fadeAnimation,
                            child: SlideTransition(
                              position: _slideAnimation,
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  left: 4,
                                  right: 6,
                                ),
                                child: Text(
                                  isAutoPlay ? 'Autoplay on' : 'Autoplay off',
                                  style: TextStyle(
                                    color: isAutoPlay
                                        ? AppColors.primary
                                        : AppColors.textSecondary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.2,
                                  ),
                                  maxLines: 1,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                      // The On/Off Switch Capsule (knob slides left/right with play/pause)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 240),
                        curve: Curves.easeOutCubic,
                        width: 34,
                        height: 20,
                        padding: const EdgeInsets.all(2.0),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: isAutoPlay
                              ? AppColors.primary
                              : AppColors.textMuted.withValues(alpha: 0.28),
                          border: Border.all(
                            color: isAutoPlay
                                ? AppColors.primary
                                : AppColors.glassBorder,
                            width: 0.5,
                          ),
                        ),
                        child: AnimatedAlign(
                          duration: const Duration(milliseconds: 240),
                          curve: Curves.easeOutCubic,
                          alignment: isAutoPlay
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            width: 15.2,
                            height: 15.2,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.35),
                                  blurRadius: 2.5,
                                  offset: const Offset(0, 0.8),
                                ),
                              ],
                            ),
                            child: Center(
                              child: Icon(
                                isAutoPlay
                                    ? Icons.play_arrow_rounded
                                    : Icons.pause_rounded,
                                size: 11,
                                color: isAutoPlay
                                    ? AppColors.primary
                                    : const Color(0xFF616161),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// YouTube-style custom Chewie controls with systematic spacing and Auto Next Play integration
class AppChewieControls extends StatefulWidget {
  final ChewieController? chewieController;
  final bool hasPrevious;
  final bool hasNext;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final bool isAutoPlayNext;
  final VoidCallback? onToggleAutoPlayNext;
  final VoidCallback? onOptionsPressed;
  final String? serverName;
  final ValueNotifier<String?>? serverNotifier;
  final VoidCallback? onServerPressed;
  final Duration? fallbackDuration;
  final String? currentQuality;
  final double? currentSpeed;
  final VoidCallback? onSpeedPressed;
  final VoidCallback? onQualityPressed;
  final VoidCallback? onPipPressed;
  final VoidCallback? onUserInteraction;
  final void Function(Duration target, Duration totalDuration)? onSeekRequested;

  const AppChewieControls({
    super.key,
    this.chewieController,
    this.hasPrevious = false,
    this.hasNext = false,
    this.onPrevious,
    this.onNext,
    this.isAutoPlayNext = true,
    this.onToggleAutoPlayNext,
    this.onOptionsPressed,
    this.serverName,
    this.serverNotifier,
    this.onServerPressed,
    this.fallbackDuration,
    this.currentQuality,
    this.currentSpeed,
    this.onSpeedPressed,
    this.onQualityPressed,
    this.onPipPressed,
    this.onUserInteraction,
    this.onSeekRequested,
  });

  @override
  State<AppChewieControls> createState() => _AppChewieControlsState();
}

class _AppChewieControlsState extends State<AppChewieControls>
    with SingleTickerProviderStateMixin {
  bool _hideControls = false;
  Timer? _hideTimer;
  bool _isDragging = false;
  double _dragPositionMs = 0.0;
  bool _showRemainingTime = false;
  VideoPlayerController? _lastController;
  bool _isLocked = false;
  Timer? _positionUpdateTimer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final chewie = (widget.chewieController ?? ChewieController.of(context));
    final controller = chewie.videoPlayerController;
    if (_lastController != controller) {
      _lastController?.removeListener(_onControllerUpdate);
      _lastController = controller;
      _lastController?.addListener(_onControllerUpdate);
    }
    _startPositionTimer();
    _startHideTimer();
  }

  @override
  void dispose() {
    _positionUpdateTimer?.cancel();
    _hideTimer?.cancel();
    _lastController?.removeListener(_onControllerUpdate);
    super.dispose();
  }

  void _startPositionTimer() {
    _positionUpdateTimer?.cancel();
    _positionUpdateTimer = Timer.periodic(const Duration(milliseconds: 300), (
      _,
    ) {
      if (mounted && !_hideControls && !_isDragging) {
        setState(() {});
      }
    });
  }

  void _stopPositionTimer() {
    _positionUpdateTimer?.cancel();
    _positionUpdateTimer = null;
  }

  void _onControllerUpdate() {
    if (mounted && !_isDragging) {
      if (_hideControls) return;
      setState(() {});
    }
  }

  void _startHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: 3500), () {
      if (mounted && !_isDragging) {
        final chewie =
            (widget.chewieController ?? ChewieController.of(context));
        if (chewie.videoPlayerController.value.isPlaying &&
            !chewie.videoPlayerController.value.isBuffering) {
          setState(() {
            _hideControls = true;
          });
          _stopPositionTimer();
        }
      }
    });
  }

  void _hideControlsNow() {
    widget.onUserInteraction?.call();
    _hideTimer?.cancel();
    _stopPositionTimer();
    if (!_hideControls) {
      setState(() {
        _hideControls = true;
      });
    }
  }

  void _showControlsNow() {
    widget.onUserInteraction?.call();
    _hideTimer?.cancel();
    if (_hideControls) {
      setState(() {
        _hideControls = false;
      });
    }
    _startPositionTimer();
    _startHideTimer();
  }

  void _safeSeekTo(
    VideoPlayerController controller,
    Duration target,
    Duration totalDur,
  ) {
    if (widget.onSeekRequested != null) {
      widget.onSeekRequested!(target, totalDur);
      return;
    }
    if (totalDur > Duration.zero &&
        controller.value.duration <= Duration.zero) {
      try {
        controller.value = controller.value.copyWith(duration: totalDur);
      } catch (_) {}
    }
    AppMediaKitVideoPlayer.seek(controller, target);
  }

  String _formatTime(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes % 60;
    final seconds = d.inSeconds % 60;
    if (hours > 0) {
      return "$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}";
    }
    return "${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}";
  }

  @override
  Widget build(BuildContext context) {
    final chewie = (widget.chewieController ?? ChewieController.of(context));
    final controller = chewie.videoPlayerController;
    final value = controller.value;
    final isInitialized = value.isInitialized;
    final isPlaying = value.isPlaying;
    final isBuffering = !isInitialized || (value.isBuffering && !isPlaying);

    // Systematic effective duration calculation
    final rawDuration = isInitialized ? value.duration : Duration.zero;
    final liveDuration = AppMediaKitVideoPlayer.getLiveDuration(controller);
    final effectiveDuration = rawDuration > Duration.zero
        ? rawDuration
        : ((liveDuration != null && liveDuration > Duration.zero)
              ? liveDuration
              : (widget.fallbackDuration ?? Duration.zero));
    final duration = effectiveDuration;

    final livePos = AppMediaKitVideoPlayer.getLivePosition(controller);
    final position = isInitialized
        ? (_isDragging
              ? Duration(milliseconds: _dragPositionMs.toInt())
              : ((livePos != null && livePos > Duration.zero)
                    ? livePos
                    : value.position))
        : Duration.zero;
    final isEnded =
        isInitialized && duration > Duration.zero && position >= duration;

    // ── Screen Lock View ──
    if (_isLocked) {
      return Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _startHideTimer();
              setState(() {
                _hideControls = !_hideControls;
              });
            },
            child: AnimatedOpacity(
              opacity: _hideControls ? 0.0 : 1.0,
              duration: const Duration(milliseconds: 200),
              child: Container(
                color: Colors.black26,
                child: Center(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.heavyImpact();
                        setState(() {
                          _isLocked = false;
                          _hideControls = false;
                        });
                        _startHideTimer();
                      },
                      borderRadius: BorderRadius.circular(28),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xE61E1E2C),
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(
                            color: AppColors.primaryLight,
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.35),
                              blurRadius: 16,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.lock_open_rounded,
                              color: AppColors.primaryLight,
                              size: 22,
                            ),
                            const SizedBox(width: 10),
                            const Text(
                              "Screen Locked • Tap to Unlock",
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        // 1. Tap gesture zone when controls are hidden to reveal them
        GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: _showControlsNow,
        ),

        // Persistent Buffering Indicator (Always visible in center when buffering, even when controls are hidden)
        if (isBuffering && _hideControls)
          Center(
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: const BoxDecoration(
                  color: Colors.black45,
                  shape: BoxShape.circle,
                ),
                child: SizedBox(
                  width: 38,
                  height: 38,
                  child: CircularProgressIndicator(
                    strokeWidth: 3.2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      AppColors.primaryLight,
                    ),
                  ),
                ),
              ),
            ),
          ),

        // 2. Main Controls Overlay (Single click dismiss anywhere on scrim, frosted glass controls)
        AnimatedOpacity(
          opacity: _hideControls ? 0.0 : 1.0,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeInOutCubic,
          child: IgnorePointer(
            ignoring: _hideControls,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap:
                  _hideControlsNow, // SINGLE CLICK ON OVERLAY HIDES IT IMMEDIATELY
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.72),
                      Colors.transparent,
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.90),
                    ],
                    stops: const [0.0, 0.22, 0.68, 1.0],
                  ),
                ),
                child: Column(
                  children: [
                    // --- TOP BAR: Server + Autoplay + Speed + Quality + PiP + Options ---
                    SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // 🟢 SERVER SELECTOR PILL (Beside Autoplay Toggle)
                                _buildServerPill(),

                                // DYNAMIC ISLAND AUTOPLAY PILL (See-through frosted glass)
                                _buildAutoPlayIslandPill(),

                                const SizedBox(width: 6),

                                // SPEED PILL
                                if (widget.onSpeedPressed != null) ...[
                                  _buildSpeedPill(),
                                  const SizedBox(width: 6),
                                ],

                                // QUALITY PILL
                                if (widget.onQualityPressed != null) ...[
                                  _buildQualityPill(),
                                  const SizedBox(width: 6),
                                ],

                                // PIP BUTTON
                                if (widget.onPipPressed != null) ...[
                                  _buildPipButton(),
                                  const SizedBox(width: 6),
                                ],

                                // OPTIONS / SETTINGS BUTTON (Frosted glass)
                                if (widget.onOptionsPressed != null)
                                  Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      onTap: () {
                                        _startHideTimer();
                                        widget.onOptionsPressed?.call();
                                      },
                                      borderRadius: BorderRadius.circular(20),
                                      child: Container(
                                        width: 32,
                                        height: 32,
                                        decoration: BoxDecoration(
                                          color: const Color(0xB31E1E28),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: Colors.white.withValues(
                                              alpha: 0.20,
                                            ),
                                            width: 0.8,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.more_vert_rounded,
                                          color: Colors.white,
                                          size: 18,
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

                    // --- CENTER CONTROLS: Previous, Replay -10s, Play/Pause, Forward +10s, Next ---
                    Expanded(
                      child: Center(
                        child: isBuffering
                            ? SizedBox(
                                width: 48,
                                height: 48,
                                child: CircularProgressIndicator(
                                  strokeWidth: 3.2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    AppColors.primaryLight,
                                  ),
                                ),
                              )
                            : Builder(
                                builder: (context) {
                                  final hasPrev =
                                      widget.hasPrevious &&
                                      widget.onPrevious != null;
                                  final hasNxt =
                                      widget.hasNext && widget.onNext != null;

                                  return Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      // PREVIOUS VIDEO BUTTON (Glassmorphic Circle)
                                      Material(
                                        color: Colors.transparent,
                                        child: InkWell(
                                          onTap: hasPrev
                                              ? () {
                                                  widget.onUserInteraction
                                                      ?.call();
                                                  _startHideTimer();
                                                  widget.onPrevious?.call();
                                                }
                                              : null,
                                          borderRadius: BorderRadius.circular(
                                            28,
                                          ),
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              28,
                                            ),
                                            child: BackdropFilter(
                                              filter: ImageFilter.blur(
                                                sigmaX: 8,
                                                sigmaY: 8,
                                              ),
                                              child: Container(
                                                width: 52,
                                                height: 52,
                                                decoration: BoxDecoration(
                                                  color: Colors.black
                                                      .withValues(
                                                        alpha: hasPrev
                                                            ? 0.45
                                                            : 0.20,
                                                      ),
                                                  shape: BoxShape.circle,
                                                  border: Border.all(
                                                    color: Colors.white
                                                        .withValues(
                                                          alpha: hasPrev
                                                              ? 0.25
                                                              : 0.10,
                                                        ),
                                                    width: 1.2,
                                                  ),
                                                  boxShadow: hasPrev
                                                      ? [
                                                          BoxShadow(
                                                            color: Colors.black
                                                                .withValues(
                                                                  alpha: 0.4,
                                                                ),
                                                            blurRadius: 10,
                                                          ),
                                                        ]
                                                      : null,
                                                ),
                                                child: Icon(
                                                  Icons.skip_previous_rounded,
                                                  color: hasPrev
                                                      ? Colors.white
                                                      : Colors.white.withValues(
                                                          alpha: 0.30,
                                                        ),
                                                  size: 32,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),

                                      const SizedBox(width: 36),

                                      // PLAY / PAUSE / REPLAY CENTER BUTTON (Radiant Neon Gradient)
                                      Material(
                                        color: Colors.transparent,
                                        child: InkWell(
                                          onTap: () {
                                            widget.onUserInteraction?.call();
                                            _startHideTimer();
                                            if (isEnded) {
                                              _safeSeekTo(
                                                controller,
                                                Duration.zero,
                                                duration,
                                              );
                                              controller.play();
                                            } else if (isPlaying) {
                                              controller.pause();
                                            } else {
                                              controller.play();
                                            }
                                          },
                                          borderRadius: BorderRadius.circular(
                                            36,
                                          ),
                                          child: Container(
                                            width: 66,
                                            height: 66,
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                begin: Alignment.topLeft,
                                                end: Alignment.bottomRight,
                                                colors: [
                                                  AppColors.primary,
                                                  AppColors.primaryLight,
                                                ],
                                              ),
                                              shape: BoxShape.circle,
                                              boxShadow: [
                                                BoxShadow(
                                                  color: AppColors.primary
                                                      .withValues(alpha: 0.50),
                                                  blurRadius: 20,
                                                  spreadRadius: 2,
                                                ),
                                                BoxShadow(
                                                  color: Colors.black
                                                      .withValues(alpha: 0.6),
                                                  blurRadius: 12,
                                                ),
                                              ],
                                            ),
                                            child: Icon(
                                              isEnded
                                                  ? Icons.replay_rounded
                                                  : (isPlaying
                                                        ? Icons.pause_rounded
                                                        : Icons
                                                              .play_arrow_rounded),
                                              color: Colors.white,
                                              size: 40,
                                            ),
                                          ),
                                        ),
                                      ),

                                      const SizedBox(width: 36),

                                      // NEXT VIDEO BUTTON (Glassmorphic Circle)
                                      Material(
                                        color: Colors.transparent,
                                        child: InkWell(
                                          onTap: hasNxt
                                              ? () {
                                                  widget.onUserInteraction
                                                      ?.call();
                                                  _startHideTimer();
                                                  widget.onNext?.call();
                                                }
                                              : null,
                                          borderRadius: BorderRadius.circular(
                                            28,
                                          ),
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              28,
                                            ),
                                            child: BackdropFilter(
                                              filter: ImageFilter.blur(
                                                sigmaX: 8,
                                                sigmaY: 8,
                                              ),
                                              child: Container(
                                                width: 52,
                                                height: 52,
                                                decoration: BoxDecoration(
                                                  color: Colors.black
                                                      .withValues(
                                                        alpha: hasNxt
                                                            ? 0.45
                                                            : 0.20,
                                                      ),
                                                  shape: BoxShape.circle,
                                                  border: Border.all(
                                                    color: Colors.white
                                                        .withValues(
                                                          alpha: hasNxt
                                                              ? 0.25
                                                              : 0.10,
                                                        ),
                                                    width: 1.2,
                                                  ),
                                                  boxShadow: hasNxt
                                                      ? [
                                                          BoxShadow(
                                                            color: Colors.black
                                                                .withValues(
                                                                  alpha: 0.4,
                                                                ),
                                                            blurRadius: 10,
                                                          ),
                                                        ]
                                                      : null,
                                                ),
                                                child: Icon(
                                                  Icons.skip_next_rounded,
                                                  color: hasNxt
                                                      ? Colors.white
                                                      : Colors.white.withValues(
                                                          alpha: 0.30,
                                                        ),
                                                  size: 32,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                      ),
                    ),

                    // --- BOTTOM BAR: Time Display, Volume, Lock, Fullscreen & Pink Scrubber Slider ---
                    Padding(
                      padding: const EdgeInsets.only(
                        left: 12,
                        right: 12,
                        bottom: 6,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Row: Timestamps + Speaker + Screen Lock + Fullscreen
                          Row(
                            children: [
                              // Current Position / Total Duration (Tap to toggle remaining time)
                              Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: () {
                                    _startHideTimer();
                                    setState(() {
                                      _showRemainingTime = !_showRemainingTime;
                                    });
                                  },
                                  borderRadius: BorderRadius.circular(8),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 2,
                                    ),
                                    child: Text(
                                      _showRemainingTime &&
                                              duration > Duration.zero
                                          ? "${_formatTime(position)} / -${_formatTime(duration - position > Duration.zero ? duration - position : Duration.zero)}"
                                          : "${_formatTime(position)} / ${_formatTime(duration)}",
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),

                              // Volume / Mute toggle
                              Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: () {
                                    _startHideTimer();
                                    if (value.volume > 0) {
                                      controller.setVolume(0.0);
                                    } else {
                                      controller.setVolume(1.0);
                                    }
                                  },
                                  borderRadius: BorderRadius.circular(16),
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: Icon(
                                      value.volume > 0
                                          ? Icons.volume_up_rounded
                                          : Icons.volume_off_rounded,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                                  ),
                                ),
                              ),

                              const Spacer(),

                              // Screen Lock Button
                              Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: () {
                                    HapticFeedback.mediumImpact();
                                    setState(() {
                                      _isLocked = true;
                                      _hideControls = false;
                                    });
                                    _startHideTimer();
                                  },
                                  borderRadius: BorderRadius.circular(16),
                                  child: const Padding(
                                    padding: EdgeInsets.all(4),
                                    child: Icon(
                                      Icons.lock_outline_rounded,
                                      color: Colors.white70,
                                      size: 20,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),

                              // Fullscreen Button
                              Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: () {
                                    _startHideTimer();
                                    if (chewie.isFullScreen) {
                                      if (!kIsWeb &&
                                          (Platform.isAndroid ||
                                              Platform.isIOS)) {
                                        FullscreenSystemUiHelper.exitFullscreen();
                                      }
                                      chewie.exitFullScreen();
                                      return;
                                    }
                                    final ctrl = chewie.videoPlayerController;
                                    final bool isPortrait =
                                        FullscreenSystemUiHelper.isPortraitVideo(
                                          ctrl,
                                        );
                                    if (!kIsWeb &&
                                        (Platform.isAndroid ||
                                            Platform.isIOS)) {
                                      FullscreenSystemUiHelper.enterFullscreen(
                                        isPortrait: isPortrait,
                                      );
                                    }
                                    chewie.enterFullScreen();
                                  },
                                  borderRadius: BorderRadius.circular(16),
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: Icon(
                                      chewie.isFullScreen
                                          ? Icons.fullscreen_exit_rounded
                                          : Icons.fullscreen_rounded,
                                      color: Colors.white,
                                      size: 22,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),

                          // YouTube Style Pink Scrubber Slider with Buffer Track Underlay
                          LayoutBuilder(
                            builder: (context, constraints) {
                              double bufferedFraction = 0.0;
                              if (duration > Duration.zero &&
                                  value.buffered.isNotEmpty) {
                                final lastBuffered = value.buffered.last.end;
                                bufferedFraction =
                                    (lastBuffered.inMilliseconds /
                                            duration.inMilliseconds)
                                        .clamp(0.0, 1.0);
                              }

                              return Stack(
                                alignment: Alignment.centerLeft,
                                children: [
                                  // Buffer track line underlay (visualizes downloaded / cached segments)
                                  if (bufferedFraction > 0.0)
                                    Positioned(
                                      left: 12,
                                      right: 12,
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: FractionallySizedBox(
                                          widthFactor: bufferedFraction,
                                          child: Container(
                                            height: 3.2,
                                            decoration: BoxDecoration(
                                              color: Colors.white.withValues(
                                                alpha: 0.35,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(2),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),

                                  SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      trackHeight: 3.2,
                                      activeTrackColor: AppColors.primary,
                                      inactiveTrackColor: Colors.white
                                          .withValues(alpha: 0.20),
                                      thumbColor: AppColors.primaryLight,
                                      thumbShape: const RoundSliderThumbShape(
                                        enabledThumbRadius: 6.0,
                                        pressedElevation: 4.0,
                                      ),
                                      overlayColor: AppColors.primary
                                          .withValues(alpha: 0.25),
                                      overlayShape:
                                          const RoundSliderOverlayShape(
                                            overlayRadius: 14.0,
                                          ),
                                    ),
                                    child: Slider(
                                      min: 0.0,
                                      max:
                                          duration.inMilliseconds.toDouble() > 0
                                          ? duration.inMilliseconds.toDouble()
                                          : 1.0,
                                      value: isInitialized
                                          ? position.inMilliseconds
                                                .toDouble()
                                                .clamp(
                                                  0.0,
                                                  duration.inMilliseconds
                                                              .toDouble() >
                                                          0
                                                      ? duration.inMilliseconds
                                                            .toDouble()
                                                      : 1.0,
                                                )
                                          : 0.0,
                                      onChangeStart: (val) {
                                        widget.onUserInteraction?.call();
                                        _hideTimer?.cancel();
                                        setState(() {
                                          _isDragging = true;
                                          _dragPositionMs = val;
                                        });
                                      },
                                      onChanged: (val) {
                                        setState(() {
                                          _dragPositionMs = val;
                                        });
                                      },
                                      onChangeEnd: (val) {
                                        setState(() {
                                          _isDragging = false;
                                        });
                                        _safeSeekTo(
                                          controller,
                                          Duration(milliseconds: val.toInt()),
                                          duration,
                                        );
                                        _startHideTimer();
                                      },
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// ⚡ Speed Selector Pill for Video Player Overlay Top Bar
  Widget _buildSpeedPill() {
    final speed = widget.currentSpeed ?? 1.0;
    final text = speed == 1.0 ? "1x" : "${speed}x";
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          _startHideTimer();
          HapticFeedback.selectionClick();
          widget.onSpeedPressed?.call();
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.25),
              width: 0.9,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.speed_rounded, color: Colors.white70, size: 13),
              const SizedBox(width: 4),
              Text(
                text,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// ⚡ Quality Selector Pill for Video Player Overlay Top Bar
  Widget _buildQualityPill() {
    final q = widget.currentQuality ?? "Auto";
    String displayQ = q;
    if (displayQ.toLowerCase().contains("auto")) {
      displayQ = "Auto";
    } else if (displayQ.contains("4K") || displayQ.contains("2160")) {
      displayQ = "4K";
    } else if (displayQ.contains("1080")) {
      displayQ = "1080p";
    } else if (displayQ.contains("720")) {
      displayQ = "720p";
    } else if (displayQ.contains("480")) {
      displayQ = "480p";
    } else if (displayQ.contains("360")) {
      displayQ = "360p";
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          _startHideTimer();
          HapticFeedback.selectionClick();
          widget.onQualityPressed?.call();
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.primaryLight.withValues(alpha: 0.50),
              width: 0.9,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.high_quality_rounded,
                color: AppColors.primaryLight,
                size: 13,
              ),
              const SizedBox(width: 4),
              Text(
                displayQ,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// ⚡ PiP Button for Video Player Overlay Top Bar
  Widget _buildPipButton() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          _startHideTimer();
          HapticFeedback.selectionClick();
          widget.onPipPressed?.call();
        },
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: const Color(0xB31E1E28),
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.20),
              width: 0.8,
            ),
          ),
          child: const Icon(
            Icons.picture_in_picture_alt_rounded,
            color: Colors.white,
            size: 16,
          ),
        ),
      ),
    );
  }

  /// 🟢 Server Selector Pill for Video Player Overlay (Shown beside Autoplay Toggle)
  Widget _buildServerPill() {
    Widget buildContent(String name) {
      return Padding(
        padding: const EdgeInsets.only(right: 8.0),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              _startHideTimer();
              HapticFeedback.selectionClick();
              widget.onServerPressed?.call();
            },
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFF10B981).withValues(alpha: 0.70),
                  width: 0.9,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF10B981).withValues(alpha: 0.22),
                    blurRadius: 6,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: Color(0xFF10B981),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 2),
                  const Icon(
                    Icons.arrow_drop_down_rounded,
                    color: Colors.white70,
                    size: 15,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (widget.serverNotifier != null) {
      return ValueListenableBuilder<String?>(
        valueListenable: widget.serverNotifier!,
        builder: (context, activeName, _) {
          final effective = activeName ?? widget.serverName;
          if (effective == null || effective.isEmpty)
            return const SizedBox.shrink();
          return buildContent(effective);
        },
      );
    }

    if (widget.serverName != null && widget.serverName!.isNotEmpty) {
      return buildContent(widget.serverName!);
    }

    return const SizedBox.shrink();
  }

  /// 🏝️ Dynamic Island Frosted Glass Autoplay Pill for Video Player Overlay
  Widget _buildAutoPlayIslandPill() {
    return ValueListenableBuilder<bool>(
      valueListenable: PlaybackSettingsService.autoPlayNextNotifier,
      builder: (context, isAutoPlay, _) {
        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              _startHideTimer();
              HapticFeedback.selectionClick();
              final newVal = !isAutoPlay;
              PlaybackSettingsService.setAutoPlayNext(newVal);
              widget.onToggleAutoPlayNext?.call();
            },
            borderRadius: BorderRadius.circular(20),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3.5),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.28),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isAutoPlay
                      ? AppColors.primary.withValues(alpha: 0.65)
                      : Colors.white.withValues(alpha: 0.20),
                  width: 0.8,
                ),
                boxShadow: [
                  BoxShadow(
                    color: isAutoPlay
                        ? AppColors.primary.withValues(alpha: 0.35)
                        : Colors.black.withValues(alpha: 0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 1.5),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Dynamic Island YouTube-style animated switch capsule
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    width: 36,
                    height: 20,
                    padding: const EdgeInsets.all(2.0),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: isAutoPlay
                          ? AppColors.primary.withValues(alpha: 0.88)
                          : Colors.white.withValues(alpha: 0.16),
                      border: Border.all(
                        color: isAutoPlay
                            ? AppColors.primaryLight.withValues(alpha: 0.5)
                            : Colors.white.withValues(alpha: 0.14),
                        width: 0.5,
                      ),
                    ),
                    child: AnimatedAlign(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      alignment: isAutoPlay
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.45),
                              blurRadius: 3,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Center(
                          child: Icon(
                            isAutoPlay
                                ? Icons.play_arrow_rounded
                                : Icons.pause_rounded,
                            size: 11.5,
                            color: isAutoPlay
                                ? AppColors.primary
                                : const Color(0xFF424242),
                          ),
                        ),
                      ),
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
