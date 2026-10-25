import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../services/chat_theme_service.dart';

/// Ultra-Premium Structured Chat Wallpaper Background
/// Features smooth ambient warmth, soft vignette lighting, and a delicate cinema & social doodle pattern.
class ChatBackgroundWallpaper extends StatelessWidget {
  final Widget child;

  const ChatBackgroundWallpaper({
    super.key,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final themeService = ChatThemeService.instance;

    return AnimatedBuilder(
      animation: themeService,
      builder: (context, _) {
        final currentTheme = themeService.currentTheme;

        return ClipRect(
          child: Stack(
            children: [
              // 1. Isolate Heavy Background & Pattern Painter inside a RepaintBoundary
              Positioned.fill(
                child: RepaintBoundary(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Dynamic Theme Gradient Background or Custom Image Wallpaper
                      if (themeService.customImagePath != null &&
                          File(themeService.customImagePath!).existsSync()) ...[
                        Positioned.fill(
                          child: Image.file(
                            File(themeService.customImagePath!),
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned.fill(
                          child: Container(
                            color: Colors.black.withValues(alpha: themeService.wallpaperDim),
                          ),
                        ),
                      ] else ...[
                        // Primary Structured Gradient Foundation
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
                      ],

                      // Cinema & Social Doodle Pattern Overlay (Popcorn, camera, clapperboard, stars, gamepad)
                      if (themeService.isDoodleEnabled)
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _CinemaDoodlePatternPainter(
                              opacity: themeService.doodleOpacity,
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
              child,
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
    this.opacity = 0.035,
    this.isLight = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final effectiveOpacity = isLight ? 0.055 : 0.035;
    final Color doodleColor = isLight ? const Color(0xFF6B4636) : Colors.white;

    final paint = Paint()
      ..color = doodleColor.withValues(alpha: effectiveOpacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fillPaint = Paint()
      ..color = doodleColor.withValues(alpha: effectiveOpacity * 0.45)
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

        // Small rotation for playful doodle feel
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
            _drawCamera(canvas, paint);
            break;
          case 3:
            _drawStar(canvas, paint, fillPaint);
            break;
          case 4:
            _drawGamepad(canvas, paint);
            break;
          case 5:
            _drawHeart(canvas, paint, fillPaint);
            break;
          case 6:
            _drawChatBubble(canvas, paint);
            break;
          case 7:
            _drawFilmReel(canvas, paint);
            break;
        }

        canvas.restore();
        itemIdx++;
      }
    }
  }

  void _drawPopcorn(Canvas canvas, Paint paint, Paint fillPaint) {
    // Tub body
    final tub = Path()
      ..moveTo(-10, -2)
      ..lineTo(-7, 14)
      ..lineTo(7, 14)
      ..lineTo(10, -2)
      ..close();
    canvas.drawPath(tub, paint);

    // Tub vertical stripes
    canvas.drawLine(const Offset(-2, -2), const Offset(-1.5, 14), paint);
    canvas.drawLine(const Offset(2, -2), const Offset(1.5, 14), paint);

    // Popcorn puffs on top
    canvas.drawCircle(const Offset(-6, -7), 4.0, paint);
    canvas.drawCircle(const Offset(0, -9), 4.5, paint);
    canvas.drawCircle(const Offset(6, -7), 4.0, paint);
  }

  void _drawClapperboard(Canvas canvas, Paint paint, Paint fillPaint) {
    // Slate body
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-11, -3, 22, 17), const Radius.circular(2)),
      paint,
    );
    // Angled clapper bar on top
    canvas.save();
    canvas.rotate(-0.15);
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-12, -9, 24, 6), const Radius.circular(2)),
      paint,
    );
    // Stripes on clapper
    canvas.drawLine(const Offset(-6, -9), const Offset(-3, -3), paint);
    canvas.drawLine(const Offset(1, -9), const Offset(4, -3), paint);
    canvas.restore();
  }

  void _drawCamera(Canvas canvas, Paint paint) {
    // Body
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-10, -6, 17, 14), const Radius.circular(3)),
      paint,
    );
    // Lens
    final lens = Path()
      ..moveTo(7, -3)
      ..lineTo(12, -7)
      ..lineTo(12, 7)
      ..lineTo(7, 3)
      ..close();
    canvas.drawPath(lens, paint);

    // Flash / shutter bump
    canvas.drawRect(const Rect.fromLTWH(-6, -9, 5, 3), paint);
  }

  void _drawStar(Canvas canvas, Paint paint, Paint fillPaint) {
    const int points = 5;
    const double outerRadius = 8.5;
    const double innerRadius = 3.8;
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
    canvas.drawPath(path, paint);
  }

  void _drawGamepad(Canvas canvas, Paint paint) {
    // Controller body
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-12, -6, 24, 13), const Radius.circular(6)),
      paint,
    );
    // D-pad cross on left
    canvas.drawLine(const Offset(-8, -1), const Offset(-4, -1), paint);
    canvas.drawLine(const Offset(-6, -3), const Offset(-6, 1), paint);

    // 2 buttons on right
    canvas.drawCircle(const Offset(5, -2), 1.2, paint);
    canvas.drawCircle(const Offset(7, 1), 1.2, paint);
  }

  void _drawHeart(Canvas canvas, Paint paint, Paint fillPaint) {
    final path = Path();
    path.moveTo(0, 3);
    path.cubicTo(-8, -5, -8, -11, 0, -6);
    path.cubicTo(8, -11, 8, -5, 0, 3);
    canvas.drawPath(path, paint);
  }

  void _drawChatBubble(Canvas canvas, Paint paint) {
    final bubble = Path();
    bubble.addRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-10, -8, 20, 14), const Radius.circular(5)));
    // Tail
    bubble.moveTo(-5, 6);
    bubble.lineTo(-8, 10);
    bubble.lineTo(-2, 6);
    canvas.drawPath(bubble, paint);
  }

  void _drawFilmReel(Canvas canvas, Paint paint) {
    canvas.drawCircle(Offset.zero, 8.5, paint);
    canvas.drawCircle(Offset.zero, 3.0, paint);
    for (int i = 0; i < 4; i++) {
      final a = i * math.pi / 2;
      canvas.drawCircle(Offset(5.5 * math.cos(a), 5.5 * math.sin(a)), 1.4, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CinemaDoodlePatternPainter oldDelegate) =>
      oldDelegate.opacity != opacity || oldDelegate.isLight != isLight;
}
