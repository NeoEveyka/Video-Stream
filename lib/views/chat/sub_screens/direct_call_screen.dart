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
import '../../../utils/constants.dart';
import '../../watch_party/widgets/safe_rtc_video_view.dart';

/// WhatsApp-Identical Full-Screen Video & Voice Call Experience
/// 1. Immersive full-screen remote video with tap-to-toggle UI
/// 2. Floating draggable & swappable local preview PiP with camera switch
/// 3. WhatsApp-style top header with E2EE tag & live timer
/// 4. WhatsApp-style frosted glass floating bottom controls dock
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

  @override
  void dispose() {
    _hideControlsTimer?.cancel();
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
                                  objectFit: isMobile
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
                                          objectFit: isMobile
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
                                  objectFit: isMobile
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

                          // Center Header Island (Contact Name + WhatsApp E2EE + Timer)
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // E2EE Lock Pill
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
                              const SizedBox(height: 4),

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

                              // Connected Timer or Status
                              if (isConnected) ...[
                                const SizedBox(height: 2),
                                Text(
                                  callProvider.formatDuration(),
                                  style: const TextStyle(
                                    color: Color(0xFF25D366),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.5,
                                  ),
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

                          // Top Right: Flip Camera / Switch Output Action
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
                            )
                          else
                            const SizedBox(width: 48),
                        ],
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
}
