import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../../../models/watch_party_room_model.dart';
import '../../../models/watch_party_participant_model.dart';
import '../../../providers/watch_party_provider.dart';
import '../../../utils/constants.dart';
import 'audio_device_selector_sheet.dart';
import 'watch_party_participants_sheet.dart';
import 'safe_rtc_video_view.dart';

enum CallPipMode {
  bubble,   // 1. Mini Floating round avatar bubble (60x60)
  compact,  // 2. Compact single-row voice capsule (320x48)
  medium,   // 3. Medium standard multi-box (310x205)
  large,    // 4. Large multi-box (360x265)
}

class DraggableCallPipWidget extends StatefulWidget {
  final WatchPartyProvider provider;
  final WatchPartyRoomModel room;
  final VoidCallback onClose;
  final VoidCallback? onToggleCallFullscreen;

  const DraggableCallPipWidget({
    super.key,
    required this.provider,
    required this.room,
    required this.onClose,
    this.onToggleCallFullscreen,
  });

  @override
  State<DraggableCallPipWidget> createState() => _DraggableCallPipWidgetState();
}

class _DraggableCallPipWidgetState extends State<DraggableCallPipWidget> {
  Offset _offset = const Offset(16, 240);
  CallPipMode _mode = CallPipMode.medium;
  bool _isGrid = true;

  @override
  void initState() {
    super.initState();
    if (widget.provider.isVideoOff) {
      _mode = CallPipMode.compact;
    } else {
      _mode = CallPipMode.medium;
    }
  }

  void _cycleNextSize() {
    setState(() {
      switch (_mode) {
        case CallPipMode.bubble:
          _mode = CallPipMode.compact;
          break;
        case CallPipMode.compact:
          _mode = CallPipMode.medium;
          break;
        case CallPipMode.medium:
          _mode = CallPipMode.large;
          break;
        case CallPipMode.large:
          _mode = CallPipMode.medium;
          break;
      }
    });
  }

  double _getWidthForMode(CallPipMode mode) {
    switch (mode) {
      case CallPipMode.bubble:
        return 64.0;
      case CallPipMode.compact:
        return 320.0;
      case CallPipMode.medium:
        return 310.0;
      case CallPipMode.large:
        return 360.0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final isHost = widget.provider.isHost;
    final youName = isHost ? widget.room.hostName : (widget.room.guestName ?? 'You');
    final friendName = isHost ? (widget.room.guestName ?? 'Waiting...') : widget.room.hostName;
    final isFriendJoined = widget.room.guestId != null || widget.provider.participants.length > 1;
    final isVideoActive = !widget.provider.isVideoOff;

    final targetWidth = _getWidthForMode(_mode);
    final clampedX = _offset.dx.clamp(8.0, (screenSize.width - targetWidth - 8.0).clamp(8.0, screenSize.width));
    final clampedY = _offset.dy.clamp(50.0, (screenSize.height - 200.0).clamp(50.0, screenSize.height));

    return Positioned(
      left: clampedX,
      top: clampedY,
      child: GestureDetector(
        onPanUpdate: (details) {
          setState(() {
            _offset += details.delta;
          });
        },
        child: Material(
          color: Colors.transparent,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: _buildContent(
              youName: youName,
              friendName: friendName,
              isHost: isHost,
              isFriendJoined: isFriendJoined,
              isVideoActive: isVideoActive,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent({
    required String youName,
    required String friendName,
    required bool isHost,
    required bool isFriendJoined,
    required bool isVideoActive,
  }) {
    switch (_mode) {
      case CallPipMode.bubble:
        return _buildBubbleMode(friendName, isFriendJoined);
      case CallPipMode.compact:
        return _buildCompactMode(youName, friendName, isHost, isFriendJoined);
      case CallPipMode.medium:
        return _buildGroupVideoMode(
          youName: youName,
          friendName: friendName,
          isHost: isHost,
          isFriendJoined: isFriendJoined,
          isVideoActive: isVideoActive,
          width: 310,
          videoHeight: 95,
          modeLabel: "Medium",
        );
      case CallPipMode.large:
        return _buildGroupVideoMode(
          youName: youName,
          friendName: friendName,
          isHost: isHost,
          isFriendJoined: isFriendJoined,
          isVideoActive: isVideoActive,
          width: 360,
          videoHeight: 145,
          modeLabel: "Large",
        );
    }
  }

  // ── Mode 1: Mini Floating Bubble ───────────────────────────────────────────
  Widget _buildBubbleMode(String friendName, bool isFriendJoined) {
    return InkWell(
      onTap: () => setState(() => _mode = CallPipMode.medium),
      borderRadius: BorderRadius.circular(32),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: AppColors.primaryGradient,
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.5),
              blurRadius: 14,
              spreadRadius: 2,
            ),
          ],
        ),
        child: CircleAvatar(
          radius: 26,
          backgroundColor: AppColors.surface,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(
                widget.provider.isVideoOff ? Icons.mic_rounded : Icons.videocam_rounded,
                color: Colors.white,
                size: 20,
              ),
              Positioned(
                bottom: 2,
                right: 2,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: isFriendJoined ? AppColors.success : Colors.amber,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.black, width: 1.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Mode 2: Compact Capsule ────────────────────────────────────────────────
  Widget _buildCompactMode(String youName, String friendName, bool isHost, bool isFriendJoined) {
    final memberCount = widget.provider.totalParticipantsCount;

    return Container(
      width: 320,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.4), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle icon
          const Icon(Icons.drag_indicator_rounded, color: Colors.white38, size: 16),
          const SizedBox(width: 4),

          // Live Participants Status Pill
          InkWell(
            onTap: () => showWatchPartyParticipantsSheet(context, widget.provider),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: isFriendJoined ? AppColors.success.withValues(alpha: 0.2) : Colors.amber.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isFriendJoined ? AppColors.success.withValues(alpha: 0.4) : Colors.amber.withValues(alpha: 0.4),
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
                      color: isFriendJoined ? AppColors.success : Colors.amber,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    "👥 $memberCount",
                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),

          // Names
          Expanded(
            child: Text(
              isFriendJoined ? "$youName & $friendName" : "$youName (Waiting...)",
              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ),
          const SizedBox(width: 4),

          // Mic Button (Hold to Talk - Auto Mute on release)
          GestureDetector(
            onTapDown: (_) {
              HapticFeedback.heavyImpact();
              widget.provider.setPushToTalkActive(true);
            },
            onTapUp: (_) {
              HapticFeedback.lightImpact();
              widget.provider.setPushToTalkActive(false);
            },
            onTapCancel: () => widget.provider.setPushToTalkActive(false),
            onLongPressStart: (_) {
              HapticFeedback.heavyImpact();
              widget.provider.setPushToTalkActive(true);
            },
            onLongPressEnd: (_) {
              HapticFeedback.lightImpact();
              widget.provider.setPushToTalkActive(false);
            },
            onLongPressCancel: () => widget.provider.setPushToTalkActive(false),
            child: _buildIconButton(
              icon: widget.provider.isPushToTalkTalking
                  ? Icons.mic_rounded
                  : Icons.mic_off_rounded,
              color: widget.provider.isPushToTalkTalking
                  ? Colors.greenAccent
                  : Colors.white60,
              tooltip: "Hold to Speak (Release to Mute)",
              onTap: () {},
            ),
          ),
          const SizedBox(width: 4),

          // Speaker Button
          _buildIconButton(
            icon: widget.provider.isSpeakerOn ? Icons.volume_up_rounded : Icons.phone_in_talk_rounded,
            color: Colors.blueAccent,
            tooltip: "Speaker",
            onTap: () => AudioDeviceSelectorSheet.showAudioOutputSelector(context, widget.provider),
            onLongPress: () => AudioDeviceSelectorSheet.showAudioOutputSelector(context, widget.provider),
          ),
          const SizedBox(width: 4),

          // Camera Toggle
          _buildIconButton(
            icon: widget.provider.isVideoOff ? Icons.videocam_off_rounded : Icons.videocam_rounded,
            color: widget.provider.isVideoOff ? AppColors.textMuted : Colors.tealAccent,
            tooltip: "Camera",
            onTap: () {
              widget.provider.toggleCamera();
              if (widget.provider.isVideoOff) {
                setState(() => _mode = CallPipMode.medium);
              }
            },
          ),
          const SizedBox(width: 4),

          // Expand
          _buildIconButton(
            icon: Icons.open_in_full_rounded,
            color: Colors.amberAccent,
            tooltip: "Expand",
            onTap: () => setState(() => _mode = CallPipMode.medium),
          ),
          const SizedBox(width: 4),

          // Fullscreen Call Button
          if (widget.onToggleCallFullscreen != null)
            _buildIconButton(
              icon: Icons.fullscreen_rounded,
              color: Colors.cyanAccent,
              tooltip: "Fullscreen Call",
              onTap: widget.onToggleCallFullscreen!,
            ),
          const SizedBox(width: 4),

          // Minimize
          _buildIconButton(
            icon: Icons.minimize_rounded,
            color: Colors.white70,
            tooltip: "Bubble",
            onTap: () => setState(() => _mode = CallPipMode.bubble),
          ),
        ],
      ),
    );
  }

  // ── Mode 3 & 4: Multi-Member Group Video Window (Medium & Large) ───────────
  Widget _buildGroupVideoMode({
    required String youName,
    required String friendName,
    required bool isHost,
    required bool isFriendJoined,
    required bool isVideoActive,
    required double width,
    required double videoHeight,
    required String modeLabel,
  }) {
    final participants = widget.provider.participants;
    final otherMembers = participants.where((p) => p.uid != widget.provider.currentUser?.uid).toList();

    return Container(
      width: width,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.4), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.25),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.6),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Top Header Row
          Row(
            children: [
              const Icon(Icons.drag_handle_rounded, color: Colors.white54, size: 16),
              const SizedBox(width: 4),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        isVideoActive ? "Live Group Call" : "Voice Party",
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 4),
                    // Participants count badge
                    InkWell(
                      onTap: () => showWatchPartyParticipantsSheet(context, widget.provider),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          "👥 ${widget.provider.totalParticipantsCount}",
                          style: TextStyle(color: AppColors.primaryLight, fontSize: 9.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),

              // Size Switcher
              InkWell(
                onTap: _cycleNextSize,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white24, width: 0.7),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _mode == CallPipMode.large ? Icons.photo_size_select_large_rounded : Icons.photo_size_select_small_rounded,
                        color: Colors.amberAccent,
                        size: 12,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        modeLabel,
                        style: const TextStyle(color: Colors.amberAccent, fontSize: 9, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 4),

              // Grid vs Strip Layout Switcher (when 3+ members)
              if (otherMembers.length > 1) ...[
                InkWell(
                  onTap: () => setState(() => _isGrid = !_isGrid),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: _isGrid ? AppColors.primary.withValues(alpha: 0.25) : Colors.white.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _isGrid ? AppColors.primaryLight : Colors.white24, width: 0.7),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _isGrid ? Icons.grid_view_rounded : Icons.view_carousel_rounded,
                          color: _isGrid ? AppColors.primaryLight : Colors.white70,
                          size: 12,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          _isGrid ? "Grid" : "Strip",
                          style: TextStyle(
                            color: _isGrid ? AppColors.primaryLight : Colors.white70,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
              ],

              // Fullscreen Call Button
              if (widget.onToggleCallFullscreen != null)
                InkWell(
                  onTap: widget.onToggleCallFullscreen,
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: Colors.tealAccent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(Icons.fullscreen_rounded, color: Colors.tealAccent, size: 15),
                  ),
                ),
              if (widget.onToggleCallFullscreen != null) const SizedBox(width: 4),

              // Compact button
              InkWell(
                onTap: () => setState(() => _mode = CallPipMode.compact),
                borderRadius: BorderRadius.circular(6),
                child: const Padding(
                  padding: EdgeInsets.all(3),
                  child: Icon(Icons.close_fullscreen_rounded, color: Colors.white70, size: 14),
                ),
              ),
              const SizedBox(width: 3),

              // Close / Hide button
              InkWell(
                onTap: widget.onClose,
                borderRadius: BorderRadius.circular(6),
                child: const Padding(
                  padding: EdgeInsets.all(3),
                  child: Icon(Icons.close_rounded, color: Colors.white70, size: 15),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Group Video or Voice Cards Display
          if (otherMembers.length > 1)
            // Multi-user view for 3+ members (Grid or Strip mode)
            _isGrid
                ? _buildMultiMemberGrid(
                    youName: youName,
                    otherMembers: otherMembers,
                    width: width,
                    videoHeight: videoHeight,
                    isHost: isHost,
                  )
                : SizedBox(
                    height: videoHeight,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        // Local User Card
                        SizedBox(
                          width: width * 0.46,
                          child: _buildVideoOrVoiceCard(
                            name: "$youName (You)",
                            photoUrl: widget.provider.currentUser?.photoUrl ?? '',
                            renderer: widget.provider.callService.localRenderer,
                            isLocal: true,
                            isVideoOff: widget.provider.isVideoOff,
                            isMuted: widget.provider.isAudioMuted,
                            isSpeaking: !widget.provider.isAudioMuted && (widget.provider.callService.isLocalSpeaking || widget.provider.isPushToTalkTalking),
                            height: videoHeight,
                          ),
                        ),
                        const SizedBox(width: 8),
                        // All other members cards
                        ...otherMembers.map((member) {
                          final renderer = widget.provider.callService.remoteRenderers[member.uid] ??
                              widget.provider.callService.remoteRenderer;
                          final hasVideo = !member.isVideoOff && renderer.srcObject != null && renderer.srcObject!.getVideoTracks().isNotEmpty;

                          final isSpeaking = member.isSpeaking || widget.provider.callService.speakingPeerUids.contains(member.uid);
                          return Padding(
                            padding: const EdgeInsets.only(right: 8.0),
                            child: SizedBox(
                              width: width * 0.46,
                              child: _buildVideoOrVoiceCard(
                                name: member.displayName,
                                photoUrl: member.photoUrl,
                                renderer: renderer,
                                isLocal: false,
                                isVideoOff: !hasVideo,
                                isMuted: member.isMuted,
                                isSpeaking: isSpeaking,
                                isHost: member.isHost,
                                height: videoHeight,
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  )
          else
            // Standard Dual Card view for 1-2 members
            Row(
              children: [
                Expanded(
                  child: _buildVideoOrVoiceCard(
                    name: "$youName (You)",
                    photoUrl: widget.provider.currentUser?.photoUrl ?? '',
                    renderer: widget.provider.callService.localRenderer,
                    isLocal: true,
                    isVideoOff: widget.provider.isVideoOff,
                    isMuted: widget.provider.isAudioMuted,
                    isSpeaking: !widget.provider.isAudioMuted && (widget.provider.callService.isLocalSpeaking || widget.provider.isPushToTalkTalking),
                    height: videoHeight,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final firstMember = otherMembers.isNotEmpty ? otherMembers.first : null;
                      final renderer = (firstMember != null
                              ? widget.provider.callService.remoteRenderers[firstMember.uid]
                              : null) ??
                          widget.provider.callService.remoteRenderer;
                      final hasVideo = renderer.srcObject != null &&
                          renderer.srcObject!.getVideoTracks().isNotEmpty;

                      final isSpeaking = firstMember != null && (firstMember.isSpeaking || widget.provider.callService.speakingPeerUids.contains(firstMember.uid));
                      return _buildVideoOrVoiceCard(
                        name: firstMember?.displayName ?? friendName,
                        photoUrl: firstMember?.photoUrl ?? '',
                        renderer: renderer,
                        isLocal: false,
                        isVideoOff: !hasVideo,
                        isMuted: firstMember?.isMuted ?? false,
                        isSpeaking: isSpeaking,
                        isWaiting: otherMembers.isEmpty && !isFriendJoined,
                        isHost: firstMember?.isHost ?? !isHost,
                        height: videoHeight,
                      );
                    },
                  ),
                ),
              ],
            ),
          const SizedBox(height: 8),

          // Control Bar
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              // Mic Control (Hold to Talk)
              GestureDetector(
                onTapDown: (_) {
                  HapticFeedback.heavyImpact();
                  widget.provider.setPushToTalkActive(true);
                },
                onTapUp: (_) {
                  HapticFeedback.lightImpact();
                  widget.provider.setPushToTalkActive(false);
                },
                onTapCancel: () => widget.provider.setPushToTalkActive(false),
                onLongPressStart: (_) {
                  HapticFeedback.heavyImpact();
                  widget.provider.setPushToTalkActive(true);
                },
                onLongPressEnd: (_) {
                  HapticFeedback.lightImpact();
                  widget.provider.setPushToTalkActive(false);
                },
                onLongPressCancel: () => widget.provider.setPushToTalkActive(false),
                child: _buildLargeControl(
                  icon: widget.provider.isPushToTalkTalking
                      ? Icons.mic_rounded
                      : Icons.mic_off_rounded,
                  label: widget.provider.isPushToTalkTalking
                      ? "Speaking..."
                      : "Hold Mic",
                  isActive: widget.provider.isPushToTalkTalking,
                  color: widget.provider.isPushToTalkTalking
                      ? Colors.greenAccent
                      : Colors.white70,
                  onTap: () {},
                  onLongPress: null,
                ),
              ),
              _buildLargeControl(
                icon: widget.provider.isVideoOff ? Icons.videocam_off_rounded : Icons.videocam_rounded,
                label: widget.provider.isVideoOff ? "Cam On" : "Cam Off",
                isActive: !widget.provider.isVideoOff,
                color: Colors.tealAccent,
                onTap: () => widget.provider.toggleCamera(),
              ),
              if (!widget.provider.isVideoOff)
                _buildLargeControl(
                  icon: Icons.flip_camera_ios_rounded,
                  label: "Flip",
                  isActive: true,
                  color: Colors.amberAccent,
                  onTap: () => widget.provider.switchCamera(),
                ),
              _buildLargeControl(
                icon: widget.provider.isSpeakerOn ? Icons.volume_up_rounded : Icons.phone_in_talk_rounded,
                label: "Speaker",
                isActive: widget.provider.isSpeakerOn,
                color: Colors.blueAccent,
                onTap: () => AudioDeviceSelectorSheet.showAudioOutputSelector(context, widget.provider),
                onLongPress: () => AudioDeviceSelectorSheet.showAudioOutputSelector(context, widget.provider),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMultiMemberGrid({
    required String youName,
    required List<WatchPartyParticipantModel> otherMembers,
    required double width,
    required double videoHeight,
    required bool isHost,
  }) {
    final localCard = _buildVideoOrVoiceCard(
      name: "$youName (You)",
      photoUrl: widget.provider.currentUser?.photoUrl ?? '',
      renderer: widget.provider.callService.localRenderer,
      isLocal: true,
      isVideoOff: widget.provider.isVideoOff,
      isMuted: widget.provider.isAudioMuted,
      isSpeaking: !widget.provider.isAudioMuted && (widget.provider.callService.isLocalSpeaking || widget.provider.isPushToTalkTalking),
      height: videoHeight * 0.92,
    );

    final remoteCards = otherMembers.map((member) {
      final renderer = widget.provider.callService.remoteRenderers[member.uid] ??
          widget.provider.callService.remoteRenderer;
      final hasVideo = !member.isVideoOff && renderer.srcObject != null && renderer.srcObject!.getVideoTracks().isNotEmpty;
      final isSpeaking = member.isSpeaking || widget.provider.callService.speakingPeerUids.contains(member.uid);

      return _buildVideoOrVoiceCard(
        name: member.displayName,
        photoUrl: member.photoUrl,
        renderer: renderer,
        isLocal: false,
        isVideoOff: !hasVideo,
        isMuted: member.isMuted,
        isSpeaking: isSpeaking,
        isHost: member.isHost,
        height: videoHeight * 0.92,
      );
    }).toList();

    final allCards = [localCard, ...remoteCards];

    // 3 Participants (You + 2 friends): 2 cards top, 1 card bottom
    if (allCards.length == 3) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: allCards[0]),
              const SizedBox(width: 6),
              Expanded(child: allCards[1]),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Spacer(flex: 1),
              Expanded(flex: 4, child: allCards[2]),
              const Spacer(flex: 1),
            ],
          ),
        ],
      );
    }

    // 4 Participants (You + 3 friends): 2x2 Balanced Quad Grid
    if (allCards.length == 4) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: allCards[0]),
              const SizedBox(width: 6),
              Expanded(child: allCards[1]),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: allCards[2]),
              const SizedBox(width: 6),
              Expanded(child: allCards[3]),
            ],
          ),
        ],
      );
    }

    // 5+ Participants: Structured 2-column GridView with smooth scrolling
    return SizedBox(
      height: videoHeight * 1.6,
      child: GridView.builder(
        shrinkWrap: true,
        physics: const BouncingScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          childAspectRatio: 1.45,
        ),
        itemCount: allCards.length,
        itemBuilder: (context, index) => allCards[index],
      ),
    );
  }

  Widget _buildVideoOrVoiceCard({
    required String name,
    String photoUrl = '',
    required RTCVideoRenderer renderer,
    required bool isLocal,
    required bool isVideoOff,
    required bool isMuted,
    required double height,
    bool isSpeaking = false,
    bool isWaiting = false,
    bool isHost = false,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      height: height,
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isSpeaking ? const Color(0xFF10B981) : Colors.white12,
          width: isSpeaking ? 2.0 : 1.0,
        ),
        boxShadow: isSpeaking
            ? [
                BoxShadow(
                  color: const Color(0xFF10B981).withValues(alpha: 0.45),
                  blurRadius: 10,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: (!isVideoOff && renderer.srcObject != null && !isWaiting)
                ? SafeRTCVideoView(
                    renderer: renderer,
                    mirror: isLocal,
                    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                    fallback: Center(
                      child: CircleAvatar(
                        radius: height > 100 ? 24 : 18,
                        backgroundColor: AppColors.primary,
                        backgroundImage: photoUrl.isNotEmpty ? NetworkImage(photoUrl) : null,
                        child: photoUrl.isEmpty
                            ? Text(
                                name.isNotEmpty ? name[0].toUpperCase() : 'U',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: height > 100 ? 16 : 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              )
                            : null,
                      ),
                    ),
                  )
                : Center(
                    child: isWaiting
                        ? const Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 1.5, color: Colors.white70)),
                              SizedBox(height: 5),
                              Text("Waiting...", style: TextStyle(color: Colors.white60, fontSize: 10)),
                            ],
                          )
                        : CircleAvatar(
                            radius: height > 100 ? 24 : 18,
                            backgroundColor: AppColors.primary,
                            backgroundImage: photoUrl.isNotEmpty ? NetworkImage(photoUrl) : null,
                            child: photoUrl.isEmpty
                                ? Text(
                                    name.isNotEmpty ? name[0].toUpperCase() : 'U',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: height > 100 ? 16 : 13,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  )
                                : null,
                          ),
                  ),
          ),
          // Host Crown Tag
          if (isHost)
            Positioned(
              top: 5,
              left: 5,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text("👑 Host", style: TextStyle(color: Colors.amberAccent, fontSize: 8, fontWeight: FontWeight.bold)),
              ),
            ),
          // Name Tag at bottom
          Positioned(
            bottom: 5,
            left: 6,
            right: 22,
            child: Text(
              name,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w600,
                shadows: [Shadow(color: Colors.black, blurRadius: 4)],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // Mic Mute Status Badge
          Positioned(
            bottom: 4,
            right: 4,
            child: Container(
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                color: isMuted ? AppColors.danger : Colors.black45,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.mic_rounded,
                color: isMuted ? Colors.redAccent : AppColors.success,
                size: 10,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIconButton({
    required IconData icon,
    required Color color,
    required String tooltip,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
  }) {
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: color, size: 14),
      ),
    );
  }

  Widget _buildLargeControl({
    required IconData icon,
    required String label,
    required bool isActive,
    required Color color,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
  }) {
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isActive ? color.withValues(alpha: 0.2) : Colors.white10,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isActive ? color.withValues(alpha: 0.5) : Colors.white24,
                  width: 1,
                ),
              ),
              child: Icon(icon, color: isActive ? color : Colors.white60, size: 16),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: isActive ? Colors.white : Colors.white60,
                fontSize: 9.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
