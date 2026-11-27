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

    final String effectiveUrl;
    if (DomainResolverService.isHotPicUrl(imageUrl)) {
      effectiveUrl = DomainResolverService.buildHotPicFullUrl(imageUrl);
    } else if (imageUrl.contains('pimpbunny') && !imageUrl.contains(AppConstants.cfWorkerHost)) {
      final sanitized = imageUrl.replaceAll('format=avif', 'format=webp');
      effectiveUrl = '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(sanitized)}&referer=${Uri.encodeComponent('https://pimpbunny.com/')}';
    } else if (imageUrl.contains('pimpbunny')) {
      effectiveUrl = imageUrl.replaceAll('format=avif', 'format=webp');
    } else {
      effectiveUrl = imageUrl;
    }
    String? resolvedFallback = fallbackUrl;
    if (resolvedFallback == null && imageUrl.contains('pimpbunny')) {
      if (imageUrl.contains(AppConstants.cfWorkerHost)) {
        final match = RegExp(r'[?&]url=([^&]+)').firstMatch(imageUrl);
        if (match != null) {
          try {
            resolvedFallback = Uri.decodeComponent(match.group(1)!).replaceAll('format=avif', 'format=webp');
          } catch (_) {
            resolvedFallback = imageUrl.replaceAll('format=avif', 'format=webp');
          }
        }
      } else {
        resolvedFallback = imageUrl.replaceAll('format=avif', 'format=webp');
      }
    }

    // Restrict decoded image size in memory while strictly preserving native aspect ratio.
    final int effectiveMemWidth = memCacheWidth > 0
        ? (memCacheWidth > 540 ? memCacheWidth.clamp(60, 2560) : memCacheWidth.clamp(60, 540))
        : ((width != null && width! > 0 && width! < 1000)
            ? (width! * 2).toInt().clamp(80, 540)
            : 480);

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
    } else if (effectiveUrl.contains('pimpbunny') ||
        (resolvedFallback != null && resolvedFallback.contains('pimpbunny')) ||
        imageUrl.contains('pimpbunny')) {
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
          // 1. Seamless Top-Quality Image-Matched Ambient Background
          // Reuses the exact same memory/disk cache entry as foreground for 0 extra network cost
          ClipRect(
            child: RepaintBoundary(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(
                  sigmaX: 8.5,
                  sigmaY: 8.5,
                  tileMode: TileMode.mirror,
                ),
                child: Transform.scale(
                  scale: 1.08,
                  child: CachedNetworkImage(
                    imageUrl: effectiveUrl,
                    width: width,
                    height: height,
                    fit: BoxFit.cover,
                    memCacheWidth: effectiveMemWidth,
                    maxWidthDiskCache: 1280,
                    maxHeightDiskCache: 1280,
                    filterQuality: FilterQuality.medium,
                    fadeInDuration: const Duration(milliseconds: 60),
                    fadeOutDuration: const Duration(milliseconds: 30),
                    httpHeaders: resolvedHeaders,
                    placeholder: (c, u) => Container(color: placeholderColor ?? const Color(0xFF111827)),
                    errorWidget: (c, u, e) => Container(color: placeholderColor ?? const Color(0xFF111827)),
                  ),
                ),
              ),
            ),
          ),
          // 2. Subtle Edge Vignette so foreground stays crisp while side image remains rich & clear
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.center,
                  radius: 0.95,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.14),
                  ],
                ),
              ),
            ),
          ),
          // 3. Crisp Full Foreground Image (BoxFit.contain with subtle depth shadow)
          Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.38),
                    blurRadius: 16,
                    spreadRadius: 1,
                  ),
                ],
              ),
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
      maxWidthDiskCache: 2560,
      maxHeightDiskCache: 2560,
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
        customFallback: resolvedFallback,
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
    String? customFallback,
  }) {
    final effectiveFb = customFallback ?? fallbackUrl;
    if (effectiveFb != null &&
        effectiveFb.isNotEmpty &&
        effectiveFb != imageUrl &&
        effectiveFb != effectiveUrl) {
      final effectiveFallback = DomainResolverService.isHotPicUrl(effectiveFb)
          ? DomainResolverService.buildHotPicFullUrl(effectiveFb)
          : effectiveFb;

      return CachedNetworkImage(
        imageUrl: effectiveFallback,
        width: width,
        height: height,
        fit: fit,
        memCacheWidth: effectiveMemWidth,
        httpHeaders: resolvedHeaders,
        placeholder: (c, u) => customPlaceholder ?? _buildPlaceholder(),
        errorWidget: (c, u, e) {
          // If first fallback failed and it's HotPic, try Cloudflare Worker proxy as ultimate resilient fallback
          final isHotPic = (DomainResolverService.isHotPicUrl(effectiveUrl) ||
                  DomainResolverService.isHotPicUrl(effectiveFallback)) &&
              !effectiveUrl.contains(AppConstants.cfWorkerHost) &&
              !effectiveFallback.contains(AppConstants.cfWorkerHost);
          if (isHotPic) {
            final proxyUrl =
                '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(effectiveUrl)}&referer=${Uri.encodeComponent('https://hotpic2.cc/')}';
            return CachedNetworkImage(
              imageUrl: proxyUrl,
              width: width,
              height: height,
              fit: fit,
              memCacheWidth: effectiveMemWidth,
              placeholder: (c2, u2) => customPlaceholder ?? _buildPlaceholder(),
              errorWidget: (c2, u2, e2) => _buildVideoOrPlaceholder(),
            );
          }
          return _buildVideoOrPlaceholder();
        },
      );
    }

    // Direct proxy fallback for HotPic if no custom fallback was provided
    final isHotPic = DomainResolverService.isHotPicUrl(effectiveUrl) &&
        !effectiveUrl.contains(AppConstants.cfWorkerHost);
    if (isHotPic) {
      final proxyUrl =
          '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(effectiveUrl)}&referer=${Uri.encodeComponent('https://hotpic2.cc/')}';
      return CachedNetworkImage(
        imageUrl: proxyUrl,
        width: width,
        height: height,
        fit: fit,
        memCacheWidth: effectiveMemWidth,
        placeholder: (c, u) => customPlaceholder ?? _buildPlaceholder(),
        errorWidget: (c, u, e) => _buildVideoOrPlaceholder(),
      );
    }

    return _buildVideoOrPlaceholder();
  }

  Widget _buildVideoOrPlaceholder() {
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
