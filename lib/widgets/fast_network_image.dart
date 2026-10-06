import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../services/domain_resolver_service.dart';
import '../utils/constants.dart';
import 'video_thumbnail_widget.dart';

/// Highly optimized network image with disk caching, shimmer placeholder,
/// smooth fade-in animation, and automatic video frame extraction fallback.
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
    // Specifying only effectiveMemWidth prevents non-uniform scaling / flattening (chapta distortion).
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
        effectiveUrl.contains('pornhub.com')) {
      resolvedHeaders = AppConstants.imageHeaders;
    } else {
      resolvedHeaders = const {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        'Accept': 'image/avif,image/webp,image/apng,image/svg+xml,image/*,*/*;q=0.8',
      };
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
      errorWidget: (context, url, error) {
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
      },
    );

    if (borderRadius != null) {
      image = ClipRRect(borderRadius: borderRadius!, child: image);
    }

    return image;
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
