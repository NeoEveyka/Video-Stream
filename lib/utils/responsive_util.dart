import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Systematic responsive layout utilities and breakpoints for LinkStream.
/// Powers seamless PC/Desktop, Tablet, and Mobile adaptive experiences.
class ResponsiveUtil {
  ResponsiveUtil._();

  // Standard Desktop / Tablet Breakpoints
  static const double mobileBreakpoint = 650.0;
  static const double desktopBreakpoint = 850.0;
  static const double ultraWideBreakpoint = 1450.0;

  /// Returns true if running on desktop OS or web desktop viewport (>= 850px)
  static bool isDesktop(BuildContext context) {
    return MediaQuery.sizeOf(context).width >= desktopBreakpoint;
  }

  /// Returns true if on tablet viewport (650px - 850px)
  static bool isTablet(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return width >= mobileBreakpoint && width < desktopBreakpoint;
  }

  /// Returns true if on mobile viewport (< 650px)
  static bool isMobile(BuildContext context) {
    return MediaQuery.sizeOf(context).width < mobileBreakpoint;
  }

  /// Returns true if device is native desktop OS (Windows, macOS, Linux)
  static bool get isNativeDesktop {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux;
  }

  /// Responsive column count for video & link card feeds
  static int getFeedGridColumns(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width >= 1650) return 5;
    if (width >= 1300) return 4;
    if (width >= 950) return 3;
    if (width >= 650) return 2;
    return 1;
  }

  /// Calculates exact mainAxisExtent for YouTube 16:9 video cards in grid
  static double getFeedCardMainAxisExtent(BuildContext context, {double extraInfoHeight = 98.0}) {
    final width = MediaQuery.sizeOf(context).width;
    final int cols = getFeedGridColumns(context);
    final double hPad = horizontalPadding(context);
    final double spacing = 16.0;
    final double availableWidth = width - (hPad * 2) - ((cols - 1) * spacing);
    final double cardWidth = (availableWidth / cols).clamp(200.0, 600.0);
    final double thumbHeight = cardWidth / (16 / 9);
    return thumbHeight + extraInfoHeight;
  }

  /// Responsive column count for albums & collections
  static int getAlbumGridColumns(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width >= 1450) return 4;
    if (width >= 1050) return 3;
    if (width >= 650) return 2;
    return 2;
  }

  /// Responsive column count for live TV channel grid
  static int getChannelGridColumns(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width >= 1600) return 6;
    if (width >= 1250) return 5;
    if (width >= 900) return 4;
    if (width >= 600) return 3;
    return 2; // Always 2 columns on mobile for modern sleek channel card look
  }

  /// Responsive aspect ratio for live TV cards (taller on desktop to accommodate badges, balanced on mobile)
  static double getChannelCardAspectRatio(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width >= 1250) return 0.92;
    if (width >= 600) return 0.95;
    return 0.88;
  }

  /// Optimal horizontal padding for content areas
  static double horizontalPadding(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width >= 1400) return 36.0;
    if (width >= 850) return 24.0;
    return 14.0;
  }

  /// Desktop dialog max constraints
  static const BoxConstraints desktopDialogConstraints = BoxConstraints(
    maxWidth: 560,
    maxHeight: 760,
  );

  /// Wrap bottom sheets or modal dialogs in desktop-friendly width constraint
  static Widget desktopConstrainedDialog({
    required Widget child,
    double maxWidth = 560,
  }) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
