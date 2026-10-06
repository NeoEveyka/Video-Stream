import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../models/hotpic_model.dart';
import '../../../../widgets/fast_network_image.dart';
import '../../../../widgets/in_app_notification.dart';
import '../../../../services/deep_link_service.dart';

/// Fullscreen systematic image gallery viewer with pinch-to-zoom and swipe
class HotPicMediaViewer extends StatefulWidget {
  final List<HotPicMediaItem> items;
  final int initialIndex;
  final String albumTitle;

  const HotPicMediaViewer({
    super.key,
    required this.items,
    this.initialIndex = 0,
    required this.albumTitle,
  });

  static void show(
    BuildContext context, {
    required List<HotPicMediaItem> items,
    int initialIndex = 0,
    required String albumTitle,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => HotPicMediaViewer(
          items: items,
          initialIndex: initialIndex,
          albumTitle: albumTitle,
        ),
      ),
    );
  }

  @override
  State<HotPicMediaViewer> createState() => _HotPicMediaViewerState();
}

class _HotPicMediaViewerState extends State<HotPicMediaViewer> {
  late PageController _pageController;
  late int _currentIndex;
  bool _showUi = true;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _shareCurrent() {
    if (_currentIndex < 0 || _currentIndex >= widget.items.length) return;
    final item = widget.items[_currentIndex];
    final message = DeepLinkService.createShareMessage(
      title: item.title.isNotEmpty ? item.title : widget.albumTitle,
      url: item.contentUrl,
      thumbnailUrl: item.thumbnailUrl,
      category: 'Gallery',
    );
    SharePlus.instance.share(
      ShareParams(
        text: message,
        subject: item.title,
      ),
    );
  }

  void _copyLink() {
    if (_currentIndex < 0 || _currentIndex >= widget.items.length) return;
    final item = widget.items[_currentIndex];
    final shareUrl = DeepLinkService.createVideoShareUrl(
      url: item.contentUrl,
      title: item.title.isNotEmpty ? item.title : widget.albumTitle,
      thumbnailUrl: item.thumbnailUrl,
      category: 'Gallery',
    );
    Clipboard.setData(ClipboardData(text: shareUrl));
    InAppNotification.show(
      context,
      title: "HeyEV Link Copied",
      message: "Direct App link copied to clipboard.",
      type: NotificationType.info,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.transparent),
        body: const Center(
          child: Text(
            "No images available",
            style: TextStyle(color: Colors.white70),
          ),
        ),
      );
    }

    final currentItem = widget.items[_currentIndex];

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // ── 1. PageView for full-screen images ─────────────────────────────
          GestureDetector(
            onTap: () => setState(() => _showUi = !_showUi),
            child: PageView.builder(
              controller: _pageController,
              itemCount: widget.items.length,
              onPageChanged: (idx) => setState(() => _currentIndex = idx),
              itemBuilder: (context, index) {
                final it = widget.items[index];
                return InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4.5,
                  child: Center(
                    child: Hero(
                      tag: 'hp_img_${it.id}',
                      child: FastNetworkImage(
                        imageUrl: it.contentUrl.isNotEmpty
                            ? it.contentUrl
                            : it.thumbnailUrl,
                        fallbackUrl: it.thumbnailUrl,
                        customPlaceholder: it.thumbnailUrl.isNotEmpty
                            ? FastNetworkImage(
                                imageUrl: it.thumbnailUrl,
                                fit: BoxFit.contain,
                                memCacheWidth: 640,
                              )
                            : null,
                        fit: BoxFit.contain,
                        memCacheWidth: 1920,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // ── 2. Top App Bar (Overlaid) ──────────────────────────────────────
          if (_showUi)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: EdgeInsets.only(
                  top: MediaQuery.of(context).padding.top + 6,
                  bottom: 12,
                  left: 12,
                  right: 12,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.black.withValues(alpha: 0.85),
                      Colors.transparent,
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.albumTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            "Photo ${_currentIndex + 1} of ${widget.items.length}",
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.7),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.copy_rounded, color: Colors.white, size: 20),
                      tooltip: "Copy Direct Link",
                      onPressed: _copyLink,
                    ),
                    IconButton(
                      icon: const Icon(Icons.share_rounded, color: Colors.white, size: 20),
                      tooltip: "Share",
                      onPressed: _shareCurrent,
                    ),
                  ],
                ),
              ),
            ),

          // ── 3. Bottom Controls / Counter Bar ──────────────────────────────
          if (_showUi)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(context).padding.bottom + 12,
                  top: 16,
                  left: 20,
                  right: 20,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.85),
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      currentItem.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 12,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                      ),
                      child: Text(
                        "${_currentIndex + 1} / ${widget.items.length}",
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
