import 'dart:io';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../services/domain_resolver_service.dart';
import '../services/video_thumbnail_service.dart';
import '../utils/constants.dart';

/// Systematic Video Thumbnail Widget
/// Displays a disk-cached extracted video frame thumbnail with seamless VideoPlayer fallback
class VideoThumbnailWidget extends StatefulWidget {
  final String videoUrl;
  final BoxFit fit;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;
  final Widget? placeholder;

  const VideoThumbnailWidget({
    super.key,
    required this.videoUrl,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.borderRadius,
    this.placeholder,
  });

  @override
  State<VideoThumbnailWidget> createState() => _VideoThumbnailWidgetState();
}

class _VideoThumbnailWidgetState extends State<VideoThumbnailWidget> {
  String? _extractedFilePath;
  bool _isExtracting = false;
  VideoPlayerController? _playerController;
  bool _playerInitialized = false;

  @override
  void initState() {
    super.initState();
    _extractedFilePath =
        VideoThumbnailService.getCachedThumbnailPathSync(widget.videoUrl);
    if (_extractedFilePath == null && widget.videoUrl.isNotEmpty) {
      _startExtraction();
    }
  }

  @override
  void didUpdateWidget(covariant VideoThumbnailWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl) {
      _playerController?.dispose();
      _playerController = null;
      _playerInitialized = false;
      _extractedFilePath =
          VideoThumbnailService.getCachedThumbnailPathSync(widget.videoUrl);
      if (_extractedFilePath == null && widget.videoUrl.isNotEmpty) {
        _startExtraction();
      }
    }
  }

  @override
  void dispose() {
    _playerController?.dispose();
    super.dispose();
  }

  Future<void> _startExtraction() async {
    if (_isExtracting || widget.videoUrl.isEmpty) return;
    _isExtracting = true;

    try {
      final path =
          await VideoThumbnailService.instance.getThumbnail(widget.videoUrl);
      if (mounted && path != null && File(path).existsSync()) {
        setState(() {
          _extractedFilePath = path;
          _isExtracting = false;
        });
        return;
      }
    } catch (_) {}

    // Fallback: If FFmpegKit did not output file, decode first frame via VideoPlayer
    if (mounted && widget.videoUrl.isNotEmpty) {
      _initPlayerFallback();
    }
  }

  Future<void> _initPlayerFallback() async {
    try {
      final headers = (DomainResolverService.isHotPicUrl(widget.videoUrl) ||
              widget.videoUrl.contains('kiwi'))
          ? const {
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
              'Referer': 'https://hotpic2.cc/',
            }
          : const <String, String>{};

      final controller = VideoPlayerController.networkUrl(
        Uri.parse(widget.videoUrl),
        httpHeaders: headers,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );

      _playerController = controller;
      await controller.initialize();
      await controller.setVolume(0);
      await controller.pause();

      if (mounted) {
        setState(() {
          _playerInitialized = true;
          _isExtracting = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isExtracting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget content;

    if (_extractedFilePath != null) {
      content = Image.file(
        File(_extractedFilePath!),
        fit: widget.fit,
        width: widget.width,
        height: widget.height,
        filterQuality: FilterQuality.low,
      );
    } else if (_playerInitialized &&
        _playerController != null &&
        _playerController!.value.isInitialized) {
      final size = _playerController!.value.size;
      content = SizedBox(
        width: widget.width,
        height: widget.height,
        child: FittedBox(
          fit: widget.fit,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(
            width: size.width > 0 ? size.width : 320,
            height: size.height > 0 ? size.height : 240,
            child: VideoPlayer(_playerController!),
          ),
        ),
      );
    } else {
      content = widget.placeholder ?? _buildPlaceholder();
    }

    if (widget.borderRadius != null) {
      content = ClipRRect(
        borderRadius: widget.borderRadius!,
        child: content,
      );
    }

    return content;
  }

  Widget _buildPlaceholder() {
    return Container(
      width: widget.width,
      height: widget.height,
      color: AppColors.surface,
      child: Center(
        child: _isExtracting
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Color(0xFFFF1744),
                ),
              )
            : Icon(
                Icons.movie_creation_outlined,
                color: AppColors.textMuted.withValues(alpha: 0.35),
                size: (widget.height != null && widget.height! < 60) ? 18 : 28,
              ),
      ),
    );
  }
}
