import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../../models/link_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/link_provider.dart';
import '../../services/duplicate_detector_service.dart';
import '../../services/recent_stream_service.dart';
import '../../services/url_extractor_service.dart';
import '../../utils/constants.dart';
import '../../widgets/duplicate_video_dialog.dart';
import 'video_player_screen.dart';

class PlayByUrlScreen extends StatefulWidget {
  const PlayByUrlScreen({super.key});

  @override
  State<PlayByUrlScreen> createState() => _PlayByUrlScreenState();
}

class _PlayByUrlScreenState extends State<PlayByUrlScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _urlController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  bool _isLoading = false;
  bool _isSaving = false;
  String? _errorMessage;

  // Persisted Recent Stream Links with Thumbnails & Titles
  final List<RecentStreamItem> _recentItems = [];

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _loadRecentStreamItems();
  }

  @override
  void dispose() {
    _urlController.dispose();
    _focusNode.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _loadRecentStreamItems() async {
    final items = await RecentStreamService.getRecentStreamItems();
    if (mounted) {
      setState(() {
        _recentItems.clear();
        _recentItems.addAll(items);
      });
    }
  }

  void _addRecentStreamItem(String url, {String? title, String? thumbnailUrl, String? category}) {
    final ytId = YoutubePlayer.convertUrlToId(url);
    final defaultThumb = (thumbnailUrl != null && thumbnailUrl.isNotEmpty)
        ? thumbnailUrl
        : (ytId != null && ytId.isNotEmpty
            ? 'https://img.youtube.com/vi/$ytId/hqdefault.jpg'
            : '');

    final cleanTitle = (title != null && title.isNotEmpty) ? title : _cleanUrlForTitle(url);
    final cat = (category != null && category.isNotEmpty)
        ? category
        : (ytId != null ? 'YouTube' : 'Web Stream');

    final initialItem = RecentStreamItem(
      url: url,
      title: cleanTitle,
      thumbnailUrl: defaultThumb,
      category: cat,
      timestamp: DateTime.now(),
    );

    RecentStreamService.addOrUpdateStreamItem(initialItem).then((_) {
      if (mounted) _loadRecentStreamItems();
    });

    // Enrich metadata in background if thumbnail or title is basic
    if (defaultThumb.isEmpty || title == null) {
      UrlExtractorService.extractMediaUrl(url).then((extraction) {
        if (!mounted) return;
        final enrichedTitle = (extraction.title != null && extraction.title!.isNotEmpty)
            ? extraction.title!
            : cleanTitle;
        final enrichedThumb = (extraction.thumbnailUrl != null && extraction.thumbnailUrl!.isNotEmpty)
            ? extraction.thumbnailUrl!
            : defaultThumb;
        final enrichedCat = (extraction.category != null && extraction.category!.isNotEmpty)
            ? extraction.category!
            : cat;

        final enrichedItem = RecentStreamItem(
          url: url,
          title: enrichedTitle,
          thumbnailUrl: enrichedThumb,
          category: enrichedCat,
          timestamp: DateTime.now(),
        );
        RecentStreamService.addOrUpdateStreamItem(enrichedItem).then((_) {
          if (mounted) _loadRecentStreamItems();
        });
      }).catchError((_) {});
    }
  }

  Future<void> _confirmClearAllHistory() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          "Clear Stream History?",
          style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: Text(
          "This will remove all instant play history stored on this phone. This cannot be undone.",
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text("Cancel", style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Clear All"),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await RecentStreamService.clearAll();
      if (mounted) {
        setState(() {
          _recentItems.clear();
        });
      }
    }
  }

  String? _extractUrl(String text) {
    final regExp = RegExp(r'(https?://[^\s]+)');
    final match = regExp.firstMatch(text.trim());
    return match?.group(0)?.trim();
  }

  /// Direct Temporary Playback — Auto-Saves to database if user enabled setting
  Future<void> _playUrl([String? overrideUrl]) async {
    final rawInput = overrideUrl ?? _urlController.text.trim();
    if (rawInput.isEmpty) {
      setState(() => _errorMessage = "Please paste or enter a video URL first.");
      return;
    }

    final url = _extractUrl(rawInput) ?? rawInput;

    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      setState(() =>
          _errorMessage = "Invalid URL. Make sure it starts with https://");
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    _focusNode.unfocus();

    final user = context.read<AuthProvider>().userModel;

    // Track in recent stream list with thumbnail & title
    _addRecentStreamItem(url);

    String cleanOriginalUrl = url;
    final ytId = YoutubePlayer.convertUrlToId(url);
    if (ytId != null && ytId.isNotEmpty) {
      cleanOriginalUrl = "https://www.youtube.com/watch?v=$ytId";
    }

    LinkModel activePlayLink = LinkModel(
      id: 'url_play_${DateTime.now().millisecondsSinceEpoch}',
      userId: user.uid,
      userName: user.displayName.isNotEmpty ? user.displayName : 'Guest User',
      userAvatar: user.photoUrl,
      title: _cleanUrlForTitle(cleanOriginalUrl),
      originalUrl: cleanOriginalUrl,
      isPublic: false,
      createdAt: DateTime.now(),
    );

    // Fast pre-flight extraction (up to 3s) so stream URL, title & thumb are ready
    final bool isDirect = VideoPlayerScreen.isDirectMediaUrl(cleanOriginalUrl);
    final bool isYt = cleanOriginalUrl.contains('youtube.com') || cleanOriginalUrl.contains('youtu.be');

    ExtractionResult? preExtraction;
    if (!isDirect && !isYt) {
      try {
        preExtraction = await UrlExtractorService.extractMediaUrl(cleanOriginalUrl)
            .timeout(const Duration(seconds: 8));
        if (preExtraction.success) {
          final validMp4 = (preExtraction.extractedMp4Url != null &&
                  preExtraction.extractedMp4Url!.isNotEmpty &&
                  UrlExtractorService.shouldSaveExtractedUrl(preExtraction.extractedMp4Url!))
              ? preExtraction.extractedMp4Url
              : null;
          activePlayLink = activePlayLink.copyWith(
            title: (preExtraction.title != null && preExtraction.title!.isNotEmpty)
                ? preExtraction.title
                : activePlayLink.title,
            thumbnailUrl: preExtraction.thumbnailUrl ?? '',
            extractedMp4Url: validMp4,
            category: preExtraction.category ?? 'Play History',
          );
        }
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() => _isLoading = false);

    // Launch player with populated stream link (isTempPlayback: true ensures NO database writes)
    Navigator.push(
      context,
      VideoPlayerScreen.route(link: activePlayLink, isTempPlayback: true),
    ).then((_) {
      if (mounted) _loadRecentStreamItems();
    });
  }

  /// Explicit Save Action — ALWAYS saves as PRIVATE (isPublic: false) by default
  Future<void> _saveUrlToLibrary([String? overrideUrl]) async {
    final rawInput = overrideUrl ?? _urlController.text.trim();
    if (rawInput.isEmpty) {
      setState(() => _errorMessage = "Please paste or enter a video URL first.");
      return;
    }

    final url = _extractUrl(rawInput) ?? rawInput;
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      setState(() =>
          _errorMessage = "Invalid URL. Make sure it starts with https://");
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    _focusNode.unfocus();

    try {
      final duplicateMatch = await DuplicateDetectorService.detectDuplicate(
        context,
        url,
      );

      if (duplicateMatch != null && mounted) {
        final proceed = await DuplicateVideoDialog.show(
          context,
          match: duplicateMatch,
          inputUrl: url,
        );
        if (!proceed) {
          setState(() => _isSaving = false);
          return;
        }
      }

      if (!mounted) return;
      final user = context.read<AuthProvider>().userModel;
      final linkProvider = context.read<LinkProvider>();

      final extraction = await UrlExtractorService.extractMediaUrl(url);

      final validMp4 = (extraction.extractedMp4Url != null &&
              extraction.extractedMp4Url!.isNotEmpty &&
              UrlExtractorService.shouldSaveExtractedUrl(extraction.extractedMp4Url!))
          ? extraction.extractedMp4Url
          : null;

      final newLink = LinkModel(
        id: 'saved_url_${DateTime.now().millisecondsSinceEpoch}',
        userId: user.uid,
        userName: user.displayName,
        userAvatar: user.photoUrl,
        title: (extraction.title != null && extraction.title!.isNotEmpty)
            ? extraction.title!
            : _cleanUrlForTitle(url),
        originalUrl: url,
        extractedMp4Url: validMp4,
        thumbnailUrl: extraction.thumbnailUrl ?? '',
        category: extraction.category ?? "Other",
        isPublic: false, // Default: ALWAYS Private
        createdAt: DateTime.now(),
      );

      final success = await linkProvider.addLink(newLink);

      // Save to recent stream list
      _addRecentStreamItem(
        url,
        title: newLink.title,
        thumbnailUrl: newLink.thumbnailUrl,
        category: newLink.category,
      );

      if (!mounted) return;
      setState(() => _isSaving = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success
                ? "🔒 Saved to your Private Library!"
                : "❌ Failed to save link. Please try again.",
          ),
          backgroundColor: success ? AppColors.success : AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
    }
  }

  String _cleanUrlForTitle(String url) {
    try {
      final uri = Uri.parse(url);
      return uri.host.replaceAll('www.', '');
    } catch (_) {
      return 'Video Playback';
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null && data!.text!.isNotEmpty) {
      setState(() {
        _urlController.text = data.text!.trim();
        _errorMessage = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          // 🌌 Ambient Glowing Backdrops
          Positioned(
            top: -90,
            left: -70,
            child: Container(
              width: 320,
              height: 320,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.primary.withValues(alpha: 0.3),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -110,
            right: -80,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.secondary.withValues(alpha: 0.22),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

          // 📱 Main Body
          SafeArea(
            child: Column(
              children: [
                // ── App Bar Header ──────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Row(
                    children: [
                      InkWell(
                        onTap: () => Navigator.pop(context),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.surfaceLight.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.glassBorder),
                          ),
                          child: Icon(
                            Icons.arrow_back_rounded,
                            color: AppColors.textPrimary,
                            size: 20,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Text(
                                  "Play Instant & Stream",
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: AppColors.secondary.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: AppColors.secondary.withValues(alpha: 0.4)),
                                  ),
                                  child: Text(
                                    "INSTANT",
                                    style: TextStyle(
                                      color: AppColors.secondary,
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              "Paste any video link to play or save privately",
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ── Hero Animated Banner ───────────────────────────
                        Center(
                          child: AnimatedBuilder(
                            animation: _pulseAnimation,
                            builder: (context, child) => Transform.scale(
                              scale: _pulseAnimation.value,
                              child: child,
                            ),
                            child: Image.asset(
                              'assets/images/image.png',
                              width: 88,
                              height: 88,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),

                        const SizedBox(height: 20),

                        // ── URL Input Card ─────────────────────────────────
                        ClipRRect(
                          borderRadius: BorderRadius.circular(22),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                            child: Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: AppColors.cardBg.withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(
                                  color: AppColors.primaryLight.withValues(alpha: 0.4),
                                  width: 1.2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.35),
                                    blurRadius: 24,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(Icons.link_rounded,
                                          color: AppColors.secondary, size: 20),
                                      const SizedBox(width: 8),
                                      Text(
                                        "Enter Stream URL",
                                        style: TextStyle(
                                          color: AppColors.textPrimary,
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const Spacer(),
                                      // 1-Tap Paste Button
                                      ElevatedButton.icon(
                                        onPressed: _pasteFromClipboard,
                                        icon: const Icon(Icons.content_paste_rounded, size: 13),
                                        label: const Text("Paste"),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppColors.secondary.withValues(alpha: 0.18),
                                          foregroundColor: AppColors.secondary,
                                          elevation: 0,
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          minimumSize: Size.zero,
                                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(10),
                                            side: BorderSide(
                                              color: AppColors.secondary.withValues(alpha: 0.4),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),

                                  // Text Field
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    decoration: BoxDecoration(
                                      color: AppColors.background.withValues(alpha: 0.7),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: _errorMessage != null
                                            ? AppColors.danger.withValues(alpha: 0.7)
                                            : AppColors.glassBorder,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: _urlController,
                                            focusNode: _focusNode,
                                            style: TextStyle(
                                              color: AppColors.textPrimary,
                                              fontSize: 13.5,
                                            ),
                                            decoration: InputDecoration(
                                              hintText: "https://youtube.com/... or mp4/eporner link",
                                              hintStyle: TextStyle(
                                                color: AppColors.textMuted,
                                                fontSize: 13,
                                              ),
                                              border: InputBorder.none,
                                              contentPadding: EdgeInsets.symmetric(
                                                  horizontal: 16, vertical: 14),
                                            ),
                                            keyboardType: TextInputType.url,
                                            textInputAction: TextInputAction.go,
                                            onSubmitted: (_) => _playUrl(),
                                            onChanged: (_) {
                                              if (_errorMessage != null) {
                                                setState(() => _errorMessage = null);
                                              }
                                            },
                                          ),
                                        ),
                                        if (_urlController.text.isNotEmpty)
                                          IconButton(
                                            icon: Icon(Icons.clear_rounded,
                                                color: AppColors.textMuted, size: 18),
                                            onPressed: () => setState(() {
                                              _urlController.clear();
                                              _errorMessage = null;
                                            }),
                                          ),
                                      ],
                                    ),
                                  ),

                                  // Error message
                                  if (_errorMessage != null) ...[
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Icon(Icons.error_outline_rounded,
                                            color: AppColors.danger, size: 14),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            _errorMessage!,
                                            style: TextStyle(
                                              color: AppColors.danger,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],

                                  const SizedBox(height: 16),

                                  // 🔘 Action Buttons Row: [Play Instant] & [Save Link (Private)]
                                  Row(
                                    children: [
                                      // 1. Instant Play Button
                                      Expanded(
                                        flex: 6,
                                        child: ElevatedButton.icon(
                                          onPressed: _isLoading ? null : () => _playUrl(),
                                          icon: _isLoading
                                              ? const SizedBox(
                                                  width: 18,
                                                  height: 18,
                                                  child: CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                    color: Colors.white,
                                                  ),
                                                )
                                              : const Icon(Icons.play_arrow_rounded, size: 22),
                                          label: Text(
                                            _isLoading ? "Buffering..." : "Play Instant",
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: AppColors.primary,
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(vertical: 14),
                                            shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(14),
                                            ),
                                            elevation: 4,
                                            shadowColor: AppColors.primary.withValues(alpha: 0.4),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),

                                      // 2. Private Save Button
                                      Expanded(
                                        flex: 5,
                                        child: OutlinedButton.icon(
                                          onPressed: _isSaving ? null : () => _saveUrlToLibrary(),
                                          icon: _isSaving
                                              ? SizedBox(
                                                  width: 16,
                                                  height: 16,
                                                  child: CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                    color: AppColors.secondary,
                                                  ),
                                                )
                                              : const Icon(Icons.lock_outline_rounded, size: 18),
                                          label: Text(
                                            _isSaving ? "Saving..." : "Save Private",
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: AppColors.secondary,
                                            side: BorderSide(
                                              color: AppColors.secondary.withValues(alpha: 0.6),
                                            ),
                                            padding: const EdgeInsets.symmetric(vertical: 14),
                                            shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(14),
                                            ),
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

                        const SizedBox(height: 20),

                        // ── Supported Sources Grid ─────────────────────────
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.surface.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.glassBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.video_library_rounded,
                                      color: AppColors.secondary, size: 16),
                                  SizedBox(width: 6),
                                  Text(
                                    "Supported Formats",
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  _buildFormatChip("YouTube", Icons.play_circle_filled, Colors.red),
                                  _buildFormatChip("Instagram / Reels", Icons.camera_alt_rounded, const Color(0xFFE1306C)),
                                  _buildFormatChip("MP4 / M3U8", Icons.movie_rounded, AppColors.success),
                                  _buildFormatChip("Eporner / 18+", Icons.explicit_rounded, AppColors.warningYellow),
                                  _buildFormatChip("Live IPTV", Icons.live_tv_rounded, const Color(0xFFEC4899)),
                                ],
                              ),
                            ],
                          ),
                        ),

                        // ── Dedicated Play Instant & Stream History ─────────
                        const SizedBox(height: 24),
                        Row(
                          children: [
                            Icon(Icons.history_toggle_off_rounded, color: AppColors.secondary, size: 20),
                            const SizedBox(width: 8),
                            Text(
                              "Play Instant & Stream History",
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 14.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.secondary.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppColors.secondary.withValues(alpha: 0.3)),
                              ),
                              child: Text(
                                "${_recentItems.length}",
                                style: TextStyle(
                                  color: AppColors.secondary,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const Spacer(),
                            if (_recentItems.isNotEmpty)
                              TextButton(
                                onPressed: _confirmClearAllHistory,
                                child: Text("Clear All", style: TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
                              ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 2, bottom: 12),
                          child: Row(
                            children: [
                              Icon(Icons.phone_android_rounded, size: 12, color: AppColors.primaryLight),
                              const SizedBox(width: 4),
                              Text(
                                "Stored locally on phone • Zero database sync",
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),

                        if (_recentItems.isEmpty)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                            margin: const EdgeInsets.only(bottom: 20),
                            decoration: BoxDecoration(
                              color: AppColors.surface.withValues(alpha: 0.4),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.glassBorder),
                            ),
                            child: Column(
                              children: [
                                Icon(Icons.history_rounded, size: 34, color: AppColors.textMuted.withValues(alpha: 0.5)),
                                const SizedBox(height: 8),
                                Text(
                                  "No Stream History Yet",
                                  style: TextStyle(color: AppColors.textPrimary, fontSize: 13, fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  "Videos played via 'Play Instant' will stay safely in your phone's storage only.",
                                  style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          )
                        else
                          ..._recentItems.map((item) => _buildRecentStreamCard(item)),

                        const SizedBox(height: 30),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentStreamCard(RecentStreamItem item) {
    final hostName = _cleanUrlForTitle(item.url);
    final hasProgress = item.watchProgressPercentage > 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.glassBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _playUrl(item.url),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                // 16:9 Thumbnail Image Preview with Watch Progress Bar
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 130,
                    height: 74,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: Container(
                            color: const Color(0xFF222222),
                            child: item.thumbnailUrl.isNotEmpty
                                ? Image.network(
                                    item.thumbnailUrl,
                                    fit: BoxFit.cover,
                                    errorBuilder: (context, error, stackTrace) =>
                                        _buildFallbackThumbIcon(item.category),
                                  )
                                : _buildFallbackThumbIcon(item.category),
                          ),
                        ),
                        if (hasProgress)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: LinearProgressIndicator(
                              value: item.watchProgressPercentage / 100.0,
                              minHeight: 3.5,
                              backgroundColor: Colors.black54,
                              valueColor: const AlwaysStoppedAnimation<Color>(Colors.redAccent),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),

                // 📝 Title, Category Tag, Host & Relative Time
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        hostName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.6),
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Text(
                            item.relativeTimeString,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.45),
                              fontSize: 10.5,
                            ),
                          ),
                          Text(
                            " • ",
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.45),
                              fontSize: 10.5,
                            ),
                          ),
                          Flexible(
                            child: Text(
                              item.category,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.45),
                                fontSize: 10.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // 🔘 Action Buttons: 3 dot menu
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert_rounded, color: Colors.white54, size: 20),
                  color: AppColors.surfaceLight,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  onSelected: (value) async {
                    if (value == 'delete') {
                      await RecentStreamService.deleteStreamItem(item.url);
                      if (mounted) _loadRecentStreamItems();
                    } else if (value == 'save') {
                      _saveUrlToLibrary(item.url);
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'save',
                      child: Row(
                        children: [
                          Icon(Icons.bookmark_add_outlined, color: AppColors.textPrimary, size: 18),
                          const SizedBox(width: 8),
                          Text("Save to Private", style: TextStyle(color: AppColors.textPrimary, fontSize: 13)),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline_rounded, color: AppColors.danger, size: 18),
                          const SizedBox(width: 8),
                          Text("Remove from history", style: TextStyle(color: AppColors.danger, fontSize: 13)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFallbackThumbIcon(String category) {
    IconData icon = Icons.movie_outlined;
    if (category.contains("YouTube")) icon = Icons.play_circle_filled;
    if (category.contains("18+")) icon = Icons.explicit_rounded;

    return Center(
      child: Icon(icon, color: AppColors.primaryLight.withValues(alpha: 0.7), size: 26),
    );
  }

  Widget _buildFormatChip(String label, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 5),
          Text(
            label,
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
}