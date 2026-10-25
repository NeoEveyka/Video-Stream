import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import '../../../models/watch_party_participant_model.dart';
import '../../../providers/watch_party_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../utils/constants.dart';

void showWatchPartyParticipantsSheet(BuildContext context, WatchPartyProvider provider) {
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) {
      return _WatchPartyParticipantsContent(provider: provider);
    },
  );
}

class _WatchPartyParticipantsContent extends StatefulWidget {
  final WatchPartyProvider provider;

  const _WatchPartyParticipantsContent({required this.provider});

  @override
  State<_WatchPartyParticipantsContent> createState() => _WatchPartyParticipantsContentState();
}

class _WatchPartyParticipantsContentState extends State<_WatchPartyParticipantsContent> {
  Future<void> _confirmKick(WatchPartyParticipantModel member) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.person_remove_rounded, color: Colors.redAccent, size: 24),
            const SizedBox(width: 8),
            const Text("Remove Member", style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          "Are you sure you want to remove ${member.displayName} from this Watch Party?",
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text("Cancel", style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text("Remove", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await widget.provider.hostKickMember(member.uid, member.displayName);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("${member.displayName} was removed from the party"),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final participants = widget.provider.participants;
    final room = widget.provider.currentRoom;
    final currentUser = widget.provider.currentUser;
    final isHost = widget.provider.isHost;

    return Container(
      padding: const EdgeInsets.only(top: 12, left: 18, right: 18, bottom: 28),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.75,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: AppColors.glassBorder),
        boxShadow: [
          BoxShadow(
            color: ThemeProvider.isCurrentLight
                ? Colors.black.withValues(alpha: 0.1)
                : Colors.black.withValues(alpha: 0.6),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle Bar
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.textMuted.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Header Row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.group_rounded, color: AppColors.primary, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Party Members (${participants.isNotEmpty ? participants.length : 1})",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isHost ? "You are the Room Host (Moderator)" : "Unlimited members can join",
                      style: TextStyle(
                        color: isHost ? const Color(0xFFFBBF24) : AppColors.textMuted,
                        fontSize: 11.5,
                        fontWeight: isHost ? FontWeight.w600 : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
              if (room != null)
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: room.roomCode));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text("Room Code #${room.roomCode} copied!"),
                        duration: const Duration(seconds: 2),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          room.roomCode,
                          style: TextStyle(
                            color: AppColors.primaryLight,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(Icons.copy_rounded, color: AppColors.primaryLight, size: 14),
                      ],
                    ),
                  ),
                ),
            ],
          ),

          // Host Quick Batch Controls
          if (isHost && participants.length > 1) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white10),
              ),
              child: Row(
                children: [
                  const Icon(Icons.admin_panel_settings_rounded, color: Color(0xFFFBBF24), size: 16),
                  const SizedBox(width: 6),
                  const Text(
                    "Host Controls:",
                    style: TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  // Mute All Mic Button
                  InkWell(
                    onTap: () async {
                      await widget.provider.hostMuteAll(muteMic: true, muteVideo: false);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text("All members' microphones muted")),
                        );
                      }
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.4)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.mic_rounded, color: Colors.redAccent, size: 13),
                          SizedBox(width: 3),
                          Text("Mute Mics", style: TextStyle(color: Colors.redAccent, fontSize: 10.5, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  // Turn Off All Cameras Button
                  InkWell(
                    onTap: () async {
                      await widget.provider.hostMuteAll(muteMic: false, muteVideo: true);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text("All members' cameras turned off")),
                        );
                      }
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.orangeAccent.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.orangeAccent.withValues(alpha: 0.4)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.videocam_off_rounded, color: Colors.orangeAccent, size: 13),
                          SizedBox(width: 3),
                          Text("Off Cams", style: TextStyle(color: Colors.orangeAccent, fontSize: 10.5, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 12),
          const Divider(color: Colors.white12, height: 1),
          const SizedBox(height: 10),

          // Members List
          Flexible(
            child: participants.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        "1 Member (You)",
                        style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: participants.length,
                    separatorBuilder: (context, index) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final member = participants[index];
                      final isMe = currentUser != null && member.uid == currentUser.uid;

                      final isSpeaking = isMe
                          ? (!widget.provider.isAudioMuted && (widget.provider.callService.isLocalSpeaking || widget.provider.isPushToTalkTalking))
                          : (member.isSpeaking || widget.provider.callService.speakingPeerUids.contains(member.uid));

                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: isSpeaking
                              ? AppColors.success.withValues(alpha: 0.1)
                              : AppColors.surfaceLight,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isSpeaking
                                ? AppColors.success
                                : (isMe
                                    ? AppColors.primary.withValues(alpha: 0.4)
                                    : AppColors.glassBorder),
                            width: isSpeaking ? 1.5 : 0.8,
                          ),
                        ),
                        child: Row(
                          children: [
                            // Avatar
                            CircleAvatar(
                              radius: 18,
                              backgroundColor: member.isHost ? const Color(0xFFF59E0B) : AppColors.primary,
                              backgroundImage: member.photoUrl.isNotEmpty
                                  ? CachedNetworkImageProvider(member.photoUrl)
                                  : null,
                              onBackgroundImageError: member.photoUrl.isNotEmpty ? (_, _) {} : null,
                              child: member.photoUrl.isEmpty
                                  ? Text(
                                      member.displayName.isNotEmpty
                                          ? member.displayName[0].toUpperCase()
                                          : 'U',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    )
                                  : null,
                            ),
                            const SizedBox(width: 12),

                            // Name & Role Tag
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          member.displayName,
                                          style: TextStyle(
                                            color: AppColors.textPrimary,
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      if (isMe) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                          decoration: BoxDecoration(
                                            color: AppColors.primary.withValues(alpha: 0.25),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            "You",
                                            style: TextStyle(
                                              color: AppColors.primaryLight,
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                      if (member.isHost) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFF59E0B).withValues(alpha: 0.25),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: const Text(
                                            "👑 Host",
                                            style: TextStyle(
                                              color: Color(0xFFFBBF24),
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ] else if (member.canControl) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF8B5CF6).withValues(alpha: 0.25),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.sports_esports_rounded, color: Color(0xFFA78BFA), size: 10),
                                              SizedBox(width: 2),
                                              Text(
                                                "Controller",
                                                style: TextStyle(
                                                  color: Color(0xFFA78BFA),
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    isSpeaking
                                        ? "🎙️ Speaking... • ${member.isVideoOff ? 'Camera Off' : 'Camera On'}"
                                        : (member.isMuted
                                            ? "Mic Muted • ${member.isVideoOff ? 'Camera Off' : 'Camera On'}"
                                            : "Mic On • ${member.isVideoOff ? 'Camera Off' : 'Camera On'}"),
                                    style: TextStyle(
                                      color: isSpeaking ? Colors.greenAccent : AppColors.textMuted,
                                      fontSize: 10.5,
                                      fontWeight: isSpeaking ? FontWeight.bold : FontWeight.normal,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // Interactive Controls for Host OR Status Indicators for Members
                            if (isHost && !isMe) ...[
                              // Host: Toggle Playback & Video Control Permission
                              InkWell(
                                onTap: () async {
                                  HapticFeedback.mediumImpact();
                                  final newCanControl = !member.canControl;
                                  await widget.provider.hostToggleMemberControl(member.uid, newCanControl);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          newCanControl
                                              ? "Granted playback & video control to ${member.displayName} 🎮"
                                              : "Revoked playback control from ${member.displayName} 🔒",
                                        ),
                                        backgroundColor: newCanControl ? const Color(0xFF8B5CF6) : Colors.blueGrey,
                                        behavior: SnackBarBehavior.floating,
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  }
                                },
                                borderRadius: BorderRadius.circular(20),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: member.canControl
                                        ? const Color(0xFF8B5CF6).withValues(alpha: 0.25)
                                        : Colors.white10,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: member.canControl ? const Color(0xFFA78BFA) : Colors.white24,
                                      width: 1,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        member.canControl ? Icons.sports_esports_rounded : Icons.lock_open_rounded,
                                        color: member.canControl ? const Color(0xFFA78BFA) : Colors.white70,
                                        size: 13,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        member.canControl ? "Allowed" : "Allow",
                                        style: TextStyle(
                                          color: member.canControl ? const Color(0xFFA78BFA) : Colors.white70,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),

                              // Host: Mute / Unmute Participant Mic
                              InkWell(
                                onTap: () => widget.provider.hostMuteMemberMic(member.uid, !member.isMuted),
                                borderRadius: BorderRadius.circular(20),
                                child: Container(
                                  padding: const EdgeInsets.all(7),
                                  decoration: BoxDecoration(
                                    color: member.isMuted
                                        ? Colors.redAccent.withValues(alpha: 0.2)
                                        : Colors.greenAccent.withValues(alpha: 0.15),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: member.isMuted ? Colors.redAccent : Colors.greenAccent,
                                      width: 1,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.mic_rounded,
                                    color: member.isMuted ? Colors.redAccent : Colors.greenAccent,
                                    size: 15,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),

                              // Host: Turn Off / On Participant Camera
                              InkWell(
                                onTap: () => widget.provider.hostMuteMemberCamera(member.uid, !member.isVideoOff),
                                borderRadius: BorderRadius.circular(20),
                                child: Container(
                                  padding: const EdgeInsets.all(7),
                                  decoration: BoxDecoration(
                                    color: member.isVideoOff
                                        ? Colors.white12
                                        : Colors.tealAccent.withValues(alpha: 0.15),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: member.isVideoOff ? Colors.white30 : Colors.tealAccent,
                                      width: 1,
                                    ),
                                  ),
                                  child: Icon(
                                    member.isVideoOff ? Icons.videocam_off_rounded : Icons.videocam_rounded,
                                    color: member.isVideoOff ? Colors.white60 : Colors.tealAccent,
                                    size: 15,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),

                              // Host: Kick / Remove Participant
                              InkWell(
                                onTap: () => _confirmKick(member),
                                borderRadius: BorderRadius.circular(20),
                                child: Container(
                                  padding: const EdgeInsets.all(7),
                                  decoration: BoxDecoration(
                                    color: Colors.red.withValues(alpha: 0.15),
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.redAccent.withValues(alpha: 0.4)),
                                  ),
                                  child: const Icon(
                                    Icons.person_remove_rounded,
                                    color: Colors.redAccent,
                                    size: 15,
                                  ),
                                ),
                              ),
                            ] else ...[
                              // Non-Host / Self Status Indicators
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: member.isMuted
                                      ? AppColors.danger.withValues(alpha: 0.15)
                                      : AppColors.success.withValues(alpha: 0.15),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.mic_rounded,
                                  color: member.isMuted ? AppColors.danger : AppColors.success,
                                  size: 14,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: member.isVideoOff
                                      ? Colors.white12
                                      : AppColors.primary.withValues(alpha: 0.2),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  member.isVideoOff ? Icons.videocam_off_rounded : Icons.videocam_rounded,
                                  color: member.isVideoOff ? Colors.white38 : AppColors.primaryLight,
                                  size: 14,
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
