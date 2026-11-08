import 'dart:io' show Platform;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:provider/provider.dart';
import '../../../models/call_session_model.dart';
import '../../../providers/direct_call_provider.dart';
import '../../../utils/constants.dart';
import '../../../services/pip_service.dart';
import '../../../../main.dart' show appNavigatorKey;
import '../../watch_party/widgets/safe_rtc_video_view.dart';
import '../sub_screens/direct_call_screen.dart';

/// WhatsApp / Telegram style Floating In-App Mini Screen (PiP)
/// Supports real-time HD Video streaming, Audio call waveforms, smooth edge-snapping,
/// and responsive layout for Mobile & Desktop PC.
class FloatingCallPipOverlay extends StatefulWidget {
  const FloatingCallPipOverlay({super.key});

  @override
  State<FloatingCallPipOverlay> createState() => _FloatingCallPipOverlayState();
}

class _FloatingCallPipOverlayState extends State<FloatingCallPipOverlay>
    with TickerProviderStateMixin {
  Offset? _bubbleOffset;
  late final AnimationController _pulseController;
  late final AnimationController _snapController;
  Animation<Offset>? _snapAnimation;
  bool _isHovered = false;
  bool _isSwappedInPip = false;
  double _scaleMultiplier = 1.0;
  double _baseScale = 1.0;
  bool _isInSystemPip = false;
  void Function()? _pipModeUnsubscribe;

  bool _isValidImageUrl(String? url) {
    if (url == null) return false;
    final trimmed = url.trim();
    if (trimmed.isEmpty) return false;
    return trimmed.startsWith('http://') || trimmed.startsWith('https://');
  }

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();

    _snapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );

    _pipModeUnsubscribe = PipService.listenPipMode((inPip) {
      if (mounted) {
        setState(() => _isInSystemPip = inPip);
      }
    });

    PipService.isInPip().then((inPip) {
      if (mounted && inPip != _isInSystemPip) {
        setState(() => _isInSystemPip = inPip);
      }
    });
  }

  @override
  void dispose() {
    _pipModeUnsubscribe?.call();
    _pulseController.dispose();
    _snapController.dispose();
    super.dispose();
  }

  void _snapToNearestEdge(Size screenSize, double itemWidth, double itemHeight) {
    if (_bubbleOffset == null) return;

    final currentX = _bubbleOffset!.dx;
    final currentY = _bubbleOffset!.dy;
    const margin = 14.0;
    const topSafeMargin = 55.0;
    const bottomSafeMargin = 95.0;

    final targetX = (currentX + (itemWidth / 2) < screenSize.width / 2)
        ? margin
        : (screenSize.width - itemWidth - margin);

    final targetY = currentY.clamp(
      topSafeMargin,
      (screenSize.height - itemHeight - bottomSafeMargin).clamp(topSafeMargin, screenSize.height),
    );

    final startOffset = _bubbleOffset!;
    final endOffset = Offset(targetX, targetY);

    _snapAnimation = Tween<Offset>(
      begin: startOffset,
      end: endOffset,
    ).animate(CurvedAnimation(
      parent: _snapController,
      curve: Curves.easeOutCubic,
    ))..addListener(() {
        setState(() {
          _bubbleOffset = _snapAnimation!.value;
        });
      });

    _snapController.forward(from: 0.0);
  }

  void _expandToFullScreen(CallSessionModel activeCall, DirectCallProvider callProvider) {
    HapticFeedback.mediumImpact();
    callProvider.setPipActive(false);
    appNavigatorKey.currentState?.push(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) =>
            DirectCallScreen(call: activeCall),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.88, end: 1.0).animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
              ),
              child: child,
            ),
          );
        },
        transitionDuration: const Duration(milliseconds: 220),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final callProvider = context.watch<DirectCallProvider>();

    // Only render if in active call and minimized into PIP mode (or in system PIP)
    if (!callProvider.isInCall || callProvider.currentCall == null || (!callProvider.isPipActive && !_isInSystemPip)) {
      return const SizedBox.shrink();
    }

    final activeCall = callProvider.currentCall!;
    final isCaller = activeCall.callerId == callProvider.currentUser?.uid;
    final otherName = isCaller
        ? (activeCall.receiverName.isNotEmpty ? activeCall.receiverName : 'Friend')
        : (activeCall.callerName.isNotEmpty ? activeCall.callerName : 'Friend');
    final otherPhoto = isCaller ? activeCall.receiverPhoto : activeCall.callerPhoto;
    final isVideo = activeCall.callType == DirectCallType.video;
    final isConnected = activeCall.status == DirectCallStatus.connected || callProvider.isConnected;

    final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    final screenSize = MediaQuery.of(context).size;

    // System PiP Mode: Fills 100% of the native Android floating PiP window
    if (_isInSystemPip && isVideo) {
      return Positioned.fill(
        child: Material(
          color: Colors.black,
          child: _buildVideoPipContent(
            activeCall: activeCall,
            callProvider: callProvider,
            otherName: otherName,
            otherPhoto: otherPhoto,
            isConnected: isConnected,
            isMobile: isMobile,
            isSystemPip: true,
          ),
        ),
      );
    }

    // Dynamic Dimensions responsive to Mobile vs Desktop PC and 2-finger pinch scaling
    final double baseWidth = isVideo ? (isMobile ? 142.0 : 235.0) : (isMobile ? 228.0 : 285.0);
    final double baseHeight = isVideo ? (isMobile ? 202.0 : 160.0) : (isMobile ? 68.0 : 72.0);

    final double pipWidth = (baseWidth * (isVideo ? _scaleMultiplier : 1.0))
        .clamp(98.0, screenSize.width - 16.0);
    final double pipHeight = (baseHeight * (isVideo ? _scaleMultiplier : 1.0))
        .clamp(60.0, screenSize.height - 75.0);

    // Default initial position if unset (top right corner)
    _bubbleOffset ??= Offset(
      screenSize.width - pipWidth - 14.0,
      isMobile ? 70.0 : 85.0,
    );

    final clampedX = _bubbleOffset!.dx.clamp(
      8.0,
      (screenSize.width - pipWidth - 8.0).clamp(8.0, screenSize.width),
    );
    final clampedY = _bubbleOffset!.dy.clamp(
      45.0,
      (screenSize.height - pipHeight - 75.0).clamp(45.0, screenSize.height),
    );

    return Positioned(
      left: clampedX,
      top: clampedY,
      child: Material(
        type: MaterialType.transparency,
        child: DefaultTextStyle(
          style: const TextStyle(
            decoration: TextDecoration.none,
            fontFamily: 'Inter',
          ),
          child: MouseRegion(
            onEnter: (_) => setState(() => _isHovered = true),
            onExit: (_) => setState(() => _isHovered = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onScaleStart: (details) {
                _snapController.stop();
                _baseScale = _scaleMultiplier;
              },
              onScaleUpdate: (details) {
                setState(() {
                  if (details.pointerCount >= 2 && isVideo) {
                    // 2-finger pinch to resize freely (like zooming an image!)
                    _scaleMultiplier = (_baseScale * details.scale).clamp(0.70, 2.30);
                  } else {
                    // 1-finger drag / pan
                    _bubbleOffset = Offset(
                      (_bubbleOffset?.dx ?? 0) + details.focalPointDelta.dx,
                      (_bubbleOffset?.dy ?? 0) + details.focalPointDelta.dy,
                    );
                  }
                });
              },
              onScaleEnd: (_) {
                _baseScale = _scaleMultiplier;
                _snapToNearestEdge(screenSize, pipWidth, pipHeight);
              },
              onDoubleTap: () {
                if (!isVideo) return;
                HapticFeedback.lightImpact();
                setState(() {
                  _scaleMultiplier = _scaleMultiplier > 1.25 ? 1.0 : 1.60;
                  _baseScale = _scaleMultiplier;
                });
                _snapToNearestEdge(screenSize, pipWidth, pipHeight);
              },
              onTap: () => _expandToFullScreen(activeCall, callProvider),
              child: Container(
                width: pipWidth,
                height: pipHeight,
                decoration: BoxDecoration(
                  color: const Color(0xFF0F121A),
                  borderRadius: BorderRadius.circular(isVideo ? 22 : 24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.60),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                    if (!isConnected)
                      BoxShadow(
                        color: (callProvider.isRinging
                                ? const Color(0xFF38BDF8)
                                : const Color(0xFFF59E0B))
                            .withValues(alpha: 0.22),
                        blurRadius: 12,
                        spreadRadius: 0.5,
                      ),
                  ],
                ),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(isVideo ? 22 : 24),
                    border: Border.all(
                      color: _isHovered
                          ? Colors.white.withValues(alpha: 0.90)
                          : (isConnected
                              ? (isVideo
                                  ? AppColors.primaryLight.withValues(alpha: 0.70)
                                  : const Color(0xFF10B981).withValues(alpha: 0.75))
                              : (callProvider.isRinging
                                  ? const Color(0xFF38BDF8).withValues(alpha: 0.55)
                                  : const Color(0xFFF59E0B).withValues(alpha: 0.50))),
                      width: 1.2,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular((isVideo ? 22 : 24) - 1.2),
                    child: isVideo
                        ? _buildVideoPipContent(
                            activeCall: activeCall,
                            callProvider: callProvider,
                            otherName: otherName,
                            otherPhoto: otherPhoto,
                            isConnected: isConnected,
                            isMobile: isMobile,
                            scaleMultiplier: _scaleMultiplier,
                          )
                        : _buildAudioPipContent(
                            activeCall: activeCall,
                            callProvider: callProvider,
                            otherName: otherName,
                            otherPhoto: otherPhoto,
                            isConnected: isConnected,
                            isMobile: isMobile,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Dual-Stream Live Video Screen (Remote Main View + Local Camera Thumbnail PiP)
  Widget _buildVideoPipContent({
    required CallSessionModel activeCall,
    required DirectCallProvider callProvider,
    required String otherName,
    required String otherPhoto,
    required bool isConnected,
    required bool isMobile,
    bool isSystemPip = false,
    double scaleMultiplier = 1.0,
  }) {
    if (!isConnected) {
      return _buildVideoConnectingContent(
        activeCall: activeCall,
        callProvider: callProvider,
        otherName: otherName,
        otherPhoto: otherPhoto,
        isMobile: isMobile,
        isSystemPip: isSystemPip,
        scaleMultiplier: scaleMultiplier,
      );
    }

    return _buildVideoConnectedContent(
      activeCall: activeCall,
      callProvider: callProvider,
      otherName: otherName,
      otherPhoto: otherPhoto,
      isMobile: isMobile,
      isSystemPip: isSystemPip,
      scaleMultiplier: scaleMultiplier,
    );
  }

  /// ⏳ Structured, Modern & Elegant Connecting / Ringing State in Video Mini Player
  Widget _buildVideoConnectingContent({
    required CallSessionModel activeCall,
    required DirectCallProvider callProvider,
    required String otherName,
    required String otherPhoto,
    required bool isMobile,
    bool isSystemPip = false,
    double scaleMultiplier = 1.0,
  }) {
    final hasLocalVideo = !callProvider.isVideoOff &&
        callProvider.callService.localRenderer.srcObject != null;
    final isRinging = callProvider.isRinging ||
        activeCall.status == DirectCallStatus.ringing ||
        callProvider.currentCall?.status == DirectCallStatus.ringing;

    return Stack(
      fit: StackFit.expand,
      children: [
        // 1. Deep Dark Modern Gradient Background
        Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFF141A28),
                Color(0xFF0E121B),
                Color(0xFF080A10),
              ],
            ),
          ),
        ),

        // 1b. Subtle Ambient Backdrop of Avatar Photo (if available)
        if (_isValidImageUrl(otherPhoto))
          Positioned.fill(
            child: Opacity(
              opacity: 0.18,
              child: CachedNetworkImage(
                imageUrl: otherPhoto.trim(),
                fit: BoxFit.cover,
                errorWidget: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ),

        // 2. Top Header Bar (Calling / Ringing Pill & Fullscreen Expand Button)
        if (!isSystemPip)
          Positioned(
            top: 7,
            left: 7,
            right: 7,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Calling / Ringing Pill
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isRinging
                          ? const Color(0xFF38BDF8).withValues(alpha: 0.40)
                          : Colors.amber.withValues(alpha: 0.40),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Animated pulsing dot
                      AnimatedBuilder(
                        animation: _pulseController,
                        builder: (context, _) {
                          return Container(
                            width: 5.5,
                            height: 5.5,
                            decoration: BoxDecoration(
                              color: isRinging ? const Color(0xFF38BDF8) : Colors.amber,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: (isRinging ? const Color(0xFF38BDF8) : Colors.amber)
                                      .withValues(alpha: 0.35 + (_pulseController.value * 0.45)),
                                  blurRadius: 4,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isRinging ? "RINGING" : "CALLING",
                        style: TextStyle(
                          color: isRinging ? const Color(0xFF38BDF8) : Colors.amber,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ),
                ),

                // Expand Fullscreen Button
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _expandToFullScreen(activeCall, callProvider),
                  child: Container(
                    padding: const EdgeInsets.all(4.5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.60),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white24, width: 0.8),
                    ),
                    child: const Icon(
                      Icons.open_in_full_rounded,
                      color: Colors.white,
                      size: 11,
                    ),
                  ),
                ),
              ],
            ),
          ),

        // 3. Local Camera Inset Thumbnail (You) in Upper-Right
        if (hasLocalVideo)
          Positioned(
            top: isSystemPip ? 8 : 34,
            right: 7,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.lightImpact();
                callProvider.switchCamera();
              },
              child: Container(
                width: (isMobile ? 38.0 : 54.0) * (scaleMultiplier > 1.0 ? 1.0 + (scaleMultiplier - 1.0) * 0.3 : 1.0),
                height: (isMobile ? 52.0 : 70.0) * (scaleMultiplier > 1.0 ? 1.0 + (scaleMultiplier - 1.0) * 0.3 : 1.0),
                decoration: BoxDecoration(
                  color: const Color(0xFF13151D),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.40),
                    width: 0.9,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.55),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(7.0),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      SafeRTCVideoView(
                        renderer: callProvider.callService.localRenderer,
                        mirror: callProvider.isFrontCamera,
                        objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                        fallback: _buildMiniFallbackAvatar("You", callProvider.currentUser?.photoUrl ?? ''),
                      ),
                      Positioned(
                        bottom: 2,
                        left: 2,
                        right: 2,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 0.5),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.75),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: const Text(
                              "You",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 7.0,
                                fontWeight: FontWeight.w700,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

        // 4. Structured Centerpiece: Animated Radar Waves + Avatar + Name + Connecting Pill
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Animated Radar Wave Rings + Avatar
                AnimatedBuilder(
                  animation: _pulseController,
                  builder: (context, _) {
                    final progress = _pulseController.value;
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        // Outer expanding pulse ring
                        Container(
                          width: 48 + (progress * 24),
                          height: 48 + (progress * 24),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: (isRinging ? const Color(0xFF38BDF8) : Colors.amber)
                                  .withValues(alpha: 0.40 * (1.0 - progress)),
                              width: 1.4,
                            ),
                          ),
                        ),
                        // Inner expanding ring
                        Container(
                          width: 48 + (progress * 12),
                          height: 48 + (progress * 12),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: (isRinging ? const Color(0xFF38BDF8) : Colors.amber)
                                  .withValues(alpha: 0.65 * (1.0 - (progress * 0.7))),
                              width: 1.2,
                            ),
                          ),
                        ),
                        // Contact Avatar Circle
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Color(0xFF3B82F6),
                                Color(0xFF1D4ED8),
                              ],
                            ),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.85),
                              width: 1.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.45),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: _isValidImageUrl(otherPhoto)
                              ? CachedNetworkImage(
                                  imageUrl: otherPhoto.trim(),
                                  fit: BoxFit.cover,
                                  placeholder: (_, _) => Center(
                                    child: Text(
                                      otherName.isNotEmpty ? otherName[0].toUpperCase() : '?',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 17,
                                        decoration: TextDecoration.none,
                                      ),
                                    ),
                                  ),
                                  errorWidget: (_, _, _) => Center(
                                    child: Text(
                                      otherName.isNotEmpty ? otherName[0].toUpperCase() : '?',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 17,
                                        decoration: TextDecoration.none,
                                      ),
                                    ),
                                  ),
                                )
                              : Center(
                                  child: Text(
                                    otherName.isNotEmpty ? otherName[0].toUpperCase() : '?',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 17,
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                ),
                        ),
                      ],
                    );
                  },
                ),

                const SizedBox(height: 7),

                // Name of the Contact
                Text(
                  otherName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                    decoration: TextDecoration.none,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),

                const SizedBox(height: 3.5),

                // Sleek Frosted Glass Status Capsule
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: (isRinging ? const Color(0xFF38BDF8) : Colors.amber).withValues(alpha: 0.35),
                      width: 0.7,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 4.5,
                        height: 4.5,
                        decoration: BoxDecoration(
                          color: isRinging ? const Color(0xFF38BDF8) : Colors.amber,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isRinging ? "Ringing..." : "Calling...",
                        style: TextStyle(
                          color: isRinging ? const Color(0xFF38BDF8) : Colors.amber,
                          fontSize: 9.0,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // 5. Clean Bottom Action Dock (Mic, Flip Camera, End Call)
        if (!isSystemPip)
          Positioned(
            bottom: 8,
            left: 8,
            right: 8,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // Quick Mute / Unmute Button
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    callProvider.toggleMute();
                  },
                  child: Container(
                    width: 29,
                    height: 29,
                    decoration: BoxDecoration(
                      color: callProvider.isAudioMuted
                          ? AppColors.danger.withValues(alpha: 0.90)
                          : Colors.white.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.22),
                        width: 0.8,
                      ),
                    ),
                    child: Icon(
                      callProvider.isAudioMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                      color: Colors.white,
                      size: 13,
                    ),
                  ),
                ),

                // Switch / Flip Camera Button
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    callProvider.switchCamera();
                  },
                  child: Container(
                    width: 29,
                    height: 29,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.22),
                        width: 0.8,
                      ),
                    ),
                    child: const Icon(
                      Icons.flip_camera_ios_rounded,
                      color: Colors.white,
                      size: 13,
                    ),
                  ),
                ),

                // End Call Red Button
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    callProvider.endCall();
                  },
                  child: Container(
                    width: 29,
                    height: 29,
                    decoration: BoxDecoration(
                      color: AppColors.danger,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.danger.withValues(alpha: 0.50),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.call_end_rounded,
                      color: Colors.white,
                      size: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// 🎬 Active Connected Dual-Stream Video View
  Widget _buildVideoConnectedContent({
    required CallSessionModel activeCall,
    required DirectCallProvider callProvider,
    required String otherName,
    required String otherPhoto,
    required bool isMobile,
    bool isSystemPip = false,
    double scaleMultiplier = 1.0,
  }) {
    final hasRemoteVideo = !callProvider.isRemoteVideoOff &&
        callProvider.callService.remoteRenderer.srcObject != null;

    final hasLocalVideo = !callProvider.isVideoOff &&
        callProvider.callService.localRenderer.srcObject != null;

    final showRemoteInMain = !_isSwappedInPip;

    return Stack(
      fit: StackFit.expand,
      children: [
        // 1. Primary Video Stream (Background)
        if (showRemoteInMain)
          (hasRemoteVideo
              ? SafeRTCVideoView(
                  renderer: callProvider.callService.remoteRenderer,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  fallback: _buildVideoFallbackAvatar(otherName, otherPhoto, true),
                )
              : _buildVideoFallbackAvatar(otherName, otherPhoto, true))
        else
          (hasLocalVideo
              ? SafeRTCVideoView(
                  renderer: callProvider.callService.localRenderer,
                  mirror: callProvider.isFrontCamera,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  fallback: _buildVideoFallbackAvatar("You", callProvider.currentUser?.photoUrl ?? '', true),
                )
              : _buildVideoFallbackAvatar("You", callProvider.currentUser?.photoUrl ?? '', true)),

        // 2. Subtle Gradient Overlay for Top & Bottom Controls
        Positioned.fill(
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.65),
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.88),
                ],
                stops: const [0.0, 0.40, 1.0],
              ),
            ),
          ),
        ),

        // 3. Top Header Bar
        if (!isSystemPip)
          Positioned(
            top: 6,
            left: 6,
            right: 6,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Live HD Pill
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.white24, width: 0.8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: Color(0xFF10B981),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 3.5),
                      const Text(
                        "HD",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.3,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ),
                ),

                // Expand Fullscreen Button
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _expandToFullScreen(activeCall, callProvider),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white24, width: 0.8),
                    ),
                    child: const Icon(
                      Icons.open_in_full_rounded,
                      color: Colors.white,
                      size: 11,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          // Minimalist Live Tag for System PiP window
          Positioned(
            top: 8,
            left: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 5,
                    height: 5,
                    decoration: const BoxDecoration(
                      color: Color(0xFF10B981),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    callProvider.formatDuration(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 8.5,
                      fontWeight: FontWeight.bold,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
            ),
          ),

        // 4. Inset Picture-in-Picture Thumbnail
        Positioned(
          top: isSystemPip ? 10 : 32,
          right: isSystemPip ? 10 : 6,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.lightImpact();
              setState(() => _isSwappedInPip = !_isSwappedInPip);
            },
            child: Container(
              width: (isMobile ? 44.0 : 64.0) * (isSystemPip ? 0.90 : (scaleMultiplier > 1.0 ? 1.0 + (scaleMultiplier - 1.0) * 0.4 : 1.0)),
              height: (isMobile ? 62.0 : 84.0) * (isSystemPip ? 0.90 : (scaleMultiplier > 1.0 ? 1.0 + (scaleMultiplier - 1.0) * 0.4 : 1.0)),
              decoration: BoxDecoration(
                color: const Color(0xFF13151D),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.50),
                  width: 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.50),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9.0),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Stream in thumbnail
                    if (showRemoteInMain)
                      (hasLocalVideo
                          ? SafeRTCVideoView(
                              renderer: callProvider.callService.localRenderer,
                              mirror: callProvider.isFrontCamera,
                              objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                              fallback: _buildMiniFallbackAvatar("You", callProvider.currentUser?.photoUrl ?? ''),
                            )
                          : _buildMiniFallbackAvatar("You", callProvider.currentUser?.photoUrl ?? ''))
                    else
                      (hasRemoteVideo
                          ? SafeRTCVideoView(
                              renderer: callProvider.callService.remoteRenderer,
                              objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                              fallback: _buildMiniFallbackAvatar(otherName, otherPhoto),
                            )
                          : _buildMiniFallbackAvatar(otherName, otherPhoto)),

                    // Mini label at bottom of thumbnail
                    Positioned(
                      bottom: 2,
                      left: 2,
                      right: 2,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 0.5),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.70),
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: Text(
                            showRemoteInMain ? "You" : otherName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 7.5,
                              fontWeight: FontWeight.w700,
                              decoration: TextDecoration.none,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // 5. Center Camera Off notice if peer video paused
        if (!hasRemoteVideo && showRemoteInMain)
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white24, width: 0.8),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.videocam_off_rounded, color: Colors.white70, size: 12),
                  SizedBox(width: 4),
                  Text(
                    "Camera Off",
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
            ),
          ),

        // 6. Bottom Control Row (Name, Duration, Mic Mute, End Call Button)
        if (!isSystemPip)
          Positioned(
            bottom: 6,
            left: 6,
            right: 6,
            child: Row(
              children: [
                // Contact Name & Duration
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        otherName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          decoration: TextDecoration.none,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 4.5,
                            height: 4.5,
                            decoration: const BoxDecoration(
                              color: Color(0xFF10B981),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 3.5),
                          Text(
                            callProvider.formatDuration(),
                            style: const TextStyle(
                              color: Color(0xFF10B981),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Quick Mute / Unmute Button
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    callProvider.toggleMute();
                  },
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: callProvider.isAudioMuted
                          ? AppColors.danger.withValues(alpha: 0.85)
                          : Colors.white.withValues(alpha: 0.22),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      callProvider.isAudioMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                      color: Colors.white,
                      size: 12,
                    ),
                  ),
                ),
                const SizedBox(width: 5),

                // End Call Red Button
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    callProvider.endCall();
                  },
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: const BoxDecoration(
                      color: AppColors.danger,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.call_end_rounded,
                      color: Colors.white,
                      size: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// Mini Avatar fallback for inset thumbnail in PiP mode
  Widget _buildMiniFallbackAvatar(String name, String photo) {
    return Container(
      color: const Color(0xFF1E222D),
      child: Center(
        child: ClipOval(
          child: Container(
            width: 26,
            height: 26,
            color: AppColors.primary,
            child: _isValidImageUrl(photo)
                ? CachedNetworkImage(
                    imageUrl: photo.trim(),
                    fit: BoxFit.cover,
                    errorWidget: (context, url, error) => Center(
                      child: Text(
                        name.isNotEmpty ? name[0].toUpperCase() : 'U',
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ),
                  )
                : Center(
                    child: Text(
                      name.isNotEmpty ? name[0].toUpperCase() : 'U',
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  /// 🎙️ Floating Audio Call Capsule / Card
  Widget _buildAudioPipContent({
    required CallSessionModel activeCall,
    required DirectCallProvider callProvider,
    required String otherName,
    required String otherPhoto,
    required bool isConnected,
    required bool isMobile,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: [
          // 1. Avatar with Pulsing Green Rings
          AnimatedBuilder(
            animation: _pulseController,
            builder: (context, _) {
              return Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 38 + (_pulseController.value * 6),
                    height: 38 + (_pulseController.value * 6),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF10B981)
                            .withValues(alpha: 0.6 * (1 - _pulseController.value)),
                        width: 1.5,
                      ),
                    ),
                  ),
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [
                          AppColors.primary,
                          AppColors.primaryLight,
                        ],
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: _isValidImageUrl(otherPhoto)
                        ? CachedNetworkImage(
                            imageUrl: otherPhoto.trim(),
                            fit: BoxFit.cover,
                            placeholder: (context, url) => Center(
                              child: Text(
                                otherName.isNotEmpty ? otherName[0].toUpperCase() : 'U',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            errorWidget: (context, url, error) => Center(
                              child: Text(
                                otherName.isNotEmpty ? otherName[0].toUpperCase() : 'U',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          )
                        : Center(
                            child: Text(
                              otherName.isNotEmpty ? otherName[0].toUpperCase() : 'U',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(width: 9),

          // 2. Caller Name + Equalizer / Duration
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  otherName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    decoration: TextDecoration.none,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    _buildAnimatedSoundWaves(),
                    const SizedBox(width: 5),
                    Text(
                      isConnected
                          ? callProvider.formatDuration()
                          : (callProvider.isRinging ? "Ringing..." : "Calling..."),
                      style: TextStyle(
                        color: isConnected
                            ? const Color(0xFF10B981)
                            : (callProvider.isRinging ? const Color(0xFF38BDF8) : Colors.amber),
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 3. Quick Mute Toggle
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.lightImpact();
              callProvider.toggleMute();
            },
            child: Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: callProvider.isAudioMuted
                    ? AppColors.danger.withValues(alpha: 0.85)
                    : Colors.white.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                callProvider.isAudioMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                color: Colors.white,
                size: 14,
              ),
            ),
          ),
          const SizedBox(width: 6),

          // 4. Expand to Fullscreen
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _expandToFullScreen(activeCall, callProvider),
            child: Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.open_in_full_rounded,
                color: Colors.white,
                size: 13,
              ),
            ),
          ),
          const SizedBox(width: 6),

          // 5. End Call Button
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.mediumImpact();
              callProvider.endCall();
            },
            child: Container(
              padding: const EdgeInsets.all(7),
              decoration: const BoxDecoration(
                color: AppColors.danger,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.call_end_rounded,
                color: Colors.white,
                size: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Animated Sound Equalizer Bars for Audio Call
  Widget _buildAnimatedSoundWaves() {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, _) {
        final val = _pulseController.value;
        final h1 = (4 + (val * 8)).clamp(3.0, 11.0);
        final h2 = (11 - (val * 7)).clamp(3.0, 11.0);
        final h3 = (6 + ((1 - val) * 6)).clamp(3.0, 11.0);

        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _buildWaveBar(h1),
            const SizedBox(width: 2),
            _buildWaveBar(h2),
            const SizedBox(width: 2),
            _buildWaveBar(h3),
          ],
        );
      },
    );
  }

  Widget _buildWaveBar(double height) {
    return Container(
      width: 2.2,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFF10B981),
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }

  /// Avatar fallback when video is off
  Widget _buildVideoFallbackAvatar(String name, String photo, bool isConnected) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF141926),
            Color(0xFF0C101A),
          ],
        ),
      ),
      child: Center(
        child: Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [
                AppColors.primary,
                AppColors.primaryLight,
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.8),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.40),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: _isValidImageUrl(photo)
              ? CachedNetworkImage(
                  imageUrl: photo.trim(),
                  fit: BoxFit.cover,
                  placeholder: (context, url) => Center(
                    child: Text(
                      name.isNotEmpty ? name[0].toUpperCase() : 'U',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                  errorWidget: (context, url, error) => Center(
                    child: Text(
                      name.isNotEmpty ? name[0].toUpperCase() : 'U',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                )
              : Center(
                  child: Text(
                    name.isNotEmpty ? name[0].toUpperCase() : 'U',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
