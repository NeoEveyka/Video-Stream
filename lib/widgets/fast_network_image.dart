import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../services/domain_resolver_service.dart';
import '../utils/constants.dart';
import 'skeleton_loader.dart';
import 'video_thumbnail_widget.dart';

/// Highly optimized network image with disk caching, shimmer placeholder,
/// smooth fade-in animation, automatic video frame extraction fallback,
/// HD clarity enhancement (high-DPI decode + FilterQuality.high + subtle contrast/vibrance),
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
  final bool enhanceQuality;

  /// Subtle HD Clarity filter (+6% contrast, +8% vibrance) for crisp 4K-like thumbnails.
  static const ColorFilter _hdClarityFilter = ColorFilter.matrix(<double>[
    1.12677, -0.06065, -0.00612, 0, -7.68,
    -0.01803, 1.08415, -0.00612, 0, -7.68,
    -0.01803, -0.06065, 1.13868, 0, -7.68,
    0, 0, 0, 1, 0,
  ]);

  const FastNetworkImage({
    super.key,
    required this.imageUrl,
    this.fallbackUrl,
    this.videoUrl,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.memCacheWidth = 480,
    this.placeholderColor,
    this.customPlaceholder,
    this.borderRadius,
    this.showFullWithBlur = false,
    this.enhanceQuality = false,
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

    // Decode at crisp resolution appropriate for card size while preserving native aspect ratio.
    final double dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0;
    final int effectiveMemWidth = memCacheWidth > 0
        ? (enhanceQuality
            ? memCacheWidth.clamp(120, 1920)
            : memCacheWidth.clamp(60, 720))
        : ((width != null && width! > 0 && width! < 1200)
            ? (width! * dpr).round().clamp(120, enhanceQuality ? 1920 : 720)
            : (enhanceQuality ? 1080 : 480));
    final int effectiveDiskCacheWidth = enhanceQuality ? 1920 : 1080;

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
    } else if (effectiveUrl.contains('mydesi') || imageUrl.contains('mydesi')) {
      resolvedHeaders = const {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        'Referer': 'https://mydesi.net/',
        'Accept': 'image/avif,image/webp,image/apng,image/svg+xml,image/*,*/*;q=0.8',
      };
    } else if (effectiveUrl.contains('desi49') || effectiveUrl.contains('pvtcdn')) {
      resolvedHeaders = const {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        'Referer': 'https://www.desi49.nl/',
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
                    maxWidthDiskCache: effectiveDiskCacheWidth,
                    maxHeightDiskCache: effectiveDiskCacheWidth,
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
          // 3. Crisp Full Foreground Image (BoxFit.contain with subtle depth shadow & HD clarity)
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
              child: enhanceQuality
                  ? ColorFiltered(
                      colorFilter: _hdClarityFilter,
                      child: CachedNetworkImage(
                        imageUrl: effectiveUrl,
                        width: width,
                        height: height,
                        fit: BoxFit.contain,
                        alignment: Alignment.center,
                        memCacheWidth: effectiveMemWidth,
                        maxWidthDiskCache: effectiveDiskCacheWidth,
                        maxHeightDiskCache: effectiveDiskCacheWidth,
                        filterQuality: enhanceQuality ? FilterQuality.high : FilterQuality.medium,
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
                    )
                  : CachedNetworkImage(
                      imageUrl: effectiveUrl,
                      width: width,
                      height: height,
                      fit: BoxFit.contain,
                      alignment: Alignment.center,
                      memCacheWidth: effectiveMemWidth,
                      maxWidthDiskCache: effectiveDiskCacheWidth,
                      maxHeightDiskCache: effectiveDiskCacheWidth,
                      filterQuality: enhanceQuality ? FilterQuality.high : FilterQuality.medium,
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
      maxWidthDiskCache: effectiveDiskCacheWidth,
      maxHeightDiskCache: effectiveDiskCacheWidth,
      filterQuality: enhanceQuality ? FilterQuality.high : FilterQuality.medium,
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

    if (enhanceQuality) {
      image = ColorFiltered(colorFilter: _hdClarityFilter, child: image);
    }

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
    return _ShimmerPlaceholderBox(
      width: width,
      height: height,
      baseColor: placeholderColor ?? AppColors.surface,
      borderRadius: borderRadius,
    );
  }
}

class _ShimmerPlaceholderBox extends StatefulWidget {
  final double? width;
  final double? height;
  final Color baseColor;
  final BorderRadius? borderRadius;

  const _ShimmerPlaceholderBox({
    this.width,
    this.height,
    required this.baseColor,
    this.borderRadius,
  });

  @override
  State<_ShimmerPlaceholderBox> createState() => _ShimmerPlaceholderBoxState();
}

class _ShimmerPlaceholderBoxState extends State<_ShimmerPlaceholderBox>
    with SingleTickerProviderStateMixin {
  AnimationController? _localCtrl;

  @override
  void dispose() {
    _localCtrl?.dispose();
    super.dispose();
  }

  AnimationController _getOrCreateLocalController() {
    return _localCtrl ??= AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1250),
    )..repeat();
  }

  @override
  Widget build(BuildContext context) {
    final scopedAnim = ShimmerScope.maybeOf(context);
    final Animation<double> activeAnim =
        scopedAnim ?? _getOrCreateLocalController();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = isDark
        ? widget.baseColor
        : Colors.grey.shade200;
    final highlight = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.white.withValues(alpha: 0.75);

    return AnimatedBuilder(
      animation: activeAnim,
      builder: (context, _) {
        final double t = scopedAnim != null
            ? ((activeAnim.value + 1.5) / 4.0).clamp(0.0, 1.0)
            : activeAnim.value;
        final slide = (t * 2.4) - 1.2;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: widget.borderRadius,
            gradient: LinearGradient(
              begin: Alignment(slide - 0.8, -0.3),
              end: Alignment(slide + 0.8, 0.3),
              colors: [base, highlight, base],
              stops: const [0.0, 0.5, 1.0],
            ),
          ),
        );
      },
    );
  }
}
