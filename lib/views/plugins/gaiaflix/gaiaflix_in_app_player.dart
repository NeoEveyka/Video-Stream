import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../../models/gaiaflix_model.dart';
import '../../../services/gaiaflix_service.dart';
import '../../../services/gaiaflix_stream_extractor.dart';

/// Cinema-grade In-App Mobile Video Player Screen for GaiaFlix Streams
/// Supports Ad-filtering, Server Switching, Fullscreen, and Episode Navigation
class GaiaFlixInAppPlayerScreen extends StatefulWidget {
  final GaiaFlixItem item;
  final int? season;
  final int? episode;
  final String? episodeTitle;
  final int initialServer;
  final List<GaiaFlixEpisode>? episodes;

  const GaiaFlixInAppPlayerScreen({
    super.key,
    required this.item,
    this.season,
    this.episode,
    this.episodeTitle,
    this.initialServer = 1,
    this.episodes,
  });

  @override
  State<GaiaFlixInAppPlayerScreen> createState() => _GaiaFlixInAppPlayerScreenState();
}

class _GaiaFlixInAppPlayerScreenState extends State<GaiaFlixInAppPlayerScreen> {
  late WebViewController _webViewController;
  late int _currentServer;
  late int _currentSeason;
  late int _currentEpisode;
  String? _currentEpTitle;

  bool _isLoading = true;
  final bool _showControls = true;
  String _activeUrl = '';

  // Known advertisement & popup domains to block
  final List<String> _adKeywords = [
    'popads', 'adsterra', 'bet', 'casino', 'propeller', 'onclick', 'track',
    'doubleclick', 'googleadservices', 'adform', 'traffic', 'redirect',
    'banner', 'promo', 'click', 'exoclick', 'juicyads', 'adcash', 'revenue'
  ];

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
    // Restore orientation
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    super.dispose();
  }

  void _initWebView() {
    _activeUrl = GaiaFlixStreamExtractor.instance.getEmbedUrlForServer(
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
        'Mozilla/5.0 (Linux; Android 13; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (NavigationRequest request) {
            final url = request.url.toLowerCase();

            // Block common ad redirects
            for (final ad in _adKeywords) {
              if (url.contains(ad) &&
                  !url.contains('vidlink.pro') &&
                  !url.contains('vidsrc.cc') &&
                  !url.contains('vidsrc.me') &&
                  !url.contains('multiembed.mov') &&
                  !url.contains('2embed.cc') &&
                  !url.contains('embedwave.cc') &&
                  !url.contains('vidstuck.xyz') &&
                  !url.contains('vidnest.fun') &&
                  !url.contains('smashy.stream')) {
                debugPrint("GaiaFlix ad-blocker prevented: ${request.url}");
                return NavigationDecision.prevent;
              }
            }
            return NavigationDecision.navigate;
          },
          onPageStarted: (_) {
            if (mounted) setState(() => _isLoading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _isLoading = false);
            // Inject CSS to clean up any third party banners
            _webViewController.runJavaScript('''
              (function() {
                const style = document.createElement('style');
                style.innerHTML = '.ad, .banner, .adsbox, [id*="pop"], [class*="pop"] { display: none !important; }';
                document.head.appendChild(style);
              })();
            ''');
          },
          onWebResourceError: (error) {
            debugPrint("GaiaFlix WebView error: ${error.description}");
          },
        ),
      )
      ..loadRequest(Uri.parse(_activeUrl));
  }

  void _switchServer(int newServerId) {
    if (_currentServer == newServerId) return;
    HapticFeedback.selectionClick();
    setState(() {
      _currentServer = newServerId;
      _isLoading = true;
    });

    _activeUrl = GaiaFlixStreamExtractor.instance.getEmbedUrlForServer(
      serverId: _currentServer,
      mediaType: widget.item.mediaType,
      tmdbId: widget.item.id,
      season: _currentSeason,
      episode: _currentEpisode,
    );

    _webViewController.loadRequest(Uri.parse(_activeUrl));
  }

  void _goToEpisode(int episodeNum, String? title) {
    HapticFeedback.selectionClick();
    setState(() {
      _currentEpisode = episodeNum;
      _currentEpTitle = title;
      _isLoading = true;
    });

    _activeUrl = GaiaFlixStreamExtractor.instance.getEmbedUrlForServer(
      serverId: _currentServer,
      mediaType: widget.item.mediaType,
      tmdbId: widget.item.id,
      season: _currentSeason,
      episode: _currentEpisode,
    );

    _webViewController.loadRequest(Uri.parse(_activeUrl));
  }

  void _showServerSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F121A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Row(
                  children: [
                    Icon(Icons.dns_rounded, color: Color(0xFF6366F1), size: 20),
                    SizedBox(width: 8),
                    Text(
                      "Select Streaming Server",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  "Agar ek server slow ya freeze ho, turant dusra server switch karein:",
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 12),
                ),
                const SizedBox(height: 14),
                ...GaiaFlixStreamExtractor.servers.map((s) {
                  final isSelected = s.id == _currentServer;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFF6366F1).withValues(alpha: 0.18)
                          : const Color(0xFF161A23),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected ? const Color(0xFF6366F1) : Colors.white12,
                        width: isSelected ? 1.5 : 1.0,
                      ),
                    ),
                    child: ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                      leading: Icon(
                        isSelected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                        color: isSelected ? const Color(0xFF6366F1) : Colors.white38,
                        size: 22,
                      ),
                      title: Row(
                        children: [
                          Text(
                            s.name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE50914).withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              s.badge,
                              style: const TextStyle(
                                color: Color(0xFFFF5252),
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      subtitle: Text(
                        s.description,
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 11),
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        _switchServer(s.id);
                      },
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.item.displayTitle;
    final isTv = widget.item.isTv;
    final epSuffix = isTv ? " • S$_currentSeason:E$_currentEpisode" : "";
    final currentServerObj = GaiaFlixStreamExtractor.servers.firstWhere(
      (s) => s.id == _currentServer,
      orElse: () => GaiaFlixStreamExtractor.servers.first,
    );

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // The Web Player View
            WebViewWidget(controller: _webViewController),

            // Top Control Bar Overlay
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 250),
                opacity: _showControls ? 1.0 : 0.0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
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
                      IconButton(
                        icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
                        onPressed: () => Navigator.maybePop(context),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              "$title$epSuffix",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (_currentEpTitle != null && _currentEpTitle!.isNotEmpty)
                              Text(
                                _currentEpTitle!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.6),
                                  fontSize: 11,
                                ),
                              ),
                          ],
                        ),
                      ),
                      // Server Switcher Pill
                      GestureDetector(
                        onTap: _showServerSheet,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFF6366F1).withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xFF6366F1), width: 1.2),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.dns_rounded, color: Color(0xFF818CF8), size: 14),
                              const SizedBox(width: 4),
                              Text(
                                "S$_currentServer",
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const Icon(Icons.arrow_drop_down_rounded, color: Colors.white70, size: 18),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: "Reload Stream",
                        icon: const Icon(Icons.refresh_rounded, color: Colors.white70, size: 20),
                        onPressed: () => _webViewController.reload(),
                      ),
                      IconButton(
                        tooltip: "Open in Browser",
                        icon: const Icon(Icons.open_in_browser_rounded, color: Colors.white70, size: 20),
                        onPressed: () => GaiaFlixService.instance.openExternalUrl(_activeUrl),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Bottom Quick Bar for TV Series Episodes
            if (isTv && widget.episodes != null && widget.episodes!.isNotEmpty)
              Positioned(
                bottom: 8,
                left: 14,
                right: 14,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 250),
                  opacity: _showControls ? 1.0 : 0.0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Previous episode
                        TextButton.icon(
                          onPressed: _currentEpisode > 1
                              ? () => _goToEpisode(_currentEpisode - 1, null)
                              : null,
                          icon: const Icon(Icons.skip_previous_rounded, size: 18),
                          label: const Text("Prev Ep", style: TextStyle(fontSize: 12)),
                        ),
                        Text(
                          "Ep $_currentEpisode of ${widget.episodes!.length}",
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        // Next episode
                        TextButton.icon(
                          onPressed: _currentEpisode < widget.episodes!.length
                              ? () => _goToEpisode(_currentEpisode + 1, null)
                              : null,
                          icon: const Icon(Icons.skip_next_rounded, size: 18),
                          label: const Text("Next Ep", style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // Loading Indicator
            if (_isLoading)
              Container(
                color: Colors.black.withValues(alpha: 0.7),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(
                        strokeWidth: 3,
                        valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF6366F1)),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        "Connecting to ${currentServerObj.name}...",
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "Bypassing ads & buffering HD stream...",
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.6),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
