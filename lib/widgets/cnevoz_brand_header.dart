import 'package:provider/provider.dart';
import '../providers/theme_provider.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../utils/constants.dart';

/// Custom Painter for the distinctive CNEVOZ Circular Monogram Logo
class CnevozLogoPainter extends CustomPainter {
  final Color color;

  const CnevozLogoPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    // ─────────────────────────────────────────────────────────────
    // 1. Stylized Outer 'C' Crescent with flared top serif terminal
    // ─────────────────────────────────────────────────────────────
    final cPath = Path();
    // Outer boundary of 'C'
    cPath.moveTo(w * 0.81, h * 0.19); // top-right serif tip
    cPath.cubicTo(w * 0.73, h * 0.12, w * 0.62, h * 0.08, w * 0.49, h * 0.08); // upper curve
    cPath.cubicTo(w * 0.22, h * 0.08, w * 0.06, h * 0.27, w * 0.06, h * 0.50); // left outer belly
    cPath.cubicTo(w * 0.06, h * 0.70, w * 0.18, h * 0.83, w * 0.41, h * 0.88); // bottom outer sweep
    cPath.lineTo(w * 0.50, h * 0.89); // anchor point into N
    
    // Bottom inner curve coming back up
    cPath.cubicTo(w * 0.30, h * 0.84, w * 0.19, h * 0.70, w * 0.19, h * 0.50); // inner left contour
    cPath.cubicTo(w * 0.19, h * 0.32, w * 0.32, h * 0.19, w * 0.51, h * 0.19); // inner top contour
    cPath.cubicTo(w * 0.60, h * 0.19, w * 0.70, h * 0.23, w * 0.75, h * 0.28); // to inner top-right
    cPath.close();

    canvas.drawPath(cPath, paint);

    // ─────────────────────────────────────────────────────────────
    // 2. Play Triangle (Centered inside 'C' opening)
    // ─────────────────────────────────────────────────────────────
    final playPath = Path();
    // Triangular points with sleek proportions
    final p1 = Offset(w * 0.36, h * 0.26); // Top-left
    final p2 = Offset(w * 0.60, h * 0.39); // Right tip
    final p3 = Offset(w * 0.36, h * 0.53); // Bottom-left

    // Rounded triangle path
    const r = 2.5; // slight corner rounding
    playPath.moveTo(p1.dx, p1.dy + r);
    playPath.quadraticBezierTo(p1.dx, p1.dy, p1.dx + r, p1.dy + (r * 0.6));
    playPath.lineTo(p2.dx - (r * 0.8), p2.dy - (r * 0.5));
    playPath.quadraticBezierTo(p2.dx, p2.dy, p2.dx - (r * 0.8), p2.dy + (r * 0.5));
    playPath.lineTo(p3.dx + r, p3.dy - (r * 0.6));
    playPath.quadraticBezierTo(p3.dx, p3.dy, p3.dx, p3.dy - r);
    playPath.close();

    canvas.drawPath(playPath, paint);

    // ─────────────────────────────────────────────────────────────
    // 3. Lower-right 'N' Monogram
    // ─────────────────────────────────────────────────────────────
    // Left vertical stem, sharp diagonal, and right vertical column with bevel cut
    final nPath = Path();
    final stemW = w * 0.082; // thickness of vertical stems

    // Left stem of N
    final leftX = w * 0.475;
    final topY = h * 0.49;
    final bottomY = h * 0.86;

    nPath.moveTo(leftX, topY);
    nPath.lineTo(leftX + stemW, topY);
    // Diagonal transition from left stem
    nPath.lineTo(w * 0.74, h * 0.75);
    // Right vertical stem top
    nPath.lineTo(w * 0.74, h * 0.49);
    nPath.lineTo(w * 0.74 + stemW * 1.25, h * 0.49);
    // Right vertical outer edge down to sharp bevel bottom
    nPath.lineTo(w * 0.74 + stemW * 1.25, h * 0.91);
    // Sharp bevel angle at bottom of N
    nPath.lineTo(w * 0.74, h * 0.82);
    // Diagonal bottom inner edge
    nPath.lineTo(leftX + stemW, h * 0.58);
    // Left stem bottom
    nPath.lineTo(leftX + stemW, bottomY);
    nPath.lineTo(leftX, bottomY);
    nPath.close();

    canvas.drawPath(nPath, paint);
  }

  @override
  bool shouldRepaint(covariant CnevozLogoPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Standalone CNEVOZ Logo Icon with optional systematic squircle gradient badge
class CnevozLogoIcon extends StatelessWidget {
  final double size;
  final Color? color;
  final bool useBadge;
  final bool useAppIconAsset;
  final String? customAssetPath;

  const CnevozLogoIcon({
    super.key,
    this.size = 36,
    this.color,
    this.useBadge = true,
    this.useAppIconAsset = true,
    this.customAssetPath,
  });

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final isLight = themeData.brightness == Brightness.light;

    if (useAppIconAsset || customAssetPath != null) {
      String assetPath = customAssetPath ?? 'assets/icons/app_icon.png';
      try {
        final theme = Provider.of<ThemeProvider>(context, listen: false);
        assetPath = customAssetPath ?? theme.activeAppIconAsset;
      } catch (_) {}

      final double badgeRadius = (size * 0.26).clamp(6.0, 16.0);
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(badgeRadius),
          border: isLight
              ? null
              : Border.all(
                  color: Colors.white.withValues(alpha: 0.32),
                  width: 1.0,
                ),
          boxShadow: isLight
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.40),
                    blurRadius: size * 0.35,
                    offset: Offset(0, size * 0.08),
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(badgeRadius),
          child: Image.asset(
            assetPath,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => Image.asset(
              'assets/icons/app_icon.png',
              width: size,
              height: size,
              fit: BoxFit.cover,
            ),
          ),
        ),
      );
    }

    final activeColor = color ?? AppColors.primary;

    if (!useBadge) {
      return SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: CnevozLogoPainter(color: activeColor)),
      );
    }

    final double badgeRadius = (size * 0.28).clamp(8.0, 32.0);
    final double innerSize = size * 0.58;
    final primaryBrand = color ?? (isLight ? const Color(0xFF0284C7) : AppColors.primary);
    final accentGlow = isLight ? const Color(0xFF38BDF8) : AppColors.primaryLight;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(badgeRadius),
        border: Border.all(
          color: Colors.white.withValues(alpha: isLight ? 0.45 : 0.32),
          width: 1.2,
        ),
        boxShadow: isLight
            ? null
            : [
                // 1. Omnidirectional Radiant Side Glow (Visible all around the left, right, top & bottom)
                BoxShadow(
                  color: primaryBrand.withValues(
                    alpha: 0.55,
                  ),
                  blurRadius: size * 0.38,
                  spreadRadius: 1.5,
                ),
                // 2. Wide Soft Ambient Aura
                BoxShadow(
                  color: accentGlow.withValues(
                    alpha: 0.35,
                  ),
                  blurRadius: size * 0.65,
                  spreadRadius: 0.5,
                ),
                // 3. Crisp Depth & Grounding Shadow
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.45),
                  blurRadius: size * 0.25,
                  offset: Offset(0, size * 0.10),
                ),
              ],
      ),
      child: Center(
        child: SizedBox(
          width: innerSize,
          height: innerSize,
          child: CustomPaint(
            painter: const CnevozLogoPainter(color: Colors.white),
          ),
        ),
      ),
    );
  }
}

/// Official Systematic CNEVOZ Brand Header
/// Structured with Squircle Badge, Bold Typography, Tag, and Subtitle
class CnevozBrandHeader extends StatelessWidget {
  final double iconSize;
  final double fontSize;
  final Color? brandColor;
  final bool showBadge;
  final bool showTag;
  final String tagText;
  final bool showSubtitle;
  final String subtitle;
  final bool useAppIconAsset;
  final String? customAssetPath;

  const CnevozBrandHeader({
    super.key,
    this.iconSize = 36,
    this.fontSize = 19,
    this.brandColor,
    this.showBadge = true,
    this.showTag = true,
    this.tagText = "STREAM",
    this.showSubtitle = false,
    this.subtitle = "Watch Anywhere",
    this.useAppIconAsset = true,
    this.customAssetPath,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    final primaryTextColor =
        brandColor ??
        (isLight ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC));

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        CnevozLogoIcon(
          size: iconSize,
          useBadge: showBadge,
          useAppIconAsset: useAppIconAsset,
          customAssetPath: customAssetPath,
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  "CNEVOZ",
                  style: GoogleFonts.outfit(
                    fontSize: fontSize,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                    color: primaryTextColor,
                    height: 1.1,
                  ),
                ),
                if (showTag) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(
                        alpha: isLight ? 0.12 : 0.22,
                      ),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: AppColors.primary.withValues(
                          alpha: isLight ? 0.40 : 0.55,
                        ),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      tagText,
                      style: GoogleFonts.inter(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: isLight
                            ? AppColors.primary
                            : AppColors.primaryLight,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (showSubtitle && subtitle.isNotEmpty) ...[
              const SizedBox(height: 1.5),
              Text(
                subtitle,
                style: GoogleFonts.inter(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.2,
                  color: isLight
                      ? const Color(0xFF64748B)
                      : const Color(0xFF94A3B8),
                  height: 1.1,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
