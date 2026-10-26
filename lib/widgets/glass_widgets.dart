import 'dart:ui';
import 'package:flutter/material.dart';
import '../utils/constants.dart';
import '../providers/theme_provider.dart';

/// Systematic High-Performance Glassmorphism Suite for CNEVOZ
/// Provides frosted glass containers, cards, ambient aura backgrounds, and interactive glass buttons.

/// 1. Ambient Glass Background with Soft Mesh Aura Lights
/// Provides subtle luminous glow orbs in the background that show through all frosted glass panels.
class GlassBackground extends StatelessWidget {
  final Widget child;
  final bool showOrbs;

  const GlassBackground({
    super.key,
    required this.child,
    this.showOrbs = true,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = ThemeProvider.isCurrentLight;
    final primary = AppColors.primary;
    final primaryLight = AppColors.primaryLight;

    return Stack(
      fit: StackFit.expand,
      children: [
        // Base solid/gradient background
        Container(
          color: AppColors.background,
        ),

        // Ambient mesh lighting orbs (visible through translucent glass)
        if (showOrbs) ...[
          // Top-right luminous ambient orb
          Positioned(
            top: -100,
            right: -80,
            child: IgnorePointer(
              child: Container(
                width: 320,
                height: 320,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      primary.withValues(alpha: isLight ? 0.12 : 0.22),
                      primary.withValues(alpha: isLight ? 0.04 : 0.08),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.5, 1.0],
                  ),
                ),
              ),
            ),
          ),

          // Bottom-left soft glow orb
          Positioned(
            bottom: -60,
            left: -80,
            child: IgnorePointer(
              child: Container(
                width: 300,
                height: 300,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      primaryLight.withValues(alpha: isLight ? 0.10 : 0.18),
                      primaryLight.withValues(alpha: isLight ? 0.03 : 0.06),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.5, 1.0],
                  ),
                ),
              ),
            ),
          ),
        ],

        // Main content foreground
        child,
      ],
    );
  }
}

/// 2. Universal Frosted Glass Container with Dual Specular Sheen Border
class GlassContainer extends StatelessWidget {
  final Widget child;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final double blur;
  final Color? color;
  final Color? borderColor;
  final double borderWidth;
  final List<BoxShadow>? shadows;
  final Gradient? gradient;
  final Clip clipBehavior;

  const GlassContainer({
    super.key,
    required this.child,
    this.width,
    this.height,
    this.padding,
    this.margin,
    this.borderRadius = 16.0,
    this.blur = 20.0,
    this.color,
    this.borderColor,
    this.borderWidth = 1.0,
    this.shadows,
    this.gradient,
    this.clipBehavior = Clip.antiAlias,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = ThemeProvider.isCurrentLight;
    final defaultGlassColor = isLight
        ? Colors.white.withValues(alpha: 0.72)
        : AppColors.surface.withValues(alpha: 0.65);

    final defaultBorderColor = borderColor ?? AppColors.glassBorder;

    final containerDecoration = BoxDecoration(
      color: color ?? defaultGlassColor,
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(
        color: defaultBorderColor,
        width: borderWidth,
      ),
      gradient: gradient ??
          LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isLight
                ? [
                    Colors.white.withValues(alpha: 0.85),
                    Colors.white.withValues(alpha: 0.60),
                  ]
                : [
                    Colors.white.withValues(alpha: 0.08),
                    Colors.white.withValues(alpha: 0.02),
                  ],
          ),
      boxShadow: shadows ?? AppColors.glassShadow,
    );

    Widget content = Container(
      width: width,
      height: height,
      padding: padding,
      decoration: containerDecoration,
      child: child,
    );

    if (blur > 0) {
      content = ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        clipBehavior: clipBehavior,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: content,
        ),
      );
    }

    if (margin != null) {
      content = Padding(padding: margin!, child: content);
    }

    return content;
  }
}

/// 3. Interactive Glass Card with Press Ripple & Specular Sheen
class GlassCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final double blur;
  final Color? color;
  final Color? borderColor;
  final double borderWidth;
  final bool isSelected;
  final Color? selectedBorderColor;

  const GlassCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = const EdgeInsets.all(12),
    this.margin,
    this.borderRadius = 16.0,
    this.blur = 16.0,
    this.color,
    this.borderColor,
    this.borderWidth = 1.0,
    this.isSelected = false,
    this.selectedBorderColor,
  });

  @override
  Widget build(BuildContext context) {
    final activeBorderColor = isSelected
        ? (selectedBorderColor ?? AppColors.primaryLight)
        : (borderColor ?? AppColors.glassBorder);

    final activeBorderWidth = isSelected ? 1.5 : borderWidth;

    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(borderRadius),
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: BorderRadius.circular(borderRadius),
          splashColor: AppColors.primary.withValues(alpha: 0.12),
          highlightColor: AppColors.primaryLight.withValues(alpha: 0.06),
          child: GlassContainer(
            borderRadius: borderRadius,
            blur: blur,
            padding: padding,
            color: color,
            borderColor: activeBorderColor,
            borderWidth: activeBorderWidth,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// 4. Frosted Glass Button with Ambient Glow
class GlassButton extends StatelessWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final EdgeInsetsGeometry? padding;
  final double borderRadius;
  final Color? backgroundColor;
  final Color? borderColor;
  final bool isPrimary;
  final double? width;
  final double? height;

  const GlassButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    this.borderRadius = 12.0,
    this.backgroundColor,
    this.borderColor,
    this.isPrimary = false,
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = ThemeProvider.isCurrentLight;

    Color bg;
    if (backgroundColor != null) {
      bg = backgroundColor!;
    } else if (isPrimary) {
      bg = AppColors.primary.withValues(alpha: 0.85);
    } else {
      bg = isLight
          ? Colors.white.withValues(alpha: 0.70)
          : Colors.white.withValues(alpha: 0.08);
    }

    final border = borderColor ??
        (isPrimary
            ? AppColors.primaryLight.withValues(alpha: 0.6)
            : AppColors.glassBorder);

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: isPrimary ? AppColors.glowShadow : AppColors.glassShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onPressed,
              borderRadius: BorderRadius.circular(borderRadius),
              splashColor: Colors.white.withValues(alpha: 0.15),
              highlightColor: Colors.white.withValues(alpha: 0.05),
              child: Container(
                padding: padding,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(borderRadius),
                  border: Border.all(color: border, width: 1.0),
                ),
                alignment: Alignment.center,
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
