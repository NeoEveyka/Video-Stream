import 'dart:io' show Platform;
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

class _DirectCallScreenState extends State<DirectCallScreen> {
  Offset _localPipOffset = const Offset(20, 90);

  @override
  Widget build(BuildContext context) {
    final callProvider = context.watch<DirectCallProvider>();
    final activeCall = callProvider.currentCall ?? widget.call;
    final isVideo = activeCall.callType == DirectCallType.video;
    final isConnected = activeCall.status == DirectCallStatus.connected || callProvider.isConnected;
    final isCaller = activeCall.callerId == callProvider.currentUser?.uid;
    final otherUserName = isCaller
        ? (activeCall.receiverName.isNotEmpty ? activeCall.receiverName : 'Friend')
        : (activeCall.callerName.isNotEmpty ? activeCall.callerName : 'Friend');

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
    final pipWidth = isMobile ? 100.0 : 160.0;
    final pipHeight = isMobile ? 140.0 : 110.0;
    final clampedX = _localPipOffset.dx.clamp(12.0, (screenSize.width - pipWidth - 12.0).clamp(12.0, screenSize.width));
    final clampedY = _localPipOffset.dy.clamp(60.0, (screenSize.height - pipHeight - 20.0).clamp(60.0, screenSize.height));

    final callShortcuts = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.keyM): () => callProvider.toggleMute(),
      if (isVideo) const SingleActivator(LogicalKeyboardKey.keyV): () async => await callProvider.toggleCamera(),
      const SingleActivator(LogicalKeyboardKey.escape): () async {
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
            backgroundColor: const Color(0xFF0F1015),
            body: SafeArea(
              child: Stack(
                children: [
                  // 1. Remote Video Canvas or Audio Call Background
              Positioned.fill(
                child: isVideo && isConnected && !callProvider.isRemoteVideoOff && callProvider.callService.remoteRenderer.srcObject != null
                    ? SafeRTCVideoView(
                        renderer: callProvider.callService.remoteRenderer,
                        objectFit: isMobile
                            ? RTCVideoViewObjectFit.RTCVideoViewObjectFitCover
                            : RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
                        fallback: _buildAudioCallBackground(otherUserName, activeCall.status, callProvider, isVideoCall: isVideo),
                      )
                    : (isVideo && !isConnected && !callProvider.isVideoOff && callProvider.callService.localRenderer.srcObject != null)
                        ? Stack(
                            fit: StackFit.expand,
                            children: [
                              SafeRTCVideoView(
                                renderer: callProvider.callService.localRenderer,
                                mirror: callProvider.isFrontCamera,
                                objectFit: isMobile
                                    ? RTCVideoViewObjectFit.RTCVideoViewObjectFitCover
                                    : RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
                              ),
                              Container(color: Colors.black45),
                              _buildAudioCallBackground(otherUserName, activeCall.status, callProvider, isVideoCall: isVideo),
                            ],
                          )
                        : _buildAudioCallBackground(otherUserName, activeCall.status, callProvider, isVideoCall: isVideo),
              ),

              // 2. Draggable Local Camera PIP (For Video Calls)
              if (isVideo && isConnected && !callProvider.isVideoOff && callProvider.callService.localRenderer.srcObject != null)
                Positioned(
                  left: clampedX,
                  top: clampedY,
                  child: GestureDetector(
                    onPanUpdate: (details) {
                      setState(() {
                        _localPipOffset += details.delta;
                      });
                    },
                    child: Container(
                      width: pipWidth,
                      height: pipHeight,
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.primaryLight, width: 1.5),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.5),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: SafeRTCVideoView(
                              renderer: callProvider.callService.localRenderer,
                              mirror: callProvider.isFrontCamera,
                              objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                            ),
                          ),
                          const Positioned(
                            bottom: 4,
                            left: 6,
                            child: Text(
                              "You",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                                shadows: [Shadow(color: Colors.black, blurRadius: 4)],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // 3. Top Call Info Bar (Minimize + E2EE Badge + Duration)
              Positioned(
                top: 16,
                left: 16,
                right: 16,
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white, size: 28),
                      onPressed: () {
                        callProvider.setPipActive(true);
                        Navigator.of(context).pop();
                      },
                    ),
                    const Spacer(),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // E2EE Badge
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.lock_rounded, color: AppColors.success, size: 12),
                              SizedBox(width: 4),
                              Text(
                                "End-to-End Encrypted",
                                style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                        if (isConnected && isVideo) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.black45,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              callProvider.formatDuration(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                              ),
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
                  top: 76,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.6)),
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
                          const Icon(Icons.mic_off_rounded, color: Colors.amberAccent, size: 15),
                          const SizedBox(width: 6),
                          Text(
                            "$otherUserName is muted",
                            style: const TextStyle(color: Colors.amberAccent, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

            // 4. Bottom Control Bar (Responsive & Centered on Desktop PC)
            Positioned(
              bottom: 24,
              left: 0,
              right: 0,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: AppColors.surface.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(32),
                        border: Border.all(color: Colors.white12),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.45),
                            blurRadius: 20,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          // Mute / Unmute
                          _buildCallActionBtn(
                            icon: callProvider.isAudioMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                            isActive: !callProvider.isAudioMuted,
                            activeColor: Colors.white24,
                            iconColor: callProvider.isAudioMuted ? AppColors.danger : Colors.white,
                            tooltip: callProvider.isAudioMuted ? "Unmute Mic (M)" : "Mute Mic (M)",
                            onTap: () => callProvider.toggleMute(),
                          ),

                          // Camera On / Off (For video calls)
                          if (isVideo)
                            _buildCallActionBtn(
                              icon: callProvider.isVideoOff ? Icons.videocam_off_rounded : Icons.videocam_rounded,
                              isActive: !callProvider.isVideoOff,
                              activeColor: Colors.white24,
                              iconColor: callProvider.isVideoOff ? AppColors.danger : Colors.tealAccent,
                              tooltip: callProvider.isVideoOff ? "Turn Camera On (V)" : "Turn Camera Off (V)",
                              onTap: () => callProvider.toggleCamera(),
                            ),

                          // Flip Camera (Mobile only)
                          if (isVideo && !callProvider.isVideoOff && isMobile)
                            _buildCallActionBtn(
                              icon: Icons.flip_camera_ios_rounded,
                              isActive: true,
                              activeColor: Colors.white24,
                              iconColor: Colors.amberAccent,
                              tooltip: "Flip Camera",
                              onTap: () => callProvider.switchCamera(),
                            ),

                          // Speakerphone
                          _buildCallActionBtn(
                            icon: callProvider.isSpeakerOn ? Icons.volume_up_rounded : Icons.phone_in_talk_rounded,
                            isActive: callProvider.isSpeakerOn,
                            activeColor: Colors.white24,
                            iconColor: Colors.blueAccent,
                            tooltip: callProvider.isSpeakerOn ? "Speaker: On" : "Speaker: Off",
                            onTap: () => callProvider.toggleSpeaker(),
                          ),

                          // End / Hang Up Button
                          Tooltip(
                            message: "End Call (Esc)",
                            child: InkWell(
                              onTap: () async {
                                await callProvider.endCall();
                                if (context.mounted && Navigator.of(context).canPop()) {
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
                                      color: AppColors.danger.withValues(alpha: 0.5),
                                      blurRadius: 14,
                                    ),
                                  ],
                                ),
                                child: const Icon(Icons.call_end_rounded, color: Colors.white, size: 24),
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
          ],
        ),
      ),
    ),
  ),
),
);
  }

  Widget _buildAudioCallBackground(
    String otherUserName,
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
        statusText = provider.formatDuration();
        statusColor = AppColors.success;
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
      statusText = "Connecting...";
      statusColor = AppColors.textMuted;
    }

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Glowing Avatar Ripple
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primary.withValues(alpha: 0.1),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primaryLight.withValues(alpha: 0.25),
                  blurRadius: 36,
                  spreadRadius: 8,
                ),
              ],
            ),
            child: CircleAvatar(
              radius: 46,
              backgroundColor: AppColors.primary,
              child: Text(
                otherUserName.isNotEmpty ? otherUserName[0].toUpperCase() : 'U',
                style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Contact Name
          Text(
            otherUserName,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),

          // Call Status or Duration
          Text(
            statusText,
            style: TextStyle(
              color: statusColor,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),

          if (isVideoCall && status == DirectCallStatus.connected && provider.isRemoteVideoOff) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white24),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.videocam_off_rounded, color: Colors.white70, size: 16),
                  const SizedBox(width: 6),
                  Text(
                    "$otherUserName's camera is off",
                    style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ],
        ],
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
