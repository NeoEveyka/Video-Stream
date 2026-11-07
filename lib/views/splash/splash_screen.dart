import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/favourite_channels_provider.dart';
import '../../providers/link_provider.dart';
import '../../providers/album_provider.dart';
import '../../providers/hd_movies_provider.dart';
import '../../providers/plugin_provider.dart';
import '../../providers/direct_chat_provider.dart';
import '../../providers/direct_call_provider.dart';
import '../../services/app_update_service.dart';
import '../../services/watch_history_service.dart';
import '../../services/framextv_service.dart';
import '../../services/chat_theme_service.dart';
import '../../widgets/app_update_dialog.dart';
import '../auth/login_screen.dart';
import '../main_layout_screen.dart';

/// Minimalist, high-performance Video Stream Splash Screen
/// Adapts dynamically to the app's selected theme & color preset:
/// Background, play icon, and loading progress indicator seamlessly match the active theme.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progressController;
  late final Animation<double> _entranceFade;

  bool _hasNavigated = false;

  @override
  void initState() {
    super.initState();

    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );

    _entranceFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _progressController,
        curve: const Interval(0.0, 0.20, curve: Curves.easeOut),
      ),
    );

    _runStartupSequence();
  }

  @override
  void dispose() {
    _progressController.dispose();
    super.dispose();
  }

  /// Coordinates smooth visual progress with actual app initialization
  /// Preloads all Home Screen data in the background so the home feed opens
  /// instantly with zero lag, zero skeleton flicker, and zero stutter.
  Future<void> _runStartupSequence() async {
    // 1. Begin smooth visual progression towards 85% while loading
    _progressController.animateTo(
      0.85,
      duration: const Duration(milliseconds: 1400),
      curve: Curves.easeOutCubic,
    );

    // 2. Await Firebase / AuthProvider initialization
    final auth = context.read<AuthProvider>();
    int waitCount = 0;
    while (!auth.isAuthInitialized && waitCount < 50) {
      await Future.delayed(const Duration(milliseconds: 30));
      waitCount++;
      if (!mounted) return;
    }

    // 3. Mandatory App Version Requirement Check
    try {
      final update = await AppUpdateService.instance.checkForUpdate();
      if (update != null && update.isMandatory) {
        if (mounted) {
          showAppUpdateDialog(context, update: update, isMandatory: true);
        }
        return; // Halt if mandatory update is required
      }
    } catch (e) {
      debugPrint("Startup version check error: $e");
    }

    if (!mounted || _hasNavigated) return;

    // 4. Preload all Home Screen & App data in the background if authenticated
    if (auth.isAuthenticated) {
      final uid = auth.userModel.uid;
      final user = auth.userModel;

      final linkProv = context.read<LinkProvider>();
      final albumProv = context.read<AlbumProvider>();
      final favProv = context.read<FavouriteChannelsProvider>();
      final hdMoviesProv = context.read<HdMoviesProvider>();
      final pluginProv = context.read<PluginProvider>();
      final directChatProv = context.read<DirectChatProvider>();
      final directCallProv = context.read<DirectCallProvider>();

      final preloadTasks = <Future<void>>[
        // A. Preload favourite channels
        favProv.load(uid).catchError((e) {
          debugPrint("Preload favourite channels note: $e");
        }),

        // B. Preload watch history into memory
        WatchHistoryService.loadDeduped(includeTemp: true).catchError((e) {
          debugPrint("Preload watch history note: $e");
          return <WatchEntry>[];
        }),

        // C. Preload HDHub4u movies catalog for Trending Now
        (() async {
          try {
            if (hdMoviesProv.catalog.isEmpty) {
              await hdMoviesProv.loadCatalog();
            }
          } catch (e) {
            debugPrint("Preload HD movies note: $e");
          }
        })(),

        // D. Preload FrameXTV trending items into TMDB in-memory cache
        (() async {
          try {
            await FrameXTVService.instance.fetchTrending(page: 1);
          } catch (e) {
            debugPrint("Preload FrameXTV trending note: $e");
          }
        })(),

        // E. Preload plugins registry
        pluginProv.init().catchError((e) {
          debugPrint("Preload plugins note: $e");
        }),

        // F. Preload Direct Chat & Calling presence and Wallpaper Cache
        directChatProv.init(user).catchError((e) {
          debugPrint("Preload direct chat note: $e");
        }),
        directCallProv.init(user).catchError((e) {
          debugPrint("Preload direct call note: $e");
        }),
        ChatThemeService.instance.prewarmWallpapers(context: context).catchError((e) {
          debugPrint("Preload chat wallpapers note: $e");
        }),

        // G. Initialize real-time streams and wait for public & user links
        (() async {
          try {
            linkProv.listenToStreams(uid);
            albumProv.listenToAlbumStreams(uid);

            // Wait until initial links are in memory (either from local cache or remote)
            int waitIterations = 0;
            while (linkProv.publicLinks.isEmpty && waitIterations < 30) {
              await Future.delayed(const Duration(milliseconds: 40));
              waitIterations++;
              if (!mounted) return;
            }
          } catch (e) {
            debugPrint("Preload link/album streams note: $e");
          }
        })(),
      ];

      // Await all background home screen loading with a safety timeout so app never hangs
      try {
        await Future.wait(preloadTasks)
            .timeout(const Duration(milliseconds: 2800));
      } catch (e) {
        debugPrint("Background preload completed or reached timeout: $e");
      }
    }

    if (!mounted || _hasNavigated) return;

    // 5. Home screen data is completely loaded! Smoothly glide progress to 100% (1.0)
    await _progressController.animateTo(
      1.0,
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeInOutCubic,
    );

    if (!mounted || _hasNavigated) return;
    _hasNavigated = true;

    // 6. Micro-delay for a visually satisfying completed state
    await Future.delayed(const Duration(milliseconds: 140));
    if (!mounted) return;

    // 7. Route to target screen (Home if authenticated, Login otherwise)
    final Widget targetScreen = auth.isAuthenticated
        ? const MainLayoutScreen()
        : const LoginScreen();

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 380),
        pageBuilder: (context, animation, secondaryAnimation) => targetScreen,
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final fadeAnimation = CurvedAnimation(
            parent: animation,
            curve: Curves.easeInOutCubic,
          );
          return FadeTransition(
            opacity: fadeAnimation,
            child: child,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final barWidth = (screenWidth * 0.52).clamp(180.0, 240.0);

    final backgroundColor = theme.scaffoldBackgroundColor;
    final iconColor = theme.colorScheme.onSurface;
    final primaryColor = theme.colorScheme.primary;
    final trackColor = theme.progressIndicatorTheme.linearTrackColor ??
        (isDark ? const Color(0xFF34414D) : const Color(0xFFE2E8F0));

    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: backgroundColor,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        backgroundColor: backgroundColor,
        body: Center(
          child: AnimatedBuilder(
            animation: _progressController,
            builder: (context, _) {
              return FadeTransition(
                opacity: _entranceFade,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Dynamic theme-adaptive play icon
                    CustomPaint(
                      size: const Size(18, 22),
                      painter: _PlayTrianglePainter(color: iconColor),
                    ),
                    const SizedBox(width: 14),
                    // Video player style loading progress bar
                    Container(
                      width: barWidth,
                      height: 3.5,
                      decoration: BoxDecoration(
                        color: trackColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: _progressController.value.clamp(0.0, 1.0),
                          child: Container(
                            decoration: BoxDecoration(
                              color: primaryColor,
                              borderRadius: BorderRadius.circular(2),
                              boxShadow: [
                                BoxShadow(
                                  color: primaryColor.withValues(alpha: 0.5),
                                  blurRadius: 6,
                                  spreadRadius: 0.5,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Custom painter for the right-pointing play triangle
/// Provides crisp geometry and slightly smoothed vertices to prevent pixel jitter
class _PlayTrianglePainter extends CustomPainter {
  final Color color;

  const _PlayTrianglePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final path = Path();
    const r = 2.0;
    final w = size.width;
    final h = size.height;

    path.moveTo(0, r);
    path.arcToPoint(const Offset(r, 0), radius: const Radius.circular(r));
    path.lineTo(w - r * 1.5, (h / 2) - r);
    path.arcToPoint(
      Offset(w - r * 1.5, (h / 2) + r),
      radius: const Radius.circular(r * 1.5),
    );
    path.lineTo(r, h);
    path.arcToPoint(Offset(0, h - r), radius: const Radius.circular(r));
    path.close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _PlayTrianglePainter oldDelegate) =>
      oldDelegate.color != color;
}
