import 'package:flutter/material.dart';
import '../utils/constants.dart';

/// Ambient scope providing a single synchronized AnimationController for all
/// nested [ShimmerBox] instances, eliminating per-box ticker overhead.
class ShimmerScope extends StatefulWidget {
  final Widget child;
  const ShimmerScope({super.key, required this.child});

  static Animation<double>? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_ShimmerInherited>()
        ?.animation;
  }

  @override
  State<ShimmerScope> createState() => _ShimmerScopeState();
}

class _ShimmerScopeState extends State<ShimmerScope>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();

    _animation = Tween<double>(begin: -1.5, end: 2.5).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOutSine),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _ShimmerInherited(animation: _animation, child: widget.child);
  }
}

class _ShimmerInherited extends InheritedWidget {
  final Animation<double> animation;

  const _ShimmerInherited({required this.animation, required super.child});

  @override
  bool updateShouldNotify(_ShimmerInherited oldWidget) =>
      animation != oldWidget.animation;
}

/// Lightweight Shimmer Box with animated sweeping swimming gradient
class ShimmerBox extends StatefulWidget {
  final double? width;
  final double height;
  final double borderRadius;
  final Margin? margin;

  const ShimmerBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = 12,
    this.margin,
  });

  @override
  State<ShimmerBox> createState() => _ShimmerBoxState();
}

typedef Margin = EdgeInsetsGeometry;

class _ShimmerBoxState extends State<ShimmerBox>
    with SingleTickerProviderStateMixin {
  AnimationController? _localController;
  Animation<double>? _localAnimation;

  @override
  void dispose() {
    _localController?.dispose();
    super.dispose();
  }

  Animation<double> _getOrCreateLocalAnimation() {
    if (_localAnimation != null) return _localAnimation!;
    _localController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
    _localAnimation = Tween<double>(begin: -1.5, end: 2.5).animate(
      CurvedAnimation(parent: _localController!, curve: Curves.easeInOutSine),
    );
    return _localAnimation!;
  }

  @override
  Widget build(BuildContext context) {
    final scopedAnimation = ShimmerScope.maybeOf(context);
    final activeAnimation = scopedAnimation ?? _getOrCreateLocalAnimation();

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: activeAnimation,
        builder: (context, child) {
          final val = activeAnimation.value;
          return Container(
            width: widget.width,
            height: widget.height,
            margin: widget.margin,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.borderRadius),
              gradient: LinearGradient(
                begin: Alignment(val - 1.3, -0.25),
                end: Alignment(val, 0.25),
                colors: [
                  AppColors.surfaceLight.withValues(alpha: 0.22),
                  AppColors.primaryLight.withValues(alpha: 0.38),
                  AppColors.surfaceLight.withValues(alpha: 0.22),
                ],
                stops: const [0.0, 0.5, 1.0],
              ),
              border: Border.all(
                color: AppColors.glassBorder.withValues(alpha: 0.4),
                width: 0.8,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Skeleton Card matching LinkCard layout
class SkeletonLinkCard extends StatelessWidget {
  const SkeletonLinkCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Thumbnail Box Skeleton (16:9 Aspect Ratio)
            const AspectRatio(
              aspectRatio: 16 / 9,
              child: ShimmerBox(height: double.infinity, borderRadius: 0),
            ),

            // YouTube Metadata Footer Skeleton
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ShimmerBox(width: 34, height: 34, borderRadius: 17),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        ShimmerBox(
                          width: double.infinity,
                          height: 13,
                          borderRadius: 4,
                        ),
                        SizedBox(height: 6),
                        ShimmerBox(width: 140, height: 11, borderRadius: 4),
                        SizedBox(height: 4),
                        ShimmerBox(width: 90, height: 10, borderRadius: 4),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton Card matching AlbumCard layout
class SkeletonAlbumCard extends StatelessWidget {
  const SkeletonAlbumCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.primaryLight.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Album Header & Badge Skeleton
          Row(
            children: const [
              ShimmerBox(width: 90, height: 20, borderRadius: 10),
              Spacer(),
              ShimmerBox(width: 60, height: 18, borderRadius: 10),
            ],
          ),
          const SizedBox(height: 10),

          // Album Cover Image Skeleton (16:9)
          const AspectRatio(
            aspectRatio: 16 / 9,
            child: ShimmerBox(height: double.infinity, borderRadius: 14),
          ),
          const SizedBox(height: 12),

          // Album Title & Creator Skeleton
          const ShimmerBox(width: 220, height: 16, borderRadius: 6),
          const SizedBox(height: 6),
          Row(
            children: const [
              ShimmerBox(width: 20, height: 20, borderRadius: 10),
              SizedBox(width: 6),
              ShimmerBox(width: 100, height: 11, borderRadius: 5),
            ],
          ),
        ],
      ),
    );
  }
}

/// Skeleton Card for Live TV channels grid
class SkeletonChannelCard extends StatelessWidget {
  const SkeletonChannelCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.vertical(top: Radius.circular(15)),
            child: ShimmerBox(
              width: double.infinity,
              height: 110,
              borderRadius: 0,
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ShimmerBox(width: 100, height: 12, borderRadius: 6),
                SizedBox(height: 6),
                ShimmerBox(width: 60, height: 10, borderRadius: 4),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Skeleton Card matching Horizontal Watch History item layout
class SkeletonHistoryCard extends StatelessWidget {
  const SkeletonHistoryCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 140,
      margin: const EdgeInsets.only(right: 12),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ShimmerBox(width: 140, height: 85, borderRadius: 12),
          SizedBox(height: 8),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: ShimmerBox(width: 110, height: 12, borderRadius: 6),
          ),
          SizedBox(height: 6),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: ShimmerBox(width: 70, height: 9, borderRadius: 4),
          ),
        ],
      ),
    );
  }
}

/// Skeleton View matching AlbumDetailScreen layout
class SkeletonAlbumDetailView extends StatelessWidget {
  const SkeletonAlbumDetailView({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Backdrop Header Skeleton
            const ShimmerBox(
              width: double.infinity,
              height: 260,
              borderRadius: 24,
            ),
            const SizedBox(height: 16),
            // Filter Pills Skeleton
            Row(
              children: const [
                ShimmerBox(width: 80, height: 38, borderRadius: 20),
                SizedBox(width: 8),
                ShimmerBox(width: 100, height: 38, borderRadius: 20),
                SizedBox(width: 8),
                ShimmerBox(width: 80, height: 38, borderRadius: 20),
              ],
            ),
            const SizedBox(height: 16),
            // Items / Sub-albums Skeleton Grid (2 Columns)
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 0.8,
              ),
              itemCount: 4,
              itemBuilder: (context, index) =>
                  const ShimmerBox(height: 180, borderRadius: 16),
            ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton Card matching Trending Now poster layout
class SkeletonTrendingCard extends StatelessWidget {
  final double cardWidth;
  final double posterHeight;

  const SkeletonTrendingCard({
    super.key,
    this.cardWidth = 126.0,
    this.posterHeight = 178.0,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: cardWidth,
      margin: const EdgeInsets.only(right: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ShimmerBox(width: cardWidth, height: posterHeight, borderRadius: 14),
          const SizedBox(height: 7),
          ShimmerBox(width: cardWidth * 0.75, height: 12, borderRadius: 4),
          const SizedBox(height: 5),
          ShimmerBox(width: cardWidth * 0.45, height: 10, borderRadius: 4),
        ],
      ),
    );
  }
}
