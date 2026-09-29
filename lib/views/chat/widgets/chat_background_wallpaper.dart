import 'dart:io';
import 'package:flutter/material.dart';
import '../../../services/chat_theme_service.dart';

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

        return Stack(
          children: [
            // 1. Isolate Heavy Background & Doodle Painter inside RepaintBoundary to eliminate scroll lag
            RepaintBoundary(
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
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: currentTheme.gradientColors,
                        ),
                      ),
                    ),

                    // Dynamic Primary & Secondary Radial Glow Orbs
                    Positioned(
                      top: -60,
                      right: -40,
                      child: Container(
                        width: 260,
                        height: 260,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: currentTheme.primaryGlow.withValues(alpha: 0.09),
                          boxShadow: [
                            BoxShadow(
                              color: currentTheme.primaryGlow.withValues(alpha: 0.15),
                              blurRadius: 110,
                              spreadRadius: 40,
                            ),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 90,
                      left: -40,
                      child: Container(
                        width: 230,
                        height: 230,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: currentTheme.secondaryGlow.withValues(alpha: 0.07),
                          boxShadow: [
                            BoxShadow(
                              color: currentTheme.secondaryGlow.withValues(alpha: 0.12),
                              blurRadius: 100,
                              spreadRadius: 35,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],

                  // Custom Telegram/WhatsApp Geometric Doodle Painter Overlay
                  if (themeService.isDoodleEnabled)
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _ChatDoodlePainter(opacity: themeService.doodleOpacity),
                        isComplex: true,
                        willChange: false,
                      ),
                    ),
                ],
              ),
            ),

            // 2. Foreground Content
            child,
          ],
        );
      },
    );
  }
}

class _ChatDoodlePainter extends CustomPainter {
  final double opacity;
  _ChatDoodlePainter({this.opacity = 0.04});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15;

    const spacing = 72.0;
    for (double x = 16; x < size.width + spacing; x += spacing) {
      for (double y = 16; y < size.height + spacing; y += spacing) {
        final patternIndex = (((x / spacing).floor() * 7) + (y / spacing).floor()) % 14;
        canvas.save();
        canvas.translate(x, y);

        switch (patternIndex) {
          case 0:
            // Cat face with ears and eyes
            final catPath = Path()
              ..moveTo(-9, -2)
              ..lineTo(-11, -11)
              ..lineTo(-3, -7)
              ..quadraticBezierTo(0, -8, 3, -7)
              ..lineTo(11, -11)
              ..lineTo(9, -2)
              ..quadraticBezierTo(10, 8, 0, 8)
              ..quadraticBezierTo(-10, 8, -9, -2);
            canvas.drawPath(catPath, paint);
            canvas.drawCircle(const Offset(-4, 0), 1.2, paint);
            canvas.drawCircle(const Offset(4, 0), 1.2, paint);
            break;

          case 1:
            // Saturn Planet with Ring
            canvas.drawCircle(Offset.zero, 6.5, paint);
            final ringPath = Path()
              ..addOval(Rect.fromCenter(center: Offset.zero, width: 22, height: 7));
            canvas.save();
            canvas.rotate(-0.35);
            canvas.drawPath(ringPath, paint);
            canvas.restore();
            break;

          case 2:
            // Gamepad Controller
            final pad = Path()
              ..addRRect(RRect.fromRectAndRadius(
                Rect.fromCenter(center: Offset.zero, width: 18, height: 11),
                const Radius.circular(5),
              ));
            canvas.drawPath(pad, paint);
            // D-Pad cross
            canvas.drawLine(const Offset(-5, -2), const Offset(-5, 2), paint);
            canvas.drawLine(const Offset(-7, 0), const Offset(-3, 0), paint);
            // Buttons
            canvas.drawCircle(const Offset(5, -1), 1, paint);
            canvas.drawCircle(const Offset(3, 1), 1, paint);
            break;

          case 3:
            // Paper Airplane
            final plane = Path()
              ..moveTo(-8, 6)
              ..lineTo(8, -6)
              ..lineTo(2, 8)
              ..lineTo(0, 2)
              ..close()
              ..moveTo(8, -6)
              ..lineTo(0, 2);
            canvas.drawPath(plane, paint);
            break;

          case 4:
            // Coffee / Tea Mug with Steam
            final cup = Path()
              ..moveTo(-6, -4)
              ..lineTo(-5, 5)
              ..quadraticBezierTo(0, 7, 5, 5)
              ..lineTo(6, -4)
              ..close();
            canvas.drawPath(cup, paint);
            // Handle
            final handle = Path()
              ..moveTo(6, -2)
              ..quadraticBezierTo(9, -2, 9, 1.5)
              ..quadraticBezierTo(9, 4, 5.5, 4);
            canvas.drawPath(handle, paint);
            // Steam
            canvas.drawLine(const Offset(-2, -6), const Offset(-2, -8), paint);
            canvas.drawLine(const Offset(2, -6), const Offset(2, -8), paint);
            break;

          case 5:
            // Rocket with Fins
            final rocket = Path()
              ..moveTo(0, -9)
              ..quadraticBezierTo(5, -2, 5, 4)
              ..lineTo(-5, 4)
              ..quadraticBezierTo(-5, -2, 0, -9)
              ..close();
            canvas.drawPath(rocket, paint);
            // Fins
            canvas.drawLine(const Offset(-5, 4), const Offset(-8, 7), paint);
            canvas.drawLine(const Offset(5, 4), const Offset(8, 7), paint);
            canvas.drawCircle(const Offset(0, -1), 2, paint);
            break;

          case 6:
            // Musical Double Note
            final music = Path()
              ..addOval(Rect.fromCenter(center: const Offset(-4, 4), width: 4.5, height: 3.5))
              ..addOval(Rect.fromCenter(center: const Offset(4, 1), width: 4.5, height: 3.5));
            canvas.drawPath(music, paint);
            canvas.drawLine(const Offset(-2, 4), const Offset(-2, -6), paint);
            canvas.drawLine(const Offset(6, 1), const Offset(6, -9), paint);
            canvas.drawLine(const Offset(-2, -6), const Offset(6, -9), paint);
            break;

          case 7:
            // Cute Cloud with Droplets
            final cloud = Path()
              ..moveTo(-7, 2)
              ..quadraticBezierTo(-9, 2, -9, 0)
              ..quadraticBezierTo(-9, -3, -6, -3)
              ..quadraticBezierTo(-4, -7, 0, -6)
              ..quadraticBezierTo(5, -7, 7, -3)
              ..quadraticBezierTo(9, -2, 9, 1)
              ..quadraticBezierTo(9, 3, 7, 3)
              ..lineTo(-7, 3)
              ..close();
            canvas.drawPath(cloud, paint);
            canvas.drawLine(const Offset(-3, 6), const Offset(-4, 8), paint);
            canvas.drawLine(const Offset(3, 6), const Offset(2, 8), paint);
            break;

          case 8:
            // Crescent Moon and Tiny Star
            final moon = Path()
              ..moveTo(0, -7)
              ..cubicTo(-6, -7, -8, -1, -5, 6)
              ..cubicTo(-2, 8, 4, 7, 6, 3)
              ..cubicTo(2, 3, 0, 1, 0, -7)
              ..close();
            canvas.drawPath(moon, paint);
            // Star
            canvas.drawLine(const Offset(5, -4), const Offset(5, -2), paint);
            canvas.drawLine(const Offset(4, -3), const Offset(6, -3), paint);
            break;

          case 9:
            // Heart with Sparkle
            final heart = Path()
              ..moveTo(0, 2)
              ..cubicTo(-5, -3, -7, -7, -2, -7)
              ..cubicTo(0, -7, 0, -4, 0, -4)
              ..cubicTo(0, -4, 0, -7, 2, -7)
              ..cubicTo(7, -7, 5, -3, 0, 2)
              ..close();
            canvas.drawPath(heart, paint);
            break;

          case 10:
            // Ice Cream Cone
            final scoop = Path()
              ..addArc(Rect.fromCenter(center: const Offset(0, -3), width: 10, height: 10), 3.14, 3.14);
            canvas.drawPath(scoop, paint);
            final cone = Path()
              ..moveTo(-5, -3)
              ..lineTo(5, -3)
              ..lineTo(0, 8)
              ..close();
            canvas.drawPath(cone, paint);
            break;

          case 11:
            // Boat on Waves
            final hull = Path()
              ..moveTo(-8, 0)
              ..lineTo(8, 0)
              ..lineTo(5, 5)
              ..lineTo(-5, 5)
              ..close();
            canvas.drawPath(hull, paint);
            // Sail
            canvas.drawLine(const Offset(0, 0), const Offset(0, -8), paint);
            final sail = Path()
              ..moveTo(0, -7)
              ..lineTo(6, -2)
              ..lineTo(0, -2)
              ..close();
            canvas.drawPath(sail, paint);
            break;

          case 12:
            // Camera
            final cam = Path()
              ..addRRect(RRect.fromRectAndRadius(
                Rect.fromCenter(center: const Offset(0, 1), width: 16, height: 11),
                const Radius.circular(3),
              ));
            canvas.drawPath(cam, paint);
            canvas.drawCircle(const Offset(0, 1), 3, paint);
            final flash = Path()..moveTo(-3, -4.5)..lineTo(3, -4.5)..lineTo(2, -6)..lineTo(-2, -6)..close();
            canvas.drawPath(flash, paint);
            break;

          case 13:
          default:
            // Headphones
            final band = Path()
              ..addArc(Rect.fromCenter(center: const Offset(0, -1), width: 14, height: 14), 3.14, 3.14);
            canvas.drawPath(band, paint);
            canvas.drawRRect(RRect.fromRectAndRadius(
              Rect.fromCenter(center: const Offset(-7, 2), width: 4, height: 7),
              const Radius.circular(2),
            ), paint);
            canvas.drawRRect(RRect.fromRectAndRadius(
              Rect.fromCenter(center: const Offset(7, 2), width: 4, height: 7),
              const Radius.circular(2),
            ), paint);
            break;
        }

        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
