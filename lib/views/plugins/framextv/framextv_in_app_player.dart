import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../../models/framextv_model.dart';
import '../../../services/framextv_stream_extractor.dart';
import '../../../utils/constants.dart';

/// Fullscreen Cinema In-App Player for FrameXTV Streams with multi-server failover & ad-shield
class FrameXTVInAppPlayerScreen extends StatefulWidget {
  final FrameXTVItem item;
  final int? season;
  final int? episode;
  final String? episodeTitle;
  final List<FrameXTVEpisode>? episodes;
  final int initialServer;

  const FrameXTVInAppPlayerScreen({
    super.key,
    required this.item,
    this.season,
    this.episode,
    this.episodeTitle,
    this.episodes,
    this.initialServer = 2, // Default to Bowler XVIII (verified title, multi-lang FHD)
  });

  @override
  State<FrameXTVInAppPlayerScreen> createState() => _FrameXTVInAppPlayerScreenState();
}

class _FrameXTVInAppPlayerScreenState extends State<FrameXTVInAppPlayerScreen> {
  late WebViewController _webViewController;
  late int _currentServer;
  late int _currentSeason;
  late int _currentEpisode;
  String? _currentEpTitle;

  bool _isLoading = true;
  bool _showControls = true;
  bool _isLandscape = false;
  String _activeUrl = '';

  @override
  void initState() {
    super.initState();
    _currentServer = widget.initialServer;
    _currentSeason = widget.season ?? 1;
    _currentEpisode = widget.episode ?? 1;
    _currentEpTitle = widget.episodeTitle;

    WakelockPlus.enable();
    _initWebView();
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    // Restore default orientation
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    super.dispose();
  }

  void _initWebView() {
    _activeUrl = FrameXTVStreamExtractor.instance.getEmbedUrlForServer(
      serverId: _currentServer,
      mediaType: widget.item.mediaType,
      tmdbId: widget.item.id,
      season: _currentSeason,
      episode: _currentEpisode,
    );

    _webViewController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setUserAgent(
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (NavigationRequest request) {
            // Block ad popups and spam redirects
            if (FrameXTVStreamExtractor.isBlockedUrl(request.url)) {
              debugPrint("FrameXTV ad-blocker prevented: ${request.url}");
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onPageStarted: (url) {
            if (mounted) setState(() => _isLoading = true);
          },
          onPageFinished: (url) {
            if (mounted) setState(() => _isLoading = false);
            // Inject minor CSS tweak to make embed player responsive
            _webViewController.runJavaScript('''
              try {
                document.body.style.backgroundColor = '#000000';
                document.body.style.margin = '0';
                document.body.style.padding = '0';
                document.body.style.overflow = 'hidden';
              } catch(e) {}
            ''');
          },
          onWebResourceError: (error) {
            debugPrint("FrameXTV WebView error: ${error.description}");
          },
        ),
      )
      ..loadRequest(Uri.parse(_activeUrl));
  }

  void _switchServer(int newServerId) {
    if (_currentServer == newServerId) return;
    setState(() {
      _currentServer = newServerId;
      _isLoading = true;
    });

    _activeUrl = FrameXTVStreamExtractor.instance.getEmbedUrlForServer(
      serverId: _currentServer,
      mediaType: widget.item.mediaType,
      tmdbId: widget.item.id,
      season: _currentSeason,
      episode: _currentEpisode,
    );

    _webViewController.loadRequest(Uri.parse(_activeUrl));
  }

  void _switchEpisode(FrameXTVEpisode ep) {
    setState(() {
      _currentEpisode = ep.episodeNumber;
      _currentSeason = ep.seasonNumber;
      _currentEpTitle = ep.name;
      _isLoading = true;
    });

    _activeUrl = FrameXTVStreamExtractor.instance.getEmbedUrlForServer(
      serverId: _currentServer,
      mediaType: widget.item.mediaType,
      tmdbId: widget.item.id,
      season: _currentSeason,
      episode: _currentEpisode,
    );

    _webViewController.loadRequest(Uri.parse(_activeUrl));
  }

  void _toggleOrientation() {
    setState(() => _isLandscape = !_isLandscape);
    if (_isLandscape) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
    }
  }

  void _showServerSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.dns_rounded, color: Color(0xFF6366F1), size: 20),
                    const SizedBox(width: 8),
                    Text(
                      "Switch FrameXTV Server",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: FrameXTVStreamExtractor.servers.length,
                    separatorBuilder: (context, index) => const SizedBox(height: 8),
                    itemBuilder: (context, idx) {
                      final s = FrameXTVStreamExtractor.servers[idx];
                      final isSelected = s.id == _currentServer;

                      return InkWell(
                        onTap: () {
                          Navigator.pop(ctx);
                          _switchServer(s.id);
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? const Color(0xFF6366F1).withValues(alpha: 0.18)
                                : AppColors.surfaceLight,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSelected
                                  ? const Color(0xFF6366F1)
                                  : AppColors.glassBorder,
                              width: isSelected ? 1.5 : 1.0,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isSelected
                                    ? Icons.radio_button_checked_rounded
                                    : Icons.radio_button_off_rounded,
                                color: isSelected ? const Color(0xFF6366F1) : Colors.white38,
                                size: 18,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          s.name,
                                          style: TextStyle(
                                            color: isSelected ? Colors.white : AppColors.textPrimary,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF6366F1).withValues(alpha: 0.25),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            s.badge,
                                            style: const TextStyle(
                                              color: Color(0xFF818CF8),
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      s.description,
                                      style: TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 11,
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
              ],
            ),
          ),
        );
      },
    );
  }

  void _showEpisodesSheet() {
    if (widget.episodes == null || widget.episodes!.isEmpty) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  "Season $_currentSeason Episodes",
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: widget.episodes!.length,
                    separatorBuilder: (context, index) => const SizedBox(height: 6),
                    itemBuilder: (context, idx) {
                      final ep = widget.episodes![idx];
                      final isSelected = ep.episodeNumber == _currentEpisode;

                      return ListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(
                            color: isSelected ? const Color(0xFF6366F1) : Colors.transparent,
                          ),
                        ),
                        tileColor: isSelected
                            ? const Color(0xFF6366F1).withValues(alpha: 0.20)
                            : AppColors.surfaceLight,
                        leading: CircleAvatar(
                          radius: 14,
                          backgroundColor: isSelected ? const Color(0xFF6366F1) : Colors.white12,
                          child: Text(
                            "${ep.episodeNumber}",
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                        ),
                        title: Text(
                          ep.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isSelected ? Colors.white : AppColors.textPrimary,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                            fontSize: 12.5,
                          ),
                        ),
                        onTap: () {
                          Navigator.pop(ctx);
                          _switchEpisode(ep);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final serverObj = FrameXTVStreamExtractor.servers.firstWhere(
      (s) => s.id == _currentServer,
      orElse: () => FrameXTVStreamExtractor.servers.first,
    );

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // 1. WebView Video Player
          Positioned.fill(
            child: GestureDetector(
              onTap: () => setState(() => _showControls = !_showControls),
              child: WebViewWidget(controller: _webViewController),
            ),
          ),

          // 2. Loading Indicator Overlay
          if (_isLoading)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.75),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(
                        color: Color(0xFF6366F1),
                        strokeWidth: 3,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        "Connecting to ${serverObj.name}...",
                        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        "Bypassing ads & buffering stream...",
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // 3. Floating Overlay Top Bar Controls
          if (_showControls)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.85),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: Row(
                    children: [
                      // Back Button
                      IconButton(
                        icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
                        onPressed: () => Navigator.maybePop(context),
                      ),
                      const SizedBox(width: 4),

                      // Title & Episode Info
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            if (widget.item.isTv)
                              Text(
                                "S$_currentSeason : E$_currentEpisode ${_currentEpTitle != null ? '• $_currentEpTitle' : ''}",
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF818CF8),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                      ),

                      // Server Switcher Chip
                      InkWell(
                        onTap: _showServerSheet,
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFF6366F1)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.tune_rounded, color: Colors.white, size: 14),
                              const SizedBox(width: 4),
                              Text(
                                "S${serverObj.id}",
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
                      const SizedBox(width: 6),

                      // TV Episodes Picker
                      if (widget.item.isTv && widget.episodes != null && widget.episodes!.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.video_library_rounded, color: Colors.white, size: 20),
                          tooltip: "Episodes",
                          onPressed: _showEpisodesSheet,
                        ),

                      // Fullscreen Orientation Toggle
                      IconButton(
                        icon: Icon(
                          _isLandscape ? Icons.screen_lock_rotation_rounded : Icons.screen_rotation_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                        tooltip: "Rotate",
                        onPressed: _toggleOrientation,
                      ),

                      // Refresh Stream Button
                      IconButton(
                        icon: const Icon(Icons.refresh_rounded, color: Colors.white, size: 20),
                        tooltip: "Reload",
                        onPressed: () {
                          setState(() => _isLoading = true);
                          _webViewController.reload();
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
