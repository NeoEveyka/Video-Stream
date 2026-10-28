import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../../../models/watch_party_room_model.dart';
import '../../../providers/watch_party_provider.dart';
import '../../../utils/constants.dart';
import 'safe_rtc_video_view.dart';

class WebRTCCallOverlayWidget extends StatelessWidget {
  final WatchPartyProvider provider;
  final WatchPartyRoomModel room;

  const WebRTCCallOverlayWidget({
    super.key,
    required this.provider,
    required this.room,
  });

  @override
  Widget build(BuildContext context) {
    final isHost = provider.isHost;
    final youName = isHost ? room.hostName : (room.guestName ?? 'You');
    final friendName = isHost ? (room.guestName ?? 'Waiting...') : room.hostName;
    final isFriendJoined = room.guestId != null;
    final isVideoActive = !provider.isVideoOff;

    return Container(
      constraints: const BoxConstraints(maxWidth: 440),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // If Video Mode is ON, render mini video preview cards
          if (isVideoActive) ...[
            Row(
              children: [
                Expanded(
                  child: _buildVideoPreview(
                    name: "$youName (You)",
                    renderer: provider.callService.localRenderer,
                    isLocal: true,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final otherMembers = provider.participants
                          .where((p) => p.uid != provider.currentUser?.uid)
                          .toList();
                      final firstMember = otherMembers.isNotEmpty ? otherMembers.first : null;
                      final renderer = (firstMember != null
                              ? provider.callService.remoteRenderers[firstMember.uid]
                              : null) ??
                          provider.callService.remoteRenderer;

                      return _buildVideoPreview(
                        name: firstMember?.displayName ?? friendName,
                        renderer: renderer,
                        isLocal: false,
                        isWaiting: !isFriendJoined,
                      );
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],

          // Compact Single-Row Voice / Control Capsule
          Row(
            children: [
              // You Avatar Pill
              _buildParticipantPill(
                name: youName,
                isHost: isHost,
                isMuted: provider.isAudioMuted,
                isYou: true,
              ),

              const SizedBox(width: 6),

              // Friend Avatar Pill
              _buildParticipantPill(
                name: friendName,
                isHost: !isHost,
                isMuted: false,
                isYou: false,
                isWaiting: !isFriendJoined,
              ),

              const Spacer(),

              // Quick Controls: Mic (Hold to Speak, Release to Mute)
              Listener(
                onPointerDown: (_) {
                  HapticFeedback.mediumImpact();
                  provider.setPushToTalkActive(true);
                },
                onPointerUp: (_) {
                  HapticFeedback.lightImpact();
                  provider.setPushToTalkActive(false);
                },
                onPointerCancel: (_) {
                  provider.setPushToTalkActive(false);
                },
                child: GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    ScaffoldMessenger.of(context).hideCurrentSnackBar();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("🎙️ Hold to talk (Bolne ke liye dabaye rakhein)"),
                        duration: Duration(milliseconds: 1400),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: !provider.isAudioMuted
                          ? const Color(0xFF25D366).withValues(alpha: 0.25)
                          : Colors.white.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: !provider.isAudioMuted
                            ? const Color(0xFF25D366)
                            : Colors.white24,
                        width: !provider.isAudioMuted ? 1.5 : 0.8,
                      ),
                    ),
                    child: Icon(
                      !provider.isAudioMuted ? Icons.mic_rounded : Icons.mic_off_rounded,
                      size: 16,
                      color: !provider.isAudioMuted ? const Color(0xFF25D366) : const Color(0xFFEF4444),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _buildCompactButton(
                icon: provider.isVideoOff ? Icons.videocam_off_rounded : Icons.videocam_rounded,
                isActive: !provider.isVideoOff,
                activeColor: Colors.tealAccent,
                inactiveColor: AppColors.textMuted,
                onTap: () => provider.toggleCamera(),
              ),
              if (!provider.isVideoOff) ...[
                const SizedBox(width: 6),
                _buildCompactButton(
                  icon: Icons.flip_camera_ios_rounded,
                  isActive: true,
                  activeColor: Colors.amberAccent,
                  inactiveColor: AppColors.textMuted,
                  onTap: () => provider.switchCamera(),
                ),
              ],
              const SizedBox(width: 6),
              _buildCompactButton(
                icon: provider.isSpeakerOn ? Icons.volume_up_rounded : Icons.phone_in_talk_rounded,
                isActive: provider.isSpeakerOn,
                activeColor: Colors.blueAccent,
                inactiveColor: AppColors.textMuted,
                onTap: () => provider.toggleSpeaker(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildParticipantPill({
    required String name,
    required bool isHost,
    required bool isMuted,
    required bool isYou,
    bool isWaiting = false,
  }) {
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'U';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isYou
            ? AppColors.primary.withValues(alpha: 0.15)
            : (isWaiting ? Colors.white.withValues(alpha: 0.04) : Colors.white.withValues(alpha: 0.08)),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isYou
              ? AppColors.primaryLight.withValues(alpha: 0.3)
              : (isWaiting ? Colors.white10 : Colors.white24),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 10,
            backgroundColor: isWaiting ? Colors.grey.shade700 : AppColors.primary,
            child: isWaiting
                ? const SizedBox(
                    width: 8,
                    height: 8,
                    child: CircularProgressIndicator(strokeWidth: 1.5, color: Colors.white70),
                  )
                : Text(
                    initial,
                    style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                  ),
          ),
          const SizedBox(width: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 65),
            child: Text(
              isYou ? "You" : name,
              style: TextStyle(
                color: isWaiting ? AppColors.textMuted : AppColors.textPrimary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 4),
          Icon(
            isMuted ? Icons.mic_rounded : Icons.circle,
            color: isMuted ? AppColors.danger : (isWaiting ? AppColors.textMuted : AppColors.success),
            size: isMuted ? 12 : 6,
          ),
        ],
      ),
    );
  }

  Widget _buildVideoPreview({
    required String name,
    required RTCVideoRenderer renderer,
    required bool isLocal,
    bool isWaiting = false,
  }) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.black45,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white12),
        ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: (renderer.srcObject != null && !isWaiting)
                ? SafeRTCVideoView(
                    renderer: renderer,
                    mirror: isLocal,
                    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                    fallback: Center(
                      child: Text(
                        isWaiting ? "Connecting video..." : name,
                        style: TextStyle(color: AppColors.textMuted, fontSize: 10),
                      ),
                    ),
                  )
                : Center(
                    child: Text(
                      isWaiting ? "Connecting video..." : name,
                      style: TextStyle(color: AppColors.textMuted, fontSize: 10),
                    ),
                  ),
          ),
          Positioned(
            bottom: 4,
            left: 6,
            child: Text(
              name,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9.5,
                fontWeight: FontWeight.bold,
                shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
              ),
            ),
          ),
        ],
      ),
    ),
    );
  }

  Widget _buildCompactButton({
    required IconData icon,
    required bool isActive,
    required Color activeColor,
    required Color inactiveColor,
    required VoidCallback onTap,
  }) {
    final color = isActive ? activeColor : inactiveColor;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.3), width: 0.8),
        ),
        child: Icon(icon, size: 16, color: color),
      ),
    );
  }
}
