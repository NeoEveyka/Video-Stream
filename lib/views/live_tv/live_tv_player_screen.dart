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

class _LiveTvPlayerScreenState extends State<LiveTvPlayerScreen> with WidgetsBindingObserver {
  late ChannelModel _currentChannel;
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  YoutubePlayerController? _youtubeController;

  bool _isInitializing = true;
  bool _isYouTube = false;
  bool _isVpnActive = false;
  String? _errorMessage;
  String _statusMessage = "Connecting to live stream...";
  int _retryAttempts = 0;

  bool _isInPip = false;
  void Function()? _pipModeUnsubscribe;
  void Function()? _pipActionUnsubscribe;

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
    WidgetsBinding.instance.removeObserver(this);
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
      _isVpnActive = forceVpn || _currentChannel.country != 'IN';
      _statusMessage = _isVpnActive
          ? "Routing through Smart In-Build VPN Tunnel..."
          : "Establishing direct high-speed stream connection...";
    });

    final channel = _currentChannel;

    String cleanUrl = channel.streamUrl.trim();

    // YouTube channel optimization
    if (channel.isYouTube) {
      if (!kIsWeb && Platform.isWindows) {
        if (mounted) {
          setState(() => _statusMessage = "Connecting to YouTube live stream on Windows...");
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


    // If stream URL is a web link / YuppTV page instead of direct stream, extract playable media URL first!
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

    final Map<String, String> headers = {
      'User-Agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
      'Accept': '*/*',
      if (referer.isNotEmpty) 'Referer': referer,
      if (origin.isNotEmpty) 'Origin': origin,
    };

    final Map<String, String> finalHeaders = Map.from(headers);
    if (!kIsWeb && Platform.isWindows) {
      finalHeaders.clear();
    }

    // HLS / M3U8 Direct Stream with Standard Headers
    try {
      if (mounted) {
        setState(() => _statusMessage = "Pre-buffering live stream...");
      }

      _videoController = VideoPlayerController.networkUrl(
        Uri.parse(cleanUrl),
        formatHint: formatHint,
        httpHeaders: finalHeaders.isNotEmpty ? finalHeaders : const {},
        videoPlayerOptions: VideoPlayerOptions(
          allowBackgroundPlayback: PlaybackSettingsService.backgroundPlay,
          mixWithOthers: true,
        ),
      );

      _videoController!.addListener(_onVideoControllerUpdate);
      await _videoController!.initialize();

      if (PlaybackSettingsService.muteOnStart) {
        await _videoController!.setVolume(0.0);
      }

      _chewieController = ChewieController(
        videoPlayerController: _videoController!,
        aspectRatio: _videoController!.value.aspectRatio > 0
            ? _videoController!.value.aspectRatio
            : 16 / 9,
        autoPlay: PlaybackSettingsService.autoPlayNext,
        looping: true,
        isLive: true,
        allowedScreenSleep: false,
        routePageBuilder: (context, animation, secondaryAnimation, controllerProvider) {
          final isPortrait = _videoController!.value.isInitialized &&
              (_videoController!.value.size.height > _videoController!.value.size.width ||
                  (_videoController!.value.aspectRatio > 0 &&
                      _videoController!.value.aspectRatio < 0.98));
          return FullScreenVideoPlayer(
            controller: _videoController!,
            isPortrait: isPortrait,
          );
        },
        bufferingBuilder: (context) => const Center(
          child: CircularProgressIndicator(
            color: Colors.red,
          ),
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
      // 1. Automatic Web Stream Re-Extraction Fallback Trigger if originalUrl or web URL exists!
      final targetWebUrl = (_currentChannel.originalUrl != null && _currentChannel.originalUrl!.isNotEmpty)
          ? _currentChannel.originalUrl
          : (!_currentChannel.streamUrl.contains('.m3u8') && _currentChannel.streamUrl.startsWith('http')
              ? _currentChannel.streamUrl
              : null);

      if (targetWebUrl != null && targetWebUrl.isNotEmpty && !_hasReExtracted) {
        _hasReExtracted = true;
        if (mounted) {
          setState(() {
            _statusMessage = "Re-extracting fresh playing stream URL from web link...";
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

      // 2. Automatic Smart VPN Fallback Trigger if direct connection failed!
      if (!forceVpn && !channel.isYouTube) {
        if (mounted) {
          setState(() {
            _statusMessage = "Direct stream failed. Activating Smart VPN Tunnel...";
          });
        }
        await Future.delayed(const Duration(milliseconds: 500));
        await _initPlayer(forceVpn: true);
        return;
      }

      if (_retryAttempts < 2) {
        _retryAttempts++;
        await Future.delayed(const Duration(milliseconds: 800));
        await _initPlayer(forceVpn: forceVpn);
        return;
      }

      if (mounted) {
        setState(() {
          _isInitializing = false;
          _errorMessage =
              "Could not connect to this live stream.\n\nThe channel may be temporarily offline.\n\n${e.toString().split('\n').first}";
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
      return;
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
          _statusMessage = "Stream connection lost. Re-extracting fresh playing URL...";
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
    _disposeControllers();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  bool _hasReExtracted = false;
  bool _isReExtractingOnRuntimeError = false;

  void _switchChannel(ChannelModel newChannel) {
    if (_currentChannel.streamUrl == newChannel.streamUrl) return;
    setState(() {
      _currentChannel = newChannel;
      _retryAttempts = 0;
      _hasReExtracted = false;
      _isReExtractingOnRuntimeError = false;
    });
    _initPlayer();
  }

  Widget _buildChannelIconWidget(String logoUrl, String name, double size) {
    final initials = name.trim().split(' ').map((e) => e.isNotEmpty ? e[0] : '').take(2).join('').toUpperCase();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.glassBorder),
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
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: size * 0.4),
                  ),
                ),
              )
            : Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(gradient: AppColors.primaryGradient),
                child: Text(
                  initials.isNotEmpty ? initials : "TV",
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: size * 0.4),
                ),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final channel = _currentChannel;

    Widget playerWidget;

    if (_isInitializing) {
      playerWidget = Container(
        height: 230,
        color: Colors.black,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(color: Colors.red),
              const SizedBox(height: 12),
              Text(
                _statusMessage,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    } else if (_errorMessage != null) {
      playerWidget = Container(
        height: 230,
        color: Colors.black,
        padding: const EdgeInsets.all(20),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, color: Colors.redAccent, size: 36),
              const SizedBox(height: 8),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                onPressed: () {
                  _retryAttempts = 0;
                  _initPlayer(forceVpn: true);
                },
                icon: const Icon(Icons.shield_rounded, size: 16),
                label: const Text("Retry via Smart VPN"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.indigo,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                ),
              ),
            ],
          ),
        ),
      );
    } else if (_isYouTube && _youtubeController != null) {
      if (!kIsWeb && Platform.isWindows) {
        playerWidget = const Center(
          child: CircularProgressIndicator(color: Colors.red),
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
            height: 230,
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
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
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
            Container(
              margin: const EdgeInsets.only(right: 10),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.red,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle, color: Colors.white, size: 8),
                  SizedBox(width: 4),
                  Text(
                    "LIVE",
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              playerWidget,

              // Channel Header Banner with Large Icon & Information
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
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
                                  fontSize: 18,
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
                          icon: Icon(Icons.share_outlined, color: AppColors.textSecondary),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: channel.streamUrl));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text("Stream URL copied!")),
                            );
                          },
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),
                    Divider(color: AppColors.glassBorder),
                    const SizedBox(height: 10),

                    // Quick Stream Info Row with Smart VPN Status Badge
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
                                      "SMART VPN ACTIVE (${channel.country.isNotEmpty ? channel.country : 'US'} TUNNEL)",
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

                    const SizedBox(height: 20),

                    // ── EPG Live Program Guide Widget ─────────────────────────────
                    EpgGuideCard(
                      channel: _currentChannel,
                      onViewFullSchedule: () => EpgScheduleSheet.show(context, _currentChannel),
                    ),

                    // Quick Channel Switcher (If channels list provided)
                    if (widget.channelList.isNotEmpty) ...[
                      const SizedBox(height: 24),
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

                    const SizedBox(height: 20),
                    Text(
                      "Stream URL:",
                      style: TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    SelectableText(
                      channel.streamUrl,
                      style: TextStyle(color: AppColors.primaryLight, fontSize: 12),
                    ),
                  ],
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