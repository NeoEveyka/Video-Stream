import 'dart:async';

import 'dart:math' as math;


import 'package:flutter/material.dart';

import 'package:google_fonts/google_fonts.dart';

import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';

import '../../providers/favourite_channels_provider.dart';

import '../../providers/theme_provider.dart';

import '../../utils/constants.dart';

import '../../widgets/cnevoz_brand_header.dart';

import '../auth/login_screen.dart';

import '../main_layout_screen.dart';

import '../../services/app_update_service.dart';

import '../../widgets/app_update_dialog.dart';



/// Next-Generation Modern Splash Screen for CNEVOZ

/// Features:

/// - Staggered cinematic entrance animation (Logo, Title, Capsule, Footer)

/// - Ambient breathing cosmic aurora background with lightweight particle mesh

/// - Luxury glassmorphic squircle logo emblem with specular reflections

/// - Shader-masked gradient brand typography with futuristic status badge

/// - Dynamic real-time stage progress pill with animated status switcher

/// - Silky-smooth, jitter-free lifecycle navigation with route transition

class SplashScreen extends StatefulWidget {

  const SplashScreen({super.key});



  @override

  State<SplashScreen> createState() => _SplashScreenState();

}



class _SplashScreenState extends State<SplashScreen>

    with TickerProviderStateMixin {

  // ── Animation Controllers ────────────────────────────────────────────────

  late final AnimationController _entranceController;

  late final AnimationController _ambientController;

  late final AnimationController _progressController;



  // ── Entrance Animations (Staggered) ──────────────────────────────────────

  late final Animation<double> _logoScale;

  late final Animation<double> _logoFade;

  late final Animation<double> _shimmerSweep;

  late final Animation<double> _titleSlide;

  late final Animation<double> _titleFade;

  late final Animation<double> _statusSlide;

  late final Animation<double> _statusFade;

  late final Animation<double> _footerFade;



  // ── Status State & Navigation ────────────────────────────────────────────

  String _statusMessage = "Initializing Core Engine...";

  Timer? _statusTimer1;

  Timer? _statusTimer2;

  Timer? _statusTimer3;

  bool _hasNavigated = false;



  @override

  void initState() {

    super.initState();

    _initAnimations();

    _startInitializationProcess();

  }



  void _initAnimations() {

    // 1. Entrance Controller (1200ms smooth choreographed entrance)

    _entranceController = AnimationController(

      vsync: this,

      duration: const Duration(milliseconds: 1200),

    );



    _logoScale = Tween<double>(begin: 0.65, end: 1.0).animate(

      CurvedAnimation(

        parent: _entranceController,

        curve: const Interval(0.0, 0.65, curve: Curves.easeOutBack),

      ),

    );



    _logoFade = Tween<double>(begin: 0.0, end: 1.0).animate(

      CurvedAnimation(

        parent: _entranceController,

        curve: const Interval(0.0, 0.45, curve: Curves.easeOut),

      ),

    );



    _shimmerSweep = Tween<double>(begin: -1.0, end: 2.0).animate(

      CurvedAnimation(

        parent: _entranceController,

        curve: const Interval(0.35, 0.95, curve: Curves.easeInOutSine),

      ),

    );



    _titleSlide = Tween<double>(begin: 26.0, end: 0.0).animate(

      CurvedAnimation(

        parent: _entranceController,

        curve: const Interval(0.25, 0.75, curve: Curves.easeOutCubic),

      ),

    );



    _titleFade = Tween<double>(begin: 0.0, end: 1.0).animate(

      CurvedAnimation(

        parent: _entranceController,

        curve: const Interval(0.25, 0.70, curve: Curves.easeIn),

      ),

    );



    _statusSlide = Tween<double>(begin: 20.0, end: 0.0).animate(

      CurvedAnimation(

        parent: _entranceController,

        curve: const Interval(0.45, 0.90, curve: Curves.easeOutCubic),

      ),

    );



    _statusFade = Tween<double>(begin: 0.0, end: 1.0).animate(

      CurvedAnimation(

        parent: _entranceController,

        curve: const Interval(0.45, 0.85, curve: Curves.easeIn),

      ),

    );



    _footerFade = Tween<double>(begin: 0.0, end: 1.0).animate(

      CurvedAnimation(

        parent: _entranceController,

        curve: const Interval(0.60, 1.0, curve: Curves.easeIn),

      ),

    );



    // 2. Continuous Ambient Controller (Slow breathing & aura pulsing)

    _ambientController = AnimationController(

      vsync: this,

      duration: const Duration(milliseconds: 4000),

    )..repeat(reverse: true);



    // 3. Smooth Progress Controller (Drives progress bar from 0.0 -> 1.0)

    _progressController = AnimationController(

      vsync: this,

      duration: const Duration(milliseconds: 1600),

    );



    _entranceController.forward();

    _progressController.forward();

  }



  @override

  void dispose() {

    _statusTimer1?.cancel();

    _statusTimer2?.cancel();

    _statusTimer3?.cancel();

    _entranceController.dispose();

    _ambientController.dispose();

    _progressController.dispose();

    super.dispose();

  }



  /// Handles sequential status text updates & robust authentication resolution

  Future<void> _startInitializationProcess() async {

    final startTime = DateTime.now();



    // Staged progress updates for a rich, responsive launch experience

    _statusTimer1 = Timer(const Duration(milliseconds: 450), () {

      if (mounted) {

        setState(() => _statusMessage = "Verifying Secure Cloud Session...");

      }

    });



    _statusTimer2 = Timer(const Duration(milliseconds: 950), () {

      if (mounted) {

        setState(() => _statusMessage = "Restoring Media Streams & Vault...");

      }

    });



    _statusTimer3 = Timer(const Duration(milliseconds: 1450), () {

      if (mounted) {

        setState(() => _statusMessage = "Ready • Welcome to CNEVOZ");

      }

    });



    // Wait until Auth is fully restored by Firebase SDK / Cloudflare (max 2s safety limit)

    final auth = context.read<AuthProvider>();

    int waitCount = 0;

    while (!auth.isAuthInitialized && waitCount < 60) {

      await Future.delayed(const Duration(milliseconds: 30));

      waitCount++;

      if (!mounted) return;

    }



    // Minimum display time (1600ms) guarantees user enjoys the fluid animations

    final elapsed = DateTime.now().difference(startTime).inMilliseconds;

    if (elapsed < 1600) {

      await Future.delayed(Duration(milliseconds: 1600 - elapsed));

    }

    if (!mounted || _hasNavigated) return;

    // Strict Minimum App Version Requirement Check
    try {
      final update = await AppUpdateService.instance.checkForUpdate();
      if (update != null && update.isMandatory) {
        if (mounted) {
          setState(() {
            _statusMessage = "Update Required (v${update.minSupportedVersion ?? update.version})";
          });
          showAppUpdateDialog(context, update: update, isMandatory: true);
        }
        return; // Halt! App cannot run if below minimum version requirement!
      }
    } catch (e) {
      debugPrint("Startup version check error: $e");
    }

    if (!mounted) return;
    _hasNavigated = true;

    // Resolve target screen
    Widget targetScreen;
    if (auth.isAuthenticated) {
      context.read<FavouriteChannelsProvider>().load(auth.userModel.uid);
      targetScreen = const MainLayoutScreen();
    } else {
      targetScreen = const LoginScreen();
    }



    if (!mounted) return;



    // Silky smooth cinematic fade & subtle scale transition to home/login

    Navigator.of(context).pushReplacement(

      PageRouteBuilder(

        transitionDuration: const Duration(milliseconds: 380),

        pageBuilder: (context, animation, secondaryAnimation) => targetScreen,

        transitionsBuilder: (context, animation, secondaryAnimation, child) {

          final curvedAnim = CurvedAnimation(

            parent: animation,

            curve: Curves.easeInOutCubic,

          );

          return FadeTransition(

            opacity: curvedAnim,

            child: ScaleTransition(

              scale: Tween<double>(begin: 0.97, end: 1.0).animate(curvedAnim),

              child: child,

            ),

          );

        },

      ),

    );

  }



  @override

  Widget build(BuildContext context) {

    final themeProv = context.watch<ThemeProvider>();

    final isDark = themeProv.isDarkMode;



    return Scaffold(

      backgroundColor: isDark ? AppColors.background : const Color(0xFFF8FAFC),

      body: Stack(

        fit: StackFit.expand,

        children: [

          // 🌌 Ambient Glowing Aurora Mesh Background

          AnimatedBuilder(

            animation: _ambientController,

            builder: (context, _) => _SplashAuroraBackground(

              progress: _ambientController.value,

              isDark: isDark,

            ),

          ),



          // ✨ Main Center Content (Logo, Brand Title, Status Capsule)

          SafeArea(

            child: Center(

              child: SingleChildScrollView(

                physics: const NeverScrollableScrollPhysics(),

                child: Padding(

                  padding: const EdgeInsets.symmetric(horizontal: 24.0),

                  child: Column(

                    mainAxisAlignment: MainAxisAlignment.center,

                    mainAxisSize: MainAxisSize.min,

                    children: [

                      // 1. Animated Luxury Emblem Logo

                      _buildAnimatedLogo(isDark),

                      const SizedBox(height: 32),



                      // 2. High-End Brand Typography & Modern Tag

                      _buildAnimatedBrandHeader(isDark),

                      const SizedBox(height: 36),



                      // 3. Dynamic Status Capsule with Micro-Progress Bar

                      _buildAnimatedStatusCapsule(isDark),

                    ],

                  ),

                ),

              ),

            ),

          ),



          // 🛡️ Elegant Floating Security & Version Footer

          _buildAnimatedFooter(isDark),

        ],

      ),

    );

  }



  // ── Sub-Components ─────────────────────────────────────────────────────────



  Widget _buildAnimatedLogo(bool isDark) {

    return AnimatedBuilder(

      animation: Listenable.merge([_entranceController, _ambientController]),

      builder: (context, _) {

        final breath = _ambientController.value;

        final auraRadius = 60.0 + (breath * 14.0);



        return FadeTransition(

          opacity: _logoFade,

          child: ScaleTransition(

            scale: _logoScale,

            child: Stack(

              alignment: Alignment.center,

              children: [

                // Layer 1: Ambient Pulsing Outer Glow Aura

                Container(

                  width: 116 + (breath * 14),

                  height: 116 + (breath * 14),

                  decoration: BoxDecoration(

                    borderRadius: BorderRadius.circular(32),

                    boxShadow: [

                      BoxShadow(

                        color: (isDark ? AppColors.primary : const Color(0xFF0284C7)).withValues(

                          alpha: isDark

                              ? (0.28 + (breath * 0.14))

                              : (0.16 + (breath * 0.08)),

                        ),

                        blurRadius: auraRadius,

                        spreadRadius: 8 + (breath * 6),

                      ),

                      BoxShadow(

                        color: (isDark ? AppColors.primaryLight : const Color(0xFF38BDF8)).withValues(

                          alpha: isDark

                              ? (0.20 + (breath * 0.10))

                              : (0.10 + (breath * 0.05)),

                        ),

                        blurRadius: auraRadius * 0.7,

                        spreadRadius: 2,

                      ),

                    ],

                  ),

                ),



                // Layer 3: Signature Brand Squircle Gradient Badge (Exact Home Screen Header Logo)

                Container(

                  width: 104,

                  height: 104,

                  decoration: BoxDecoration(

                    borderRadius: BorderRadius.circular(28),

                    gradient: AppColors.primaryGradient,

                    border: Border.all(

                      width: 1.5,

                      color: Colors.white.withValues(

                        alpha: 0.32 + (breath * 0.12),

                      ),

                    ),

                    boxShadow: [

                      BoxShadow(

                        color: isDark

                            ? Colors.black.withValues(alpha: 0.35)

                            : const Color(0xFF0284C7).withValues(alpha: 0.22),

                        blurRadius: isDark ? 24 : 20,

                        offset: const Offset(0, 10),

                      ),

                      BoxShadow(

                        color: (isDark ? AppColors.primary : const Color(0xFF0284C7)).withValues(

                          alpha: isDark ? (0.45 + (breath * 0.15)) : 0.25,

                        ),

                        blurRadius: 28,

                        spreadRadius: 2,

                      ),

                    ],

                  ),

                  child: ClipRRect(

                    borderRadius: BorderRadius.circular(26),

                    child: Stack(

                      alignment: Alignment.center,

                      children: [

                        // CNEVOZ Circular Monogram Logo Vector (Exact Home Header Logo)

                        const Center(

                          child: SizedBox(

                            width: 60,

                            height: 60,

                            child: CustomPaint(

                              painter: CnevozLogoPainter(

                                color: Colors.white,

                              ),

                            ),

                          ),

                        ),



                        // Specular Light Shimmer Sweep

                        Positioned.fill(

                          child: LayoutBuilder(

                            builder: (context, constraints) {

                              final w = constraints.maxWidth;

                              final offset = _shimmerSweep.value * w;

                              return Transform.translate(

                                offset: Offset(offset, 0),

                                child: Transform.rotate(

                                  angle: 0.45,

                                  child: Container(

                                    width: 32,

                                    height: constraints.maxHeight * 2,

                                    decoration: BoxDecoration(

                                      gradient: LinearGradient(

                                        colors: [

                                          Colors.transparent,

                                          Colors.white.withValues(alpha: 0.28),

                                          Colors.transparent,

                                        ],

                                      ),

                                    ),

                                  ),

                                ),

                              );

                            },

                          ),

                        ),

                      ],

                    ),

                  ),

                ),

              ],

            ),

          ),

        );

      },

    );

  }



  Widget _buildAnimatedBrandHeader(bool isDark) {

    return AnimatedBuilder(

      animation: _entranceController,

      builder: (context, _) {

        final badgeColor = isDark ? AppColors.primaryLight : const Color(0xFF0284C7);

        final badgeBg = isDark

            ? AppColors.primary.withValues(alpha: 0.16)

            : const Color(0xFF0284C7).withValues(alpha: 0.10);

        final badgeBorder = isDark

            ? AppColors.primaryLight.withValues(alpha: 0.40)

            : const Color(0xFF0284C7).withValues(alpha: 0.28);



        return FadeTransition(

          opacity: _titleFade,

          child: Transform.translate(

            offset: Offset(0, _titleSlide.value),

            child: Column(

              mainAxisSize: MainAxisSize.min,

              children: [

                // Top Mini Category Pill Badge

                Container(

                  padding: const EdgeInsets.symmetric(

                    horizontal: 11,

                    vertical: 3.5,

                  ),

                  decoration: BoxDecoration(

                    color: badgeBg,

                    borderRadius: BorderRadius.circular(20),

                    border: Border.all(

                      color: badgeBorder,

                      width: 1.0,

                    ),

                    boxShadow: [

                      BoxShadow(

                        color: badgeColor.withValues(alpha: isDark ? 0.20 : 0.08),

                        blurRadius: 10,

                        spreadRadius: 0,

                      ),

                    ],

                  ),

                  child: Row(

                    mainAxisSize: MainAxisSize.min,

                    children: [

                      Container(

                        width: 6,

                        height: 6,

                        decoration: BoxDecoration(

                          shape: BoxShape.circle,

                          color: badgeColor,

                          boxShadow: [

                            BoxShadow(

                              color: badgeColor.withValues(alpha: 0.6),

                              blurRadius: 6,

                              spreadRadius: 1,

                            ),

                          ],

                        ),

                      ),

                      const SizedBox(width: 6),

                      Text(

                        "NEXT-GEN CLOUD STREAMING",

                        style: GoogleFonts.inter(

                          color: badgeColor,

                          fontSize: 10.5,

                          fontWeight: FontWeight.w800,

                          letterSpacing: 1.2,

                        ),

                      ),

                    ],

                  ),

                ),

                const SizedBox(height: 12),



                // Luminous Gradient ShaderMask Brand Title

                ShaderMask(

                  shaderCallback: (bounds) {

                    return LinearGradient(

                      begin: Alignment.topLeft,

                      end: Alignment.bottomRight,

                      colors: isDark

                          ? [

                              Colors.white,

                              const Color(0xFFF1F5F9),

                              AppColors.primaryLight,

                              const Color(0xFF38BDF8),

                            ]

                          : [

                              const Color(0xFF0F172A),

                              const Color(0xFF1E293B),

                              const Color(0xFF0284C7),

                              const Color(0xFF0EA5E9),

                            ],

                      stops: const [0.0, 0.35, 0.75, 1.0],

                    ).createShader(bounds);

                  },

                  child: Text(

                    AppConstants.appName,

                    style: GoogleFonts.outfit(

                      fontSize: 40,

                      fontWeight: FontWeight.w900,

                      letterSpacing: 4.5,

                      color: Colors.white,

                      height: 1.05,

                    ),

                  ),

                ),

                const SizedBox(height: 8),



                // Modern Tagline / Subtitle

                Text(

                  "Universal Video Player • Watch Party • Vault",

                  style: GoogleFonts.inter(

                    color: isDark ? AppColors.textMuted : const Color(0xFF475569),

                    fontSize: 12.8,

                    letterSpacing: 0.8,

                    fontWeight: FontWeight.w600,

                  ),

                ),

              ],

            ),

          ),

        );

      },

    );

  }



  Widget _buildAnimatedStatusCapsule(bool isDark) {

    return AnimatedBuilder(

      animation: Listenable.merge([_entranceController, _progressController]),

      builder: (context, _) {

        final dotColor = isDark ? AppColors.primaryLight : const Color(0xFF0284C7);



        return FadeTransition(

          opacity: _statusFade,

          child: Transform.translate(

            offset: Offset(0, _statusSlide.value),

            child: Column(

              mainAxisSize: MainAxisSize.min,

              children: [

                // Floating Status Pill

                Container(

                      padding: const EdgeInsets.symmetric(

                        horizontal: 16,

                        vertical: 9,

                      ),

                      decoration: BoxDecoration(

                        color: isDark

                            ? AppColors.surface.withValues(alpha: 0.65)

                            : Colors.white.withValues(alpha: 0.90),

                        borderRadius: BorderRadius.circular(24),

                        border: Border.all(

                          color: isDark

                              ? AppColors.glassBorder.withValues(alpha: 0.70)

                              : const Color(0xFFE2E8F0),

                          width: 1.1,

                        ),

                        boxShadow: [

                          BoxShadow(

                            color: isDark

                                ? Colors.black.withValues(alpha: 0.25)

                                : const Color(0xFF64748B).withValues(alpha: 0.12),

                            blurRadius: 16,

                            offset: const Offset(0, 4),

                          ),

                        ],

                      ),

                      child: Row(

                        mainAxisSize: MainAxisSize.min,

                        children: [

                          // Pulsing Status Dot Indicator

                          AnimatedBuilder(

                            animation: _ambientController,

                            builder: (context, _) {

                              final v = _ambientController.value;

                              return Container(

                                width: 8,

                                height: 8,

                                decoration: BoxDecoration(

                                  shape: BoxShape.circle,

                                  color: dotColor,

                                  boxShadow: [

                                    BoxShadow(

                                      color: dotColor.withValues(

                                        alpha: 0.4 + (v * 0.5),

                                      ),

                                      blurRadius: 6 + (v * 4),

                                      spreadRadius: 1 + (v * 1.5),

                                    ),

                                  ],

                                ),

                              );

                            },

                          ),

                          const SizedBox(width: 10),



                          // Smooth Animated Switcher for Text

                          AnimatedSwitcher(

                            duration: const Duration(milliseconds: 280),

                            transitionBuilder: (child, anim) {

                              return FadeTransition(

                                opacity: anim,

                                child: SlideTransition(

                                  position: Tween<Offset>(

                                    begin: const Offset(0.0, 0.25),

                                    end: Offset.zero,

                                  ).animate(anim),

                                  child: child,

                                ),

                              );

                            },

                            child: Text(

                              _statusMessage,

                              key: ValueKey<String>(_statusMessage),

                              style: GoogleFonts.inter(

                                color: isDark ? AppColors.textSecondary : const Color(0xFF1E293B),

                                fontSize: 12.2,

                                fontWeight: FontWeight.w600,

                                letterSpacing: 0.3,

                              ),

                            ),

                          ),

                        ],

                      ),

                ),

                const SizedBox(height: 18),



                // Sleek Micro Progress Bar

                Container(

                  width: 160,

                  height: 3.5,

                  decoration: BoxDecoration(

                    color: isDark

                        ? AppColors.surfaceLight.withValues(alpha: 0.45)

                        : const Color(0xFFE2E8F0),

                    borderRadius: BorderRadius.circular(3),

                  ),

                  child: Align(

                    alignment: Alignment.centerLeft,

                    child: FractionallySizedBox(

                      widthFactor: _progressController.value.clamp(0.05, 1.0),

                      child: Container(

                        decoration: BoxDecoration(

                          borderRadius: BorderRadius.circular(3),

                          gradient: LinearGradient(

                            colors: isDark

                                ? [

                                    AppColors.primary,

                                    AppColors.primaryLight,

                                    const Color(0xFF38BDF8),

                                  ]

                                : [

                                    const Color(0xFF0284C7),

                                    const Color(0xFF38BDF8),

                                  ],

                          ),

                          boxShadow: [

                            BoxShadow(

                              color: (isDark ? AppColors.primaryLight : const Color(0xFF0284C7))

                                  .withValues(alpha: isDark ? 0.55 : 0.30),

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

          ),

        );

      },

    );

  }



  Widget _buildAnimatedFooter(bool isDark) {

    return Positioned(

      bottom: 24,

      left: 0,

      right: 0,

      child: AnimatedBuilder(

        animation: _entranceController,

        builder: (context, _) {

          return FadeTransition(

            opacity: _footerFade,

            child: Row(

              mainAxisAlignment: MainAxisAlignment.center,

              children: [

                Icon(

                  Icons.verified_user_rounded,

                  size: 13,

                  color: isDark

                      ? AppColors.primaryLight.withValues(alpha: 0.65)

                      : const Color(0xFF0284C7),

                ),

                const SizedBox(width: 6),

                Text(

                  "256-BIT ENCRYPTED • CLOUD SYNC",

                  style: GoogleFonts.inter(

                    color: isDark

                        ? AppColors.textMuted.withValues(alpha: 0.70)

                        : const Color(0xFF64748B),

                    fontSize: 10.5,

                    fontWeight: FontWeight.w600,

                    letterSpacing: 0.7,

                  ),

                ),

                Container(

                  margin: const EdgeInsets.symmetric(horizontal: 8),

                  width: 3,

                  height: 3,

                  decoration: BoxDecoration(

                    shape: BoxShape.circle,

                    color: isDark

                        ? AppColors.textMuted.withValues(alpha: 0.40)

                        : const Color(0xFF94A3B8),

                  ),

                ),

                Text(

                  "v${AppConstants.appVersion}",

                  style: GoogleFonts.inter(

                    color: isDark

                        ? AppColors.textMuted.withValues(alpha: 0.60)

                        : const Color(0xFF64748B),

                    fontSize: 10.5,

                    fontWeight: FontWeight.w700,

                  ),

                ),

              ],

            ),

          );

        },

      ),

    );

  }

}



/// Dynamic Aurora Mesh & Ambient Particle Background

class _SplashAuroraBackground extends StatelessWidget {

  final double progress;

  final bool isDark;



  const _SplashAuroraBackground({

    required this.progress,

    required this.isDark,

  });



  @override

  Widget build(BuildContext context) {

    final size = MediaQuery.of(context).size;



    return Stack(

      fit: StackFit.expand,

      children: [

        // Base Deep Background

        Container(

          color: isDark ? AppColors.background : const Color(0xFFF8FAFC),

        ),



        // Ambient Particle Dust & Star Grid (Shown only in dark mode to keep light mode pristine)

        if (isDark)

          CustomPaint(

            size: size,

            painter: _AtmosphericParticlePainter(

              accentColor: AppColors.primaryLight,

              pulse: progress,

            ),

          ),



        // Orb 1: Top-Right Glowing Primary/Cyan Aurora

        Positioned(

          top: -90 + (progress * 24),

          right: -80 + (progress * 18),

          child: Container(

            width: 320,

            height: 320,

            decoration: BoxDecoration(

              shape: BoxShape.circle,

              gradient: RadialGradient(

                colors: isDark

                    ? [

                        AppColors.primary.withValues(alpha: 0.28 + (progress * 0.08)),

                        AppColors.primaryLight.withValues(alpha: 0.12),

                        Colors.transparent,

                      ]

                    : [

                        const Color(0xFF38BDF8).withValues(alpha: 0.20 + (progress * 0.05)),

                        const Color(0xFFBAE6FD).withValues(alpha: 0.12),

                        Colors.transparent,

                      ],

                stops: const [0.0, 0.45, 1.0],

              ),

            ),

          ),

        ),



        // Orb 2: Bottom-Left Deep Aurora

        Positioned(

          bottom: -110 - (progress * 20),

          left: -90 - (progress * 16),

          child: Container(

            width: 340,

            height: 340,

            decoration: BoxDecoration(

              shape: BoxShape.circle,

              gradient: RadialGradient(

                colors: isDark

                    ? [

                        AppColors.accentPink.withValues(alpha: 0.18 + (progress * 0.06)),

                        AppColors.primary.withValues(alpha: 0.08),

                        Colors.transparent,

                      ]

                    : [

                        const Color(0xFF818CF8).withValues(alpha: 0.14 + (progress * 0.04)),

                        const Color(0xFFE0E7FF).withValues(alpha: 0.08),

                        Colors.transparent,

                      ],

                stops: const [0.0, 0.50, 1.0],

              ),

            ),

          ),

        ),



        // Orb 3: Subtle Center Atmospheric Glow

        Center(

          child: Container(

            width: 260,

            height: 260,

            decoration: BoxDecoration(

              shape: BoxShape.circle,

              gradient: RadialGradient(

                colors: isDark

                    ? [

                        AppColors.primary.withValues(alpha: 0.08 + (progress * 0.04)),

                        Colors.transparent,

                      ]

                    : [

                        const Color(0xFF0284C7).withValues(alpha: 0.04 + (progress * 0.02)),

                        Colors.transparent,

                      ],

                stops: const [0.0, 0.70],

              ),

            ),

          ),

        ),



        // Clean ambient lighting veil

        const SizedBox.shrink(),

      ],

    );

  }

}



/// Subtle lightweight atmospheric star points & ambient particles

class _AtmosphericParticlePainter extends CustomPainter {

  final Color accentColor;

  final double pulse;



  const _AtmosphericParticlePainter({

    required this.accentColor,

    required this.pulse,

  });



  @override

  void paint(Canvas canvas, Size size) {

    final random = math.Random(42); // Deterministic seed for stable constellation points

    final paint = Paint()..style = PaintingStyle.fill;



    for (int i = 0; i < 28; i++) {

      final x = random.nextDouble() * size.width;

      final y = random.nextDouble() * size.height;

      final radius = 0.8 + (random.nextDouble() * 1.6);

      final alphaFactor = 0.10 + (random.nextDouble() * 0.25);

      final dynamicAlpha = (alphaFactor + (math.sin(pulse * math.pi + i) * 0.08))

          .clamp(0.04, 0.40);



      paint.color = accentColor.withValues(alpha: dynamicAlpha);

      canvas.drawCircle(Offset(x, y), radius, paint);

    }

  }



  @override

  bool shouldRepaint(covariant _AtmosphericParticlePainter oldDelegate) {

    return oldDelegate.pulse != pulse || oldDelegate.accentColor != accentColor;

  }

}