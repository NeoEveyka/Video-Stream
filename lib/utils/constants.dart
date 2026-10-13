import 'package:flutter/material.dart';
import '../providers/theme_provider.dart';

class AppConstants {
  static const String appName = "HeyEV";
  static const String appVersion = "1.3.1";

  // ── GitHub Public Releases & In-App Auto-Update ────────────────────────
  static const String githubOwner = "NeoEveyka";
  static const String githubRepo = "EV-Public";
  static const String githubReleasesApiUrl =
      "https://api.github.com/repos/$githubOwner/$githubRepo/releases/latest";
  static const String githubReleasesWebUrl =
      "https://github.com/$githubOwner/$githubRepo/releases";

  // Go High-Speed Video Engine Endpoint (Live Cloud Server)
  static const String goBackendUrl = "https://go-video-stream-server.onrender.com";
  // For local USB adb reverse debugging use: "http://localhost:8080"
  // For production Render: "https://go-video-stream-server.onrender.com"




  // ── Cloudflare Worker — Single Source of Truth ────────────────────────────
  // Change only this ONE URL if you ever rename/redeploy the worker.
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
  static String telegramStreamerUrl = "https://go-video-stream-server.onrender.com";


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
    "Albums",
    "Movies",
    "Film & Animation",
    "Music",
    "Sports",
    "Gaming",
    "Entertainment",
    "Comedy",
    "News & Politics",
    "Educational",
    "Science & Technology",
    "People & Blogs",
    "Autos & Vehicles",
    "Pets & Animals",
    "Travel & Events",
    "Howto & Style",
    "Nonprofits & Activism",
    "Trailers",
    "TV Series",
    "Anime",
    "Shorts / Reels",
    "Vlogs",
    "Podcasts",
    "Beauty & Fashion",
    "Tech & Gadgets",
    "Fitness & Health",
    "Cooking & Food",
    "Documentary",
    "18+ / Adult",
    "General",
    "Other",
  ];
}

class AppColors {
  // Dynamic Background & Surfaces
  static Color get background => ThemeProvider.currentBackground;
  static Color get surface => ThemeProvider.currentSurface;
  static Color get surfaceLight => ThemeProvider.currentSurfaceLight;
  static Color get cardBg => ThemeProvider.currentCardBg;
  static Color get glassBorder => ThemeProvider.currentGlassBorder;

  // Floating Bar & Glassmorphism Surfaces
  static Color get navBarBg => ThemeProvider.currentNavBarBg;
  static Color get glassSurface => ThemeProvider.currentGlassSurface;
  static Color get glassSurfaceSubtle => ThemeProvider.currentGlassSurfaceSubtle;
  static Color get glassBorderHighlight => ThemeProvider.currentGlassBorderHighlight;

  // Dynamic Accent Palette
  static Color get primary => ThemeProvider.currentPrimary;
  static Color get primaryLight => ThemeProvider.currentPrimaryLight;
  static Color get primaryAccent => ThemeProvider.currentPrimaryAccent;

  static Color get secondary => ThemeProvider.currentSecondary;
  static const Color success = Color(0xFF10B981); // Emerald Green
  static const Color warning = Color(0xFFF59E0B); // Amber
  static const Color danger = Color(0xFFEF4444); // Coral Red

  // Aliases for smooth compatibility
  static Color get accent => primaryLight;
  static Color get border => glassBorder;
  static Color get card => cardBg;
  static Color get cardBorder => glassBorder;
  static Color get chipBg => surfaceLight;
  static const Color accentPink = Color(0xFFEF4444);
  static const Color successGreen = Color(0xFF10B981);
  static const Color warningYellow = Color(0xFFF59E0B);

  // Dynamic Text Colors
  static Color get textPrimary => ThemeProvider.currentTextPrimary;
  static Color get textSecondary => ThemeProvider.currentTextSecondary;
  static Color get textMuted => ThemeProvider.currentTextMuted;

  // Dynamic Glassmorphism Gradients
  static LinearGradient get glassCardGradient => LinearGradient(
    colors: ThemeProvider.isCurrentLight
        ? [
            Colors.white.withValues(alpha: 0.90),
            Colors.white.withValues(alpha: 0.65),
          ]
        : [
            Colors.white.withValues(alpha: 0.08),
            Colors.white.withValues(alpha: 0.02),
          ],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static LinearGradient get glassSheenGradient => LinearGradient(
    colors: [
      Colors.white.withValues(alpha: ThemeProvider.isCurrentLight ? 0.35 : 0.15),
      Colors.white.withValues(alpha: ThemeProvider.isCurrentLight ? 0.08 : 0.02),
      Colors.transparent,
    ],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: const [0.0, 0.45, 1.0],
  );

  static LinearGradient get glassDockGradient => LinearGradient(
    colors: ThemeProvider.isCurrentLight
        ? [
            const Color(0xF8FFFFFF),
            const Color(0xEEEDF2F7),
          ]
        : [
            cardBg.withValues(alpha: 0.88),
            surface.withValues(alpha: 0.78),
          ],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  static LinearGradient get primaryGradient => LinearGradient(
    colors: ThemeProvider.isCurrentLight
        ? [ThemeProvider.currentPrimary, Color.lerp(ThemeProvider.currentPrimary, const Color(0xFF2563EB), 0.3) ?? ThemeProvider.currentPrimary]
        : [ThemeProvider.currentPrimary, ThemeProvider.currentPrimaryLight],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static LinearGradient get cardGradient => LinearGradient(
    colors: ThemeProvider.isCurrentLight
        ? [const Color(0xFFFFFFFF), const Color(0xFFF8FAFC)]
        : [const Color(0xFF191A22), const Color(0xFF13141A)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static LinearGradient get activeTabGradient => LinearGradient(
    colors: ThemeProvider.isCurrentLight
        ? [ThemeProvider.currentPrimary, Color.lerp(ThemeProvider.currentPrimary, const Color(0xFF2563EB), 0.3) ?? ThemeProvider.currentPrimary]
        : [ThemeProvider.currentPrimary, ThemeProvider.currentPrimaryLight],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  static const LinearGradient extractBadgeGradient = LinearGradient(
    colors: [Color(0xFF059669), Color(0xFF10B981)],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  static const LinearGradient imageScrimGradient = LinearGradient(
    colors: [Colors.transparent, Color(0x99000000), Color(0xE6000000)],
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
      offset: const Offset(0, 8),
    ),
  ];

  static List<BoxShadow> get glowShadow => [
    BoxShadow(
      color: ThemeProvider.currentPrimary.withValues(
        alpha: ThemeProvider.isCurrentLight ? 0.25 : 0.35,
      ),
      blurRadius: 12,
      spreadRadius: 1,
      offset: const Offset(0, 4),
    ),
  ];
}

/// Global notifier — HomeFeedScreen controls visibility, MainLayoutScreen listens
final ValueNotifier<bool> scrollBarVisible = ValueNotifier<bool>(true);

