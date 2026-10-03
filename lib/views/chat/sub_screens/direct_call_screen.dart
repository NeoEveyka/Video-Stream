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
  }

  @override
  void dispose() {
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
        ? (activeCall.receiverName.isNotEmpty ? activeCall.receiverName : 'Friend')
        : (activeCall.callerName.isNotEmpty ? activeCall.callerName : 'Friend');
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
    final pipWidth = isMobile ? 116.0 : 172.0;
    final pipHeight = isMobile ? 162.0 : 128.0;
    final clampedX = _localPipOffset.dx.clamp(
        12.0, (screenSize.width - pipWidth - 12.0).clamp(12.0, screenSize.width));
    final clampedY = _localPipOffset.dy.clamp(
        70.0, (screenSize.height - pipHeight - 100.0).clamp(70.0, screenSize.height));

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
            backgroundColor: const Color(0xFF0A0C10),
            body: SafeArea(
              child: Stack(
                children: [
                  // 1. Main Background Canvas (Remote Video or Local Video if swapped)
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
                                  fallback: _buildAudioCallBackground(
                                    otherUserName,
                                    otherUserPhoto,
                                    activeCall.status,
                                    callProvider,
                                    isVideoCall: isVideo,
                                  ),
                                )
                              : (isVideo &&
                                      !isConnected &&
                                      hasLocalVideo)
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
                                                Colors.black.withValues(alpha: 0.6),
                                                Colors.black.withValues(alpha: 0.3),
                                                Colors.black.withValues(alpha: 0.75),
                                              ],
                                            ),
                                          ),
                                        ),
                                        _buildAudioCallBackground(
                                          otherUserName,
                                          otherUserPhoto,
                                          activeCall.status,
                                          callProvider,
                                          isVideoCall: isVideo,
                                        ),
                                      ],
                                    )
                                  : _buildAudioCallBackground(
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
                                  fallback: _buildAudioCallBackground(
                                    callProvider.currentUser?.displayName ?? 'You',
                                    callProvider.currentUser?.photoUrl ?? '',
                                    activeCall.status,
                                    callProvider,
                                    isVideoCall: isVideo,
                                  ),
                                )
                              : _buildAudioCallBackground(
                                  callProvider.currentUser?.displayName ?? 'You',
                                  callProvider.currentUser?.photoUrl ?? '',
                                  activeCall.status,
                                  callProvider,
                                  isVideoCall: isVideo,
                                )),
                    ),
                  ),

                  // 2. Interactive Draggable & Swappable PiP Screen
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
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: pipWidth,
                          height: pipHeight,
                          decoration: BoxDecoration(
                            color: const Color(0xFF141822),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: AppColors.primaryLight.withValues(alpha: 0.85),
                              width: 1.8,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.65),
                                blurRadius: 18,
                                offset: const Offset(0, 6),
                              ),
                              BoxShadow(
                                color: AppColors.primaryLight.withValues(alpha: 0.3),
                                blurRadius: 12,
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: !_isSwapped
                                    ? (hasLocalVideo
                                        ? SafeRTCVideoView(
                                            renderer: callProvider.callService.localRenderer,
                                            mirror: callProvider.isFrontCamera,
                                            objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                                          )
                                        : _buildAudioCallBackground(
                                            callProvider.currentUser?.displayName ?? 'You',
                                            callProvider.currentUser?.photoUrl ?? '',
                                            activeCall.status,
                                            callProvider,
                                            isVideoCall: true,
                                          ))
                                    : (hasRemoteVideo
                                        ? SafeRTCVideoView(
                                            renderer: callProvider.callService.remoteRenderer,
                                            objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                                            fallback: _buildAudioCallBackground(
                                              otherUserName,
                                              otherUserPhoto,
                                              activeCall.status,
                                              callProvider,
                                              isVideoCall: true,
                                            ),
                                          )
                                        : _buildAudioCallBackground(
                                            otherUserName,
                                            otherUserPhoto,
                                            activeCall.status,
                                            callProvider,
                                            isVideoCall: true,
                                          )),
                              ),

                              // Top Left: Tap to Swap indicator badge
                              Positioned(
                                top: 6,
                                left: 6,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.65),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.white24, width: 0.8),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.swap_horiz_rounded,
                                        color: Colors.white,
                                        size: 12,
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                              // Top Right: Camera Flip button (if showing local stream)
                              if (!_isSwapped && isMobile)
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
                                        size: 12,
                                      ),
                                    ),
                                  ),
                                ),

                              // Bottom label (Shows "You (HD)" or "[otherUserName] (HD)")
                              Positioned(
                                bottom: 6,
                                left: 6,
                                right: 6,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.65),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    !_isSwapped ? "You (HD)" : "$otherUserName (HD)",
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                  // 3. Top Call Info Header (Minimize + HD Badge + E2EE + Duration + Signal Quality)
                  Positioned(
                    top: 12,
                    left: 12,
                    right: 12,
                    child: Row(
                      children: [
                        // Minimize to PiP Button
                        IconButton(
                          icon: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.black.withValues(alpha: 0.4),
                              border: Border.all(color: Colors.white12),
                            ),
                            child: const Icon(Icons.keyboard_arrow_down_rounded,
                                color: Colors.white, size: 22),
                          ),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            callProvider.setPipActive(true);
                            Navigator.of(context).pop();
                          },
                        ),
                        const Spacer(),

                        // Center Status Island (HD Badge + E2EE + Timer)
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Badges Row
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _buildHdQualityBadge(isVideo, isConnected),
                                const SizedBox(width: 6),
                                // E2EE Badge
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.5),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                        color: Colors.white.withValues(alpha: 0.15)),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.lock_rounded,
                                          color: AppColors.success, size: 11),
                                      SizedBox(width: 4),
                                      Text(
                                        "E2EE Encrypted",
                                        style: TextStyle(
                                          color: Colors.white70,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                _buildSignalStrength(isConnected),
                              ],
                            ),
                            if (isConnected) ...[
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.55),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: Colors.white12),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: const BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: AppColors.success,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      callProvider.formatDuration(),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                        const Spacer(),
                        const SizedBox(width: 48),
                      ],
                    ),
                  ),

                  // Remote Audio Muted Indicator Pill
                  if (isConnected && callProvider.isRemoteAudioMuted)
                    Positioned(
                      top: 86,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.75),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: Colors.amberAccent.withValues(alpha: 0.6)),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.4),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.mic_off_rounded,
                                  color: Colors.amberAccent, size: 15),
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

                  // 4. Glassmorphic Bottom Control Island
                  Positioned(
                    bottom: 24,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(36),
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 18, vertical: 12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF161A24)
                                      .withValues(alpha: 0.88),
                                  borderRadius: BorderRadius.circular(36),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.14),
                                    width: 1.0,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.5),
                                      blurRadius: 24,
                                      offset: const Offset(0, 8),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                  children: [
                                    // Mute / Unmute
                                    _buildCallActionBtn(
                                      icon: callProvider.isAudioMuted
                                          ? Icons.mic_off_rounded
                                          : Icons.mic_rounded,
                                      isActive: !callProvider.isAudioMuted,
                                      activeColor: callProvider.isAudioMuted
                                          ? AppColors.danger.withValues(alpha: 0.25)
                                          : Colors.white.withValues(alpha: 0.12),
                                      iconColor: callProvider.isAudioMuted
                                          ? AppColors.danger
                                          : Colors.white,
                                      tooltip: callProvider.isAudioMuted
                                          ? "Unmute Mic (M)"
                                          : "Mute Mic (M)",
                                      onTap: () {
                                        HapticFeedback.lightImpact();
                                        callProvider.toggleMute();
                                      },
                                    ),

                                    // Camera On / Off (For video calls)
                                    if (isVideo)
                                      _buildCallActionBtn(
                                        icon: callProvider.isVideoOff
                                            ? Icons.videocam_off_rounded
                                            : Icons.videocam_rounded,
                                        isActive: !callProvider.isVideoOff,
                                        activeColor: callProvider.isVideoOff
                                            ? AppColors.danger
                                                .withValues(alpha: 0.25)
                                            : Colors.white.withValues(alpha: 0.12),
                                        iconColor: callProvider.isVideoOff
                                            ? AppColors.danger
                                            : const Color(0xFF38BDF8),
                                        tooltip: callProvider.isVideoOff
                                            ? "Turn Camera On (V)"
                                            : "Turn Camera Off (V)",
                                        onTap: () async {
                                          HapticFeedback.lightImpact();
                                          await callProvider.toggleCamera();
                                        },
                                      ),

                                    // Flip Camera (Mobile only)
                                    if (isVideo &&
                                        !callProvider.isVideoOff &&
                                        isMobile)
                                      _buildCallActionBtn(
                                        icon: Icons.flip_camera_ios_rounded,
                                        isActive: true,
                                        activeColor:
                                            Colors.white.withValues(alpha: 0.12),
                                        iconColor: Colors.amberAccent,
                                        tooltip: "Flip Camera",
                                        onTap: () {
                                          HapticFeedback.lightImpact();
                                          callProvider.switchCamera();
                                        },
                                      ),

                                    // Speakerphone (Loudspeaker vs Earpiece)
                                    _buildCallActionBtn(
                                      icon: callProvider.isSpeakerOn
                                          ? Icons.volume_up_rounded
                                          : Icons.phone_in_talk_rounded,
                                      isActive: callProvider.isSpeakerOn,
                                      activeColor: callProvider.isSpeakerOn
                                          ? const Color(0xFF38BDF8)
                                              .withValues(alpha: 0.22)
                                          : Colors.white.withValues(alpha: 0.12),
                                      iconColor: callProvider.isSpeakerOn
                                          ? const Color(0xFF38BDF8)
                                          : Colors.white70,
                                      tooltip: callProvider.isSpeakerOn
                                          ? "Speaker: On"
                                          : "Speaker: Off",
                                      onTap: () {
                                        HapticFeedback.lightImpact();
                                        callProvider.toggleSpeaker();
                                      },
                                    ),

                                    // End / Hang Up Button
                                    Tooltip(
                                      message: "End Call (Esc)",
                                      child: InkWell(
                                        onTap: () async {
                                          HapticFeedback.mediumImpact();
                                          await callProvider.endCall();
                                          if (context.mounted &&
                                              Navigator.of(context).canPop()) {
                                            Navigator.of(context).pop();
                                          }
                                        },
                                        borderRadius: BorderRadius.circular(28),
                                        child: Container(
                                          padding: const EdgeInsets.all(14),
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: AppColors.danger,
                                            boxShadow: [
                                              BoxShadow(
                                                color: AppColors.danger
                                                    .withValues(alpha: 0.55),
                                                blurRadius: 16,
                                                spreadRadius: 2,
                                              ),
                                            ],
                                          ),
                                          child: const Icon(
                                            Icons.call_end_rounded,
                                            color: Colors.white,
                                            size: 22,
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

  Widget _buildHdQualityBadge(bool isVideo, bool isConnected) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF0D9488).withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF2DD4BF).withValues(alpha: 0.65),
          width: 0.9,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2DD4BF).withValues(alpha: 0.25),
            blurRadius: 8,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.auto_awesome_rounded,
              color: Color(0xFF2DD4BF), size: 11),
          const SizedBox(width: 4),
          Text(
            isVideo ? "HD 720p 30FPS" : "HD Voice 48kHz",
            style: const TextStyle(
              color: Color(0xFF2DD4BF),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSignalStrength(bool isConnected) {
    final color = isConnected ? AppColors.success : Colors.amberAccent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 3,
            height: 6,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(1),
            ),
          ),
          const SizedBox(width: 2),
          Container(
            width: 3,
            height: 9,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(1),
            ),
          ),
          const SizedBox(width: 2),
          Container(
            width: 3,
            height: 12,
            decoration: BoxDecoration(
              color: isConnected ? color : Colors.white24,
              borderRadius: BorderRadius.circular(1),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAudioCallBackground(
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
        statusText = "HD Connected";
        statusColor = const Color(0xFF2DD4BF);
      }
    } else if (status == DirectCallStatus.ringing) {
      statusText = "Ringing 🔔...";
      statusColor = Colors.amberAccent;
    } else if (status == DirectCallStatus.declined) {
      statusText = provider.callEndReason ?? "Call Declined";
      statusColor = AppColors.danger;
    } else if (status == DirectCallStatus.ended) {
      statusText = provider.callEndReason ?? "Call Ended";
      statusColor = AppColors.textMuted;
    } else {
      statusText = "Securing HD Connection...";
      statusColor = AppColors.textMuted;
    }

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Ambient Pulsing Avatar Wave
          AnimatedBuilder(
            animation: _pulseController,
            builder: (context, child) {
              final scale = 1.0 + (_pulseController.value * 0.15);
              final opacity = (1.0 - _pulseController.value) * 0.45;
              return Stack(
                alignment: Alignment.center,
                children: [
                  if (status == DirectCallStatus.connected ||
                      status == DirectCallStatus.calling ||
                      status == DirectCallStatus.ringing)
                    Transform.scale(
                      scale: scale,
                      child: Container(
                        width: 130,
                        height: 130,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFF2DD4BF).withValues(alpha: opacity),
                            width: 2.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF2DD4BF)
                                  .withValues(alpha: opacity * 0.5),
                              blurRadius: 28,
                              spreadRadius: 4,
                            ),
                          ],
                        ),
                      ),
                    ),
                  Container(
                    width: 104,
                    height: 104,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [
                          AppColors.primaryLight,
                          const Color(0xFF2DD4BF),
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF2DD4BF).withValues(alpha: 0.35),
                          blurRadius: 30,
                          spreadRadius: 6,
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(3),
                    child: ClipOval(
                      child: otherUserPhoto.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: otherUserPhoto,
                              fit: BoxFit.cover,
                              placeholder: (context, url) => _buildInitials(otherUserName),
                              errorWidget: (context, url, error) =>
                                  _buildInitials(otherUserName),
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
              fontSize: 22,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 8),

          // Call Status or Duration
          Text(
            statusText,
            style: TextStyle(
              color: statusColor,
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            ),
          ),

          if (isVideoCall &&
              status == DirectCallStatus.connected &&
              provider.isRemoteVideoOff) ...[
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
                  const Icon(Icons.videocam_off_rounded,
                      color: Colors.amberAccent, size: 16),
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
    );
  }

  Widget _buildInitials(String name) {
    return Container(
      color: const Color(0xFF1E2430),
      alignment: Alignment.center,
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : 'U',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 36,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildCallActionBtn({
    required IconData icon,
    required bool isActive,
    required Color activeColor,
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
          color: activeColor,
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Icon(icon, color: iconColor, size: 20),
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

