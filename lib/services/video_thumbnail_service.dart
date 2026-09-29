import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Ultra-Fast Hardware-Accelerated Video Thumbnail Service & Widget
class VideoThumbnailService {
  static const MethodChannel _mediaChannel =
      MethodChannel('video.play.in.link_saver/media_scanner');

  static final Map<String, Uint8List> _cache = {};

  /// Get Video Thumbnail Bytes with In-Memory Caching
  static Future<Uint8List?> getThumbnail(String videoPath) async {
    if (videoPath.isEmpty) return null;

    if (_cache.containsKey(videoPath)) {
      return _cache[videoPath];
    }

    try {
      if (Platform.isAndroid) {
        final dynamic rawBytes = await _mediaChannel
            .invokeMethod('getVideoThumbnail', {'path': videoPath});
        if (rawBytes is Uint8List && rawBytes.isNotEmpty) {
          _cache[videoPath] = rawBytes;
          return rawBytes;
        } else if (rawBytes is List) {
          final u8 = Uint8List.fromList(List<int>.from(rawBytes));
          _cache[videoPath] = u8;
          return u8;
        }
      }
    } catch (e) {
      debugPrint("Native video thumbnail error: $e");
    }

    return null;
  }
}

/// Smooth Hardware-Accelerated Video Thumbnail Image Widget
class VideoThumbnailWidget extends StatefulWidget {
  final String videoPath;
  final BoxFit fit;
  final double? width;
  final double? height;
  final Widget? placeholder;

  const VideoThumbnailWidget({
    super.key,
    required this.videoPath,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.placeholder,
  });

  @override
  State<VideoThumbnailWidget> createState() => _VideoThumbnailWidgetState();
}

class _VideoThumbnailWidgetState extends State<VideoThumbnailWidget> {
  Uint8List? _thumbBytes;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadThumbnail();
  }

  @override
  void didUpdateWidget(covariant VideoThumbnailWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoPath != widget.videoPath) {
      _loadThumbnail();
    }
  }

  Future<void> _loadThumbnail() async {
    final cached = VideoThumbnailService._cache[widget.videoPath];
    if (cached != null) {
      if (mounted) {
        setState(() {
          _thumbBytes = cached;
          _isLoading = false;
        });
      }
      return;
    }

    final bytes = await VideoThumbnailService.getThumbnail(widget.videoPath);
    if (mounted) {
      setState(() {
        _thumbBytes = bytes;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_thumbBytes != null) {
      return Image.memory(
        _thumbBytes!,
        fit: widget.fit,
        width: widget.width,
        height: widget.height,
        gaplessPlayback: true,
      );
    }

    if (_isLoading) {
      return widget.placeholder ??
          Container(
            width: widget.width,
            height: widget.height,
            color: const Color(0xFF1E293B),
            child: const Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white30,
                ),
              ),
            ),
          );
    }

    return widget.placeholder ??
        Container(
          width: widget.width,
          height: widget.height,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
            ),
          ),
          child: const Center(
            child: Icon(
              Icons.movie_rounded,
              color: Colors.white24,
              size: 32,
            ),
          ),
        );
  }
}
