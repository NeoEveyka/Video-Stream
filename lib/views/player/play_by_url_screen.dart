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
import '../../utils/string_utils.dart';
import '../../widgets/duplicate_video_dialog.dart';
import '../../widgets/fast_network_image.dart';
import '../../widgets/cnevoz_brand_header.dart';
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

  // Filter & Search state for History
  String _historyFilter = 'All'; // 'All', 'YouTube', 'Direct', 'Other'
  String _historySearchQuery = '';
  final TextEditingController _historySearchController = TextEditingController();
  bool _isHistorySearchVisible = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.92, end: 1.05).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _urlController.addListener(() {
      if (mounted) setState(() {});
    });

    _historySearchController.addListener(() {
      final q = _historySearchController.text.trim().toLowerCase();
      if (_historySearchQuery != q) {
        setState(() => _historySearchQuery = q);
      }
    });

    _loadRecentStreamItems();
  }

  @override
  void dispose() {
    _urlController.dispose();
    _historySearchController.dispose();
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

    final cleanTitle = (title != null && title.isNotEmpty) ? StringUtils.cleanMediaTitle(title) : _cleanUrlForTitle(url);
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
            ? StringUtils.cleanMediaTitle(extraction.title!)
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
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: AppColors.glassBorder),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.delete_sweep_rounded, color: AppColors.danger, size: 18),
            ),
            const SizedBox(width: 10),
            Text(
              "Clear History?",
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Text(
          "Remove all stream history saved on this phone? This cannot be undone.",
          style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text("Cancel", style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Clear All", style: TextStyle(fontSize: 12.5)),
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

  /// Direct Temporary Playback — Auto-Saves to recent items, zero Firestore writes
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

    // Fast pre-flight extraction (up to 8s) so stream URL, title & thumb are ready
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
    HapticFeedback.lightImpact();
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isNotEmpty) {
      setState(() {
        _urlController.text = text;
        _errorMessage = null;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Icon(Icons.check_circle_rounded, color: AppColors.success, size: 16),
                const SizedBox(width: 8),
                const Text("Link pasted from clipboard", style: TextStyle(fontSize: 12)),
              ],
            ),
            backgroundColor: AppColors.surfaceLight,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(milliseconds: 1200),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
        );
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text("Clipboard is empty", style: TextStyle(fontSize: 12)),
            backgroundColor: AppColors.surfaceLight,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(milliseconds: 1000),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
        );
      }
    }
  }

  /// Detected Protocol Details based on user input
  Map<String, dynamic>? _detectUrlProtocol(String url) {
    final lower = url.toLowerCase().trim();
    if (lower.isEmpty) return null;
    if (lower.contains('youtube.com') || lower.contains('youtu.be')) {
      return {
        'label': 'YouTube Stream',
        'icon': Icons.play_circle_filled_rounded,
        'color': Colors.redAccent,
        'badge': 'YOUTUBE',
      };
    } else if (lower.contains('instagram.com')) {
      return {
        'label': 'Instagram Reel / Media',
        'icon': Icons.camera_alt_rounded,
        'color': const Color(0xFFE1306C),
        'badge': 'INSTAGRAM',
      };
    } else if (lower.contains('.m3u8') || lower.contains('.m3u')) {
      return {
        'label': 'HLS / M3U8 Live Stream',
        'icon': Icons.live_tv_rounded,
        'color': Colors.cyanAccent,
        'badge': 'HLS STREAM',
      };
    } else if (lower.contains('.mp4') || lower.contains('.mkv') || lower.contains('.webm') || lower.contains('.mov')) {
      return {
        'label': 'Direct Video File',
        'icon': Icons.movie_filter_rounded,
        'color': AppColors.success,
        'badge': 'DIRECT MP4',
      };
    } else if (lower.contains('eporner') || lower.contains('pornhub') || lower.contains('xvideos')) {
      return {
        'label': 'Adult Web Stream',
        'icon': Icons.explicit_rounded,
        'color': AppColors.warningYellow,
        'badge': '18+ ADULT',
      };
    } else if (lower.startsWith('http://') || lower.startsWith('https://')) {
      return {
        'label': 'Web Media URL',
        'icon': Icons.language_rounded,
        'color': AppColors.secondary,
        'badge': 'WEB URL',
      };
    }
    return null;
  }

  void _showInfoDialog() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 22),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            border: Border.all(color: AppColors.glassBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 3.5,
                  decoration: BoxDecoration(
                    color: AppColors.textMuted.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(Icons.bolt_rounded, color: AppColors.primary, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    "About Instant Stream",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _buildInfoRow(
                icon: Icons.play_arrow_rounded,
                title: "Play Instant",
                desc: "Streams video directly in the native player without adding anything to the cloud database.",
                color: AppColors.primary,
              ),
              const SizedBox(height: 10),
              _buildInfoRow(
                icon: Icons.lock_outline_rounded,
                title: "Save to Private Library",
                desc: "Stores link securely in your private cloud account so only you can access it across devices.",
                color: AppColors.secondary,
              ),
              const SizedBox(height: 10),
              _buildInfoRow(
                icon: Icons.phone_android_rounded,
                title: "Local Phone History",
                desc: "Recent plays are saved strictly on this phone's internal storage for 1-tap replay.",
                color: AppColors.success,
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const Text("Got it", style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String title,
    required String desc,
    required Color color,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 2),
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 13),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 1.5),
              Text(
                desc,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 11.5,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showFormatSheet(String name, String details, IconData icon, Color color) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            border: Border.all(color: AppColors.glassBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: color, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          "Streaming Protocol Info",
                          style: TextStyle(color: AppColors.textMuted, fontSize: 10.5),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: AppColors.textMuted, size: 18),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                details,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _focusNode.requestFocus();
                  },
                  icon: const Icon(Icons.paste_rounded, size: 14),
                  label: Text("Enter $name URL", style: const TextStyle(fontSize: 12.5)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: color.withValues(alpha: 0.18),
                    foregroundColor: color,
                    elevation: 0,
                    side: BorderSide(color: color.withValues(alpha: 0.35)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<RecentStreamItem> get _filteredHistoryItems {
    var list = _recentItems;
    if (_historyFilter == 'YouTube') {
      list = list.where((i) => i.category.contains('YouTube') || i.url.contains('youtu')).toList();
    } else if (_historyFilter == 'Direct') {
      final terms = ['.mp4', '.m3u8', '.m3u', '.mkv', '.webm'];
      list = list.where((i) => terms.any((t) => i.url.toLowerCase().contains(t))).toList();
    } else if (_historyFilter == 'Other') {
      list = list.where((i) => !i.category.contains('YouTube') && !i.url.contains('youtu')).toList();
    }

    if (_historySearchQuery.isNotEmpty) {
      list = list.where((i) {
        return i.title.toLowerCase().contains(_historySearchQuery) ||
            i.url.toLowerCase().contains(_historySearchQuery) ||
            i.category.toLowerCase().contains(_historySearchQuery);
      }).toList();
    }

    return list;
  }

  @override
  Widget build(BuildContext context) {
    final protocol = _detectUrlProtocol(_urlController.text);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          // 🌌 Ambient Glowing Radial Backdrops
          Positioned(
            top: -80,
            left: -60,
            child: IgnorePointer(
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.primary.withValues(alpha: 0.22),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -90,
            right: -60,
            child: IgnorePointer(
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.secondary.withValues(alpha: 0.16),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),

          // 📱 Main Structured Compact Layout
          SafeArea(
            child: Column(
              children: [
                // ── Top Navigation Bar Header ─────────────────────────────
                _buildTopAppBar(),

                // ── Structured Scroll Body ────────────────────────────────
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final screenWidth = constraints.maxWidth;
                      final hPadding = screenWidth < 360
                          ? 10.0
                          : (screenWidth < 600 ? 14.0 : 20.0);

                      return Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 620),
                          child: SingleChildScrollView(
                            physics: const BouncingScrollPhysics(),
                            padding: EdgeInsets.symmetric(horizontal: hPadding, vertical: 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // ── Compact Engine Status Strip ───────────────
                                _buildCompactEngineStrip(),

                                const SizedBox(height: 12),

                                // ── Step 01: Stream Console Card ──────────────
                                _buildStreamConsoleCard(screenWidth, protocol),

                                const SizedBox(height: 12),

                                // ── Step 02: Supported Formats Grid ───────────
                                _buildSupportedFormatsCard(),

                                const SizedBox(height: 14),

                                // ── Step 03: Stream History ───────────────────
                                _buildHistorySection(screenWidth),

                                const SizedBox(height: 24),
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
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════════
  // ── SUB-COMPONENTS & SYSTEMATIC SECTIONS (COMPACT DESIGN) ─────────────────
  // ══════════════════════════════════════════════════════════════════════════════

  /// Compact Top App Bar
  Widget _buildTopAppBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
      decoration: BoxDecoration(
        color: AppColors.background.withValues(alpha: 0.85),
        border: Border(
          bottom: BorderSide(color: AppColors.glassBorder.withValues(alpha: 0.5)),
        ),
      ),
      child: Row(
        children: [
          // Back button
          InkWell(
            onTap: () => Navigator.pop(context),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: AppColors.surfaceLight.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: Icon(
                Icons.arrow_back_rounded,
                color: AppColors.textPrimary,
                size: 18,
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Systematic CNEVOZ Brand Logo & Title
          Expanded(
            child: Row(
              children: [
                const CnevozLogoIcon(size: 34, useBadge: true),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              "Play Instant",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(
                                color: AppColors.primary.withValues(alpha: 0.4),
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              "STREAM",
                              style: TextStyle(
                                color: AppColors.primary,
                                fontSize: 8.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        "Zero cloud sync • Direct local buffer",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Info / Help button
          IconButton(
            onPressed: _showInfoDialog,
            icon: Icon(Icons.info_outline_rounded, color: AppColors.textMuted, size: 19),
            tooltip: "About",
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
        ],
      ),
    );
  }

  /// Compact Engine Status Strip
  Widget _buildCompactEngineStrip() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.cardBg.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.glassBorder.withValues(alpha: 0.7)),
          ),
          child: Row(
            children: [
              // Systematic CNEVOZ Brand Logo Badge
              AnimatedBuilder(
                animation: _pulseAnimation,
                builder: (context, child) => Transform.scale(
                  scale: _pulseAnimation.value,
                  child: child,
                ),
                child: const CnevozLogoIcon(size: 34, useBadge: true),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      "Direct Stream Engine",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        _buildCompactPill("100% Private", AppColors.success),
                        const SizedBox(width: 5),
                        _buildCompactPill("Direct Buffer", AppColors.primaryLight),
                        const SizedBox(width: 5),
                        _buildCompactPill("No Cloud Sync", AppColors.secondary),
                      ],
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

  Widget _buildCompactPill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 8.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  /// Step 01: Stream Console Input Box (Compact & Structured)
  Widget _buildStreamConsoleCard(double screenWidth, Map<String, dynamic>? protocol) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: AppColors.cardBg.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _errorMessage != null
                  ? AppColors.danger.withValues(alpha: 0.6)
                  : AppColors.primaryLight.withValues(alpha: 0.3),
              width: 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Row: Section indicator + Paste button
              Row(
                children: [
                  _buildSectionBadge("01"),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "STREAM CONSOLE",
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                        Text(
                          "Paste video or stream link to begin",
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Compact Paste Button with dynamic primary tint
                  ElevatedButton.icon(
                    onPressed: _pasteFromClipboard,
                    icon: const Icon(Icons.content_paste_rounded, size: 12),
                    label: const Text("Paste", style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary.withValues(alpha: 0.16),
                      foregroundColor: AppColors.primaryLight,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(
                          color: AppColors.primary.withValues(alpha: 0.4),
                          width: 0.8,
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),

              // Compact Text Field Box
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                decoration: BoxDecoration(
                  color: AppColors.background.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: _errorMessage != null
                        ? AppColors.danger.withValues(alpha: 0.8)
                        : (_focusNode.hasFocus
                            ? AppColors.primary.withValues(alpha: 0.8)
                            : AppColors.glassBorder),
                    width: _focusNode.hasFocus ? 1.3 : 0.9,
                  ),
                ),
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 10, right: 4),
                      child: Icon(
                        Icons.link_rounded,
                        color: protocol != null
                            ? protocol['color'] as Color
                            : AppColors.textMuted,
                        size: 17,
                      ),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _urlController,
                        focusNode: _focusNode,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 12.5,
                        ),
                        decoration: InputDecoration(
                          hintText: "Paste YouTube, Reels, MP4, M3U8, or Web link...",
                          hintStyle: TextStyle(
                            color: AppColors.textMuted.withValues(alpha: 0.55),
                            fontSize: 11.5,
                          ),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(vertical: 10),
                          isDense: true,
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
                        icon: Icon(Icons.close_rounded, color: AppColors.textMuted, size: 15),
                        onPressed: () {
                          setState(() {
                            _urlController.clear();
                            _errorMessage = null;
                          });
                        },
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ),

              // Live Protocol Detection Pill
              if (protocol != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: (protocol['color'] as Color).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: (protocol['color'] as Color).withValues(alpha: 0.3),
                          width: 0.7,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(protocol['icon'] as IconData, size: 10, color: protocol['color'] as Color),
                          const SizedBox(width: 3.5),
                          Text(
                            protocol['badge'] as String,
                            style: TextStyle(
                              color: protocol['color'] as Color,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        protocol['label'] as String,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 10.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ],

              // Error Feedback Pill
              if (_errorMessage != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline_rounded, color: AppColors.danger, size: 13),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(
                            color: AppColors.danger,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 12),

              // Action Buttons: Play Instant & Save Private
              _buildConsoleActionButtons(screenWidth),
            ],
          ),
        ),
      ),
    );
  }

  /// Compact Action Buttons
  Widget _buildConsoleActionButtons(double screenWidth) {
    final isNarrow = screenWidth < 340;

    final playButton = Container(
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.38),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: _isLoading ? null : () => _playUrl(),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_isLoading)
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                else
                  const Icon(Icons.play_arrow_rounded, size: 20, color: Colors.white),
                const SizedBox(width: 7),
                Text(
                  _isLoading ? "Buffering..." : "Play Instant",
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final saveButton = Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceLight.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.35),
          width: 1.0,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: _isSaving ? null : () => _saveUrlToLibrary(),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_isSaving)
                  SizedBox(
                    width: 13,
                    height: 13,
                    child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                  )
                else
                  Icon(Icons.lock_outline_rounded, size: 16, color: AppColors.primaryLight),
                const SizedBox(width: 6),
                Text(
                  _isSaving ? "Saving..." : "Save Private",
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryLight,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (isNarrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          playButton,
          const SizedBox(height: 8),
          saveButton,
        ],
      );
    }

    return Row(
      children: [
        Expanded(flex: 6, child: playButton),
        const SizedBox(width: 8),
        Expanded(flex: 5, child: saveButton),
      ],
    );
  }

  /// Step 02: Supported Protocols (Compact Grid)
  Widget _buildSupportedFormatsCard() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _buildSectionBadge("02"),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "SUPPORTED PROTOCOLS",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                    Text(
                      "Tap to view specification",
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 9.5,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.surfaceLight,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  "5 ENGINES",
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 8.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Compact Wrap of Interactive Chips
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _buildCompactFormatChip(
                label: "YouTube",
                icon: Icons.play_circle_filled_rounded,
                color: Colors.redAccent,
                description:
                    "Supports standard YouTube videos, YouTube Shorts, and live streams. Paste standard URL (youtube.com/watch?v=...) or short URL (youtu.be/...).",
              ),
              _buildCompactFormatChip(
                label: "Instagram",
                icon: Icons.camera_alt_rounded,
                color: const Color(0xFFE1306C),
                description:
                    "Supports Instagram Reels and public video posts. Paste direct share link (instagram.com/reel/...).",
              ),
              _buildCompactFormatChip(
                label: "MP4 / M3U8",
                icon: Icons.movie_filter_rounded,
                color: AppColors.success,
                description:
                    "Direct .mp4, .mkv, .webm video files and .m3u8 HLS playlists over HTTP/HTTPS with hardware acceleration.",
              ),
              _buildCompactFormatChip(
                label: "Eporner / 18+",
                icon: Icons.explicit_rounded,
                color: AppColors.warningYellow,
                description:
                    "Direct web streaming extraction from supported platforms with fast buffer and private playback.",
              ),
              _buildCompactFormatChip(
                label: "Live IPTV",
                icon: Icons.live_tv_rounded,
                color: const Color(0xFFEC4899),
                description:
                    "Stream live TV feeds from valid IPTV streams, TS chunks, and HLS manifests.",
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompactFormatChip({
    required String label,
    required IconData icon,
    required Color color,
    required String description,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showFormatSheet(label, description, icon, color),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4.5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withValues(alpha: 0.28), width: 0.8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 12.5),
              const SizedBox(width: 4.5),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Step 03: Play Instant & Stream History (Compact)
  Widget _buildHistorySection(double screenWidth) {
    final filtered = _filteredHistoryItems;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header Row: Badge 03 + Title + Clear All
        Row(
          children: [
            _buildSectionBadge("03"),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        "STREAM HISTORY",
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: AppColors.primary.withValues(alpha: 0.35),
                            width: 0.7,
                          ),
                        ),
                        child: Text(
                          "${_recentItems.length}",
                          style: TextStyle(
                            color: AppColors.primaryLight,
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    "Local phone storage • 0% database sync",
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
            if (_recentItems.isNotEmpty) ...[
              IconButton(
                icon: Icon(
                  _isHistorySearchVisible ? Icons.search_off_rounded : Icons.search_rounded,
                  color: AppColors.textMuted,
                  size: 18,
                ),
                tooltip: "Search",
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: () {
                  setState(() {
                    _isHistorySearchVisible = !_isHistorySearchVisible;
                    if (!_isHistorySearchVisible) {
                      _historySearchController.clear();
                      _historySearchQuery = '';
                    }
                  });
                },
              ),
              TextButton(
                onPressed: _confirmClearAllHistory,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                child: Text(
                  "Clear",
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.danger.withValues(alpha: 0.85),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),

        const SizedBox(height: 8),

        // Optional History Search Bar
        if (_isHistorySearchVisible) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: TextField(
              controller: _historySearchController,
              style: TextStyle(color: AppColors.textPrimary, fontSize: 12),
              decoration: InputDecoration(
                hintText: "Search history...",
                hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 11),
                prefixIcon: Icon(Icons.search_rounded, color: AppColors.textMuted, size: 15),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                suffixIcon: _historySearchController.text.isNotEmpty
                    ? IconButton(
                        icon: Icon(Icons.clear_rounded, color: AppColors.textMuted, size: 14),
                        onPressed: () => _historySearchController.clear(),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                      )
                    : null,
              ),
            ),
          ),
        ],

        // Category Filter Pills if more than 3 items
        if (_recentItems.length >= 3) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                _buildCompactFilterChip("All"),
                _buildCompactFilterChip("YouTube"),
                _buildCompactFilterChip("Direct"),
                _buildCompactFilterChip("Other"),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],

        // Content: Empty State vs Compact Cards
        if (_recentItems.isEmpty)
          _buildEmptyHistoryState()
        else if (filtered.isEmpty)
          _buildNoMatchingFilterState()
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filtered.length,
            itemBuilder: (context, index) => _buildCompactRecentStreamCard(filtered[index], screenWidth),
          ),
      ],
    );
  }

  Widget _buildCompactFilterChip(String label) {
    final isSelected = _historyFilter == label;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            color: isSelected ? Colors.white : AppColors.textMuted,
          ),
        ),
        selected: isSelected,
        selectedColor: AppColors.primary,
        backgroundColor: AppColors.surface,
        side: BorderSide(
          color: isSelected ? AppColors.primary : AppColors.glassBorder,
          width: 0.7,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
        visualDensity: VisualDensity.compact,
        onSelected: (val) {
          if (val) setState(() => _historyFilter = label);
        },
      ),
    );
  }

  /// Compact Empty History State
  Widget _buildEmptyHistoryState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Column(
        children: [
          const CnevozLogoIcon(size: 36, useBadge: true),
          const SizedBox(height: 6),
          Text(
            "No Stream History Yet",
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            "Videos played via 'Play Instant' stay strictly inside phone memory.",
            style: TextStyle(color: AppColors.textMuted, fontSize: 10.5),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  /// No results matching search/filter
  Widget _buildNoMatchingFilterState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Center(
        child: Text(
          "No history matching '$_historySearchQuery'",
          style: TextStyle(color: AppColors.textMuted, fontSize: 11),
        ),
      ),
    );
  }

  /// Compact Recent Stream Card
  Widget _buildCompactRecentStreamCard(RecentStreamItem item, double screenWidth) {
    final hostName = _cleanUrlForTitle(item.url);
    final hasProgress = item.watchProgressPercentage > 0;

    // Compact thumbnail sizing (80px x 45px)
    const thumbWidth = 82.0;
    const thumbHeight = 48.0;

    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _playUrl(item.url),
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Compact 16:9 Thumbnail
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: thumbWidth,
                    height: thumbHeight,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: FastNetworkImage(
                            imageUrl: item.thumbnailUrl,
                            videoUrl: item.url,
                            fit: BoxFit.cover,
                            borderRadius: BorderRadius.circular(8),
                            customPlaceholder: Container(
                              color: const Color(0xFF222222),
                              child: _buildFallbackThumbIcon(item.category),
                            ),
                          ),
                        ),
                        // Dark scrim overlay
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: 0.5),
                                ],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                            ),
                          ),
                        ),
                        // Tiny Play icon
                        Center(
                          child: Container(
                            padding: const EdgeInsets.all(3.5),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 12),
                          ),
                        ),
                        // Watch progress bar
                        if (hasProgress)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: LinearProgressIndicator(
                              value: item.watchProgressPercentage / 100.0,
                              minHeight: 2.5,
                              backgroundColor: Colors.black54,
                              valueColor: const AlwaysStoppedAnimation<Color>(Colors.redAccent),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 9),

                // Title, Host & Time
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(Icons.language_rounded, size: 9, color: AppColors.textMuted),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              hostName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 9.5,
                              ),
                            ),
                          ),
                          Text(
                            " • ",
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.4),
                              fontSize: 9.5,
                            ),
                          ),
                          Text(
                            item.relativeTimeString,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.45),
                              fontSize: 9.5,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // 3 Dot Menu
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert_rounded, color: Colors.white54, size: 17),
                  color: AppColors.surfaceLight,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  onSelected: (value) async {
                    if (value == 'play') {
                      _playUrl(item.url);
                    } else if (value == 'copy') {
                      await Clipboard.setData(ClipboardData(text: item.url));
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text("Stream URL copied", style: TextStyle(fontSize: 12)),
                            behavior: SnackBarBehavior.floating,
                            duration: Duration(milliseconds: 1000),
                          ),
                        );
                      }
                    } else if (value == 'save') {
                      _saveUrlToLibrary(item.url);
                    } else if (value == 'delete') {
                      await RecentStreamService.deleteStreamItem(item.url);
                      if (mounted) _loadRecentStreamItems();
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'play',
                      child: Row(
                        children: [
                          Icon(Icons.play_circle_outline_rounded, color: AppColors.primaryLight, size: 16),
                          const SizedBox(width: 8),
                          Text("Play Now", style: TextStyle(color: AppColors.textPrimary, fontSize: 12)),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'copy',
                      child: Row(
                        children: [
                          Icon(Icons.copy_rounded, color: AppColors.textPrimary, size: 16),
                          const SizedBox(width: 8),
                          Text("Copy Link", style: TextStyle(color: AppColors.textPrimary, fontSize: 12)),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'save',
                      child: Row(
                        children: [
                          Icon(Icons.bookmark_add_outlined, color: AppColors.secondary, size: 16),
                          const SizedBox(width: 8),
                          Text("Save Private", style: TextStyle(color: AppColors.textPrimary, fontSize: 12)),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline_rounded, color: AppColors.danger, size: 16),
                          const SizedBox(width: 8),
                          Text("Remove", style: TextStyle(color: AppColors.danger, fontSize: 12)),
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
      child: Icon(icon, color: AppColors.primaryLight.withValues(alpha: 0.7), size: 18),
    );
  }

  /// Compact Systematic Number Badge
  Widget _buildSectionBadge(String number) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.25),
            AppColors.primaryLight.withValues(alpha: 0.12),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.45),
          width: 0.9,
        ),
      ),
      child: Center(
        child: Text(
          number,
          style: TextStyle(
            color: AppColors.primaryLight,
            fontSize: 10,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.2,
          ),
        ),
      ),
    );
  }
}