import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path/path.dart' as p;
import '../../../models/direct_chat_message_model.dart';
import '../../../services/chat_local_storage_service.dart';
import '../../../services/domain_resolver_service.dart';

class ChatMediaItem {
  final String? messageId;
  final String? localFilePath;
  final String? mediaUrl;
  final String? caption;
  final String? senderName;
  final DateTime? timestamp;
  final String? thumbBase64;
  final bool isViewOnce;
  final int? viewDurationSeconds;
  final Uint8List? preloadedBytes;

  const ChatMediaItem({
    this.messageId,
    this.localFilePath,
    this.mediaUrl,
    this.caption,
    this.senderName,
    this.timestamp,
    this.thumbBase64,
    this.isViewOnce = false,
    this.viewDurationSeconds,
    this.preloadedBytes,
  });

  factory ChatMediaItem.fromMessage(DirectChatMessageModel message, {Uint8List? preloadedBytes}) {
    final extra = message.extraData;
    final isViewOnce = (extra?['isViewOnce'] == true) || (extra?['viewMode'] != null);
    final duration = (extra?['viewDurationSeconds'] as num?)?.toInt();

    return ChatMediaItem(
      messageId: message.id,
      localFilePath: message.localFilePath,
      mediaUrl: message.mediaUrl,
      caption: (message.text.isNotEmpty && message.text != '📷 Photo')
          ? message.text
          : (message.extraData?['caption'] as String?),
      senderName: message.senderName,
      timestamp: message.timestamp,
      thumbBase64: message.extraData?['thumb'] as String?,
      isViewOnce: isViewOnce,
      viewDurationSeconds: duration,
      preloadedBytes: preloadedBytes,
    );
  }
}

class ChatMediaViewerDialog extends StatefulWidget {
  final List<ChatMediaItem> items;
  final int initialIndex;
  final String title;
  final VoidCallback? onDismissEphemeral;

  const ChatMediaViewerDialog({
    super.key,
    required this.items,
    this.initialIndex = 0,
    this.title = 'Photo',
    this.onDismissEphemeral,
  });

  static void show(
    BuildContext context, {
    String? localFilePath,
    String? mediaUrl,
    String? caption,
    String? senderName,
    DateTime? timestamp,
    String? thumbBase64,
    Uint8List? preloadedBytes,
    List<DirectChatMessageModel>? messages,
    List<ChatMediaItem>? customItems,
    int initialIndex = 0,
    String title = 'Photo',
    VoidCallback? onDismissEphemeral,
  }) {
    List<ChatMediaItem> items = [];

    if (customItems != null && customItems.isNotEmpty) {
      items = customItems;
    } else if (messages != null && messages.isNotEmpty) {
      items = messages
          .map((m) => ChatMediaItem.fromMessage(m, preloadedBytes: preloadedBytes))
          .toList();
    } else {
      items = [
        ChatMediaItem(
          localFilePath: localFilePath,
          mediaUrl: mediaUrl,
          caption: caption,
          senderName: senderName,
          timestamp: timestamp,
          thumbBase64: thumbBase64,
          preloadedBytes: preloadedBytes,
        ),
      ];
    }

    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        fullscreenDialog: true,
        pageBuilder: (context, anim, secAnim) => ChatMediaViewerDialog(
          items: items,
          initialIndex: initialIndex.clamp(0, items.isEmpty ? 0 : items.length - 1),
          title: title,
          onDismissEphemeral: onDismissEphemeral,
        ),
        transitionsBuilder: (context, anim, secAnim, child) {
          return FadeTransition(opacity: anim, child: child);
        },
      ),
    );
  }

  @override
  State<ChatMediaViewerDialog> createState() => _ChatMediaViewerDialogState();
}

class _ChatMediaViewerDialogState extends State<ChatMediaViewerDialog> {
  late final PageController _pageController;
  late final ScrollController _thumbnailScrollController;
  late int _currentIndex;
  bool _showControls = true;

  // ⏱️ Ephemeral countdown state
  Timer? _ephemeralTimer;
  int _remainingSeconds = 0;
  bool _isEphemeralConsumed = false;

  // 🔒 In-memory bytes for view_once items (never written to disk)
  final Map<int, Uint8List?> _viewOnceInMemoryBytes = {};
  final Map<int, bool> _viewOnceLoading = {};
  final Map<int, String?> _viewOnceError = {};

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: _currentIndex);
    _thumbnailScrollController = ScrollController();

    // ⚡ Seed preloaded view_once bytes immediately into in-memory map
    for (int i = 0; i < widget.items.length; i++) {
      if (widget.items[i].preloadedBytes != null) {
        _viewOnceInMemoryBytes[i] = widget.items[i].preloadedBytes;
      }
    }

    _syncSecureScreen();
    _initEphemeralTimerForCurrentItem();
    // Pre-fetch view_once bytes in-memory immediately if not preloaded
    if (!_viewOnceInMemoryBytes.containsKey(_currentIndex)) {
      _prefetchViewOnceInMemory(_currentIndex);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToThumbnail(_currentIndex);
    });
  }

  /// 🔒 Fetch view_once image bytes into memory only — no disk write
  Future<void> _prefetchViewOnceInMemory(int index) async {
    if (index < 0 || index >= widget.items.length) return;
    final item = widget.items[index];
    if (!item.isViewOnce) return;
    if (_viewOnceInMemoryBytes.containsKey(index)) return; // already fetched

    setState(() {
      _viewOnceLoading[index] = true;
      _viewOnceError[index] = null;
    });

    try {
      Uint8List? bytes;
      if (item.mediaUrl != null && item.mediaUrl!.isNotEmpty) {
        final response = await http
            .get(Uri.parse(item.mediaUrl!),
                headers: const {
                  'User-Agent':
                      'Mozilla/5.0 (Linux; Android 11) AppleWebKit/537.36',
                  'Accept': 'image/*,*/*',
                })
            .timeout(const Duration(seconds: 30));
        if (response.statusCode == 200) {
          bytes = response.bodyBytes;
        } else {
          _viewOnceError[index] = 'Failed to load (${response.statusCode})';
        }
      } else if (item.localFilePath != null &&
          File(item.localFilePath!).existsSync()) {
        // Read local file into memory only — do not re-save
        bytes = await File(item.localFilePath!).readAsBytes();
      }

      if (mounted) {
        setState(() {
          _viewOnceInMemoryBytes[index] = bytes;
          _viewOnceLoading[index] = false;
        });
        if (index == _currentIndex && _ephemeralTimer == null) {
          _initEphemeralTimerForCurrentItem();
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _viewOnceLoading[index] = false;
          _viewOnceError[index] = 'Error: $e';
        });
      }
    }
  }

  /// 🗑️ Wipe all in-memory view_once bytes and evict from Flutter image cache
  void _clearViewOnceMemory() {
    for (final entry in _viewOnceInMemoryBytes.entries) {
      entry.value; // nullify reference
    }
    _viewOnceInMemoryBytes.clear();
    // Evict all cached network images for view_once URLs
    for (final item in widget.items) {
      if (item.isViewOnce && item.mediaUrl != null) {
        try {
          CachedNetworkImage.evictFromCache(item.mediaUrl!);
        } catch (_) {}
        try {
          final provider = NetworkImage(item.mediaUrl!);
          PaintingBinding.instance.imageCache.evict(provider);
        } catch (_) {}
      }
    }
    PaintingBinding.instance.imageCache.clearLiveImages();
  }

  void _syncSecureScreen() {
    if (widget.items.isEmpty) return;
    final item = widget.items[_currentIndex];
    if (item.isViewOnce) {
      _setNativeSecureScreen(true);
    }
  }

  Future<void> _setNativeSecureScreen(bool enable) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      const channel = MethodChannel('video.play.in.link_saver/media_scanner');
      await channel.invokeMethod('setSecureScreen', {'enabled': enable});
    } catch (e) {
      debugPrint("Native secure screen error: $e");
    }
  }

  void _initEphemeralTimerForCurrentItem() {
    _ephemeralTimer?.cancel();
    if (widget.items.isEmpty) return;
    final item = widget.items[_currentIndex];
    if (item.isViewOnce) {
      _setNativeSecureScreen(true);
      // ⏱️ Countdown only starts when bytes are loaded in memory and visible!
      if (!_viewOnceInMemoryBytes.containsKey(_currentIndex) ||
          _viewOnceInMemoryBytes[_currentIndex] == null) {
        return;
      }
      final duration = item.viewDurationSeconds;
      if (duration != null && duration > 0) {
        _remainingSeconds = duration;
        _ephemeralTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
          if (!mounted) {
            timer.cancel();
            return;
          }
          if (_remainingSeconds <= 1) {
            timer.cancel();
            _triggerEphemeralClose();
          } else {
            setState(() {
              _remainingSeconds--;
            });
          }
        });
      }
    }
  }

  void _triggerEphemeralClose() {
    if (_isEphemeralConsumed) return;
    _isEphemeralConsumed = true;
    _ephemeralTimer?.cancel();
    _setNativeSecureScreen(false);
    _clearViewOnceMemory();
    widget.onDismissEphemeral?.call();
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _ephemeralTimer?.cancel();
    _setNativeSecureScreen(false);
    _clearViewOnceMemory();
    // If viewing an ephemeral message and dialog is dismissed, consume it
    if (!_isEphemeralConsumed && widget.items.isNotEmpty) {
      final item = widget.items[_currentIndex];
      if (item.isViewOnce) {
        _isEphemeralConsumed = true;
        widget.onDismissEphemeral?.call();
      }
    }
    _pageController.dispose();
    _thumbnailScrollController.dispose();
    super.dispose();
  }

  void _scrollToThumbnail(int index) {
    if (!_thumbnailScrollController.hasClients) return;
    const itemWidth = 62.0; // 52 width + 10 margin
    final targetOffset = (index * itemWidth) -
        (MediaQuery.of(context).size.width / 2) +
        (itemWidth / 2);
    _thumbnailScrollController.animateTo(
      targetOffset.clamp(
          0.0, _thumbnailScrollController.position.maxScrollExtent),
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
  }

  void _toggleControls() {
    setState(() {
      _showControls = !_showControls;
    });
  }

  String _formatTimestamp(DateTime? dt) {
    if (dt == null) return '';
    final now = DateTime.now();
    final isToday =
        now.year == dt.year && now.month == dt.month && now.day == dt.day;
    final timeStr = DateFormat('h:mm a').format(dt);
    if (isToday) {
      return "today at $timeStr";
    }
    return "${DateFormat('MMM d').format(dt)} at $timeStr";
  }

  Future<void> _saveCurrentMediaToGallery(ChatMediaItem? item) async {
    if (item == null || item.isViewOnce) return;
    HapticFeedback.mediumImpact();

    try {
      Uint8List? bytes;
      String ext = '.jpg';
      DirectMessageType type = DirectMessageType.image;

      if (item.localFilePath != null && File(item.localFilePath!).existsSync()) {
        final f = File(item.localFilePath!);
        bytes = await f.readAsBytes();
        final rawExt = p.extension(item.localFilePath!).toLowerCase();
        if (rawExt.isNotEmpty) ext = rawExt;
        if (ext == '.mp4' || ext == '.mov' || ext == '.mkv' || ext == '.avi') {
          type = DirectMessageType.video;
        }
      } else if (item.mediaUrl != null && item.mediaUrl!.isNotEmpty) {
        final resp = await http
            .get(Uri.parse(item.mediaUrl!))
            .timeout(const Duration(seconds: 30));
        if (resp.statusCode == 200) {
          bytes = resp.bodyBytes;
          if (item.mediaUrl!.toLowerCase().contains('.mp4') ||
              item.mediaUrl!.toLowerCase().contains('.mov')) {
            ext = '.mp4';
            type = DirectMessageType.video;
          }
        }
      }

      if (bytes != null && bytes.isNotEmpty) {
        final fileName =
            "${type.name}_${DateTime.now().millisecondsSinceEpoch}$ext";
        final savedPath = await ChatLocalStorageService.saveFileToPublicGallery(
          bytes: bytes,
          fileName: fileName,
          type: type,
        );

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(savedPath != null
                  ? "💾 Saved to phone gallery"
                  : "💾 Saved to phone gallery"),
              backgroundColor: const Color(0xFF10B981),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("⚠️ Failed to load media to save"),
              backgroundColor: Color(0xFFEF4444),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error saving to gallery: $e"),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    }
  }

  Future<void> _shareMedia(ChatMediaItem? item) async {
    if (item == null) return;

    // View Once protection
    if (item.isViewOnce) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("🔒 View Once media can't be shared"),
            backgroundColor: Color(0xFFEF4444),
            duration: Duration(seconds: 2),
          ),
        );
      }
      return;
    }

    HapticFeedback.lightImpact();

    File? fileToShare;
    File? tempFileToDelete;

    try {
      if (mounted) {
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
                SizedBox(width: 12),
                Text("Preparing media to share..."),
              ],
            ),
            backgroundColor: Color(0xFF1E293B),
            duration: Duration(milliseconds: 1000),
          ),
        );
      }

      // 1. Check local file path first
      if (item.localFilePath != null && item.localFilePath!.isNotEmpty) {
        final local = File(item.localFilePath!);
        if (await local.exists()) {
          fileToShare = local;
        }
      }

      // 2. Check if mediaUrl is actually a local file path
      if (fileToShare == null && item.mediaUrl != null && item.mediaUrl!.isNotEmpty) {
        final url = item.mediaUrl!;
        if (url.startsWith('/data/') ||
            url.startsWith('/storage/') ||
            url.startsWith('file://')) {
          final local = File(url.replaceFirst('file://', ''));
          if (await local.exists()) {
            fileToShare = local;
          }
        }
      }

      // 3. If remote HTTP URL, check CacheManager or download
      if (fileToShare == null && item.mediaUrl != null && item.mediaUrl!.isNotEmpty) {
        final resolvedUrl = DomainResolverService.isHotPicUrl(item.mediaUrl!)
            ? DomainResolverService.buildHotPicFullUrl(item.mediaUrl!)
            : item.mediaUrl!;

        // Try DefaultCacheManager
        try {
          final fileInfo = await DefaultCacheManager().getFileFromCache(resolvedUrl);
          if (fileInfo != null && await fileInfo.file.exists()) {
            fileToShare = fileInfo.file;
          }
        } catch (_) {}

        // If not cached, download bytes
        if (fileToShare == null) {
          final resp = await http.get(Uri.parse(resolvedUrl)).timeout(const Duration(seconds: 25));
          if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
            final tempDir = await getTemporaryDirectory();
            final isVideo = resolvedUrl.toLowerCase().contains('.mp4') ||
                resolvedUrl.toLowerCase().contains('.mov');
            final ext = isVideo ? '.mp4' : '.jpg';
            final tempFile = File(p.join(
              tempDir.path,
              'share_${DateTime.now().millisecondsSinceEpoch}$ext',
            ));
            await tempFile.writeAsBytes(resp.bodyBytes);
            fileToShare = tempFile;
            tempFileToDelete = tempFile;
          }
        }
      }

      if (fileToShare != null && await fileToShare.exists()) {
        final isVideo = fileToShare.path.toLowerCase().endsWith('.mp4') ||
            fileToShare.path.toLowerCase().endsWith('.mov') ||
            fileToShare.path.toLowerCase().endsWith('.mkv');
        final mimeType = isVideo ? 'video/mp4' : 'image/jpeg';
        final fileName = isVideo
            ? 'VID_${item.messageId ?? DateTime.now().millisecondsSinceEpoch}.mp4'
            : 'IMG_${item.messageId ?? DateTime.now().millisecondsSinceEpoch}.jpg';

        final captionText = (item.caption != null &&
                item.caption!.trim().isNotEmpty &&
                item.caption != '📷 Photo' &&
                item.caption != '🎥 Video')
            ? item.caption!.trim()
            : null;

        final xFile = XFile(
          fileToShare.path,
          mimeType: mimeType,
          name: fileName,
        );

        if (!mounted) return;
        final box = context.findRenderObject() as RenderBox?;
        final origin = box != null
            ? (box.localToGlobal(Offset.zero) & box.size)
            : null;

        await SharePlus.instance.share(
          ShareParams(
            files: [xFile],
            text: captionText,
            sharePositionOrigin: origin,
          ),
        );
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("⚠️ Unable to load media for sharing"),
              backgroundColor: Color(0xFFEF4444),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Share error: $e"),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    } finally {
      if (tempFileToDelete != null) {
        Future.delayed(const Duration(seconds: 15), () async {
          try {
            if (await tempFileToDelete!.exists()) {
              await tempFileToDelete!.delete();
            }
          } catch (_) {}
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final currentItem = items.isNotEmpty ? items[_currentIndex] : null;
    final totalCount = items.length;

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          _triggerEphemeralClose();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Full Screen Interactive PageView
          GestureDetector(
            onTap: _toggleControls,
            child: PageView.builder(
              controller: _pageController,
              itemCount: items.length,
              physics: const BouncingScrollPhysics(),
              onPageChanged: (index) {
                setState(() {
                  _currentIndex = index;
                });
                _scrollToThumbnail(index);
                // 🔒 Prefetch view_once bytes if swiping to a new view_once page
                if (index < widget.items.length && widget.items[index].isViewOnce) {
                  _prefetchViewOnceInMemory(index);
                }
              },
              itemBuilder: (context, index) {
                final item = items[index];
                return _buildPhotoPage(item);
              },
            ),
          ),

          // 2. Telegram Top Header Bar
          AnimatedPositioned(
            duration: const Duration(milliseconds: 220),
            top: _showControls ? 0 : -100,
            left: 0,
            right: 0,
            child: Container(
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top + 4,
                bottom: 8,
                left: 6,
                right: 6,
              ),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.black.withValues(alpha: 0.85),
                    Colors.black.withValues(alpha: 0.5),
                    Colors.transparent,
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      // Back Button
                      IconButton(
                        icon: const Icon(Icons.arrow_back_rounded,
                            color: Colors.white, size: 24),
                        onPressed: () {
                          _triggerEphemeralClose();
                        },
                      ),

                      // Sender Name and Timestamp (Image 5 reference)
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              currentItem?.senderName ?? widget.title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16.5,
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (currentItem?.timestamp != null)
                              Text(
                                _formatTimestamp(currentItem!.timestamp),
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                          ],
                        ),
                      ),

                      // ⏱️ Ephemeral Countdown Badge / View Once Indicator
                      if (currentItem?.isViewOnce == true) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4444).withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFEF4444), width: 1.2),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.timer_rounded, color: Color(0xFFEF4444), size: 16),
                              const SizedBox(width: 5),
                              Text(
                                _remainingSeconds > 0
                                    ? "$_remainingSeconds s"
                                    : (currentItem?.viewDurationSeconds != null
                                        ? "${currentItem!.viewDurationSeconds}s"
                                        : "View Once"),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],

                      // Edit Pencil Icon (Disabled on ephemeral media)
                      if (currentItem?.isViewOnce != true)
                        IconButton(
                          icon: const Icon(Icons.edit_outlined,
                              color: Colors.white, size: 22),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text("✏️ Photo editor"),
                                backgroundColor: Color(0xFF1E293B),
                                duration: Duration(seconds: 1),
                              ),
                            );
                          },
                        ),

                      // Share Icon
                      IconButton(
                        icon: const Icon(Icons.share_outlined,
                            color: Colors.white, size: 22),
                        onPressed: () => _shareMedia(currentItem),
                      ),

                      // 3-dots Menu (Disabled on ephemeral media to protect privacy)
                      if (currentItem?.isViewOnce != true)
                        PopupMenuButton<String>(
                          icon: const Icon(Icons.more_vert_rounded,
                              color: Colors.white, size: 22),
                          color: const Color(0xFF242F3D),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          onSelected: (val) {
                            if (val == 'save') {
                              _saveCurrentMediaToGallery(currentItem);
                            }
                          },
                          itemBuilder: (ctx) => [
                            const PopupMenuItem(
                              value: 'save',
                              child: Row(
                                children: [
                                  Icon(Icons.save_alt_rounded,
                                      color: Colors.white, size: 20),
                                  SizedBox(width: 12),
                                  Text("Save to gallery",
                                      style: TextStyle(color: Colors.white)),
                                ],
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'details',
                              child: Row(
                                children: [
                                  Icon(Icons.info_outline_rounded,
                                      color: Colors.white, size: 20),
                                  SizedBox(width: 12),
                                  Text("Photo details",
                                      style: TextStyle(color: Colors.white)),
                                ],
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),

                  // "3 of 5" indicator below header (Telegram Image 5)
                  if (totalCount > 1)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 2),
                      child: Text(
                        "${_currentIndex + 1} of $totalCount",
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // 3. Telegram Bottom Bar: Caption & Filmstrip Carousel (Image 5)
          AnimatedPositioned(
            duration: const Duration(milliseconds: 220),
            bottom: _showControls ? 0 : -130,
            left: 0,
            right: 0,
            child: Container(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).padding.bottom + 10,
                top: 10,
              ),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.6),
                    Colors.black.withValues(alpha: 0.92),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Caption pill if available
                  if (currentItem?.caption != null &&
                      currentItem!.caption!.trim().isNotEmpty)
                    Container(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Text(
                        currentItem.caption!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),

                  // Bottom Carousel Thumbnails strip (matching Image 5!)
                  if (totalCount > 1)
                    SizedBox(
                      height: 58,
                      child: ListView.builder(
                        controller: _thumbnailScrollController,
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemCount: items.length,
                        itemBuilder: (context, idx) {
                          final item = items[idx];
                          final isSelected = idx == _currentIndex;

                          return GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              _pageController.animateToPage(
                                idx,
                                duration: const Duration(milliseconds: 280),
                                curve: Curves.easeInOutCubic,
                              );
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: 52,
                              height: 52,
                              margin:
                                  const EdgeInsets.symmetric(horizontal: 4),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: isSelected
                                      ? Colors.white
                                      : Colors.transparent,
                                  width: isSelected ? 2.5 : 1,
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: _buildThumbnailImage(item),
                              ),
                            ),
                          );
                        },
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

  Widget _buildPhotoPage(ChatMediaItem item) {
    final itemIndex = widget.items.indexOf(item);

    // 🔒 View Once: render ONLY from in-memory bytes — never from disk or CachedNetworkImage
    if (item.isViewOnce) {
      final bytes = _viewOnceInMemoryBytes[itemIndex];
      final isLoading = _viewOnceLoading[itemIndex] ?? false;
      final error = _viewOnceError[itemIndex];

      // Trigger fetch if not yet started
      if (!_viewOnceInMemoryBytes.containsKey(itemIndex) && !isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _prefetchViewOnceInMemory(itemIndex);
        });
      }

      if (isLoading) {
        // Show blurred thumbnail while loading
        return Center(
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (item.thumbBase64 != null && item.thumbBase64!.isNotEmpty)
                Opacity(
                  opacity: 0.35,
                  child: Image.memory(
                    base64Decode(item.thumbBase64!),
                    fit: BoxFit.contain,
                    width: double.infinity,
                    height: double.infinity,
                  ),
                ),
              const CircularProgressIndicator(
                color: Color(0xFF2AABEE),
                strokeWidth: 2.5,
              ),
              const Positioned(
                bottom: 60,
                child: Text(
                  "🔒 Loading view-once photo...",
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ),
            ],
          ),
        );
      }

      if (error != null || bytes == null) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline_rounded,
                  color: Colors.white54, size: 54),
              const SizedBox(height: 10),
              Text(
                error ?? "View-once photo unavailable",
                style: const TextStyle(color: Colors.white54),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        );
      }

      // Render from in-memory bytes only
      return Center(
        child: InteractiveViewer(
          minScale: 0.85,
          maxScale: 4.5,
          child: Image.memory(
            bytes,
            fit: BoxFit.contain,
            width: double.infinity,
            height: double.infinity,
            gaplessPlayback: true,
          ),
        ),
      );
    }

    // Normal (non-view-once) photo display
    final hasLocal =
        item.localFilePath != null && File(item.localFilePath!).existsSync();

    return Center(
      child: InteractiveViewer(
        minScale: 0.85,
        maxScale: 4.5,
        child: hasLocal
            ? Image.file(
                File(item.localFilePath!),
                fit: BoxFit.contain,
                width: double.infinity,
                height: double.infinity,
              )
            : item.mediaUrl != null
                ? CachedNetworkImage(
                    imageUrl: DomainResolverService.isHotPicUrl(item.mediaUrl!)
                        ? DomainResolverService.buildHotPicFullUrl(
                            item.mediaUrl!)
                        : item.mediaUrl!,
                    fit: BoxFit.contain,
                    width: double.infinity,
                    height: double.infinity,
                    httpHeaders: const {
                      'User-Agent':
                          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
                      'Accept': 'image/avif,image/webp,image/apng,image/svg+xml,image/*,*/*;q=0.8',
                    },
                    placeholder: (context, url) {
                      if (item.thumbBase64 != null &&
                          item.thumbBase64!.isNotEmpty) {
                        try {
                          final thumbBytes = base64Decode(item.thumbBase64!);
                          return Stack(
                            alignment: Alignment.center,
                            children: [
                              Image.memory(
                                thumbBytes,
                                fit: BoxFit.contain,
                                width: double.infinity,
                                height: double.infinity,
                              ),
                              const Center(
                                child: CircularProgressIndicator(
                                  color: Color(0xFF2AABEE),
                                  strokeWidth: 2.5,
                                ),
                              ),
                            ],
                          );
                        } catch (_) {}
                      }
                      return const Center(
                        child: CircularProgressIndicator(
                          color: Color(0xFF2AABEE),
                          strokeWidth: 2.5,
                        ),
                      );
                    },
                    errorWidget: (context, url, error) {
                      if (item.thumbBase64 != null &&
                          item.thumbBase64!.isNotEmpty) {
                        try {
                          final thumbBytes = base64Decode(item.thumbBase64!);
                          return Image.memory(
                            thumbBytes,
                            fit: BoxFit.contain,
                            width: double.infinity,
                            height: double.infinity,
                          );
                        } catch (_) {}
                      }
                      return const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.broken_image_rounded,
                                color: Colors.white54, size: 54),
                            SizedBox(height: 8),
                            Text("Media unavailable",
                                style: TextStyle(color: Colors.white54)),
                          ],
                        ),
                      );
                    },
                  )
                : const Center(
                    child: Text("Media unavailable",
                        style: TextStyle(color: Colors.white54)),
                  ),
      ),
    );
  }

  Widget _buildThumbnailImage(ChatMediaItem item) {
    final hasLocal =
        item.localFilePath != null && File(item.localFilePath!).existsSync();

    if (hasLocal) {
      return Image.file(
        File(item.localFilePath!),
        fit: BoxFit.cover,
      );
    } else if (item.mediaUrl != null) {
      return CachedNetworkImage(
        imageUrl: DomainResolverService.isHotPicUrl(item.mediaUrl!)
            ? DomainResolverService.buildHotPicFullUrl(item.mediaUrl!)
            : item.mediaUrl!,
        fit: BoxFit.cover,
        httpHeaders: const {
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
          'Accept': 'image/avif,image/webp,image/apng,image/svg+xml,image/*,*/*;q=0.8',
        },
        placeholder: (context, url) {
          if (item.thumbBase64 != null && item.thumbBase64!.isNotEmpty) {
            try {
              final bytes = base64Decode(item.thumbBase64!);
              return Image.memory(bytes, fit: BoxFit.cover);
            } catch (_) {}
          }
          return Container(color: Colors.grey[900]);
        },
        errorWidget: (context, url, error) {
          if (item.thumbBase64 != null && item.thumbBase64!.isNotEmpty) {
            try {
              final bytes = base64Decode(item.thumbBase64!);
              return Image.memory(bytes, fit: BoxFit.cover);
            } catch (_) {}
          }
          return Container(
            color: Colors.grey[900],
            child: const Icon(Icons.image_not_supported,
                color: Colors.white24, size: 16),
          );
        },
      );
    }
    return Container(
      color: Colors.grey[900],
      child: const Icon(Icons.image, color: Colors.white24, size: 16),
    );
  }
}
