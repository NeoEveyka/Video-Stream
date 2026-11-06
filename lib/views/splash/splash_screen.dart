import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/favourite_channels_provider.dart';
import '../../services/app_update_service.dart';
import '../../widgets/app_update_dialog.dart';
import '../auth/login_screen.dart';
import '../main_layout_screen.dart';

/// Minimalist, high-performance Video Stream Splash Screen
/// Matches the custom video loading indicator design:
/// Pitch-black OLED background with a centered white play icon and smooth red progress bar.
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
  /// Home screen opens smoothly only after all background loading completes.
  Future<void> _runStartupSequence() async {
    // 1. Begin smooth visual progression towards 88% while loading
    _progressController.animateTo(
      0.88,
      duration: const Duration(milliseconds: 1300),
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

    // 4. Preload favourite channels if authenticated
    if (auth.isAuthenticated) {
      try {
        context.read<FavouriteChannelsProvider>().load(auth.userModel.uid);
      } catch (_) {}
    }

    // 5. Smoothly glide progress to 100% (1.0)
    await _progressController.animateTo(
      1.0,
      duration: const Duration(milliseconds: 400),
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
    final screenWidth = MediaQuery.sizeOf(context).width;
    final barWidth = (screenWidth * 0.52).clamp(180.0, 240.0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.black,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: Colors.black,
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
                    // Clean, sharp white play icon
                    const CustomPaint(
                      size: Size(18, 22),
                      painter: _PlayTrianglePainter(color: Colors.white),
                    ),
                    const SizedBox(width: 14),
                    // Video player style loading progress bar
                    Container(
                      width: barWidth,
                      height: 3.5,
                      decoration: BoxDecoration(
                        color: const Color(0xFF6E6E6E),
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: _progressController.value.clamp(0.0, 1.0),
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFFE50914),
                              borderRadius: BorderRadius.circular(2),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFE50914).withValues(alpha: 0.5),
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
