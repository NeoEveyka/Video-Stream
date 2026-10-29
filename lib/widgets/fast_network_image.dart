import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../services/domain_resolver_service.dart';
import '../utils/constants.dart';
import 'video_thumbnail_widget.dart';

/// Highly optimized network image with disk caching, shimmer placeholder,
/// smooth fade-in animation, automatic video frame extraction fallback,
/// and ambient blurred background mode to show full non-standard/portrait images without cropping.
class FastNetworkImage extends StatelessWidget {
  final String imageUrl;
  final String? fallbackUrl;
  final String? videoUrl;
  final BoxFit fit;
  final double? width;
  final double? height;
  final int memCacheWidth;
  final Color? placeholderColor;
  final Widget? customPlaceholder;
  final BorderRadius? borderRadius;
  final bool showFullWithBlur;

  const FastNetworkImage({
    super.key,
    required this.imageUrl,
    this.fallbackUrl,
    this.videoUrl,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.memCacheWidth = 320,
    this.placeholderColor,
    this.customPlaceholder,
    this.borderRadius,
    this.showFullWithBlur = false,
  });

  @override
  Widget build(BuildContext context) {
    if (imageUrl.isEmpty || imageUrl.toLowerCase().contains('.svg')) {
      if (videoUrl != null && videoUrl!.trim().isNotEmpty) {
        return VideoThumbnailWidget(
          videoUrl: videoUrl!.trim(),
          fit: fit,
          width: width,
          height: height,
          borderRadius: borderRadius,
          placeholder: customPlaceholder ?? _buildPlaceholder(),
        );
      }
      return _buildPlaceholder();
    }

    final effectiveUrl = DomainResolverService.isHotPicUrl(imageUrl)
        ? DomainResolverService.buildHotPicFullUrl(imageUrl)
        : imageUrl;

    // Restrict decoded image size in memory while strictly preserving native aspect ratio.
    final int? effectiveMemWidth = memCacheWidth > 0
        ? memCacheWidth
        : ((width != null && width! > 0 && width! < 1000)
            ? (width! * 2).toInt().clamp(80, 1280)
            : null);

    final Map<String, String> resolvedHeaders;
    if (DomainResolverService.isHotPicUrl(effectiveUrl) ||
        effectiveUrl.contains('kiwi') ||
        effectiveUrl.contains('hotpic')) {
      resolvedHeaders = const {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        'Referer': 'https://hotpic2.cc/',
        'Accept': 'image/avif,image/webp,image/apng,image/svg+xml,image/*,*/*;q=0.8',
      };
    } else if (effectiveUrl.contains('phncdn.com') ||
        effectiveUrl.contains('pornhub.com') ||
        effectiveUrl.contains('xhcdn.com') ||
        effectiveUrl.contains('xhpingcdn.com') ||
        effectiveUrl.contains('xhamster')) {
      resolvedHeaders = AppConstants.imageHeaders;
    } else if (effectiveUrl.contains('pimpbunny')) {
      resolvedHeaders = const {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        'Referer': 'https://pimpbunny.com/',
        'Accept': 'image/avif,image/webp,image/apng,image/svg+xml,image/*,*/*;q=0.8',
      };
    } else {
      resolvedHeaders = const {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        'Accept': 'image/avif,image/webp,image/apng,image/svg+xml,image/*,*/*;q=0.8',
      };
    }

    // Full Image Mode with Ambient Blurred Border/Sides
    if (showFullWithBlur) {
      Widget fullWithBlur = RepaintBoundary(
        child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Ambient Blurred Background Image filling the card area
          ClipRect(
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 25, sigmaY: 25),
              child: Transform.scale(
                scale: 1.35,
                child: CachedNetworkImage(
                  imageUrl: effectiveUrl,
                  width: width,
                  height: height,
                  fit: BoxFit.cover,
                  memCacheWidth: 150,
                  maxWidthDiskCache: 600,
                  maxHeightDiskCache: 600,
                  filterQuality: FilterQuality.low,
                  httpHeaders: resolvedHeaders,
                  placeholder: (c, u) => Container(color: placeholderColor ?? const Color(0xFF111827)),
                  errorWidget: (c, u, e) => Container(color: placeholderColor ?? const Color(0xFF111827)),
                ),
              ),
            ),
          ),
          // 2. Subtle Dark Scrim to provide contrast and let the foreground image pop
          Positioned.fill(
            child: Container(
              color: Colors.black.withValues(alpha: 0.28),
            ),
          ),
          // 3. Crisp Full Foreground Image (BoxFit.contain so nothing is cropped)
          Center(
            child: CachedNetworkImage(
              imageUrl: effectiveUrl,
              width: width,
              height: height,
              fit: BoxFit.contain,
              alignment: Alignment.center,
              memCacheWidth: effectiveMemWidth,
              maxWidthDiskCache: 1280,
              maxHeightDiskCache: 1280,
              filterQuality: FilterQuality.medium,
              fadeInDuration: const Duration(milliseconds: 60),
              fadeOutDuration: const Duration(milliseconds: 30),
              httpHeaders: resolvedHeaders,
              placeholder: (context, url) => customPlaceholder ?? _buildPlaceholder(),
              errorWidget: (context, url, error) => _buildErrorWidget(
                context,
                effectiveUrl,
                resolvedHeaders,
                effectiveMemWidth,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ],
        ),
      );

      if (borderRadius != null) {
        fullWithBlur = ClipRRect(borderRadius: borderRadius!, child: fullWithBlur);
      }
      return fullWithBlur;
    }

    Widget image = CachedNetworkImage(
      imageUrl: effectiveUrl,
      width: width,
      height: height,
      fit: fit,
      memCacheWidth: effectiveMemWidth,
      memCacheHeight: null,
      maxWidthDiskCache: 1280,
      maxHeightDiskCache: 1280,
      filterQuality: FilterQuality.low,
      fadeInDuration: const Duration(milliseconds: 60),
      fadeOutDuration: const Duration(milliseconds: 30),
      httpHeaders: resolvedHeaders,
      placeholder: (context, url) => customPlaceholder ?? _buildPlaceholder(),
      errorWidget: (context, url, error) => _buildErrorWidget(
        context,
        effectiveUrl,
        resolvedHeaders,
        effectiveMemWidth,
        fit: fit,
      ),
    );

    if (borderRadius != null) {
      image = ClipRRect(borderRadius: borderRadius!, child: image);
    }

    return RepaintBoundary(child: image);
  }

  Widget _buildErrorWidget(
    BuildContext context,
    String effectiveUrl,
    Map<String, String> resolvedHeaders,
    int? effectiveMemWidth, {
    required BoxFit fit,
  }) {
    if (fallbackUrl != null &&
        fallbackUrl!.isNotEmpty &&
        fallbackUrl != imageUrl &&
        fallbackUrl != effectiveUrl) {
      final effectiveFallback = DomainResolverService.isHotPicUrl(fallbackUrl!)
          ? DomainResolverService.buildHotPicFullUrl(fallbackUrl!)
          : fallbackUrl!;
      return CachedNetworkImage(
        imageUrl: effectiveFallback,
        width: width,
        height: height,
        fit: fit,
        memCacheWidth: effectiveMemWidth,
        httpHeaders: resolvedHeaders,
        placeholder: (c, u) => customPlaceholder ?? _buildPlaceholder(),
        errorWidget: (c, u, e) {
          if (videoUrl != null && videoUrl!.trim().isNotEmpty) {
            return VideoThumbnailWidget(
              videoUrl: videoUrl!.trim(),
              fit: fit,
              width: width,
              height: height,
              borderRadius: borderRadius,
              placeholder: customPlaceholder ?? _buildPlaceholder(),
            );
          }
          return _buildPlaceholder();
        },
      );
    }

    if (videoUrl != null && videoUrl!.trim().isNotEmpty) {
      return VideoThumbnailWidget(
        videoUrl: videoUrl!.trim(),
        fit: fit,
        width: width,
        height: height,
        borderRadius: borderRadius,
        placeholder: customPlaceholder ?? _buildPlaceholder(),
      );
    }

    return _buildPlaceholder();
  }

  Widget _buildPlaceholder() {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: placeholderColor ?? AppColors.surface,
        borderRadius: borderRadius,
      ),
      child: Center(
        child: Icon(
          Icons.video_library_rounded,
          color: AppColors.textMuted.withValues(alpha: 0.3),
          size: (height != null && height! < 60) ? 18 : 28,
        ),
      ),
    );
  }
}
