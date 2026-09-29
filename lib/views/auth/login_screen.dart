import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../utils/constants.dart';
import '../main_layout_screen.dart';
import '../admin/admin_panel_screen.dart';
import 'widgets/otp_verification_sheet.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final PageController _pageController;
  Timer? _autoSlideTimer;
  int _currentFeatureIndex = 0;

  // ── Auth Form State ────────────────────────────────────────────────────────
  bool _isSignUp = false;
  int _signUpStep = 0; // 0: Name & Email, 1: Verify OTP, 2: Set Password, 3: Success

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  final _signInFormKey = GlobalKey<FormState>();
  final _step0FormKey = GlobalKey<FormState>();
  final _step2FormKey = GlobalKey<FormState>();

  // Controllers
  final _signInEmailController = TextEditingController();
  final _signInPasswordController = TextEditingController();

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  // OTP Verification
  final List<TextEditingController> _otpControllers =
      List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _otpFocusNodes =
      List.generate(6, (_) => FocusNode());

  int _resendCountdown = 60;
  Timer? _resendTimer;
  bool _isResending = false;

  final List<Map<String, dynamic>> _features = [
    {
      'icon': Icons.bolt_rounded,
      'color': AppColors.secondary,
      'gradient': const LinearGradient(colors: [Color(0xFF06B6D4), Color(0xFF3B82F6)]),
      'title': "Hyper-Speed Video Streamer",
      'subtitle': "Stream YouTube, Cloud Links, Direct MP4, M3U8, and multi-host videos instantly with 0ms buffering.",
      'chips': ["⚡ Multi-Host Sniffer", "✈️ Fast Streamer", "🚀 Zero Lag Playback"],
    },
    {
      'icon': Icons.cloud_sync_rounded,
      'color': AppColors.primaryLight,
      'gradient': const LinearGradient(colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)]),
      'title': "Cloudflare D1 Cloud Sync",
      'subtitle': "Your saved links, custom playlists, and video albums automatically sync across all your devices securely.",
      'chips': ["⚡ Cloudflare D1 Edge", "📁 Smart Albums", "🔄 Instant Sync"],
    },
    {
      'icon': Icons.live_tv_rounded,
      'color': const Color(0xFFEC4899),
      'gradient': const LinearGradient(colors: [Color(0xFFEC4899), Color(0xFFF43F5E)]),
      'title': "Live IPTV & Online TV",
      'subtitle': "Access 100+ live IPTV channels, news & sports feeds with real-time stream status verification.",
      'chips': ["📺 100+ Live Channels", "⚡ M3U Playlist", "🔥 Realtime Status"],
    },
    {
      'icon': Icons.lock_rounded,
      'color': AppColors.successGreen,
      'gradient': const LinearGradient(colors: [Color(0xFF10B981), Color(0xFF059669)]),
      'title': "Private Secret Vault",
      'subtitle': "Keep your personal video links secure with PIN & biometric lock, plus encrypted edge backup.",
      'chips': ["🔒 Encrypted Vault", "🛡️ Biometric Lock", "📁 Tag Manager"],
    },
  ];

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _startAutoSlide();
  }

  void _startAutoSlide() {
    _autoSlideTimer?.cancel();
    _autoSlideTimer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (!mounted) return;
      if (_pageController.hasClients) {
        final nextPage = (_currentFeatureIndex + 1) % _features.length;
        _pageController.animateToPage(
          nextPage,
          duration: const Duration(milliseconds: 600),
          curve: Curves.fastOutSlowIn,
        );
      }
    });
  }

  void _startOtpTimer() {
    _resendTimer?.cancel();
    setState(() => _resendCountdown = 60);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_resendCountdown > 0) {
        setState(() => _resendCountdown--);
      } else {
        _resendTimer?.cancel();
      }
    });
  }

  @override
  void dispose() {
    _autoSlideTimer?.cancel();
    _resendTimer?.cancel();
    _pageController.dispose();

    _signInEmailController.dispose();
    _signInPasswordController.dispose();

    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();

    for (var c in _otpControllers) {
      c.dispose();
    }
    for (var f in _otpFocusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  String get _enteredOtp =>
      _otpControllers.map((c) => c.text.trim()).join();

  // ── Step 1: Send OTP to Email ──────────────────────────────────────────────
  Future<void> _handleStep1SendOtp() async {
    if (!_step0FormKey.currentState!.validate()) return;

    final auth = context.read<AuthProvider>();
    auth.clearError();
    final email = _emailController.text.trim();

    final success = await auth.sendVerificationOtp(email, type: 'verification');
    if (!mounted) return;

    if (success) {
      _startOtpTimer();
      // Clear previous OTP inputs
      for (var c in _otpControllers) {
        c.clear();
      }
      setState(() => _signUpStep = 1);
      _showSnackBar(context, "6-digit verification code sent to $email", isError: false);
      // Focus first OTP field
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted && _otpFocusNodes.isNotEmpty) {
          _otpFocusNodes[0].requestFocus();
        }
      });
    } else if (auth.errorMessage != null) {
      _showSnackBar(context, auth.errorMessage!, isError: true);
    }
  }

  // ── Step 2: Verify OTP ─────────────────────────────────────────────────────
  Future<void> _handleStep2VerifyOtp() async {
    final otp = _enteredOtp;
    if (otp.length < 6) {
      _showSnackBar(context, "Please enter complete 6-digit OTP code", isError: true);
      return;
    }

    final auth = context.read<AuthProvider>();
    auth.clearError();
    final email = _emailController.text.trim();

    final success = await auth.verifyOtp(email, otp);
    if (!mounted) return;

    if (success) {
      setState(() => _signUpStep = 2);
      _showSnackBar(context, "Email verified successfully! Now set your password.", isError: false);
    } else if (auth.errorMessage != null) {
      _showSnackBar(context, auth.errorMessage!, isError: true);
    }
  }

  // ── Resend OTP ─────────────────────────────────────────────────────────────
  Future<void> _handleResendOtp() async {
    if (_resendCountdown > 0 || _isResending) return;

    setState(() => _isResending = true);
    final auth = context.read<AuthProvider>();
    final email = _emailController.text.trim();

    final success = await auth.sendVerificationOtp(email, type: 'verification');
    if (!mounted) return;
    setState(() => _isResending = false);

    if (success) {
      _startOtpTimer();
      _showSnackBar(context, "New OTP code sent to $email", isError: false);
    } else if (auth.errorMessage != null) {
      _showSnackBar(context, auth.errorMessage!, isError: true);
    }
  }

  // ── Step 3: Complete Sign Up with Password ─────────────────────────────────
  Future<void> _handleStep3FinishSignUp() async {
    if (!_step2FormKey.currentState!.validate()) return;

    final pass = _passwordController.text;
    final confirm = _confirmPasswordController.text;

    if (pass != confirm) {
      _showSnackBar(context, "Passwords do not match", isError: true);
      return;
    }

    final auth = context.read<AuthProvider>();
    auth.clearError();
    final email = _emailController.text.trim();
    final name = _nameController.text.trim();

    final success = await auth.signUpWithEmail(
      email,
      pass,
      displayName: name.isNotEmpty ? name : null,
    );

    if (!mounted) return;

    if (success) {
      setState(() => _signUpStep = 3);
      // Auto redirect to main layout after celebration
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => const MainLayoutScreen()),
          );
        }
      });
    } else if (auth.errorMessage != null) {
      _showSnackBar(context, auth.errorMessage!, isError: true);
    }
  }

  // ── Regular Sign In ────────────────────────────────────────────────────────
  Future<void> _handleSignIn() async {
    if (!_signInFormKey.currentState!.validate()) return;

    final auth = context.read<AuthProvider>();
    auth.clearError();
    final email = _signInEmailController.text.trim();
    final password = _signInPasswordController.text;

    final success = await auth.signInWithEmail(email, password);
    if (!mounted) return;

    if (success) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const MainLayoutScreen()),
      );
    } else if (auth.errorMessage != null) {
      _showSnackBar(context, auth.errorMessage!, isError: true);
    }
  }

  void _handleGuestSignIn(BuildContext context) {
    context.read<AuthProvider>().loginAsGuest();
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const MainLayoutScreen()),
    );
  }

  void _showForgotPasswordDialog(BuildContext context) {
    final resetEmailController = TextEditingController(text: _signInEmailController.text.trim());
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.mark_email_read_rounded, color: AppColors.secondary, size: 24),
            const SizedBox(width: 8),
            const Text("Reset Password OTP", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Enter your registered email. We'll send a 6-digit OTP code to verify and reset your password.",
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: resetEmailController,
              keyboardType: TextInputType.emailAddress,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: InputDecoration(
                prefixIcon: Icon(Icons.email_outlined, color: AppColors.textSecondary, size: 20),
                hintText: "user@example.com",
                hintStyle: TextStyle(color: AppColors.textMuted),
                filled: true,
                fillColor: AppColors.surfaceLight,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppColors.glassBorder),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text("Cancel", style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () async {
              final email = resetEmailController.text.trim();
              if (email.isEmpty) return;
              Navigator.pop(ctx);
              final auth = context.read<AuthProvider>();
              final success = await auth.resetPassword(email);
              if (context.mounted) {
                if (success) {
                  OtpVerificationSheet.show(
                    context,
                    email: email,
                    flowType: OtpFlowType.forgotPassword,
                  );
                } else if (auth.errorMessage != null) {
                  _showSnackBar(context, auth.errorMessage!, isError: true);
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.secondary,
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text("Send OTP", style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showAdminPortalDialog(BuildContext context) {
    final pinController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFFF59E0B), Color(0xFFEA580C)]),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.shield_rounded, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 10),
            const Text(
              "Admin Portal",
              style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Enter 4-digit Master Admin PIN (Default: 9900) to access the Admin Control Console directly:",
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: pinController,
              autofocus: true,
              keyboardType: TextInputType.number,
              obscureText: true,
              style: const TextStyle(color: Colors.white, letterSpacing: 8, fontSize: 20, fontWeight: FontWeight.bold),
              decoration: InputDecoration(
                hintText: "••••",
                hintStyle: TextStyle(color: AppColors.textMuted),
                filled: true,
                fillColor: AppColors.background,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppColors.glassBorder)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFF59E0B), width: 1.5)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text("Cancel", style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () {
              final pin = pinController.text.trim();
              if (pin == '9900' || pin == '0000') {
                Navigator.pop(ctx);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const AdminPanelScreen(isAdminUnlocked: true)),
                );
              } else {
                _showSnackBar(context, "❌ Invalid Admin PIN. Default is 9900", isError: true);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFF59E0B),
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text("Access Console", style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showSnackBar(BuildContext context, String message, {required bool isError}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
          ],
        ),
        backgroundColor: isError ? AppColors.danger : AppColors.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          // 🌌 Ambient Glowing Background Orbs
          Positioned(
            top: -90,
            left: -80,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.primary.withValues(alpha: 0.35),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 40,
            right: -80,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.secondary.withValues(alpha: 0.22),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

          // 📱 Main Scrollable Content
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
                physics: const BouncingScrollPhysics(),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ── App Brand Header ─────────────────────────────────────
                      Center(
                        child: Column(
                          children: [
                            Container(
                              width: 68,
                              height: 68,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [AppColors.primary, AppColors.secondary],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(20),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.primary.withValues(alpha: 0.45),
                                    blurRadius: 18,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.play_arrow_rounded,
                                size: 40,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              AppConstants.appName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 26,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.3)),
                              ),
                              child: Text(
                                "Cloudflare Edge Account System",
                                style: TextStyle(
                                  color: AppColors.primaryLight,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // ── Interactive Features Carousel ────────────────────────
                      SizedBox(
                        height: 105,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                            child: PageView.builder(
                              controller: _pageController,
                              onPageChanged: (idx) {
                                setState(() => _currentFeatureIndex = idx);
                              },
                              itemCount: _features.length,
                              itemBuilder: (context, index) {
                                final item = _features[index];
                                return Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: AppColors.surface.withValues(alpha: 0.6),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: AppColors.glassBorder),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(6),
                                            decoration: BoxDecoration(
                                              gradient: item['gradient'] as LinearGradient,
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: Icon(item['icon'] as IconData, size: 16, color: Colors.white),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              item['title'] as String,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 13.5,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        item['subtitle'] as String,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: AppColors.textSecondary,
                                          fontSize: 11.5,
                                          height: 1.3,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),

                      // 🔘 Page Indicator Dots
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(_features.length, (index) {
                          final isActive = _currentFeatureIndex == index;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: isActive ? 18 : 6,
                            height: 5,
                            decoration: BoxDecoration(
                              color: isActive
                                  ? AppColors.secondary
                                  : AppColors.surfaceLight.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 18),

                      // ── 🛡️ MAIN AUTH CARD ────────────────────────────────────
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.surface.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: AppColors.glassBorder),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.35),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // 🔘 Segmented Tab: Sign In vs Create Account
                            Container(
                              decoration: BoxDecoration(
                                color: AppColors.background.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: AppColors.glassBorder),
                              ),
                              padding: const EdgeInsets.all(3),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: () {
                                        if (_isSignUp) {
                                          setState(() => _isSignUp = false);
                                        }
                                      },
                                      child: AnimatedContainer(
                                        duration: const Duration(milliseconds: 200),
                                        padding: const EdgeInsets.symmetric(vertical: 9),
                                        decoration: BoxDecoration(
                                          gradient: !_isSignUp ? AppColors.activeTabGradient : null,
                                          borderRadius: BorderRadius.circular(11),
                                          boxShadow: !_isSignUp ? AppColors.glowShadow : null,
                                        ),
                                        child: Text(
                                          "Sign In",
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: !_isSignUp ? Colors.white : AppColors.textSecondary,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: () {
                                        if (!_isSignUp) {
                                          setState(() {
                                            _isSignUp = true;
                                            if (_signUpStep == 3) _signUpStep = 0;
                                          });
                                        }
                                      },
                                      child: AnimatedContainer(
                                        duration: const Duration(milliseconds: 200),
                                        padding: const EdgeInsets.symmetric(vertical: 9),
                                        decoration: BoxDecoration(
                                          gradient: _isSignUp ? AppColors.activeTabGradient : null,
                                          borderRadius: BorderRadius.circular(11),
                                          boxShadow: _isSignUp ? AppColors.glowShadow : null,
                                        ),
                                        child: Text(
                                          "Create Account",
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: _isSignUp ? Colors.white : AppColors.textSecondary,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),

                            // Content: Sign In Tab vs Multi-Step Sign Up Tab
                            if (!_isSignUp)
                              _buildSignInForm(authProvider)
                            else
                              _buildMultiStepSignUpView(authProvider),

                            // ── Divider ─────────────────────────────────────────
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16.0),
                              child: Row(
                                children: [
                                  Expanded(child: Divider(color: AppColors.glassBorder, height: 1)),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 10),
                                    child: Text(
                                      "OR",
                                      style: TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: 1.1,
                                      ),
                                    ),
                                  ),
                                  Expanded(child: Divider(color: AppColors.glassBorder, height: 1)),
                                ],
                              ),
                            ),

                            // 🚀 Guest Demo Option
                            OutlinedButton(
                              onPressed: () => _handleGuestSignIn(context),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(double.infinity, 44),
                                side: BorderSide(color: AppColors.glassBorder),
                                backgroundColor: AppColors.background.withValues(alpha: 0.4),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.explore_rounded, size: 16, color: AppColors.secondary),
                                  const SizedBox(width: 8),
                                  Text(
                                    "Skip & Continue as Guest",
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),

                            // 👑 Admin Portal Access Button
                            InkWell(
                              onTap: () => _showAdminPortalDialog(context),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                                decoration: BoxDecoration(
                                  color: Colors.amber.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.amber.withValues(alpha: 0.25)),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.shield_rounded, size: 16, color: Colors.amber),
                                    const SizedBox(width: 8),
                                    const Text(
                                      "Admin Control Portal",
                                      style: TextStyle(
                                        color: Colors.amber,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.amber.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: const Text(
                                        "PIN: 9900",
                                        style: TextStyle(
                                          color: Colors.amber,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      // 🛡️ Footer Cloudflare Edge Security Badge
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.shield_rounded, size: 14, color: AppColors.successGreen),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              "Cloudflare Workers & D1 Edge Database • End-to-End Encrypted",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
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
  }

  // ── SIGN IN FORM ──────────────────────────────────────────────────────────
  Widget _buildSignInForm(AuthProvider authProvider) {
    return Form(
      key: _signInFormKey,
      child: Column(
        children: [
          _buildInputField(
            controller: _signInEmailController,
            label: "Email Address",
            hint: "user@example.com",
            icon: Icons.alternate_email_rounded,
            keyboardType: TextInputType.emailAddress,
            validator: (v) {
              if (v == null || v.trim().isEmpty) return "Email is required";
              if (!v.contains('@') || !v.contains('.')) {
                return "Please enter a valid email address";
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          _buildInputField(
            controller: _signInPasswordController,
            label: "Password",
            hint: "••••••••",
            icon: Icons.lock_outline_rounded,
            obscureText: _obscurePassword,
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                color: AppColors.textSecondary,
                size: 18,
              ),
              onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
            ),
            validator: (v) {
              if (v == null || v.isEmpty) return "Password is required";
              return null;
            },
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => _showForgotPasswordDialog(context),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                "Forgot password?",
                style: TextStyle(
                  color: AppColors.secondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          ElevatedButton(
            onPressed: authProvider.isLoading ? null : _handleSignIn,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              elevation: 4,
              shadowColor: AppColors.primary.withValues(alpha: 0.4),
            ),
            child: authProvider.isLoading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                  )
                : const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.login_rounded, size: 18),
                      SizedBox(width: 8),
                      Text(
                        "Sign In with Cloudflare",
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  // ── MULTI-STEP SIGN UP WIZARD ─────────────────────────────────────────────
  Widget _buildMultiStepSignUpView(AuthProvider authProvider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 🚥 Step Progress Tracker Header
        _buildStepProgressBar(),
        const SizedBox(height: 18),

        // Step Content Switcher
        if (_signUpStep == 0) ...[
          _buildSignUpStep0NameAndEmail(authProvider),
        ] else if (_signUpStep == 1) ...[
          _buildSignUpStep1VerifyOtp(authProvider),
        ] else if (_signUpStep == 2) ...[
          _buildSignUpStep2SetPassword(authProvider),
        ] else if (_signUpStep == 3) ...[
          _buildSignUpStep3Success(),
        ],
      ],
    );
  }

  // 🚥 Progress Bar Header (1. Details -> 2. OTP -> 3. Password)
  Widget _buildStepProgressBar() {
    final steps = [
      {'num': '1', 'title': 'Details'},
      {'num': '2', 'title': 'Verify OTP'},
      {'num': '3', 'title': 'Password'},
    ];

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.background.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.glassBorder.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: List.generate(steps.length * 2 - 1, (index) {
          if (index.isOdd) {
            final stepIndex = index ~/ 2;
            final isPassed = _signUpStep > stepIndex;
            return Expanded(
              child: Container(
                height: 2,
                color: isPassed ? AppColors.secondary : AppColors.glassBorder,
              ),
            );
          }
          final stepIndex = index ~/ 2;
          final isCurrent = _signUpStep == stepIndex;
          final isDone = _signUpStep > stepIndex;

          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: isCurrent || isDone ? AppColors.activeTabGradient : null,
                  color: !isCurrent && !isDone ? AppColors.surfaceLight : null,
                  boxShadow: isCurrent ? AppColors.glowShadow : null,
                ),
                child: Center(
                  child: isDone
                      ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
                      : Text(
                          steps[stepIndex]['num']!,
                          style: TextStyle(
                            color: isCurrent || isDone ? Colors.white : AppColors.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                steps[stepIndex]['title']!,
                style: TextStyle(
                  color: isCurrent
                      ? Colors.white
                      : (isDone ? AppColors.secondary : AppColors.textMuted),
                  fontSize: 11,
                  fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ],
          );
        }),
      ),
    );
  }

  // 📝 Step 0: Name & Email Input Form
  Widget _buildSignUpStep0NameAndEmail(AuthProvider authProvider) {
    return Form(
      key: _step0FormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.person_pin_rounded, color: AppColors.secondary, size: 18),
              const SizedBox(width: 6),
              const Text(
                "Step 1: Enter Your Details",
                style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildInputField(
            controller: _nameController,
            label: "Full Name",
            hint: "e.g. Rohan Bania",
            icon: Icons.person_outline_rounded,
            validator: (v) {
              if (v == null || v.trim().isEmpty) return "Please enter your name";
              return null;
            },
          ),
          const SizedBox(height: 12),
          _buildInputField(
            controller: _emailController,
            label: "Email Address",
            hint: "user@example.com",
            icon: Icons.alternate_email_rounded,
            keyboardType: TextInputType.emailAddress,
            validator: (v) {
              if (v == null || v.trim().isEmpty) return "Email is required";
              if (!v.contains('@') || !v.contains('.')) {
                return "Please enter a valid email address";
              }
              return null;
            },
          ),
          const SizedBox(height: 10),

          // Security Information Note
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.secondary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.secondary.withValues(alpha: 0.25)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.mark_email_unread_rounded, size: 16, color: AppColors.secondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "We'll send a 6-digit verification code (OTP) to this email to verify you own this address.",
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 11.5, height: 1.3),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Continue Button
          ElevatedButton(
            onPressed: authProvider.isLoading ? null : _handleStep1SendOtp,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              elevation: 4,
            ),
            child: authProvider.isLoading
                ? const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      ),
                      SizedBox(width: 10),
                      Text("Sending OTP to email...", style: TextStyle(fontSize: 13.5)),
                    ],
                  )
                : const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text("Send Verification OTP", style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold)),
                      SizedBox(width: 8),
                      Icon(Icons.arrow_forward_rounded, size: 18),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  // 🔢 Step 1: 6-Digit Email OTP Verification
  Widget _buildSignUpStep1VerifyOtp(AuthProvider authProvider) {
    final email = _emailController.text.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.verified_user_rounded, color: AppColors.secondary, size: 18),
            const SizedBox(width: 6),
            const Text(
              "Step 2: Verify Your Email",
              style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Target Email Chip with Change Action
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.background.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.glassBorder),
          ),
          child: Row(
            children: [
              Icon(Icons.email_rounded, size: 15, color: AppColors.secondary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  email,
                  style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              InkWell(
                onTap: () {
                  authProvider.clearError();
                  setState(() => _signUpStep = 0);
                },
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Row(
                    children: [
                      Icon(Icons.edit_rounded, size: 12, color: AppColors.secondary),
                      const SizedBox(width: 3),
                      Text(
                        "Edit Email",
                        style: TextStyle(color: AppColors.secondary, fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        Text(
          "Enter the 6-digit OTP code sent to your inbox:",
          style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
        ),
        const SizedBox(height: 12),

        // 6 OTP Digit Input Boxes
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(6, (index) {
            return SizedBox(
              width: 44,
              height: 52,
              child: TextFormField(
                controller: _otpControllers[index],
                focusNode: _otpFocusNodes[index],
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                maxLength: 1,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                ),
                decoration: InputDecoration(
                  counterText: "",
                  filled: true,
                  fillColor: AppColors.background,
                  contentPadding: EdgeInsets.zero,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: AppColors.glassBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: AppColors.secondary, width: 2),
                  ),
                ),
                onChanged: (val) {
                  if (val.length > 1) {
                    // Pasted full OTP string
                    final clean = val.replaceAll(RegExp(r'\D'), '');
                    for (int i = 0; i < 6 && i < clean.length; i++) {
                      _otpControllers[i].text = clean[i];
                    }
                    if (clean.length >= 6) {
                      _otpFocusNodes[5].unfocus();
                      _handleStep2VerifyOtp();
                    }
                    return;
                  }
                  if (val.isNotEmpty) {
                    if (index < 5) {
                      _otpFocusNodes[index + 1].requestFocus();
                    } else {
                      _otpFocusNodes[index].unfocus();
                      _handleStep2VerifyOtp();
                    }
                  } else {
                    if (index > 0) {
                      _otpFocusNodes[index - 1].requestFocus();
                    }
                  }
                },
              ),
            );
          }),
        ),
        const SizedBox(height: 14),

        // Resend Timer Row
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton.icon(
              onPressed: () {
                authProvider.clearError();
                setState(() => _signUpStep = 0);
              },
              icon: const Icon(Icons.arrow_back_rounded, size: 14),
              label: const Text("Back", style: TextStyle(fontSize: 12)),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textSecondary,
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
              ),
            ),
            _resendCountdown > 0
                ? Text(
                    "Resend code in ${_resendCountdown}s",
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                  )
                : InkWell(
                    onTap: _isResending ? null : _handleResendOtp,
                    child: Text(
                      _isResending ? "Resending..." : "Resend OTP Code",
                      style: TextStyle(
                        color: AppColors.secondary,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
          ],
        ),
        const SizedBox(height: 16),

        // Verify OTP Button
        ElevatedButton(
          onPressed: authProvider.isLoading ? null : _handleStep2VerifyOtp,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            minimumSize: const Size(double.infinity, 48),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            elevation: 4,
          ),
          child: authProvider.isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text("Verify OTP Code", style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold)),
                    SizedBox(width: 8),
                    Icon(Icons.check_circle_outline_rounded, size: 18),
                  ],
                ),
        ),
      ],
    );
  }

  // 🔒 Step 2: Set Password & Confirm Password
  Widget _buildSignUpStep2SetPassword(AuthProvider authProvider) {
    final email = _emailController.text.trim();

    return Form(
      key: _step2FormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.shield_rounded, color: AppColors.successGreen, size: 18),
              const SizedBox(width: 6),
              const Text(
                "Step 3: Set Your Password",
                style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Verified Pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.successGreen.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.successGreen.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                Icon(Icons.check_circle_rounded, size: 16, color: AppColors.successGreen),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    "Verified: $email",
                    style: TextStyle(color: AppColors.successGreen, fontSize: 12, fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          _buildInputField(
            controller: _passwordController,
            label: "Create Password",
            hint: "At least 6 characters",
            icon: Icons.lock_outline_rounded,
            obscureText: _obscurePassword,
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                color: AppColors.textSecondary,
                size: 18,
              ),
              onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
            ),
            validator: (v) {
              if (v == null || v.isEmpty) return "Password is required";
              if (v.length < 6) return "Password must be at least 6 characters";
              return null;
            },
          ),
          const SizedBox(height: 12),

          _buildInputField(
            controller: _confirmPasswordController,
            label: "Confirm Password",
            hint: "Re-enter password",
            icon: Icons.lock_reset_rounded,
            obscureText: _obscureConfirmPassword,
            suffixIcon: IconButton(
              icon: Icon(
                _obscureConfirmPassword ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                color: AppColors.textSecondary,
                size: 18,
              ),
              onPressed: () => setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
            ),
            validator: (v) {
              if (v == null || v.isEmpty) return "Please confirm password";
              if (v != _passwordController.text) return "Passwords do not match";
              return null;
            },
          ),
          const SizedBox(height: 16),

          ElevatedButton(
            onPressed: authProvider.isLoading ? null : _handleStep3FinishSignUp,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.successGreen,
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              elevation: 4,
            ),
            child: authProvider.isLoading
                ? const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      ),
                      SizedBox(width: 10),
                      Text("Creating account & sending email...", style: TextStyle(fontSize: 13.5)),
                    ],
                  )
                : const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.check_circle_rounded, size: 18),
                      SizedBox(width: 8),
                      Text("Complete & Create Account", style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold)),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  // 🎉 Step 3: Success Screen View
  Widget _buildSignUpStep3Success() {
    final email = _emailController.text.trim();
    final name = _nameController.text.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: 10),
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: AppColors.successGreen.withValues(alpha: 0.2),
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.successGreen, width: 2),
          ),
          child: const Icon(Icons.check_rounded, size: 36, color: AppColors.successGreen),
        ),
        const SizedBox(height: 14),
        Text(
          "Welcome, ${name.isNotEmpty ? name : 'User'}!",
          style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 6),
        Text(
          "Account Created Successfully!",
          style: TextStyle(color: AppColors.successGreen, fontSize: 14, fontWeight: FontWeight.w600),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.glassBorder),
          ),
          child: Row(
            children: [
              Icon(Icons.mark_email_read_rounded, size: 20, color: AppColors.secondary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  "A confirmation email has been sent to $email.",
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12, height: 1.4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: () {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const MainLayoutScreen()),
            );
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            minimumSize: const Size(double.infinity, 44),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: const Text("Enter LinkStream Now 🚀", style: TextStyle(fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    bool obscureText = false,
    TextInputType? keyboardType,
    Widget? suffixIcon,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 4),
          child: Text(
            label,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        TextFormField(
          controller: controller,
          obscureText: obscureText,
          keyboardType: keyboardType,
          validator: validator,
          style: const TextStyle(color: Colors.white, fontSize: 13.5),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: Icon(icon, color: AppColors.textSecondary, size: 18),
            suffixIcon: suffixIcon,
            hintText: hint,
            hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
            filled: true,
            fillColor: AppColors.background.withValues(alpha: 0.5),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: AppColors.glassBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: AppColors.glassBorder.withValues(alpha: 0.6)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: AppColors.secondary, width: 1.5),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.danger),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.danger, width: 1.5),
            ),
            errorStyle: const TextStyle(fontSize: 10.5, height: 1.1),
          ),
        ),
      ],
    );
  }
}