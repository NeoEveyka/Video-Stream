import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Custom-painted Popcorn Bucket & Film Clapperboard Illustration
/// Matching the exact artwork shown on the top-right of CNEVOZ Watch Party screens
class WatchPartyBannerArt extends StatelessWidget {
  final double width;
  final double height;
  final bool isDark;

  const WatchPartyBannerArt({
    super.key,
    this.width = 115,
    this.height = 100,
    this.isDark = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _WatchPartyArtPainter(isDark: isDark),
      ),
    );
  }
}

class _WatchPartyArtPainter extends CustomPainter {
  final bool isDark;

  _WatchPartyArtPainter({this.isDark = false});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Soft Warm Pastel Background glow/arc
    final bgPaint = Paint()
      ..color = isDark
          ? const Color(0xFFFDE8D7).withValues(alpha: 0.15)
          : const Color(0xFFFDE8D7).withValues(alpha: 0.65)
      ..style = PaintingStyle.fill;
    final bgPath = Path()
      ..moveTo(w * 0.1, h * 0.5)
      ..quadraticBezierTo(w * 0.25, h * 0.05, w * 0.95, h * 0.1)
      ..lineTo(w, h * 0.95)
      ..quadraticBezierTo(w * 0.45, h * 0.95, w * 0.1, h * 0.5)
      ..close();
    canvas.drawPath(bgPath, bgPaint);

    // Decorative sparkle stars
    _drawSparkle(canvas, Offset(w * 0.12, h * 0.72), 3.5, const Color(0xFF38BDF8));
    _drawSparkle(canvas, Offset(w * 0.18, h * 0.25), 4.0, const Color(0xFFF59E0B));
    _drawSparkle(canvas, Offset(w * 0.92, h * 0.05), 3.0, const Color(0xFFF59E0B));

    // 2. Film Clapperboard (in the background, tilted to the right)
    canvas.save();
    canvas.translate(w * 0.74, h * 0.48);
    canvas.rotate(0.12);

    final clapperRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: w * 0.44, height: h * 0.42),
      const Radius.circular(7),
    );

    // Clapperboard Body (Deep Slate Navy)
    final clapperPaint = Paint()
      ..color = const Color(0xFF0F2648)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(clapperRect, clapperPaint);

    // Clapperboard Slate Top Strip (Striped)
    final topBarRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(-w * 0.22, -h * 0.21, w * 0.44, h * 0.11),
      topLeft: const Radius.circular(7),
      topRight: const Radius.circular(7),
    );
    final topBarPaint = Paint()..color = const Color(0xFF1E3A60);
    canvas.drawRRect(topBarRect, topBarPaint);

    // White diagonal chevrons on top bar
    final stripePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    for (double x = -w * 0.18; x <= w * 0.18; x += 9.0) {
      canvas.drawLine(
        Offset(x, -h * 0.11),
        Offset(x + 6, -h * 0.21),
        stripePaint,
      );
    }

    // Play icon on Clapperboard center
    final playTriangle = Path()
      ..moveTo(-w * 0.04, -h * 0.05)
      ..lineTo(w * 0.06, 0)
      ..lineTo(-w * 0.04, h * 0.05)
      ..close();
    final playPaint = Paint()
      ..color = const Color(0xFF38BDF8)
      ..style = PaintingStyle.fill;
    canvas.drawPath(playTriangle, playPaint);

    canvas.restore();

    // 3. Popcorn Bucket (in the foreground, tilted slightly left)
    canvas.save();
    canvas.translate(w * 0.38, h * 0.62);
    canvas.rotate(-0.08);

    // Bucket Trapeze Path (Tapered Bucket)
    final bucketPath = Path()
      ..moveTo(-w * 0.22, -h * 0.16)
      ..lineTo(w * 0.22, -h * 0.16)
      ..lineTo(w * 0.17, h * 0.28)
      ..lineTo(-w * 0.17, h * 0.28)
      ..close();

    // Bucket Background (White base)
    final whitePaint = Paint()..color = Colors.white;
    canvas.drawPath(bucketPath, whitePaint);

    // Red Stripes
    canvas.save();
    canvas.clipPath(bucketPath);
    final redPaint = Paint()..color = const Color(0xFFEF4444);

    // 5 vertical red stripes
    final stripeWidth = w * 0.07;
    for (double sx = -w * 0.22; sx <= w * 0.22; sx += stripeWidth * 1.8) {
      canvas.drawRect(
        Rect.fromLTWH(sx, -h * 0.2, stripeWidth, h * 0.55),
        redPaint,
      );
    }
    canvas.restore();

    // Subtle bucket rim highlight
    final rimPaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    canvas.drawPath(bucketPath, rimPaint);

    // 4. Popping Yellow Fluffy Popcorn Kernels overflowing the bucket
    final kernelPaint = Paint()..color = const Color(0xFFFACC15);
    final kernelShadow = Paint()..color = const Color(0xFFEAB308);

    final kernels = [
      [-w * 0.16, -h * 0.19, 7.5],
      [-w * 0.08, -h * 0.22, 9.0],
      [0.0, -h * 0.24, 10.0],
      [w * 0.09, -h * 0.21, 8.5],
      [w * 0.16, -h * 0.18, 7.0],
      [-w * 0.04, -h * 0.29, 8.0],
      [w * 0.05, -h * 0.30, 8.5],
      [-w * 0.12, -h * 0.27, 6.5],
      [w * 0.13, -h * 0.26, 7.0],
    ];

    for (final k in kernels) {
      canvas.drawCircle(Offset(k[0], k[1] + 1.2), k[2], kernelShadow);
      canvas.drawCircle(Offset(k[0], k[1]), k[2], kernelPaint);
    }

    canvas.restore();

    // Little floating popcorn kernels & little friends popping on the side
    final floatCorn1 = Paint()..color = const Color(0xFFFDE047);
    canvas.drawCircle(Offset(w * 0.14, h * 0.42), 4.5, floatCorn1);
    canvas.drawCircle(Offset(w * 0.88, h * 0.76), 5.0, floatCorn1);
  }

  void _drawSparkle(Canvas canvas, Offset center, double radius, Color color) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final path = Path();
    for (int i = 0; i < 4; i++) {
      final angle = i * (math.pi / 2);
      final nextAngle = angle + (math.pi / 4);
      final p1 = Offset(center.dx + math.cos(angle) * radius, center.dy + math.sin(angle) * radius);
      final p2 = Offset(center.dx + math.cos(nextAngle) * (radius * 0.35), center.dy + math.sin(nextAngle) * (radius * 0.35));
      if (i == 0) {
        path.moveTo(p1.dx, p1.dy);
      } else {
        path.lineTo(p1.dx, p1.dy);
      }
      path.lineTo(p2.dx, p2.dy);
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
