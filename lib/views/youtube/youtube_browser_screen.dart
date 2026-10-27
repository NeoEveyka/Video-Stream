import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../../models/link_model.dart';
import '../../providers/auth_provider.dart';
import '../../utils/constants.dart';
import '../player/video_player_screen.dart';

class YouTubeBrowserScreen extends StatefulWidget {
  final String? initialUrl;

  const YouTubeBrowserScreen({
    super.key,
    this.initialUrl,
  });

  @override
  State<YouTubeBrowserScreen> createState() => _YouTubeBrowserScreenState();
}

class _YouTubeBrowserScreenState extends State<YouTubeBrowserScreen> {
  late final WebViewController _controller;

  bool _isLoading = true;
  double _loadingProgress = 0.0;
  String _currentUrl = "https://m.youtube.com";
  String _pageTitle = "YouTube";
  bool _canGoBack = false;
  bool _canGoForward = false;
  bool _isNavigatingToPlayer = false;

  static const String _defaultUserAgent =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8 Build/UD1A.230803.041) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

  @override
  void initState() {
    super.initState();
    _initWebViewController();
  }

  String? _initError;

  void _initWebViewController() {
    try {
      final startUrl = widget.initialUrl ?? "https://m.youtube.com";
      _currentUrl = startUrl;

      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setUserAgent(_defaultUserAgent)
        ..setBackgroundColor(AppColors.background)
        ..setNavigationDelegate(
          NavigationDelegate(
            onProgress: (int progress) {
              if (mounted) {
                setState(() {
                  _loadingProgress = progress / 100.0;
                });
              }
            },
            onPageStarted: (String url) {
              if (mounted) {
                setState(() {
                  _isLoading = true;
                  _currentUrl = url;
                });
                _updateNavState();
              }
            },
            onPageFinished: (String url) async {
              if (mounted) {
                setState(() {
                  _isLoading = false;
                  _currentUrl = url;
                });
                _updateNavState();

                try {
                  final title = await _controller.getTitle();
                  if (title != null && title.isNotEmpty && mounted) {
                    setState(() => _pageTitle = title);
                  }
                } catch (_) {}
              }
            },
            onUrlChange: (UrlChange change) {
              final newUrl = change.url;
              if (newUrl != null && mounted) {
                setState(() => _currentUrl = newUrl);
                _updateNavState();
              }
            },
            onNavigationRequest: (NavigationRequest request) {
              final targetUrl = request.url;
              if (_isYouTubeVideoUrl(targetUrl)) {
                _openInNativeAdFreePlayer(targetUrl);
                return NavigationDecision.prevent;
              }
              return NavigationDecision.navigate;
            },
          ),
        )
        ..loadRequest(Uri.parse(startUrl));

      _controller = controller;
    } catch (e) {
      if (mounted) {
        setState(() {
          _initError = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _updateNavState() async {
    try {
      final canBack = await _controller.canGoBack();
      final canForward = await _controller.canGoForward();
      if (mounted) {
        setState(() {
          _canGoBack = canBack;
          _canGoForward = canForward;
        });
      }
    } catch (_) {}
  }

  bool _isYouTubeVideoUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('youtube.com/watch?v=') ||
        lower.contains('youtu.be/') ||
        lower.contains('youtube.com/shorts/');
  }

  void _openInNativeAdFreePlayer(String videoUrl) {
    if (_isNavigatingToPlayer) return;
    _isNavigatingToPlayer = true;

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final user = auth.userModel;

    // Normalize YouTube URL to clean share URL
    String cleanOriginalUrl = videoUrl;
    final ytId = YoutubePlayer.convertUrlToId(videoUrl);
    if (ytId != null && ytId.isNotEmpty) {
      cleanOriginalUrl = "https://www.youtube.com/watch?v=$ytId";
    }

    final tempLink = LinkModel(
      id: 'temp_yt_${DateTime.now().millisecondsSinceEpoch}',
      userId: user.uid,
      userName: user.displayName,
      userAvatar: user.photoUrl,
      title: _pageTitle.isNotEmpty && !_pageTitle.contains("YouTube")
          ? _pageTitle
          : "YouTube Video",
      originalUrl: cleanOriginalUrl,
      isPublic: false,
      createdAt: DateTime.now(),
    );

    Navigator.push(
      context,
      VideoPlayerScreen.route(link: tempLink, isTempPlayback: true),
    ).then((_) {
      _isNavigatingToPlayer = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isVideoPage = _isYouTubeVideoUrl(_currentUrl);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
          onPressed: () async {
            if (await _controller.canGoBack()) {
              _controller.goBack();
            } else {
              if (context.mounted) Navigator.pop(context);
            }
          },
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(Icons.play_circle_fill_rounded, color: Color(0xFFFF0000), size: 18),
                SizedBox(width: 6),
                Text(
                  "YouTube Ad-Free",
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
            Text(
              _currentUrl.replaceAll("https://", "").replaceAll("http://", ""),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 11,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.home_rounded, color: AppColors.textPrimary),
            tooltip: "YouTube Home",
            onPressed: () {
              _controller.loadRequest(Uri.parse("https://m.youtube.com"));
            },
          ),
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: AppColors.textPrimary),
            tooltip: "Refresh Page",
            onPressed: () {
              _controller.reload();
            },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(3.0),
          child: _isLoading
              ? LinearProgressIndicator(
                  value: _loadingProgress > 0 ? _loadingProgress : null,
                  backgroundColor: AppColors.surface,
                  valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFFF0000)),
                )
              : const SizedBox(height: 3.0),
        ),
      ),
      body: _initError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.sync_problem_rounded, color: Colors.amber, size: 54),
                    const SizedBox(height: 16),
                    Text(
                      "Full App Restart Required",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      "A new native WebView plugin was installed. Flutter requires a full app restart/rebuild to register native Android Method Channels.\n\nPlease STOP the app and run it again (flutter run).",
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.textMuted, fontSize: 13, height: 1.4),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text("Try Re-Initializing"),
                      onPressed: () {
                        setState(() => _initError = null);
                        _initWebViewController();
                      },
                    ),
                  ],
                ),
              ),
            )
          : Stack(
              children: [
                WebViewWidget(controller: _controller),
                if (isVideoPage)
            Positioned(
              bottom: 24,
              left: 20,
              right: 20,
              child: SafeArea(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF0000),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 8,
                    shadowColor: Colors.red.withValues(alpha: 0.5),
                  ),
                  icon: const Icon(Icons.flash_on_rounded, size: 22),
                  label: const Text(
                    "⚡ Play Video Ad-Free (High Speed)",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      letterSpacing: 0.3,
                    ),
                  ),
                  onPressed: () {
                    _openInNativeAdFreePlayer(_currentUrl);
                  },
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: Container(
        height: 48,
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.glassBorder)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            IconButton(
              icon: Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 18,
                color: _canGoBack ? AppColors.textPrimary : AppColors.textMuted,
              ),
              onPressed: _canGoBack ? () => _controller.goBack() : null,
            ),
            IconButton(
              icon: Icon(
                Icons.arrow_forward_ios_rounded,
                size: 18,
                color: _canGoForward ? AppColors.textPrimary : AppColors.textMuted,
              ),
              onPressed: _canGoForward ? () => _controller.goForward() : null,
            ),
            IconButton(
              icon: Icon(Icons.search_rounded, size: 22, color: AppColors.primaryLight),
              onPressed: () {
                _controller.loadRequest(Uri.parse("https://m.youtube.com/results?search_query="));
              },
            ),
            IconButton(
              icon: Icon(Icons.account_circle_rounded, size: 22, color: AppColors.textPrimary),
              tooltip: "Google Account Login",
              onPressed: () {
                _controller.loadRequest(Uri.parse("https://accounts.google.com/ServiceLogin?service=youtube"));
              },
            ),
          ],
        ),
      ),
    );
  }
}