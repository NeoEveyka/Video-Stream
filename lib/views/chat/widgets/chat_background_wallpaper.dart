import 'dart:io';
import 'package:flutter/material.dart';
import '../../../services/chat_theme_service.dart';

/// Ultra-Premium Structured Chat Wallpaper Background
/// Features smooth ambient depth, soft vignette lighting, and a refined architectural micro-grid pattern.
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
              // strictly bounded to parent container (prevents desktop overflow leaks)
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
                    // Dynamic darkening scrim to manage custom photo wallpaper brightness & legibility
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

                    // Atmospheric Ambient Glow (Smoothly blended, no harsh circle edges)
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: const Alignment(0.0, -0.4),
                            radius: 1.1,
                            colors: [
                              currentTheme.primaryGlow.withValues(alpha: 0.10),
                              currentTheme.secondaryGlow.withValues(alpha: 0.04),
                              Colors.transparent,
                            ],
                            stops: const [0.0, 0.55, 1.0],
                          ),
                        ),
                      ),
                    ),

                    // Soft Ambient Vignette for Header and Footer Contrast (Dark Themes only)
                    if (!currentTheme.isLight)
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.28),
                                Colors.transparent,
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.35),
                              ],
                              stops: const [0.0, 0.15, 0.82, 1.0],
                            ),
                          ),
                        ),
                      ),
                  ],

                  // Structured Architectural Grid & Micro-Matrix Pattern Overlay
                  if (themeService.isDoodleEnabled)
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _StructuredChatPatternPainter(
                          opacity: themeService.doodleOpacity,
                          accentColor: currentTheme.accentColor,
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

/// Structured Luxury Geometric Micro-Grid & Dot-Matrix Pattern Painter
class _StructuredChatPatternPainter extends CustomPainter {
  final double opacity;
  final Color accentColor;
  final bool isLight;

  _StructuredChatPatternPainter({
    this.opacity = 0.035,
    this.accentColor = Colors.white,
    this.isLight = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final effectiveOpacity = opacity.clamp(0.015, 0.08);
    final Color basePatternColor = isLight ? const Color(0xFF0A1128) : Colors.white;

    // Subtle grid lines
    final linePaint = Paint()
      ..color = basePatternColor.withValues(alpha: effectiveOpacity * (isLight ? 0.35 : 0.45))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6;

    // Crosshairs & node points
    final crossPaint = Paint()
      ..color = basePatternColor.withValues(alpha: effectiveOpacity * (isLight ? 0.8 : 1.2))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;

    // Dot matrix paint
    final dotPaint = Paint()
      ..color = basePatternColor.withValues(alpha: effectiveOpacity * (isLight ? 0.7 : 0.9))
      ..style = PaintingStyle.fill;

    // Subtle accent diamond nodes
    final accentDiamondPaint = Paint()
      ..color = accentColor.withValues(alpha: effectiveOpacity * 1.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75;

    const spacing = 44.0;
    const crossSize = 3.0;

    // Draw structured horizontal & vertical subtle guide matrix
    for (double x = 0; x <= size.width + spacing; x += spacing) {
      for (double y = 0; y <= size.height + spacing; y += spacing) {
        final col = (x / spacing).round();
        final row = (y / spacing).round();

        // 1. Grid Intersection Crosshairs
        canvas.drawLine(
          Offset(x - crossSize, y),
          Offset(x + crossSize, y),
          crossPaint,
        );
        canvas.drawLine(
          Offset(x, y - crossSize),
          Offset(x, y + crossSize),
          crossPaint,
        );

        // 2. Center Matrix Dots between grid cells
        final centerX = x + (spacing / 2);
        final centerY = y + (spacing / 2);
        if (centerX < size.width && centerY < size.height) {
          if ((col + row) % 3 == 0) {
            // Elegant micro diamond
            final dPath = Path()
              ..moveTo(centerX, centerY - 2.5)
              ..lineTo(centerX + 2.5, centerY)
              ..lineTo(centerX, centerY + 2.5)
              ..lineTo(centerX - 2.5, centerY)
              ..close();
            canvas.drawPath(dPath, accentDiamondPaint);
          } else {
            // Crisp micro dot
            canvas.drawCircle(Offset(centerX, centerY), 0.9, dotPaint);
          }
        }
      }
    }

    // Draw ultra-light subtle structured line grid in background
    for (double x = 0; x <= size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), linePaint);
    }
    for (double y = 0; y <= size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
