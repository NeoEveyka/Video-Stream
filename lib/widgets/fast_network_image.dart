import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../services/domain_resolver_service.dart';
import '../utils/constants.dart';

/// Highly optimized network image with disk caching, shimmer placeholder,
/// and smooth fade-in animation.
class FastNetworkImage extends StatelessWidget {
  final String imageUrl;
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
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.memCacheWidth = 600,
    this.placeholderColor,
    this.customPlaceholder,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    if (imageUrl.isEmpty) {
      return _buildPlaceholder();
    }

    final effectiveUrl = DomainResolverService.isHotPicUrl(imageUrl)
        ? DomainResolverService.buildHotPicFullUrl(imageUrl)
        : imageUrl;

    // Restrict decoded image size in memory to prevent scroll lag & high RAM usage
    final int effectiveMemWidth = (width != null && width! > 0 && width! < 1000)
        ? (width! * 2).toInt()
        : memCacheWidth;
    final int? effectiveMemHeight = (height != null && height! > 0 && height! < 1000)
        ? (height! * 2).toInt()
        : null;

    Widget image = CachedNetworkImage(
      imageUrl: effectiveUrl,
      width: width,
      height: height,
      fit: fit,
      memCacheWidth: effectiveMemWidth,
      memCacheHeight: effectiveMemHeight,
      maxWidthDiskCache: 1280,
      maxHeightDiskCache: 1280,
      filterQuality: FilterQuality.low,
      fadeInDuration: const Duration(milliseconds: 100),
      fadeOutDuration: const Duration(milliseconds: 50),
      httpHeaders: AppConstants.imageHeaders,
      placeholder: (context, url) => customPlaceholder ?? _buildPlaceholder(),
      errorWidget: (context, url, error) => _buildPlaceholder(),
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
