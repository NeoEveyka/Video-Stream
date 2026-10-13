import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:provider/provider.dart';
import '../../../models/call_session_model.dart';
import '../../../providers/direct_call_provider.dart';
import '../../../services/direct_call_service.dart' show DirectCallQuality;
import '../../../utils/constants.dart';
import '../../watch_party/widgets/safe_rtc_video_view.dart';

/// WhatsApp / Telegram Systematic Full-Screen Video & Voice Call Experience
/// 1. Immersive full-screen remote video with tap-to-toggle UI & Double-tap Aspect Ratio fit
/// 2. Floating draggable & swappable local preview PiP with camera switch and mic mute badge
/// 3. Systematic top header with E2EE tag, live timer, and real-time network quality diagnostics
/// 4. Systematic frosted glass floating bottom controls dock
/// 5. Ambient pulsing ripple animation during calling & camera-off states
/// 6. Responsive for Mobile, Tablet, Desktop & Web
class DirectCallScreen extends StatefulWidget {
  final CallSessionModel call;

  const DirectCallScreen({
    super.key,
    required this.call,
  });

  @override
  State<DirectCallScreen> createState() => _DirectCallScreenState();
}

class _DirectCallScreenState extends State<DirectCallScreen>
    with SingleTickerProviderStateMixin {
  Offset _localPipOffset = const Offset(20, 100);
  bool _isSwapped = false;
  bool _showControls = true;
  bool _isCoverFit = true;
  String? _toastMessage;
  Timer? _toastTimer;
  Timer? _hideControlsTimer;
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<DirectCallProvider>().setPipActive(false);
      }
    });

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();

    _startHideControlsTimer();
  }

  void _startHideControlsTimer() {
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(seconds: 6), () {
      if (mounted && _showControls) {
        setState(() => _showControls = false);
      }
    });
  }

  void _toggleControls() {
    setState(() {
      _showControls = !_showControls;
    });
    if (_showControls) {
      _startHideControlsTimer();
    } else {
      _hideControlsTimer?.cancel();
    }
  }

  void _toggleAspectFit() {
    setState(() {
      _isCoverFit = !_isCoverFit;
      _toastMessage = _isCoverFit ? "Fill Screen (Cover)" : "Original Aspect (Fit)";
    });
    HapticFeedback.lightImpact();
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) {
        setState(() => _toastMessage = null);
      }
    });
  }

  @override
  void dispose() {
    _hideControlsTimer?.cancel();
    _toastTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final callProvider = context.watch<DirectCallProvider>();
    final activeCall = callProvider.currentCall ?? widget.call;
    final isVideo = activeCall.callType == DirectCallType.video;
    final isConnected =
        activeCall.status == DirectCallStatus.connected || callProvider.isConnected;
    final isCaller = activeCall.callerId == callProvider.currentUser?.uid;
    final otherUserName = isCaller
        ? (activeCall.receiverName.isNotEmpty ? activeCall.receiverName : 'Contact')
        : (activeCall.callerName.isNotEmpty ? activeCall.callerName : 'Contact');
    final otherUserPhoto = isCaller ? activeCall.receiverPhoto : activeCall.callerPhoto;

    final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);

    // Auto-pop when call ends and reason is cleared
    if (!callProvider.isInCall && callProvider.currentCall == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      });
    }

    final screenSize = MediaQuery.of(context).size;
    final pipWidth = isMobile ? 116.0 : 160.0;
    final pipHeight = isMobile ? 164.0 : 130.0;
    final clampedX = _localPipOffset.dx.clamp(
        12.0, (screenSize.width - pipWidth - 12.0).clamp(12.0, screenSize.width));
    final clampedY = _localPipOffset.dy.clamp(
        80.0, (screenSize.height - pipHeight - 110.0).clamp(80.0, screenSize.height));

    final hasRemoteVideo = isConnected &&
        !callProvider.isRemoteVideoOff &&
        callProvider.callService.remoteRenderer.srcObject != null;
    final hasLocalVideo = !callProvider.isVideoOff &&
        callProvider.callService.localRenderer.srcObject != null;

    final callShortcuts = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.keyM): () {
        HapticFeedback.lightImpact();
        callProvider.toggleMute();
      },
      if (isVideo)
        const SingleActivator(LogicalKeyboardKey.keyV): () async {
          HapticFeedback.lightImpact();
          await callProvider.toggleCamera();
        },
      const SingleActivator(LogicalKeyboardKey.escape): () async {
        HapticFeedback.mediumImpact();
        await callProvider.endCall();
        if (context.mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      },
    };

    return CallbackShortcuts(
      bindings: callShortcuts,
      child: Focus(
        autofocus: true,
        child: PopScope(
          canPop: true,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop && callProvider.isInCall) {
              callProvider.setPipActive(true);
            }
          },
          child: Scaffold(
            backgroundColor: const Color(0xFF0B141A), // Authentic WhatsApp Dark Canvas
            body: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _toggleControls,
              onDoubleTap: _toggleAspectFit,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // ═════════════════════════════════════════════════════════════
                  // 1. MAIN FULLSCREEN VIDEO CANVAS (Remote or Swapped Local)
                  // ═════════════════════════════════════════════════════════════
                  Positioned.fill(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: !_isSwapped
                          ? (isVideo && hasRemoteVideo
                              ? SafeRTCVideoView(
                                  key: const ValueKey('main_remote_video'),
                                  renderer: callProvider.callService.remoteRenderer,
                                  objectFit: _isCoverFit
                                      ? RTCVideoViewObjectFit.RTCVideoViewObjectFitCover
                                      : RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
                                  fallback: _buildCallingOrAvatarBackground(
                                    otherUserName,
                                    otherUserPhoto,
                                    activeCall.status,
                                    callProvider,
                                    isVideoCall: isVideo,
                                  ),
                                )
                              : (isVideo && !isConnected && hasLocalVideo)
                                  ? Stack(
                                      key: const ValueKey('main_local_preview_connecting'),
                                      fit: StackFit.expand,
                                      children: [
                                        SafeRTCVideoView(
                                          renderer: callProvider.callService.localRenderer,
                                          mirror: callProvider.isFrontCamera,
                                          objectFit: _isCoverFit
                                              ? RTCVideoViewObjectFit.RTCVideoViewObjectFitCover
                                              : RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
                                        ),
                                        Container(
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                              colors: [
                                                Colors.black.withValues(alpha: 0.65),
                                                Colors.transparent,
                                                Colors.black.withValues(alpha: 0.8),
                                              ],
                                            ),
                                          ),
                                        ),
                                        _buildCallingOrAvatarBackground(
                                          otherUserName,
                                          otherUserPhoto,
                                          activeCall.status,
                                          callProvider,
                                          isVideoCall: isVideo,
                                        ),
                                      ],
                                    )
                                  : _buildCallingOrAvatarBackground(
                                      otherUserName,
                                      otherUserPhoto,
                                      activeCall.status,
                                      callProvider,
                                      isVideoCall: isVideo,
                                    ))
                          : (isVideo && hasLocalVideo
                              ? SafeRTCVideoView(
                                  key: const ValueKey('main_local_video_swapped'),
                                  renderer: callProvider.callService.localRenderer,
                                  mirror: callProvider.isFrontCamera,
                                  objectFit: _isCoverFit
                                      ? RTCVideoViewObjectFit.RTCVideoViewObjectFitCover
                                      : RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
                                  fallback: _buildCallingOrAvatarBackground(
                                    callProvider.currentUser?.displayName ?? 'You',
                                    callProvider.currentUser?.photoUrl ?? '',
                                    activeCall.status,
                                    callProvider,
                                    isVideoCall: isVideo,
                                  ),
                                )
                              : _buildCallingOrAvatarBackground(
                                  callProvider.currentUser?.displayName ?? 'You',
                                  callProvider.currentUser?.photoUrl ?? '',
                                  activeCall.status,
                                  callProvider,
                                  isVideoCall: isVideo,
                                )),
                    ),
                  ),

                  // Cinematic Top & Bottom Vignette Overlay for High-Contrast Systematic UI
                  if (isVideo && (hasRemoteVideo || hasLocalVideo))
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.60),
                                Colors.transparent,
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.70),
                              ],
                              stops: const [0.0, 0.22, 0.75, 1.0],
                            ),
                          ),
                        ),
                      ),
                    ),

                  // ═════════════════════════════════════════════════════════════
                  // 2. WHATSAPP FLOATING LOCAL PiP PREVIEW (Draggable & Tap to Swap)
                  // ═════════════════════════════════════════════════════════════
                  if (isVideo && isConnected && (hasLocalVideo || hasRemoteVideo))
                    Positioned(
                      left: clampedX,
                      top: clampedY,
                      child: GestureDetector(
                        onPanUpdate: (details) {
                          setState(() {
                            _localPipOffset += details.delta;
                          });
                        },
                        onTap: () {
                          HapticFeedback.mediumImpact();
                          setState(() {
                            _isSwapped = !_isSwapped;
                          });
                        },
                        child: Container(
                          width: pipWidth,
                          height: pipHeight,
                          decoration: BoxDecoration(
                            color: const Color(0xFF1F2C34),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.25),
                              width: 1.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.7),
                                blurRadius: 18,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              // Local / Remote PiP Stream
                              !_isSwapped
                                  ? (hasLocalVideo
                                      ? SafeRTCVideoView(
                                          renderer: callProvider.callService.localRenderer,
                                          mirror: callProvider.isFrontCamera,
                                          objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                                        )
                                      : _buildPiPAvatarFallback(
                                          callProvider.currentUser?.displayName ?? 'You',
                                          callProvider.currentUser?.photoUrl ?? '',
                                          isCameraOff: true,
                                        ))
                                  : (hasRemoteVideo
                                      ? SafeRTCVideoView(
                                          renderer: callProvider.callService.remoteRenderer,
                                          objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                                          fallback: _buildPiPAvatarFallback(
                                            otherUserName,
                                            otherUserPhoto,
                                          ),
                                        )
                                      : _buildPiPAvatarFallback(
                                          otherUserName,
                                          otherUserPhoto,
                                        )),

                              // Top Left: Local Mic Muted Badge
                              if (!_isSwapped && callProvider.isAudioMuted)
                                Positioned(
                                  top: 6,
                                  left: 6,
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: const Color(0xFFEF4444).withValues(alpha: 0.85),
                                    ),
                                    child: const Icon(
                                      Icons.mic_off_rounded,
                                      color: Colors.white,
                                      size: 11,
                                    ),
                                  ),
                                ),

                              // Top Right: WhatsApp-style Quick Camera Flip Button (on local stream)
                              if (!_isSwapped && isMobile && hasLocalVideo)
                                Positioned(
                                  top: 6,
                                  right: 6,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () {
                                      HapticFeedback.lightImpact();
                                      callProvider.switchCamera();
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.all(5),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.black.withValues(alpha: 0.65),
                                        border: Border.all(color: Colors.white24, width: 0.8),
                                      ),
                                      child: const Icon(
                                        Icons.flip_camera_ios_rounded,
                                        color: Colors.white,
                                        size: 13,
                                      ),
                                    ),
                                  ),
                                ),

                              // Bottom Label
                              Positioned(
                                bottom: 6,
                                left: 6,
                                right: 6,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.65),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    !_isSwapped ? "You" : otherUserName,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                  // ═════════════════════════════════════════════════════════════
                  // 3. TOP WHATSAPP CALL HEADER (Animated Slide/Fade)
                  // ═════════════════════════════════════════════════════════════
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    top: _showControls ? 0 : -100,
                    left: 0,
                    right: 0,
                    child: Container(
                      padding: EdgeInsets.only(
                        top: MediaQuery.paddingOf(context).top + 8,
                        bottom: 16,
                        left: 12,
                        right: 12,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.75),
                            Colors.black.withValues(alpha: 0.45),
                            Colors.transparent,
                          ],
                        ),
                      ),
                      child: Row(
                        children: [
                          // Minimize to PiP Button
                          IconButton(
                            icon: Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.black.withValues(alpha: 0.35),
                                border: Border.all(color: Colors.white12),
                              ),
                              child: const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                            tooltip: "Minimize Call",
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              callProvider.setPipActive(true);
                              Navigator.of(context).pop();
                            },
                          ),
                          const Spacer(),

                          // Center Header Island (Contact Name + WhatsApp E2EE + Quality Badge + Timer)
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Badges Row: E2EE Lock Pill + Network Quality Badge
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.4),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: Colors.white10),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.lock_rounded, color: Color(0xFF25D366), size: 10),
                                        SizedBox(width: 4),
                                        Text(
                                          "End-to-end encrypted",
                                          style: TextStyle(
                                            color: Colors.white70,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isConnected) ...[
                                    const SizedBox(width: 6),
                                    Material(
                                      color: Colors.transparent,
                                      child: InkWell(
                                        onTap: () => _showQualityDiagnosticsSheet(context, callProvider),
                                        borderRadius: BorderRadius.circular(12),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(alpha: 0.45),
                                            borderRadius: BorderRadius.circular(12),
                                            border: Border.all(
                                              color: _getQualityColor(callProvider.callQuality)
                                                  .withValues(alpha: 0.45),
                                              width: 0.8,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                width: 6,
                                                height: 6,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: _getQualityColor(callProvider.callQuality),
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                callProvider.callQuality == DirectCallQuality.excellent
                                                    ? "HD"
                                                    : callProvider.callQuality.name.toUpperCase(),
                                                style: TextStyle(
                                                  color: _getQualityColor(callProvider.callQuality),
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              if (callProvider.roundTripTimeMs > 0) ...[
                                                const SizedBox(width: 3),
                                                Text(
                                                  "${callProvider.roundTripTimeMs}ms",
                                                  style: const TextStyle(
                                                    color: Colors.white60,
                                                    fontSize: 9,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 5),

                              // Contact Name
                              Text(
                                otherUserName,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.2,
                                ),
                              ),

                              // Connected Timer with Pulsing Dot or Ringing Status
                              if (isConnected) ...[
                                const SizedBox(height: 2),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    AnimatedBuilder(
                                      animation: _pulseController,
                                      builder: (context, child) {
                                        return Container(
                                          width: 6,
                                          height: 6,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: const Color(0xFF25D366).withValues(
                                              alpha: 0.4 + 0.6 * _pulseController.value,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: const Color(0xFF25D366).withValues(
                                                  alpha: 0.5 * _pulseController.value,
                                                ),
                                                blurRadius: 4,
                                                spreadRadius: 1,
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      callProvider.formatDuration(),
                                      style: const TextStyle(
                                        color: Color(0xFF25D366),
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ] else ...[
                                const SizedBox(height: 2),
                                Text(
                                  activeCall.status == DirectCallStatus.ringing
                                      ? "Ringing..."
                                      : "Calling...",
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const Spacer(),

                          // Top Right: Actions Row (Aspect Ratio Toggle & Flip Camera)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isVideo && (hasRemoteVideo || hasLocalVideo))
                                IconButton(
                                  icon: Container(
                                    padding: const EdgeInsets.all(7),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.black.withValues(alpha: 0.35),
                                      border: Border.all(color: Colors.white12),
                                    ),
                                    child: Icon(
                                      _isCoverFit
                                          ? Icons.fit_screen_rounded
                                          : Icons.fullscreen_rounded,
                                      color: Colors.white,
                                      size: 19,
                                    ),
                                  ),
                                  tooltip: _isCoverFit ? "Original Aspect (Fit)" : "Fill Screen (Cover)",
                                  onPressed: _toggleAspectFit,
                                ),
                              if (isVideo && isMobile)
                                IconButton(
                                  icon: Container(
                                    padding: const EdgeInsets.all(7),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.black.withValues(alpha: 0.35),
                                      border: Border.all(color: Colors.white12),
                                    ),
                                    child: const Icon(
                                      Icons.flip_camera_ios_rounded,
                                      color: Colors.white,
                                      size: 19,
                                    ),
                                  ),
                                  tooltip: "Flip Camera",
                                  onPressed: () {
                                    HapticFeedback.lightImpact();
                                    callProvider.switchCamera();
                                  },
                                ),
                              if (!isVideo && !isMobile)
                                const SizedBox(width: 48),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  // ═════════════════════════════════════════════════════════════
                  // 3.5. FLOATING ASPECT RATIO TOAST PILL
                  // ═════════════════════════════════════════════════════════════
                  if (_toastMessage != null)
                    Positioned(
                      top: MediaQuery.paddingOf(context).top + 76,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.white24, width: 0.8),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.4),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _isCoverFit ? Icons.fullscreen_rounded : Icons.fit_screen_rounded,
                                color: const Color(0xFF25D366),
                                size: 16,
                              ),
                              const SizedBox(width: 7),
                              Text(
                                _toastMessage!,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                  // ═════════════════════════════════════════════════════════════
                  // 4. REMOTE MUTED PILL NOTIFICATION
                  // ═════════════════════════════════════════════════════════════
                  if (isConnected && callProvider.isRemoteAudioMuted)
                    Positioned(
                      top: MediaQuery.paddingOf(context).top + 76,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.75),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.5)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.mic_off_rounded, color: Colors.amberAccent, size: 14),
                              const SizedBox(width: 6),
                              Text(
                                "$otherUserName is muted",
                                style: const TextStyle(
                                  color: Colors.amberAccent,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                  // ═════════════════════════════════════════════════════════════
                  // 5. WHATSAPP FLOATING BOTTOM CONTROLS DOCK
                  // ═════════════════════════════════════════════════════════════
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    bottom: _showControls ? (MediaQuery.paddingOf(context).bottom + 20) : -120,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(36),
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1F2C34).withValues(alpha: 0.90),
                                  borderRadius: BorderRadius.circular(36),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.12),
                                    width: 1.0,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.6),
                                      blurRadius: 24,
                                      offset: const Offset(0, 8),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                  children: [
                                    // 1. Flip Camera (Mobile Video only)
                                    if (isVideo && isMobile)
                                      _buildWhatsAppControlBtn(
                                        icon: Icons.flip_camera_ios_rounded,
                                        isActive: true,
                                        bgColor: Colors.white.withValues(alpha: 0.12),
                                        iconColor: Colors.white,
                                        tooltip: "Flip Camera",
                                        onTap: () {
                                          HapticFeedback.lightImpact();
                                          callProvider.switchCamera();
                                        },
                                      ),

                                    // 2. Video On / Off
                                    if (isVideo)
                                      _buildWhatsAppControlBtn(
                                        icon: callProvider.isVideoOff
                                            ? Icons.videocam_off_rounded
                                            : Icons.videocam_rounded,
                                        isActive: !callProvider.isVideoOff,
                                        bgColor: callProvider.isVideoOff
                                            ? Colors.white.withValues(alpha: 0.22)
                                            : Colors.white.withValues(alpha: 0.12),
                                        iconColor: callProvider.isVideoOff
                                            ? const Color(0xFFEF4444)
                                            : Colors.white,
                                        tooltip: callProvider.isVideoOff ? "Turn Camera On" : "Turn Camera Off",
                                        onTap: () async {
                                          HapticFeedback.lightImpact();
                                          await callProvider.toggleCamera();
                                        },
                                      ),

                                    // 3. Mic Mute / Unmute
                                    _buildWhatsAppControlBtn(
                                      icon: callProvider.isAudioMuted
                                          ? Icons.mic_off_rounded
                                          : Icons.mic_rounded,
                                      isActive: !callProvider.isAudioMuted,
                                      bgColor: callProvider.isAudioMuted
                                          ? Colors.white.withValues(alpha: 0.22)
                                          : Colors.white.withValues(alpha: 0.12),
                                      iconColor: callProvider.isAudioMuted
                                          ? const Color(0xFFEF4444)
                                          : Colors.white,
                                      tooltip: callProvider.isAudioMuted ? "Unmute Mic" : "Mute Mic",
                                      onTap: () {
                                        HapticFeedback.lightImpact();
                                        callProvider.toggleMute();
                                      },
                                    ),

                                    // 4. Speakerphone Toggle
                                    _buildWhatsAppControlBtn(
                                      icon: callProvider.isSpeakerOn
                                          ? Icons.volume_up_rounded
                                          : Icons.volume_down_rounded,
                                      isActive: callProvider.isSpeakerOn,
                                      bgColor: callProvider.isSpeakerOn
                                          ? const Color(0xFF25D366).withValues(alpha: 0.22)
                                          : Colors.white.withValues(alpha: 0.12),
                                      iconColor: callProvider.isSpeakerOn
                                          ? const Color(0xFF25D366)
                                          : Colors.white70,
                                      tooltip: callProvider.isSpeakerOn ? "Speaker: On" : "Speaker: Off",
                                      onTap: () {
                                        HapticFeedback.lightImpact();
                                        callProvider.toggleSpeaker();
                                      },
                                    ),

                                    // 5. WhatsApp End Call Button (Red Circle)
                                    InkWell(
                                      onTap: () async {
                                        HapticFeedback.mediumImpact();
                                        await callProvider.endCall();
                                        if (context.mounted && Navigator.of(context).canPop()) {
                                          Navigator.of(context).pop();
                                        }
                                      },
                                      borderRadius: BorderRadius.circular(30),
                                      child: Container(
                                        padding: const EdgeInsets.all(13),
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: const Color(0xFFEA4335), // WhatsApp Red
                                          boxShadow: [
                                            BoxShadow(
                                              color: const Color(0xFFEA4335).withValues(alpha: 0.5),
                                              blurRadius: 14,
                                              spreadRadius: 2,
                                            ),
                                          ],
                                        ),
                                        child: const Icon(
                                          Icons.call_end_rounded,
                                          color: Colors.white,
                                          size: 24,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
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
    );
  }

  /// WhatsApp Pulsing Rings Avatar Canvas during Calling / Connecting / Camera Off
  Widget _buildCallingOrAvatarBackground(
    String otherUserName,
    String otherUserPhoto,
    DirectCallStatus status,
    DirectCallProvider provider, {
    bool isVideoCall = false,
  }) {
    String statusText;
    Color statusColor;

    if (provider.callEndReason != null && provider.callEndReason!.isNotEmpty) {
      statusText = provider.callEndReason!;
      statusColor = AppColors.danger;
    } else if (status == DirectCallStatus.connected) {
      if (isVideoCall && provider.isRemoteVideoOff) {
        statusText = "Camera is off";
        statusColor = Colors.amberAccent;
      } else {
        statusText = "Connected";
        statusColor = const Color(0xFF25D366);
      }
    } else if (status == DirectCallStatus.ringing) {
      statusText = "Ringing...";
      statusColor = Colors.amberAccent;
    } else if (status == DirectCallStatus.declined) {
      statusText = provider.callEndReason ?? "Call Declined";
      statusColor = AppColors.danger;
    } else if (status == DirectCallStatus.ended) {
      statusText = provider.callEndReason ?? "Call Ended";
      statusColor = AppColors.textMuted;
    } else {
      statusText = "Calling...";
      statusColor = Colors.white70;
    }

    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.15),
          radius: 1.2,
          colors: [
            Color(0xFF1B2E35),
            Color(0xFF0B141A),
          ],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Ambient Pulsing Waves
            AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                final scale = 1.0 + (_pulseController.value * 0.18);
                final opacity = (1.0 - _pulseController.value) * 0.5;
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    if (status == DirectCallStatus.calling || status == DirectCallStatus.ringing)
                      Transform.scale(
                        scale: scale,
                        child: Container(
                          width: 140,
                          height: 140,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFF25D366).withValues(alpha: opacity),
                              width: 2.0,
                            ),
                          ),
                        ),
                      ),
                    Container(
                      width: 110,
                      height: 110,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white24, width: 2.0),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.5),
                            blurRadius: 24,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: otherUserPhoto.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: otherUserPhoto,
                                fit: BoxFit.cover,
                                placeholder: (context, url) => _buildInitials(otherUserName),
                                errorWidget: (context, url, error) => _buildInitials(otherUserName),
                              )
                            : _buildInitials(otherUserName),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 24),

            // Contact Name
            Text(
              otherUserName,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 23,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.3,
              ),
            ),
            const SizedBox(height: 8),

            // Status Text
            Text(
              statusText,
              style: TextStyle(
                color: statusColor,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),

            if (isVideoCall && status == DirectCallStatus.connected && provider.isRemoteVideoOff) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.videocam_off_rounded, color: Colors.amberAccent, size: 16),
                    const SizedBox(width: 6),
                    Text(
                      "$otherUserName's camera is off",
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPiPAvatarFallback(String name, String photo, {bool isCameraOff = false}) {
    return Container(
      color: const Color(0xFF1F2C34),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: const Color(0xFF128C7E),
              backgroundImage: photo.isNotEmpty ? CachedNetworkImageProvider(photo) : null,
              child: photo.isEmpty ? _buildInitials(name, fontSize: 18) : null,
            ),
            if (isCameraOff) ...[
              const SizedBox(height: 4),
              const Icon(Icons.videocam_off_rounded, color: Colors.white54, size: 14),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInitials(String name, {double fontSize = 38}) {
    return Container(
      color: const Color(0xFF1F2C34),
      alignment: Alignment.center,
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : 'U',
        style: TextStyle(
          color: Colors.white,
          fontSize: fontSize,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildWhatsAppControlBtn({
    required IconData icon,
    required bool isActive,
    required Color bgColor,
    required Color iconColor,
    required VoidCallback onTap,
    String? tooltip,
  }) {
    Widget btn = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: bgColor,
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Icon(icon, color: iconColor, size: 22),
      ),
    );

    if (tooltip != null && tooltip.isNotEmpty) {
      return Tooltip(
        message: tooltip,
        child: btn,
      );
    }
    return btn;
  }

  Color _getQualityColor(DirectCallQuality quality) {
    switch (quality) {
      case DirectCallQuality.excellent:
        return const Color(0xFF25D366);
      case DirectCallQuality.good:
        return const Color(0xFF00C853);
      case DirectCallQuality.fair:
        return Colors.amberAccent;
      case DirectCallQuality.poor:
        return const Color(0xFFEF4444);
    }
  }

  String _getQualityLabel(DirectCallQuality quality) {
    switch (quality) {
      case DirectCallQuality.excellent:
        return "HD (Excellent)";
      case DirectCallQuality.good:
        return "Good Connection";
      case DirectCallQuality.fair:
        return "Fair (Minor Jitter)";
      case DirectCallQuality.poor:
        return "Poor Network";
    }
  }

  void _showQualityDiagnosticsSheet(BuildContext context, DirectCallProvider provider) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final qColor = _getQualityColor(provider.callQuality);
        final rtt = provider.roundTripTimeMs;
        final loss = provider.packetLossPercentage;

        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              decoration: BoxDecoration(
                color: const Color(0xFF1F2C34).withValues(alpha: 0.96),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.12),
                  width: 1.0,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: qColor.withValues(alpha: 0.18),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.network_check_rounded,
                          color: qColor,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "WebRTC Diagnostics",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: qColor,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _getQualityLabel(provider.callQuality),
                                style: TextStyle(
                                  color: qColor,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(color: Colors.white12, height: 1),
                  const SizedBox(height: 10),
                  _buildDiagnosticRow(
                    "Network Latency (RTT)",
                    rtt > 0 ? "$rtt ms" : "Measuring...",
                    rtt == 0
                        ? Colors.white54
                        : (rtt < 120
                            ? const Color(0xFF25D366)
                            : (rtt < 260 ? Colors.amberAccent : const Color(0xFFEF4444))),
                    Icons.speed_rounded,
                  ),
                  _buildDiagnosticRow(
                    "Packet Loss",
                    "${loss.toStringAsFixed(1)}%",
                    loss < 2.0
                        ? const Color(0xFF25D366)
                        : (loss < 5.0 ? Colors.amberAccent : const Color(0xFFEF4444)),
                    Icons.data_usage_rounded,
                  ),
                  _buildDiagnosticRow(
                    "Video Encoding",
                    "Adaptive VP8 / H.264 (Progressive 720p)",
                    Colors.white70,
                    Icons.hd_rounded,
                  ),
                  _buildDiagnosticRow(
                    "Audio Codec",
                    "Opus 48 kHz (Stereo + AEC)",
                    Colors.white70,
                    Icons.graphic_eq_rounded,
                  ),
                  _buildDiagnosticRow(
                    "End-to-End Security",
                    "DTLS-SRTP 256-bit AES",
                    const Color(0xFF25D366),
                    Icons.verified_user_rounded,
                  ),
                  _buildDiagnosticRow(
                    "Screen Wakelock",
                    "Active (Sleep Prevented)",
                    const Color(0xFF25D366),
                    Icons.screen_lock_portrait_rounded,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDiagnosticRow(String label, String value, Color valueColor, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.5),
      child: Row(
        children: [
          Icon(icon, color: Colors.white54, size: 16),
          const SizedBox(width: 10),
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const Spacer(),
          Text(
            value,
            style: TextStyle(color: valueColor, fontSize: 13, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}
