import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../utils/constants.dart';
import '../../services/domain_resolver_service.dart';

/// Simple, clean, and interactive full-screen Image Viewer
class ImageViewerScreen extends StatefulWidget {
  final String imageUrl;
  final String title;
  final String originalUrl;

  const ImageViewerScreen({
    super.key,
    required this.imageUrl,
    this.title = 'Image Preview',
    this.originalUrl = '',
  });

  @override
  State<ImageViewerScreen> createState() => _ImageViewerScreenState();
}

class _ImageViewerScreenState extends State<ImageViewerScreen> {
  final TransformationController _transformationController = TransformationController();
  TapDownDetails? _doubleTapDetails;
  String? _resolvedUrl;
  bool _isResolvingMirror = false;

  String get _activeUrl {
    final raw = _resolvedUrl ?? (widget.imageUrl.isNotEmpty ? widget.imageUrl : widget.originalUrl);
    return DomainResolverService.isHotPicUrl(raw)
        ? DomainResolverService.buildHotPicFullUrl(raw)
        : raw;
  }

  void _tryResolveMirror() async {
    if (_isResolvingMirror) return;
    final initialUrl = widget.imageUrl.isNotEmpty ? widget.imageUrl : widget.originalUrl;
    if (DomainResolverService.hasDomainFallbacks(initialUrl)) {
      setState(() => _isResolvingMirror = true);
      final working = await DomainResolverService.findWorkingMediaUrl(initialUrl);
      if (mounted && working != null && working.isNotEmpty) {
        setState(() {
          _resolvedUrl = working;
          _isResolvingMirror = false;
        });
      } else if (mounted) {
        setState(() => _isResolvingMirror = false);
      }
    }
  }

  void _handleDoubleTap() {
    if (_transformationController.value != Matrix4.identity()) {
      _transformationController.value = Matrix4.identity();
    } else {
      final position = _doubleTapDetails?.localPosition ?? const Offset(200, 200);
      final Matrix4 matrix = Matrix4.translationValues(
        -position.dx * 1.5,
        -position.dy * 1.5,
        0.0,
      );
      matrix.scaleByDouble(2.5, 2.5, 1.0, 1.0);
      _transformationController.value = matrix;
    }
  }

  void _copyLink() {
    if (_activeUrl.isNotEmpty) {
      Clipboard.setData(ClipboardData(text: _activeUrl));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('📋 Image URL copied to clipboard'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _shareImage() async {
    final url = _activeUrl;
    if (url.isEmpty) return;

    File? fileToShare;
    File? tempFileToDelete;

    try {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              ),
              SizedBox(width: 12),
              Text("Preparing image to share..."),
            ],
          ),
          backgroundColor: Color(0xFF1E293B),
          duration: Duration(milliseconds: 1000),
        ),
      );

      // Local path check
      if (url.startsWith('/data/') || url.startsWith('/storage/') || url.startsWith('file://')) {
        final local = File(url.replaceFirst('file://', ''));
        if (await local.exists()) {
          fileToShare = local;
        }
      }

      // Remote URL
      if (fileToShare == null && url.startsWith('http')) {
        try {
          final fileInfo = await DefaultCacheManager().getFileFromCache(url);
          if (fileInfo != null && await fileInfo.file.exists()) {
            fileToShare = fileInfo.file;
          }
        } catch (_) {}

        if (fileToShare == null) {
          final resp = await http.get(Uri.parse(url), headers: AppConstants.imageHeaders)
              .timeout(const Duration(seconds: 25));
          if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
            final tempDir = await getTemporaryDirectory();
            final tempFile = File(p.join(
              tempDir.path,
              'share_${DateTime.now().millisecondsSinceEpoch}.jpg',
            ));
            await tempFile.writeAsBytes(resp.bodyBytes);
            fileToShare = tempFile;
            tempFileToDelete = tempFile;
          }
        }
      }

      if (fileToShare != null && await fileToShare.exists()) {
        if (!mounted) return;
        final box = context.findRenderObject() as RenderBox?;
        final origin = box != null ? (box.localToGlobal(Offset.zero) & box.size) : null;
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(fileToShare.path, mimeType: 'image/jpeg', name: 'IMG_${DateTime.now().millisecondsSinceEpoch}.jpg')],
            sharePositionOrigin: origin,
          ),
        );
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("⚠️ Unable to load image for sharing"),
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

  Future<void> _openInBrowser() async {
    final uri = Uri.tryParse(_activeUrl);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  void dispose() {
    _transformationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black.withValues(alpha: 0.8),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          widget.title.isNotEmpty ? widget.title : 'Image Preview',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_rounded, color: Colors.white, size: 20),
            tooltip: 'Share Image',
            onPressed: _shareImage,
          ),
          IconButton(
            icon: const Icon(Icons.copy_rounded, color: Colors.white, size: 20),
            tooltip: 'Copy Image Link',
            onPressed: _copyLink,
          ),
          IconButton(
            icon: const Icon(Icons.open_in_browser_rounded, color: Colors.white, size: 22),
            tooltip: 'Open in Browser',
            onPressed: _openInBrowser,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: GestureDetector(
          onDoubleTapDown: (details) => _doubleTapDetails = details,
          onDoubleTap: _handleDoubleTap,
          child: InteractiveViewer(
            transformationController: _transformationController,
            minScale: 0.8,
            maxScale: 4.0,
            clipBehavior: Clip.none,
            child: Image.network(
              _activeUrl,
              headers: AppConstants.imageHeaders,
              fit: BoxFit.contain,
              loadingBuilder: (context, child, loadingProgress) {
                if (loadingProgress == null) return child;
                final progress = loadingProgress.expectedTotalBytes != null
                    ? loadingProgress.cumulativeBytesLoaded /
                        loadingProgress.expectedTotalBytes!
                    : null;
                return Center(
                  child: CircularProgressIndicator(
                    value: progress,
                    color: AppColors.primary,
                  ),
                );
              },
              errorBuilder: (context, error, stackTrace) {
                if (!_isResolvingMirror && _resolvedUrl == null) {
                  WidgetsBinding.instance.addPostFrameCallback((_) => _tryResolveMirror());
                }
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _isResolvingMirror
                          ? CircularProgressIndicator(color: AppColors.primary)
                          : const Icon(Icons.broken_image_rounded, color: Colors.white38, size: 64),
                      const SizedBox(height: 12),
                      Text(
                        _isResolvingMirror ? 'Resolving active mirror domain...' : 'Failed to load image',
                        style: const TextStyle(color: Colors.white54, fontSize: 14),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
