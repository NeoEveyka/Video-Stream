import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:chewie/chewie.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../../models/channel_model.dart';
import '../../services/iptv_service.dart';
import '../../services/url_extractor_service.dart';
import '../../services/playback_settings_service.dart';
import '../../services/media_notification_service.dart';
import '../../services/pip_service.dart';
import '../../utils/constants.dart';
import '../../widgets/epg_schedule_sheet.dart';
import '../../services/youtube_downloader_service.dart';
import '../player/fullscreen_video_player.dart';
import '../chat/widgets/direct_media_share_sheet.dart';
import '../../services/global_playback_manager.dart';
import '../../utils/back_to_top_helper.dart';
import '../../main.dart';

class LiveTvPlayerScreen extends StatefulWidget {
  final ChannelModel channel;
  final List<ChannelModel> channelList;

  const LiveTvPlayerScreen({
    super.key,
    required this.channel,
    this.channelList = const [],
  });

  @override
  State<LiveTvPlayerScreen> createState() => _LiveTvPlayerScreenState();
}

class _LiveTvPlayerScreenState extends State<LiveTvPlayerScreen>
    with WidgetsBindingObserver, RouteAware {
  late ChannelModel _currentChannel;
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  YoutubePlayerController? _youtubeController;
  String? _playbackSessionId;

  void _pausePlayerImmediately() {
    try {
      _videoController?.pause();
      _chewieController?.pause();
      _youtubeController?.pause();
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
    // When another route/player is pushed on top, pause live TV playback immediately!
    _pausePlayerImmediately();
    super.didPushNext();
  }

  @override
  void didPopNext() {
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

  bool _isInitializing = true;
  bool _isYouTube = false;
  bool _isVpnActive = false;
  String? _errorMessage;
  String _statusMessage = "Connecting to live stream...";
  int _retryAttempts = 0;
  bool _hasReExtracted = false;
  bool _isReExtractingOnRuntimeError = false;

  bool _isInPip = false;
  void Function()? _pipModeUnsubscribe;
  void Function()? _pipActionUnsubscribe;

  // Sidebar search & category filter on PC/Desktop
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedCategory = 'All';

  final List<String> _categories = [
    'All',
    'India 🇮🇳',
    'News',
    'Entertainment',
    'Movies',
    'Music',
    'Sports',
    'Religious',
    'Kids',
  ];

  void _updatePipEnabledState() {
    final isPlaying = (_videoController?.value.isPlaying ?? false) ||
        (_youtubeController?.value.isPlaying ?? false);

    final enableSystemPipOnMinimize = PlaybackSettingsService.showMiniPlayer;

    PipService.setPipEnabled(
      enabled: enableSystemPipOnMinimize,
      isPlaying: isPlaying,
      aspectRatio: 16.0 / 9.0,
    );
  }

  @override
  void initState() {
    super.initState();
    try {
      WakelockPlus.enable();
    } catch (_) {}
    WidgetsBinding.instance.addObserver(this);
    PlaybackSettingsService.loadSettings();
    _currentChannel = widget.channel;
    _playbackSessionId = 'live_tv_${widget.channel.name}_${identityHashCode(this)}';
    GlobalPlaybackManager.instance.requestPlaybackAuthority(
      sessionId: _playbackSessionId!,
      onStopRequested: () {
        if (mounted) _pausePlayerImmediately();
      },
    );

    _pipModeUnsubscribe = PipService.listenPipMode((isInPip) {
      if (mounted) {
        setState(() {
          _isInPip = isInPip;
        });
      }
    });

    _pipActionUnsubscribe = PipService.listenPipAction((action) {
      if (action == 'play_pause' && mounted) {
        final currentlyPlaying = (_videoController?.value.isPlaying ?? false) ||
            (_youtubeController?.value.isPlaying ?? false);
        if (currentlyPlaying) {
          _videoController?.pause();
          _youtubeController?.pause();
        } else {
          _videoController?.play();
          _youtubeController?.play();
        }
        setState(() {});
        _updatePipEnabledState();
      }
    });

    _initPlayer();
  }

  @override
  void dispose() {
    try {
      WakelockPlus.disable();
    } catch (_) {}
    appRouteObserver.unsubscribe(this);
    if (_playbackSessionId != null) {
      GlobalPlaybackManager.instance.releasePlaybackAuthority(_playbackSessionId!);
    }
    _pausePlayerImmediately();
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    _pipModeUnsubscribe?.call();
    _pipActionUnsubscribe?.call();
    PipService.setPipEnabled(enabled: false, isPlaying: false);
    if (!PlaybackSettingsService.backgroundPlay) {
      MediaNotificationService.dismissMediaNotification();
    }
    _disposeControllers();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      if (!PlaybackSettingsService.backgroundPlay) {
        _videoController?.pause();
        _youtubeController?.pause();
        MediaNotificationService.dismissMediaNotification();
      } else {
        if (!PlaybackSettingsService.showMiniPlayer) {
          _updateMediaNotification();
        }
      }
    } else if (state == AppLifecycleState.resumed) {
      MediaNotificationService.dismissMediaNotification();
    }
    _updatePipEnabledState();
  }

  void _updateMediaNotification() {
    if (!PlaybackSettingsService.backgroundPlay || PlaybackSettingsService.showMiniPlayer) return;

    final isPlaying = (_videoController?.value.isPlaying ?? false) ||
        (_youtubeController?.value.isPlaying ?? false);

    MediaNotificationService.showMediaNotification(
      title: _currentChannel.name.isNotEmpty ? _currentChannel.name : "Live TV Stream",
      subtitle: isPlaying ? "Live Channel Streaming" : "Paused",
      isPlaying: isPlaying,
      onPlayPause: () {
        if (mounted) {
          final currentlyPlaying = (_videoController?.value.isPlaying ?? false) ||
              (_youtubeController?.value.isPlaying ?? false);
          if (currentlyPlaying) {
            _videoController?.pause();
            _youtubeController?.pause();
          } else {
            _videoController?.play();
            _youtubeController?.play();
          }
          setState(() {});
          _updateMediaNotification();
        }
      },
      onStop: () {
        if (mounted) {
          _videoController?.pause();
          _youtubeController?.pause();
          setState(() {});
          MediaNotificationService.dismissMediaNotification();
        }
      },
    );
  }

  void _disposeControllers() {
    _pausePlayerImmediately();
    if (_chewieController != null && _chewieController!.isFullScreen) {
      try {
        _chewieController!.exitFullScreen();
      } catch (_) {}
    }
    _videoController?.removeListener(_onVideoControllerUpdate);
    _videoController?.dispose();
    _videoController = null;
    _chewieController?.dispose();
    _chewieController = null;
    _youtubeController?.dispose();
    _youtubeController = null;
  }

  Future<void> _initPlayer({bool forceVpn = false}) async {
    _disposeControllers();
    setState(() {
      _isInitializing = true;
      _errorMessage = null;
      _isVpnActive = forceVpn || (_currentChannel.country.isNotEmpty && _currentChannel.country != 'IN');
      _statusMessage = _isVpnActive
          ? "Routing through Fast Smart VPN Tunnel..."
          : "Establishing direct high-speed live stream connection...";
    });

    final channel = _currentChannel;
    String cleanUrl = channel.streamUrl.trim();

    // YouTube channel playback
    if (channel.isYouTube) {
      if (!kIsWeb && Platform.isWindows) {
        if (mounted) {
          setState(() => _statusMessage = "Resolving YouTube live stream on Windows...");
        }
        final streamUrl = await YoutubeDownloaderService.getDirectPlayableStream(channel.streamUrl);
        if (streamUrl != null && streamUrl.isNotEmpty) {
          cleanUrl = streamUrl;
        }
      } else {
        final videoId = YoutubePlayer.convertUrlToId(channel.streamUrl);
        if (videoId != null) {
          _youtubeController = YoutubePlayerController(
            initialVideoId: videoId,
            flags: YoutubePlayerFlags(
              autoPlay: PlaybackSettingsService.autoPlayNext,
              mute: PlaybackSettingsService.muteOnStart,
              forceHD: true,
              enableCaption: false,
            ),
          );
          if (mounted) {
            setState(() {
              _isYouTube = true;
              _isInitializing = false;
            });
          }
          return;
        }
      }
    }

    // Determine Stream URL (Direct vs Smart VPN Proxy)
    if (forceVpn) {
      cleanUrl = IptvService.getProxiedStreamUrl(channel).trim();
    }

    // Web stream URL re-extraction
    if (!cleanUrl.contains('.m3u8') && !cleanUrl.contains('.mp4') && cleanUrl.startsWith('http')) {
      try {
        final extResult = await UrlExtractorService.extractMediaUrl(cleanUrl);
        if (extResult.extractedMp4Url != null && extResult.extractedMp4Url!.isNotEmpty) {
          cleanUrl = extResult.extractedMp4Url!;
          _currentChannel = _currentChannel.copyWith(
            streamUrl: cleanUrl,
            originalUrl: channel.streamUrl,
          );
        }
      } catch (_) {}
    }

    final lowerUrl = cleanUrl.toLowerCase();
    final isHlsStream = lowerUrl.contains('.m3u8') ||
        lowerUrl.contains('manifest') ||
        lowerUrl.contains('hls') ||
        lowerUrl.contains('mpegurl') ||
        lowerUrl.contains('yuppcdn') ||
        lowerUrl.contains('yupptv');

    VideoFormat? formatHint;
    if (isHlsStream) {
      formatHint = VideoFormat.hls;
    }

    String referer = '';
    String origin = '';
    try {
      final uri = Uri.parse(cleanUrl);
      origin = '${uri.scheme}://${uri.host}';
      if (cleanUrl.contains('yuppcdn') || cleanUrl.contains('yupptv')) {
        referer = 'https://www.yupptv.com/';
        origin = 'https://www.yupptv.com';
      } else {
        referer = '$origin/';
      }
    } catch (_) {}

    final Map<String, String> finalHeaders = {
      'User-Agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
      'Accept': '*/*',
      if (referer.isNotEmpty) 'Referer': referer,
      if (origin.isNotEmpty) 'Origin': origin,
    };

    try {
      if (mounted) {
        setState(() => _statusMessage = "Pre-buffering live stream...");
      }

      final controller = VideoPlayerController.networkUrl(
        Uri.parse(cleanUrl),
        formatHint: formatHint,
        httpHeaders: finalHeaders,
        videoPlayerOptions: VideoPlayerOptions(
          allowBackgroundPlayback: PlaybackSettingsService.backgroundPlay,
          mixWithOthers: true,
        ),
      );

      _videoController = controller;
      controller.addListener(_onVideoControllerUpdate);

      // Fast 6-second timeout race to prevent infinite buffering hang on dead/CORS streams
      await controller.initialize().timeout(
        const Duration(seconds: 6),
        onTimeout: () {
          throw TimeoutException("Stream pre-buffering timed out.");
        },
      );

      if (PlaybackSettingsService.muteOnStart) {
        await controller.setVolume(0.0);
      }

      if (!mounted) return;

      _chewieController = ChewieController(
        videoPlayerController: controller,
        aspectRatio: controller.value.aspectRatio > 0
            ? controller.value.aspectRatio
            : 16 / 9,
        autoPlay: PlaybackSettingsService.autoPlayNext,
        looping: true,
        isLive: true,
        allowedScreenSleep: false,
        deviceOrientationsOnEnterFullScreen: null,
        deviceOrientationsAfterFullScreen: const [
          DeviceOrientation.portraitUp,
        ],
        routePageBuilder: (context, animation, secondaryAnimation, controllerProvider) {
          final double ratio = (controller.value.isInitialized && controller.value.aspectRatio > 0)
              ? controller.value.aspectRatio
              : 16 / 9;
          final isPortrait = ratio <= 1.01;
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            ),
            child: FullScreenVideoPlayer(
              controller: controller,
              aspectRatio: ratio,
              isPortrait: isPortrait,
            ),
          );
        },
        bufferingBuilder: (context) => const Center(
          child: CircularProgressIndicator(color: Colors.redAccent, strokeWidth: 3),
        ),
        materialProgressColors: ChewieProgressColors(
          playedColor: Colors.red,
          handleColor: Colors.redAccent,
          backgroundColor: Colors.white24,
          bufferedColor: Colors.red.withValues(alpha: 0.4),
        ),
      );

      if (mounted) {
        setState(() => _isInitializing = false);
      }
    } catch (e) {
      debugPrint("Live TV init error: $e");

      // 1. Automatic Smart Proxy VPN Fallback if direct connection failed / timed out
      if (!forceVpn && !channel.isYouTube) {
        if (mounted) {
          setState(() {
            _statusMessage = "Direct stream slow. Activating Smart VPN Tunnel...";
          });
        }
        await Future.delayed(const Duration(milliseconds: 300));
        await _initPlayer(forceVpn: true);
        return;
      }

      // 2. Web Stream Re-Extraction Fallback if original URL exists
      final targetWebUrl = (_currentChannel.originalUrl != null && _currentChannel.originalUrl!.isNotEmpty)
          ? _currentChannel.originalUrl
          : (!_currentChannel.streamUrl.contains('.m3u8') && _currentChannel.streamUrl.startsWith('http')
              ? _currentChannel.streamUrl
              : null);

      if (targetWebUrl != null && targetWebUrl.isNotEmpty && !_hasReExtracted) {
        _hasReExtracted = true;
        if (mounted) {
          setState(() {
            _statusMessage = "Re-resolving high-speed stream URL...";
          });
        }
        try {
          final result = await UrlExtractorService.extractMediaUrl(targetWebUrl);
          final newStream = result.extractedMp4Url;
          if (newStream != null && newStream.isNotEmpty && newStream != channel.streamUrl) {
            _currentChannel = _currentChannel.copyWith(
              streamUrl: newStream,
              originalUrl: targetWebUrl,
              name: (result.title != null && result.title!.isNotEmpty) ? result.title : channel.name,
              logoUrl: (result.thumbnailUrl != null && result.thumbnailUrl!.isNotEmpty) ? result.thumbnailUrl : channel.logoUrl,
            );
            await _initPlayer(forceVpn: false);
            return;
          }
        } catch (_) {}
      }

      if (_retryAttempts < 2) {
        _retryAttempts++;
        await Future.delayed(const Duration(milliseconds: 600));
        await _initPlayer(forceVpn: true);
        return;
      }

      if (mounted) {
        setState(() {
          _isInitializing = false;
          _errorMessage =
              "Could not connect to this live channel stream.\n\nThe broadcast feed may be temporarily offline or restricted by provider.";
        });
      }
    }
  }

  void _onVideoControllerUpdate() {
    if (_videoController == null || !mounted) return;
    _updatePipEnabledState();
    final value = _videoController!.value;

    if (value.hasError && !_isReExtractingOnRuntimeError) {
      _handlePlaybackRuntimeError();
    }
  }

  Future<void> _handlePlaybackRuntimeError() async {
    _isReExtractingOnRuntimeError = true;
    final targetWebUrl = (_currentChannel.originalUrl != null && _currentChannel.originalUrl!.isNotEmpty)
        ? _currentChannel.originalUrl
        : (!_currentChannel.streamUrl.contains('.m3u8') && _currentChannel.streamUrl.startsWith('http')
            ? _currentChannel.streamUrl
            : null);

    if (targetWebUrl != null && targetWebUrl.isNotEmpty) {
      if (mounted) {
        setState(() {
          _isInitializing = true;
          _statusMessage = "Stream lost. Re-establishing connection...";
        });
      }
      try {
        final result = await UrlExtractorService.extractMediaUrl(targetWebUrl);
        final newStream = result.extractedMp4Url;
        if (newStream != null && newStream.isNotEmpty) {
          _currentChannel = _currentChannel.copyWith(
            streamUrl: newStream,
            originalUrl: targetWebUrl,
          );
          _isReExtractingOnRuntimeError = false;
          await _initPlayer(forceVpn: false);
          return;
        }
      } catch (_) {}
    }
    _isReExtractingOnRuntimeError = false;
  }

  void _handleBackPress() {
    if (BackToTopHelper.maybeScrollToTop(context)) {
      return;
    }
    _disposeControllers();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  void _switchChannel(ChannelModel newChannel) {
    if (_currentChannel.streamUrl == newChannel.streamUrl) return;
    _pausePlayerImmediately();
    HapticFeedback.lightImpact();
    setState(() {
      _currentChannel = newChannel;
      _retryAttempts = 0;
      _hasReExtracted = false;
      _isReExtractingOnRuntimeError = false;
    });
    _playbackSessionId = 'live_tv_${newChannel.name}_${identityHashCode(this)}';
    GlobalPlaybackManager.instance.requestPlaybackAuthority(
      sessionId: _playbackSessionId!,
      onStopRequested: () {
        if (mounted) _pausePlayerImmediately();
      },
    );
    _initPlayer();
  }

  Widget _buildChannelIconWidget(String logoUrl, String name, double size) {
    final initials = name.trim().split(' ').map((e) => e.isNotEmpty ? e[0] : '').take(2).join('').toUpperCase();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF161922),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: logoUrl.isNotEmpty
            ? Image.network(
                logoUrl,
                width: size,
                height: size,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stack) => Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(gradient: AppColors.primaryGradient),
                  child: Text(
                    initials.isNotEmpty ? initials : "TV",
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: size * 0.38),
                  ),
                ),
              )
            : Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(gradient: AppColors.primaryGradient),
                child: Text(
                  initials.isNotEmpty ? initials : "TV",
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: size * 0.38),
                ),
              ),
      ),
    );
  }

  List<ChannelModel> _getFilteredChannels() {
    if (widget.channelList.isEmpty) return [];

    return widget.channelList.where((ch) {
      final matchesSearch = _searchQuery.isEmpty ||
          ch.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          ch.groupTitle.toLowerCase().contains(_searchQuery.toLowerCase());

      if (!matchesSearch) return false;

      if (_selectedCategory == 'All') return true;
      if (_selectedCategory == 'India 🇮🇳') return IptvService.isIndianChannel(ch);

      return ch.groupTitle.toLowerCase().contains(_selectedCategory.toLowerCase()) ||
          ch.name.toLowerCase().contains(_selectedCategory.toLowerCase());
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final channel = _currentChannel;
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 920;

    Widget playerWidget;

    if (_isInitializing) {
      playerWidget = Container(
        color: const Color(0xFF0C0E14),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(
                width: 44,
                height: 44,
                child: CircularProgressIndicator(
                  color: Colors.redAccent,
                  strokeWidth: 3,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _statusMessage,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                "Connecting live video pipeline...",
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.5),
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
      );
    } else if (_errorMessage != null) {
      playerWidget = Container(
        color: const Color(0xFF0C0E14),
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.cloud_off_rounded, color: Colors.redAccent, size: 36),
              ),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 12.5),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ElevatedButton.icon(
                    onPressed: () {
                      _retryAttempts = 0;
                      _initPlayer(forceVpn: false);
                    },
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text("Retry Direct"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF262A36),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: () {
                      _retryAttempts = 0;
                      _initPlayer(forceVpn: true);
                    },
                    icon: const Icon(Icons.shield_rounded, size: 16),
                    label: const Text("Smart VPN Proxy"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.indigoAccent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    } else if (_isYouTube && _youtubeController != null) {
      if (!kIsWeb && Platform.isWindows) {
        playerWidget = const Center(
          child: CircularProgressIndicator(color: Colors.redAccent),
        );
      } else {
        playerWidget = YoutubePlayerBuilder(
          player: YoutubePlayer(
            controller: _youtubeController!,
            showVideoProgressIndicator: true,
            progressIndicatorColor: Colors.red,
            progressColors: const ProgressBarColors(
              playedColor: Colors.red,
              handleColor: Colors.redAccent,
              bufferedColor: Colors.white38,
              backgroundColor: Colors.white12,
            ),
          ),
          builder: (context, player) => player,
        );
      }
    } else {
      playerWidget = ClipRect(
        child: InteractiveViewer(
          clipBehavior: Clip.hardEdge,
          minScale: 1.0,
          maxScale: 4.0,
          child: Container(
            color: Colors.black,
            child: Chewie(controller: _chewieController!),
          ),
        ),
      );
    }

    if (_isInPip) {
      Widget pipWidget;
      if (_isYouTube && _youtubeController != null) {
        pipWidget = YoutubePlayer(controller: _youtubeController!);
      } else if (_videoController != null && _videoController!.value.isInitialized) {
        pipWidget = Center(
          child: AspectRatio(
            aspectRatio: _videoController!.value.aspectRatio > 0
                ? _videoController!.value.aspectRatio
                : 16 / 9,
            child: VideoPlayer(_videoController!),
          ),
        );
      } else {
        pipWidget = Container(color: Colors.black);
      }
      return Scaffold(
        backgroundColor: Colors.black,
        body: pipWidget,
      );
    }

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          _disposeControllers();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF080A0F),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0F1118),
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 19),
            onPressed: _handleBackPress,
          ),
          title: Row(
            children: [
              _buildChannelIconWidget(channel.logoUrl, channel.name, 32),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  channel.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, color: Colors.white, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          actions: [
            // Live Red Badge
            Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.red,
                borderRadius: BorderRadius.circular(6),
                boxShadow: [
                  BoxShadow(
                    color: Colors.red.withValues(alpha: 0.4),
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
                      fontWeight: FontWeight.bold,
                      fontSize: 10.5,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: isDesktop
              ? _buildDesktopCinemaLayout(playerWidget, channel)
              : _buildMobileLayout(playerWidget, channel),
        ),
      ),
    );
  }

  /// 🖥️ Modern Desktop PC / Cinema Split Layout
  Widget _buildDesktopCinemaLayout(Widget playerWidget, ChannelModel channel) {
    final filteredChannels = _getFilteredChannels();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── LEFT PANE: Video Cinema Stage & Channel Info (70%) ──
        Expanded(
          flex: 7,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 16:9 Cinema Player Screen
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.8),
                          blurRadius: 24,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: playerWidget,
                  ),
                ),
                const SizedBox(height: 18),

                // Channel Info Card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF12151E),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                  ),
                  child: Row(
                    children: [
                      _buildChannelIconWidget(channel.logoUrl, channel.name, 56),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              channel.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 19,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.red.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: Colors.red.withValues(alpha: 0.4)),
                                  ),
                                  child: Text(
                                    channel.groupTitle.isNotEmpty ? channel.groupTitle.toUpperCase() : "LIVE TV",
                                    style: const TextStyle(
                                      color: Colors.redAccent,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    channel.country.isNotEmpty ? "[${channel.country}]" : "[IN]",
                                    style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _isVpnActive
                                    ? Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: Colors.indigo.withValues(alpha: 0.25),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: Colors.indigoAccent.withValues(alpha: 0.5)),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.shield_rounded, color: Colors.indigoAccent, size: 12),
                                            SizedBox(width: 4),
                                            Text(
                                              "SMART VPN ACTIVE",
                                              style: TextStyle(color: Colors.indigoAccent, fontSize: 10, fontWeight: FontWeight.bold),
                                            ),
                                          ],
                                        ),
                                      )
                                    : Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: Colors.green.withValues(alpha: 0.15),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: Colors.green.withValues(alpha: 0.4)),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.bolt_rounded, color: Colors.greenAccent, size: 12),
                                            SizedBox(width: 4),
                                            Text(
                                              "DIRECT FAST PLAY",
                                              style: TextStyle(color: Colors.greenAccent, fontSize: 10, fontWeight: FontWeight.bold),
                                            ),
                                          ],
                                        ),
                                      ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2AABEE).withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.send_rounded, color: Color(0xFF2AABEE), size: 18),
                        ),
                        tooltip: "Share Channel to Direct Chat",
                        onPressed: () {
                          DirectMediaShareSheet.showForChannel(context, channel);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // EPG Live Program Guide Widget
                EpgGuideCard(
                  channel: _currentChannel,
                  onViewFullSchedule: () => EpgScheduleSheet.show(context, _currentChannel),
                ),
              ],
            ),
          ),
        ),

        // ── RIGHT PANE: Channel Guide & Quick Zapper (30%) ──
        Container(
          width: 360,
          decoration: BoxDecoration(
            color: const Color(0xFF0E1118),
            border: Border(left: BorderSide(color: Colors.white.withValues(alpha: 0.08))),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Sidebar Header
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Colors.redAccent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          "LIVE CHANNELS",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      "${filteredChannels.length} Available",
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),

              // Search Box
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: TextField(
                  controller: _searchController,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: "Search channels or genres...",
                    hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.4), fontSize: 12.5),
                    prefixIcon: const Icon(Icons.search_rounded, color: Colors.white54, size: 18),
                    filled: true,
                    fillColor: const Color(0xFF161A24),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onChanged: (val) {
                    setState(() {
                      _searchQuery = val.trim();
                    });
                  },
                ),
              ),
              const SizedBox(height: 10),

              // Category Filter Pills (Horizontal Scroll)
              SizedBox(
                height: 32,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  itemCount: _categories.length,
                  separatorBuilder: (context, index) => const SizedBox(width: 6),
                  itemBuilder: (context, index) {
                    final cat = _categories[index];
                    final isSelected = _selectedCategory == cat;
                    return GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() {
                          _selectedCategory = cat;
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: isSelected ? Colors.redAccent : const Color(0xFF181C26),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isSelected ? Colors.transparent : Colors.white.withValues(alpha: 0.08),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          cat,
                          style: TextStyle(
                            color: isSelected ? Colors.white : Colors.white70,
                            fontSize: 11,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              Divider(color: Colors.white.withValues(alpha: 0.08), height: 1),

              // Channel List
              Expanded(
                child: filteredChannels.isEmpty
                    ? Center(
                        child: Text(
                          "No channels found",
                          style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                        ),
                      )
                    : ListView.builder(
                        itemCount: filteredChannels.length,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemBuilder: (context, idx) {
                          final item = filteredChannels[idx];
                          final isCurrent = item.streamUrl == _currentChannel.streamUrl;
                          return Container(
                            margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: isCurrent
                                  ? Colors.redAccent.withValues(alpha: 0.15)
                                  : const Color(0xFF131620),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isCurrent
                                    ? Colors.redAccent
                                    : Colors.white.withValues(alpha: 0.05),
                                width: isCurrent ? 1.5 : 1.0,
                              ),
                            ),
                            child: ListTile(
                              dense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                              leading: _buildChannelIconWidget(item.logoUrl, item.name, 36),
                              title: Text(
                                item.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isCurrent ? Colors.redAccent : Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: isCurrent ? FontWeight.bold : FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                item.groupTitle.isNotEmpty ? item.groupTitle : "General",
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 10.5,
                                ),
                              ),
                              trailing: isCurrent
                                  ? const Icon(Icons.graphic_eq_rounded, color: Colors.redAccent, size: 16)
                                  : Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.06),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        item.quality,
                                        style: const TextStyle(color: Colors.white70, fontSize: 9),
                                      ),
                                    ),
                              onTap: () => _switchChannel(item),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 📱 Mobile Stacked Layout
  Widget _buildMobileLayout(Widget playerWidget, ChannelModel channel) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 16:9 Aspect Ratio Player
          AspectRatio(
            aspectRatio: 16 / 9,
            child: playerWidget,
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Channel Header Row
                Row(
                  children: [
                    _buildChannelIconWidget(channel.logoUrl, channel.name, 52),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            channel.name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.red.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  channel.groupTitle.isNotEmpty ? channel.groupTitle : "LIVE TV",
                                  style: const TextStyle(color: Colors.redAccent, fontSize: 10, fontWeight: FontWeight.bold),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                channel.country.isNotEmpty ? "[${channel.country}]" : "[IN]",
                                style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.send_rounded, color: Color(0xFF2AABEE), size: 20),
                      tooltip: "Share Channel to Direct Chat",
                      onPressed: () {
                        DirectMediaShareSheet.showForChannel(context, channel);
                      },
                    ),
                  ],
                ),

                const SizedBox(height: 14),
                Divider(color: AppColors.glassBorder),
                const SizedBox(height: 8),

                // Quick Stream Info Row
                Row(
                  children: [
                    _isVpnActive
                        ? Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.indigo.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.indigoAccent.withValues(alpha: 0.5)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.shield_rounded, color: Colors.indigoAccent, size: 14),
                                const SizedBox(width: 4),
                                Text(
                                  "SMART VPN ACTIVE (${channel.country.isNotEmpty ? channel.country : 'US'})",
                                  style: const TextStyle(color: Colors.indigoAccent, fontSize: 10, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          )
                        : Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.green.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.green.withValues(alpha: 0.4)),
                            ),
                            child: const Row(
                              children: [
                                Icon(Icons.bolt_rounded, color: Colors.greenAccent, size: 14),
                                SizedBox(width: 4),
                                Text(
                                  "DIRECT FAST PLAY",
                                  style: TextStyle(color: Colors.greenAccent, fontSize: 10, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.glassBorder),
                      ),
                      child: Text(
                        channel.quality,
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // EPG Live Program Guide Card
                EpgGuideCard(
                  channel: _currentChannel,
                  onViewFullSchedule: () => EpgScheduleSheet.show(context, _currentChannel),
                ),

                // Quick Channel Switcher (Horizontal scroll)
                if (widget.channelList.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(
                    "MORE LIVE CHANNELS",
                    style: TextStyle(
                      color: AppColors.primaryAccent,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 90,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: widget.channelList.length,
                      itemBuilder: (context, idx) {
                        final item = widget.channelList[idx];
                        final isCurrent = item.streamUrl == _currentChannel.streamUrl;
                        return GestureDetector(
                          onTap: () => _switchChannel(item),
                          child: Container(
                            width: 80,
                            margin: const EdgeInsets.only(right: 10),
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: isCurrent ? Colors.red.withValues(alpha: 0.2) : AppColors.surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isCurrent ? Colors.red : AppColors.glassBorder,
                                width: isCurrent ? 1.5 : 1.0,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _buildChannelIconWidget(item.logoUrl, item.name, 36),
                                const SizedBox(height: 6),
                                Text(
                                  item.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: isCurrent ? Colors.redAccent : AppColors.textPrimary,
                                    fontSize: 10,
                                    fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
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
          ),
        ],
      ),
    );
  }
}