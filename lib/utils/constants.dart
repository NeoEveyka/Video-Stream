import 'package:flutter/material.dart';
import '../providers/theme_provider.dart';

class AppConstants {
  static const String appName = "CNEVOZ";
  static const String appVersion = "1.3.2";

  // ── GitHub Public Releases & In-App Auto-Update ────────────────────────
  static const String githubOwner = "NeoEveyka";
  static const String githubRepo = "EV-Public";
  static const String githubReleasesApiUrl =
      "https://api.github.com/repos/$githubOwner/$githubRepo/releases/latest";
  static const String githubReleasesWebUrl =
      "https://github.com/$githubOwner/$githubRepo/releases";

  // Go High-Speed Video Engine Endpoint (Live Cloud Server)
  static const String goBackendUrl =
      "https://go-video-stream-server.onrender.com";

  // ── Cloudflare Worker — Single Source of Truth ────────────────────────────
  static const String cfWorkerHost =
      'https://2ndbackendterastrem.baniarohan009.workers.dev';

  /// Proxy base — append encoded target URL directly after this string.
  static const String cfWorkerProxyBase = '$cfWorkerHost/proxy?url=';

  // Legacy alias (kept for backward compat — points to same worker)
  static const String cloudflareWorkerUrl = cfWorkerHost;
  static const String renderBackendUrl =
      "https://go-video-stream-server.onrender.com";
  static const String vercelServerUrl =
      "https://iptv-verifier-server.vercel.app";
  static String telegramStreamerUrl =
      "https://go-video-stream-server.onrender.com";

  // Network Headers for CDN Image Loading
  static const Map<String, String> imageHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
    'Referer': 'https://www.pornhub.com/',
  };

  // Fixed Card Sizes (Portrait vs Horizontal)
  static const double cardMaxWidth = 360.0;

  // Portrait Cards (Reels, Shorts, 9:16 Vertical Videos)
  static const double portraitCardMaxWidth = 360.0;
  static const double portraitCardMaxHeight = 460.0;
  static const double portraitCardAspectRatio =
      3 / 4; // Fixed 3:4 vertical aspect ratio for portrait cards

  // Horizontal Cards (YouTube 16:9, Movies, Standard Landscape Videos)
  static const double horizontalCardMaxWidth = 360.0;
  static const double horizontalCardMaxHeight = 320.0;
  static const double horizontalCardAspectRatio =
      16 / 9; // Fixed 16:9 landscape aspect ratio for horizontal cards

  // Dynamic Theme-Bound Corner Radius & Animation Control
  static double get borderRadius => ThemeProvider.currentCornerRadius;
  static bool get enableAnimations => ThemeProvider.currentEnableAnimations;

  // Categories (Includes all YouTube categories & standard video presets)
  static const List<String> categories = [
    "All",
    "Movies",
    "Series",
    "Anime",
    "Live",
    "Party",
    "Albums",
    "Film & Animation",
    "Music",
    "Sports",
    "Gaming",
    "Entertainment",
    "Comedy",
    "News & Politics",
    "Educational",
    "Science & Technology",
    "Shorts / Reels",
    "General",
  ];
}

class AppColors {
  // ── Exact CNEVOZ Brand Static Constants ──────────────────────────────────
  static const Color brandBrown = Color(0xFF6B4636);
  static const Color brandBronze = Color(0xFFC18A65);
  static const Color errorRed = Color(0xFFF04452);
  static const Color onlineGreen = Color(0xFF22C55E);

  // ── Dynamic Semantic Brand Color ─────────────────────────────────────────
  static Color get brand => ThemeProvider.currentBrand;

  // ── Dynamic Backgrounds & Surfaces ───────────────────────────────────────
  static Color get background => ThemeProvider.currentBackground;
  static Color get surface => ThemeProvider.currentSurface;
  static Color get surfaceLight => ThemeProvider.currentSurfaceLight;
  static Color get cardBg => ThemeProvider.currentCardBg;
  static Color get secondaryBackground => ThemeProvider.currentSecondaryBg;
  static Color get secondaryBg => ThemeProvider.currentSecondaryBg;
  static Color get elevatedSurface => ThemeProvider.currentSecondaryBg;
  static Color get glassBorder => ThemeProvider.currentGlassBorder;

  // ── Floating Bar & Glassmorphism Surfaces ────────────────────────────────
  static Color get navBarBg => ThemeProvider.currentNavBarBg;
  static Color get glassSurface => ThemeProvider.currentGlassSurface;
  static Color get glassSurfaceSubtle =>
      ThemeProvider.currentGlassSurfaceSubtle;
  static Color get glassBorderHighlight =>
      ThemeProvider.currentGlassBorderHighlight;

  // ── Dynamic Interactive Palette ──────────────────────────────────────────
  static Color get primary => ThemeProvider.currentPrimary;
  static Color get primaryLight => ThemeProvider.currentPrimaryLight;
  static Color get primaryAccent => ThemeProvider.currentPrimaryAccent;
  static Color get blueHighlight => ThemeProvider.currentBlueHighlight;
  static Color get secondary => ThemeProvider.currentSecondary;

  // ── Semantic Status Colors (Consistent Across Both Themes) ───────────────
  static const Color success = Color(0xFF22C55E); // Green #22C55E
  static const Color online = Color(0xFF22C55E); // Green #22C55E
  static const Color successGreen = Color(0xFF22C55E);
  static const Color danger = Color(0xFFF04452); // Red #F04452
  static const Color error = Color(0xFFF04452); // Red #F04452
  static const Color endCall = Color(0xFFF04452); // Red #F04452
  static const Color warning = Color(0xFFF59E0B); // Amber
  static const Color warningYellow = Color(0xFFF59E0B);
  static const Color accentPink = Color(0xFFF04452);

  // ── Aliases for Smooth Compatibility ────────────────────────────────────
  static Color get accent => primary;
  static Color get border => glassBorder;
  static Color get card => cardBg;
  static Color get cardBorder => glassBorder;
  static Color get chipBg => surfaceLight;
  static Color get divider => ThemeProvider.currentDivider;

  // ── Dynamic High-Contrast Typography Colors ──────────────────────────────
  static Color get textPrimary => ThemeProvider.currentTextPrimary;
  static Color get textSecondary => ThemeProvider.currentTextSecondary;
  static Color get textMuted => ThemeProvider.currentTextMuted;

  // ── Modern Dynamic Gradients ─────────────────────────────────────────────
  static LinearGradient get glassCardGradient => LinearGradient(
    colors: ThemeProvider.isCurrentLight
        ? [Colors.white, const Color(0xFFF8FAFC).withValues(alpha: 0.95)]
        : [
            const Color(0xFF182632).withValues(alpha: 0.95),
            const Color(0xFF101820).withValues(alpha: 0.92),
          ],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static LinearGradient get glassSheenGradient => LinearGradient(
    colors: [
      Colors.white.withValues(
        alpha: ThemeProvider.isCurrentLight ? 0.25 : 0.08,
      ),
      Colors.white.withValues(
        alpha: ThemeProvider.isCurrentLight ? 0.06 : 0.02,
      ),
      Colors.transparent,
    ],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: const [0.0, 0.45, 1.0],
  );

  static LinearGradient get glassDockGradient => LinearGradient(
    colors: ThemeProvider.isCurrentLight
        ? [const Color(0xFFFFFFFF), const Color(0xFFF8FAFC)]
        : [const Color(0xFF182632), const Color(0xFF101820)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  static LinearGradient get primaryGradient => LinearGradient(
    colors: [
      ThemeProvider.currentPrimary,
      ThemeProvider.currentPrimaryLight,
    ],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static LinearGradient get cardGradient => LinearGradient(
    colors: ThemeProvider.isCurrentLight
        ? [const Color(0xFFFFFFFF), const Color(0xFFFFFFFF)]
        : [const Color(0xFF182632), const Color(0xFF182632)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static LinearGradient get activeTabGradient => LinearGradient(
    colors: [
      ThemeProvider.currentPrimary,
      ThemeProvider.currentPrimaryLight,
    ],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  static LinearGradient get extractBadgeGradient => LinearGradient(
    colors: [
      ThemeProvider.currentPrimary,
      ThemeProvider.currentPrimaryLight,
    ],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  static const LinearGradient imageScrimGradient = LinearGradient(
    colors: [Colors.transparent, Color(0x66000000), Color(0xE6000000)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  // Modern Box Shadows
  static Color get shadowColor => ThemeProvider.currentShadowColor;

  static List<BoxShadow> get glassShadow => [
    BoxShadow(
      color: shadowColor,
      blurRadius: 16,
      spreadRadius: 0,
      offset: const Offset(0, 6),
    ),
  ];

  static List<BoxShadow> get glowShadow => [
    BoxShadow(
      color: ThemeProvider.currentPrimary.withValues(
        alpha: ThemeProvider.isCurrentLight ? 0.22 : 0.32,
      ),
      blurRadius: 12,
      spreadRadius: 1,
      offset: const Offset(0, 4),
    ),
  ];
}

/// Global notifier — HomeFeedScreen controls visibility, MainLayoutScreen listens
final ValueNotifier<bool> scrollBarVisible = ValueNotifier<bool>(true);
