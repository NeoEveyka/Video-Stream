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
      duration: const Duration(milliseconds: 400),
    );

    _entranceFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _progressController,
        curve: const Interval(0.0, 0.40, curve: Curves.easeOut),
      ),
    );

    _runStartupSequence();
  }

  @override
  void dispose() {
    _progressController.dispose();
    super.dispose();
  }

  /// Coordinates ultra-fast visual progress with non-blocking app initialization.
  /// Launches home screen in ~300ms while running heavy network tasks in the background.
  Future<void> _runStartupSequence() async {
    // 1. Snappy visual progression towards 90%
    _progressController.animateTo(
      0.90,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );

    // 2. Await local AuthProvider state resolution (cached in SharedPreferences)
    final auth = context.read<AuthProvider>();
    int waitCount = 0;
    while (!auth.isAuthInitialized && waitCount < 15) {
      await Future.delayed(const Duration(milliseconds: 20));
      waitCount++;
      if (!mounted) return;
    }

    if (!mounted || _hasNavigated) return;

    // 3. Fast non-blocking App Version Requirement Check (max 250ms)
    try {
      final update = await AppUpdateService.instance
          .checkForUpdate()
          .timeout(const Duration(milliseconds: 250));
      if (update != null && update.isMandatory) {
        if (mounted) {
          showAppUpdateDialog(context, update: update, isMandatory: true);
        }
        return; // Halt if mandatory update is required
      }
    } catch (_) {}

    if (!mounted || _hasNavigated) return;

    // 4. Background Data Streams (Non-blocking: Home screen opens immediately)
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

      // ⚡ Asynchronous background preloading — never blocks the splash screen
      unawaited(() async {
        try {
          linkProv.listenToStreams(uid);
          albumProv.listenToAlbumStreams(uid);
          favProv.load(uid).catchError((_) {});
          WatchHistoryService.loadDeduped(includeTemp: true).catchError((_) => <WatchEntry>[]);
          directChatProv.init(user).catchError((_) {});
          directCallProv.init(user).catchError((_) {});
          pluginProv.init().catchError((_) {});
          if (hdMoviesProv.catalog.isEmpty) {
            hdMoviesProv.loadCatalog().catchError((_) {});
          }
        } catch (e) {
          debugPrint("Background preload note: $e");
        }
      }());
    }

    if (!mounted || _hasNavigated) return;
    _hasNavigated = true;

    // 5. Complete visual progress
    await _progressController.animateTo(
      1.0,
      duration: const Duration(milliseconds: 80),
      curve: Curves.easeOut,
    );

    if (!mounted) return;

    // 6. Route instantly to target screen (Home if authenticated, Login otherwise)
    final Widget targetScreen = auth.isAuthenticated
        ? const MainLayoutScreen()
        : const LoginScreen();

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 240),
        pageBuilder: (context, animation, secondaryAnimation) => targetScreen,
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final fadeAnimation = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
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

    // Exact theme adaptation: Crisp light off-white & brand blue in light mode, deep navy & cyan in dark mode
    final backgroundColor = isDark ? const Color(0xFF101820) : const Color(0xFFF8FAFC);
    final iconColor = isDark ? Colors.white : const Color(0xFF1689D5);
    final primaryColor = isDark ? const Color(0xFF93D5FF) : const Color(0xFF1689D5);
    final trackColor = isDark ? const Color(0xFF34414D) : const Color(0xFFE2E8F0);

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
