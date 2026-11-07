import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../services/chat_theme_service.dart';

/// Ultra-Premium Structured Chat Wallpaper Background
/// Features smooth ambient warmth, soft vignette lighting, and a delicate cinema & social doodle pattern.
class ChatBackgroundWallpaper extends StatefulWidget {
  final Widget child;
  final String? chatId;

  const ChatBackgroundWallpaper({
    super.key,
    required this.child,
    this.chatId,
  });

  @override
  State<ChatBackgroundWallpaper> createState() => _ChatBackgroundWallpaperState();
}

class _ChatBackgroundWallpaperState extends State<ChatBackgroundWallpaper> {
  ImageProvider? _cachedImageProvider;
  String? _lastLoadedPath;

  void _syncImageProvider(String? path) {
    if (path == _lastLoadedPath) return;
    _lastLoadedPath = path;
    if (path != null && path.isNotEmpty) {
      _cachedImageProvider = ChatThemeService.instance.getOptimizedImageProvider(path);
      return;
    }
    _cachedImageProvider = null;
  }

  @override
  void initState() {
    super.initState();
    _syncImageProvider(ChatThemeService.instance.getEffectiveWallpaperPath(widget.chatId));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncImageProvider(ChatThemeService.instance.getEffectiveWallpaperPath(widget.chatId));
    if (_cachedImageProvider != null) {
      precacheImage(_cachedImageProvider!, context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeService = ChatThemeService.instance;
    final effectivePath = themeService.getEffectiveWallpaperPath(widget.chatId);
    _syncImageProvider(effectivePath);
    final screenSize = MediaQuery.sizeOf(context);

    return AnimatedBuilder(
      animation: themeService,
      builder: (context, _) {
        final currentTheme = themeService.getEffectiveTheme(widget.chatId);
        final wallpaperDim = themeService.getEffectiveWallpaperDim(widget.chatId);
        final isDoodleEnabled = themeService.getEffectiveDoodleEnabled(widget.chatId);
        final doodleOpacity = themeService.getEffectiveDoodleOpacity(widget.chatId);

        return ClipRect(
          child: Stack(
            children: [
              // 1. Fixed-Dimension Stationary Background Layer
              // Uses physical screen dimensions so keyboard appearance never forces repainting
              Positioned(
                top: 0,
                left: 0,
                width: screenSize.width,
                height: screenSize.height,
                child: RepaintBoundary(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Primary Structured Gradient Foundation (Always active underneath so zero blank/white flicker occurs)
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: currentTheme.gradientColors,
                          ),
                        ),
                      ),

                      // Atmospheric Warmth
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: const Alignment(0.0, -0.3),
                              radius: 1.2,
                              colors: [
                                currentTheme.primaryGlow.withValues(alpha: currentTheme.isLight ? 0.03 : 0.08),
                                Colors.transparent,
                              ],
                              stops: const [0.0, 1.0],
                            ),
                          ),
                        ),
                      ),

                      // Custom Image Wallpaper Layer (Pre-warmed, memory-cached, display-bounded)
                      if (_cachedImageProvider != null) ...[
                        Positioned.fill(
                          child: Image(
                            image: _cachedImageProvider!,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                            frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
                              if (wasSynchronouslyLoaded || frame != null) {
                                return child;
                              }
                              return const SizedBox.shrink();
                            },
                          ),
                        ),
                        Positioned.fill(
                          child: Container(
                            color: Colors.black.withValues(alpha: wallpaperDim),
                          ),
                        ),
                      ],

                      // Cinema & Social Doodle Pattern Overlay (Popcorn, camera, clapperboard, stars, gamepad)
                      if (isDoodleEnabled)
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _CinemaDoodlePatternPainter(
                              opacity: doodleOpacity,
                              isLight: currentTheme.isLight,
                            ),
                            isComplex: true,
                            willChange: false,
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              // 2. Foreground Content
              widget.child,
            ],
          ),
        );
      },
    );
  }
}

/// Handcrafted Cinema, Entertainment & Chat Doodle Pattern Painter
class _CinemaDoodlePatternPainter extends CustomPainter {
  final double opacity;
  final bool isLight;

  _CinemaDoodlePatternPainter({
    this.opacity = 0.08,
    this.isLight = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Smooth, distinct visibility curve tailored for both light & dark backdrops
    final effectiveOpacity = (opacity * (isLight ? 1.55 : 1.35)).clamp(0.075, 0.22);
    final Color doodleColor = isLight ? const Color(0xFF5D4037) : Colors.white;

    final paint = Paint()
      ..color = doodleColor.withValues(alpha: effectiveOpacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.35
      ..isAntiAlias = true
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fillPaint = Paint()
      ..color = doodleColor.withValues(alpha: effectiveOpacity * 0.32)
      ..isAntiAlias = true
      ..style = PaintingStyle.fill;

    const double stepX = 110.0;
    const double stepY = 115.0;

    int itemIdx = 0;
    for (double y = 25.0; y < size.height + stepY; y += stepY) {
      final isOddRow = ((y / stepY).round() % 2) == 1;
      final startX = isOddRow ? 30.0 : (30.0 + stepX / 2);

      for (double x = startX; x < size.width + stepX; x += stepX) {
        canvas.save();
        canvas.translate(x, y);

        // Gentle playful angle for organic doodle aesthetic
        final angle = ((itemIdx % 7) - 3) * 0.07;
        canvas.rotate(angle);

        switch (itemIdx % 8) {
          case 0:
            _drawPopcorn(canvas, paint, fillPaint);
            break;
          case 1:
            _drawClapperboard(canvas, paint, fillPaint);
            break;
          case 2:
            _drawCamera(canvas, paint, fillPaint);
            break;
          case 3:
            _drawStar(canvas, paint, fillPaint);
            break;
          case 4:
            _drawGamepad(canvas, paint, fillPaint);
            break;
          case 5:
            _drawHeart(canvas, paint, fillPaint);
            break;
          case 6:
            _drawChatBubble(canvas, paint, fillPaint);
            break;
          case 7:
            _drawFilmReel(canvas, paint, fillPaint);
            break;
        }

        canvas.restore();
        itemIdx++;
      }
    }
  }

  void _drawPopcorn(Canvas canvas, Paint paint, Paint fillPaint) {
    // Tub body with soft fill
    final tub = Path()
      ..moveTo(-10, -2)
      ..lineTo(-7, 14)
      ..lineTo(7, 14)
      ..lineTo(10, -2)
      ..close();
    canvas.drawPath(tub, fillPaint);
    canvas.drawPath(tub, paint);

    // Tub vertical stripes
    canvas.drawLine(const Offset(-3.5, -2), const Offset(-2.5, 14), paint);
    canvas.drawLine(const Offset(3.5, -2), const Offset(2.5, 14), paint);

    // Popcorn puffs on top
    canvas.drawCircle(const Offset(-6, -7), 4.2, fillPaint);
    canvas.drawCircle(const Offset(-6, -7), 4.2, paint);
    canvas.drawCircle(const Offset(0, -9), 4.6, fillPaint);
    canvas.drawCircle(const Offset(0, -9), 4.6, paint);
    canvas.drawCircle(const Offset(6, -7), 4.2, fillPaint);
    canvas.drawCircle(const Offset(6, -7), 4.2, paint);
  }

  void _drawClapperboard(Canvas canvas, Paint paint, Paint fillPaint) {
    // Slate body with soft fill
    final slate = RRect.fromRectAndRadius(const Rect.fromLTWH(-11, -3, 22, 17), const Radius.circular(2.5));
    canvas.drawRRect(slate, fillPaint);
    canvas.drawRRect(slate, paint);

    // Angled clapper bar on top
    canvas.save();
    canvas.rotate(-0.14);
    final clapperBar = RRect.fromRectAndRadius(const Rect.fromLTWH(-12, -9, 24, 6), const Radius.circular(2));
    canvas.drawRRect(clapperBar, fillPaint);
    canvas.drawRRect(clapperBar, paint);

    // Stripes on clapper
    canvas.drawLine(const Offset(-6, -9), const Offset(-3, -3), paint);
    canvas.drawLine(const Offset(1, -9), const Offset(4, -3), paint);
    canvas.drawLine(const Offset(8, -9), const Offset(11, -3), paint);
    canvas.restore();
  }

  void _drawCamera(Canvas canvas, Paint paint, Paint fillPaint) {
    // Body with soft fill
    final body = RRect.fromRectAndRadius(const Rect.fromLTWH(-10, -6, 17, 14), const Radius.circular(3.5));
    canvas.drawRRect(body, fillPaint);
    canvas.drawRRect(body, paint);

    // Lens
    final lens = Path()
      ..moveTo(7, -3)
      ..lineTo(12, -7)
      ..lineTo(12, 7)
      ..lineTo(7, 3)
      ..close();
    canvas.drawPath(lens, fillPaint);
    canvas.drawPath(lens, paint);

    // Inner camera objective circle
    canvas.drawCircle(const Offset(-1.5, 1), 3.2, paint);

    // Flash / shutter bump
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-6, -9, 5, 3), const Radius.circular(1)),
      paint,
    );
  }

  void _drawStar(Canvas canvas, Paint paint, Paint fillPaint) {
    const int points = 5;
    const double outerRadius = 8.8;
    const double innerRadius = 4.0;
    final path = Path();

    for (int i = 0; i < points * 2; i++) {
      final double r = (i.isEven) ? outerRadius : innerRadius;
      final double a = (i * math.pi / points) - math.pi / 2;
      final double px = r * math.cos(a);
      final double py = r * math.sin(a);
      if (i == 0) {
        path.moveTo(px, py);
      } else {
        path.lineTo(px, py);
      }
    }
    path.close();
    canvas.drawPath(path, fillPaint);
    canvas.drawPath(path, paint);
  }

  void _drawGamepad(Canvas canvas, Paint paint, Paint fillPaint) {
    // Controller body with soft fill
    final body = RRect.fromRectAndRadius(const Rect.fromLTWH(-12, -6, 24, 13), const Radius.circular(6));
    canvas.drawRRect(body, fillPaint);
    canvas.drawRRect(body, paint);

    // D-pad cross on left
    canvas.drawLine(const Offset(-8.5, 0), const Offset(-3.5, 0), paint);
    canvas.drawLine(const Offset(-6, -2.5), const Offset(-6, 2.5), paint);

    // 2 action buttons on right
    canvas.drawCircle(const Offset(4.5, -2), 1.4, fillPaint);
    canvas.drawCircle(const Offset(4.5, -2), 1.4, paint);
    canvas.drawCircle(const Offset(7.5, 1), 1.4, fillPaint);
    canvas.drawCircle(const Offset(7.5, 1), 1.4, paint);
  }

  void _drawHeart(Canvas canvas, Paint paint, Paint fillPaint) {
    final path = Path();
    path.moveTo(0, 3.5);
    path.cubicTo(-8.5, -5.5, -8.5, -11.5, 0, -6.5);
    path.cubicTo(8.5, -11.5, 8.5, -5.5, 0, 3.5);
    canvas.drawPath(path, fillPaint);
    canvas.drawPath(path, paint);
  }

  void _drawChatBubble(Canvas canvas, Paint paint, Paint fillPaint) {
    final bubble = Path();
    bubble.addRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-10, -8, 20, 14), const Radius.circular(5.5)));
    // Tail
    bubble.moveTo(-5, 6);
    bubble.lineTo(-8, 10);
    bubble.lineTo(-2, 6);
    canvas.drawPath(bubble, fillPaint);
    canvas.drawPath(bubble, paint);

    // Three inner message dots
    canvas.drawCircle(const Offset(-4.5, -1), 1.1, paint);
    canvas.drawCircle(const Offset(0, -1), 1.1, paint);
    canvas.drawCircle(const Offset(4.5, -1), 1.1, paint);
  }

  void _drawFilmReel(Canvas canvas, Paint paint, Paint fillPaint) {
    canvas.drawCircle(Offset.zero, 8.8, fillPaint);
    canvas.drawCircle(Offset.zero, 8.8, paint);
    canvas.drawCircle(Offset.zero, 3.2, paint);
    for (int i = 0; i < 4; i++) {
      final a = i * math.pi / 2;
      canvas.drawCircle(Offset(5.8 * math.cos(a), 5.8 * math.sin(a)), 1.5, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CinemaDoodlePatternPainter oldDelegate) =>
      oldDelegate.opacity != opacity || oldDelegate.isLight != isLight;
}
