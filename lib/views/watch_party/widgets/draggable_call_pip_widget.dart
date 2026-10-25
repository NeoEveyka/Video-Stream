import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../../../models/watch_party_room_model.dart';
import '../../../models/watch_party_participant_model.dart';
import '../../../providers/watch_party_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../utils/constants.dart';
import 'audio_device_selector_sheet.dart';
import 'watch_party_participants_sheet.dart';
import 'safe_rtc_video_view.dart';

enum CallPipMode {
  bubble,   // 1. Mini Floating round avatar bubble (64x64)
  capsule,  // 2. Compact single-row voice capsule (310x46)
  small,    // 3. Small compact dual-card (280x165)
  medium,   // 4. Medium standard multi-box (330x215)
  large,    // 5. Large theater multi-box (365x285)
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
  Offset? _offset;
  CallPipMode _mode = CallPipMode.medium;
  bool _isGrid = true;

  @override
  void initState() {
    super.initState();
    if (widget.provider.isVideoOff) {
      _mode = CallPipMode.capsule;
    } else {
      _mode = CallPipMode.medium;
    }
  }

  void _setMode(CallPipMode newMode) {
    HapticFeedback.selectionClick();
    setState(() => _mode = newMode);
  }

  void _cycleNextSize() {
    HapticFeedback.lightImpact();
    setState(() {
      switch (_mode) {
        case CallPipMode.bubble:
          _mode = CallPipMode.capsule;
          break;
        case CallPipMode.capsule:
          _mode = CallPipMode.small;
          break;
        case CallPipMode.small:
          _mode = CallPipMode.medium;
          break;
        case CallPipMode.medium:
          _mode = CallPipMode.large;
          break;
        case CallPipMode.large:
          _mode = CallPipMode.small;
          break;
      }
    });
  }

  double _getWidthForMode(CallPipMode mode, double screenWidth) {
    switch (mode) {
      case CallPipMode.bubble:
        return 64.0;
      case CallPipMode.capsule:
        return (screenWidth - 28.0).clamp(280.0, 330.0);
      case CallPipMode.small:
        return (screenWidth - 28.0).clamp(260.0, 290.0);
      case CallPipMode.medium:
        return (screenWidth - 24.0).clamp(290.0, 335.0);
      case CallPipMode.large:
        return (screenWidth - 20.0).clamp(320.0, 370.0);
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

    final targetWidth = _getWidthForMode(_mode, screenSize.width);
    final initialX = (screenSize.width - targetWidth - 14.0).clamp(10.0, screenSize.width);
    final initialY = (screenSize.height * 0.52).clamp(100.0, screenSize.height - 200.0);
    final currentOffset = _offset ?? Offset(initialX, initialY);
    final clampedX = currentOffset.dx.clamp(6.0, (screenSize.width - targetWidth - 6.0).clamp(6.0, screenSize.width));
    final clampedY = currentOffset.dy.clamp(48.0, (screenSize.height - 180.0).clamp(48.0, screenSize.height));

    return Positioned(
      left: clampedX,
      top: clampedY,
      child: GestureDetector(
        onPanUpdate: (details) {
          setState(() {
            _offset = (currentOffset) + details.delta;
          });
        },
        child: Material(
          color: Colors.transparent,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: _buildContent(
              youName: youName,
              friendName: friendName,
              isHost: isHost,
              isFriendJoined: isFriendJoined,
              isVideoActive: isVideoActive,
              screenWidth: screenSize.width,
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
    required double screenWidth,
  }) {
    switch (_mode) {
      case CallPipMode.bubble:
        return _buildBubbleMode(friendName, isFriendJoined);
      case CallPipMode.capsule:
        return _buildCapsuleMode(youName, friendName, isHost, isFriendJoined, screenWidth);
      case CallPipMode.small:
        return _buildGroupVideoMode(
          youName: youName,
          friendName: friendName,
          isHost: isHost,
          isFriendJoined: isFriendJoined,
          isVideoActive: isVideoActive,
          width: _getWidthForMode(CallPipMode.small, screenWidth),
          videoHeight: 78,
          modeLabel: "Small",
          mode: CallPipMode.small,
        );
      case CallPipMode.medium:
        return _buildGroupVideoMode(
          youName: youName,
          friendName: friendName,
          isHost: isHost,
          isFriendJoined: isFriendJoined,
          isVideoActive: isVideoActive,
          width: _getWidthForMode(CallPipMode.medium, screenWidth),
          videoHeight: 104,
          modeLabel: "Medium",
          mode: CallPipMode.medium,
        );
      case CallPipMode.large:
        return _buildGroupVideoMode(
          youName: youName,
          friendName: friendName,
          isHost: isHost,
          isFriendJoined: isFriendJoined,
          isVideoActive: isVideoActive,
          width: _getWidthForMode(CallPipMode.large, screenWidth),
          videoHeight: 148,
          modeLabel: "Large",
          mode: CallPipMode.large,
        );
    }
  }

  // ── Mode 1: Mini Floating Round Bubble (64x64) ─────────────────────────────
  Widget _buildBubbleMode(String friendName, bool isFriendJoined) {
    return InkWell(
      onTap: () => _setMode(CallPipMode.medium),
      borderRadius: BorderRadius.circular(32),
      child: Container(
        width: 62,
        height: 62,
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
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.6),
              blurRadius: 10,
              offset: const Offset(0, 4),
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
                size: 22,
              ),
              Positioned(
                bottom: 2,
                right: 2,
                child: Container(
                  width: 11,
                  height: 11,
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

  // ── Mode 2: Ultra-Slim Single-Row Capsule (310x46) ──────────────────────────
  Widget _buildCapsuleMode(String youName, String friendName, bool isHost, bool isFriendJoined, double screenWidth) {
    final memberCount = widget.provider.totalParticipantsCount;
    final width = _getWidthForMode(CallPipMode.capsule, screenWidth);

    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.glassBorder, width: 1.1),
        boxShadow: [
          BoxShadow(
            color: ThemeProvider.isCurrentLight
                ? Colors.black.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.55),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          Icon(Icons.drag_indicator_rounded, color: AppColors.textMuted, size: 15),
          const SizedBox(width: 3),

          // Participants Count Pill
          InkWell(
            onTap: () => showWatchPartyParticipantsSheet(context, widget.provider),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: isFriendJoined
                    ? AppColors.success.withValues(alpha: 0.15)
                    : (ThemeProvider.isCurrentLight ? const Color(0xFFFEF3C7) : Colors.amber.withValues(alpha: 0.2)),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isFriendJoined ? AppColors.success.withValues(alpha: 0.4) : Colors.amber.withValues(alpha: 0.4),
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: isFriendJoined ? AppColors.success : Colors.amber,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Text(
                    "👥 $memberCount",
                    style: TextStyle(
                      color: isFriendJoined
                          ? AppColors.success
                          : (ThemeProvider.isCurrentLight ? const Color(0xFFB45309) : Colors.amberAccent),
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 5),

          // Names
          Expanded(
            child: Text(
              isFriendJoined ? "$youName & $friendName" : "$youName (Waiting...)",
              style: TextStyle(color: AppColors.textPrimary, fontSize: 10.5, fontWeight: FontWeight.w600),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ),
          const SizedBox(width: 4),

          // Mic (Push to Talk)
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
                  ? AppColors.success
                  : AppColors.textSecondary,
              tooltip: "Hold Mic",
              onTap: () {},
            ),
          ),
          const SizedBox(width: 3),

          // Speaker
          _buildIconButton(
            icon: widget.provider.isSpeakerOn ? Icons.volume_up_rounded : Icons.phone_in_talk_rounded,
            color: AppColors.primary,
            tooltip: "Speaker",
            onTap: () => AudioDeviceSelectorSheet.showAudioOutputSelector(context, widget.provider),
          ),
          const SizedBox(width: 3),

          // Camera Toggle
          _buildIconButton(
            icon: widget.provider.isVideoOff ? Icons.videocam_off_rounded : Icons.videocam_rounded,
            color: widget.provider.isVideoOff ? AppColors.textMuted : AppColors.primary,
            tooltip: "Camera",
            onTap: () {
              widget.provider.toggleCamera();
              if (widget.provider.isVideoOff) {
                _setMode(CallPipMode.medium);
              }
            },
          ),
          const SizedBox(width: 3),

          // Size Menu Button
          _buildSizeMenuButton(isCapsule: true),
          const SizedBox(width: 3),

          // Minimize to Bubble
          _buildIconButton(
            icon: Icons.minimize_rounded,
            color: AppColors.textSecondary,
            tooltip: "Bubble",
            onTap: () => _setMode(CallPipMode.bubble),
          ),
        ],
      ),
    );
  }

  // ── Mode 3, 4 & 5: Video & Voice Window (Small, Medium, Large) ─────────────
  Widget _buildGroupVideoMode({
    required String youName,
    required String friendName,
    required bool isHost,
    required bool isFriendJoined,
    required bool isVideoActive,
    required double width,
    required double videoHeight,
    required String modeLabel,
    required CallPipMode mode,
  }) {
    final participants = widget.provider.participants;
    final otherMembers = participants.where((p) => p.uid != widget.provider.currentUser?.uid).toList();

    return Container(
      width: width,
      padding: const EdgeInsets.fromLTRB(9, 8, 9, 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.glassBorder, width: 1.1),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.15),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: ThemeProvider.isCurrentLight
                ? Colors.black.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.65),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Header Row with Drag & Sizing System ────────────────────────
          GestureDetector(
            onDoubleTap: _cycleNextSize,
            child: Row(
              children: [
                Icon(Icons.drag_handle_rounded, color: AppColors.textMuted, size: 15),
                const SizedBox(width: 3),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          isVideoActive ? "Group Call" : "Voice Party",
                          style: TextStyle(color: AppColors.textPrimary, fontSize: 10.5, fontWeight: FontWeight.bold),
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
                          padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            "👥 ${widget.provider.totalParticipantsCount}",
                            style: TextStyle(color: AppColors.primary, fontSize: 9, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 3),

                // Systematic Size Selector (Chota Bada Selector)
                _buildSizeSelectorPills(modeLabel),
                const SizedBox(width: 3),

                // Grid vs Strip Switcher (for 3+ members)
                if (otherMembers.length > 1) ...[
                  InkWell(
                    onTap: () => setState(() => _isGrid = !_isGrid),
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      decoration: BoxDecoration(
                        color: _isGrid ? AppColors.primary.withValues(alpha: 0.25) : Colors.white10,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: _isGrid ? AppColors.primaryLight : Colors.white24, width: 0.7),
                      ),
                      child: Icon(
                        _isGrid ? Icons.grid_view_rounded : Icons.view_carousel_rounded,
                        color: _isGrid ? AppColors.primaryLight : Colors.white70,
                        size: 11,
                      ),
                    ),
                  ),
                  const SizedBox(width: 3),
                ],

                // Fullscreen Call Button
                if (widget.onToggleCallFullscreen != null) ...[
                  InkWell(
                    onTap: widget.onToggleCallFullscreen,
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.all(2.5),
                      decoration: BoxDecoration(
                        color: Colors.tealAccent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(Icons.fullscreen_rounded, color: Colors.tealAccent, size: 14),
                    ),
                  ),
                  const SizedBox(width: 3),
                ],

                // Minimize to Capsule
                InkWell(
                  onTap: () => _setMode(CallPipMode.capsule),
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.all(2.5),
                    child: Icon(Icons.remove_rounded, color: AppColors.textSecondary, size: 14),
                  ),
                ),
                const SizedBox(width: 2),

                // Close / Hide
                InkWell(
                  onTap: widget.onClose,
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.all(2.5),
                    child: Icon(Icons.close_rounded, color: AppColors.textSecondary, size: 14),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),

          // ── Video/Voice Cards Display ────────────────────────────────────
          if (otherMembers.length > 1)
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
                        const SizedBox(width: 6),
                        // Remote Members Cards
                        ...otherMembers.map((member) {
                          final renderer = widget.provider.callService.remoteRenderers[member.uid] ??
                              widget.provider.callService.remoteRenderer;
                          final hasVideo = !member.isVideoOff && renderer.srcObject != null && renderer.srcObject!.getVideoTracks().isNotEmpty;
                          final isSpeaking = member.isSpeaking || widget.provider.callService.speakingPeerUids.contains(member.uid);
                          return Padding(
                            padding: const EdgeInsets.only(right: 6.0),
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
                const SizedBox(width: 6),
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
          const SizedBox(height: 6),

          // ── Bottom Control Bar & Corner Resize Grip ───────────────────────
          Row(
            children: [
              // Controls
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    // Mic Control (Tap to Toggle Mute, Long-press to Hold Mic)
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        widget.provider.toggleMute();
                      },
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
                        icon: !widget.provider.isAudioMuted
                            ? Icons.mic_rounded
                            : Icons.mic_off_rounded,
                        label: !widget.provider.isAudioMuted
                            ? "Mic On"
                            : "Mic Off",
                        isActive: !widget.provider.isAudioMuted,
                        color: !widget.provider.isAudioMuted
                            ? const Color(0xFF25D366)
                            : const Color(0xFFEF4444),
                        onTap: () {
                          HapticFeedback.lightImpact();
                          widget.provider.toggleMute();
                        },
                      ),
                    ),
                    // Camera Toggle
                    _buildLargeControl(
                      icon: widget.provider.isVideoOff ? Icons.videocam_off_rounded : Icons.videocam_rounded,
                      label: widget.provider.isVideoOff ? "Cam On" : "Cam Off",
                      isActive: !widget.provider.isVideoOff,
                      color: Colors.tealAccent,
                      onTap: () => widget.provider.toggleCamera(),
                    ),
                    // Flip Camera (if active)
                    if (!widget.provider.isVideoOff)
                      _buildLargeControl(
                        icon: Icons.flip_camera_ios_rounded,
                        label: "Flip",
                        isActive: true,
                        color: Colors.amberAccent,
                        onTap: () => widget.provider.switchCamera(),
                      ),
                    // Speaker
                    _buildLargeControl(
                      icon: widget.provider.isSpeakerOn ? Icons.volume_up_rounded : Icons.phone_in_talk_rounded,
                      label: "Speaker",
                      isActive: widget.provider.isSpeakerOn,
                      color: Colors.blueAccent,
                      onTap: () => AudioDeviceSelectorSheet.showAudioOutputSelector(context, widget.provider),
                    ),
                  ],
                ),
              ),

              // Bottom-Right Corner Quick Resize Indicator (Tap to cycle size)
              InkWell(
                onTap: _cycleNextSize,
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(
                    Icons.aspect_ratio_rounded,
                    color: Colors.white54,
                    size: 14,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Systematic Sizing Pill Selector in Header: [ S | M | L ]
  Widget _buildSizeSelectorPills(String currentLabel) {
    return PopupMenuButton<CallPipMode>(
      tooltip: "Resize Mini Player",
      padding: EdgeInsets.zero,
      color: AppColors.surfaceLight,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: _setMode,
      itemBuilder: (context) => [
        _buildSizeMenuItem(CallPipMode.capsule, "Capsule (Slim Bar)", Icons.horizontal_rule_rounded, _mode == CallPipMode.capsule),
        _buildSizeMenuItem(CallPipMode.small, "Small (280px)", Icons.photo_size_select_small_rounded, _mode == CallPipMode.small),
        _buildSizeMenuItem(CallPipMode.medium, "Medium (330px)", Icons.crop_din_rounded, _mode == CallPipMode.medium),
        _buildSizeMenuItem(CallPipMode.large, "Large (365px)", Icons.photo_size_select_large_rounded, _mode == CallPipMode.large),
        _buildSizeMenuItem(CallPipMode.bubble, "Mini Bubble (64px)", Icons.circle_outlined, _mode == CallPipMode.bubble),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.amberAccent.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.4), width: 0.7),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.aspect_ratio_rounded, color: Colors.amberAccent, size: 11),
            const SizedBox(width: 2.5),
            Text(
              currentLabel,
              style: const TextStyle(color: Colors.amberAccent, fontSize: 8.5, fontWeight: FontWeight.bold),
            ),
            const Icon(Icons.arrow_drop_down_rounded, color: Colors.amberAccent, size: 13),
          ],
        ),
      ),
    );
  }

  PopupMenuItem<CallPipMode> _buildSizeMenuItem(CallPipMode mode, String title, IconData icon, bool isSelected) {
    return PopupMenuItem(
      value: mode,
      height: 38,
      child: Row(
        children: [
          Icon(icon, color: isSelected ? AppColors.primary : AppColors.textSecondary, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: isSelected ? AppColors.primary : AppColors.textPrimary,
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
          if (isSelected)
            Icon(Icons.check_rounded, color: AppColors.primary, size: 16),
        ],
      ),
    );
  }

  Widget _buildSizeMenuButton({required bool isCapsule}) {
    return PopupMenuButton<CallPipMode>(
      tooltip: "Resize",
      padding: EdgeInsets.zero,
      color: AppColors.surfaceLight,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: _setMode,
      itemBuilder: (context) => [
        _buildSizeMenuItem(CallPipMode.small, "Small", Icons.photo_size_select_small_rounded, _mode == CallPipMode.small),
        _buildSizeMenuItem(CallPipMode.medium, "Medium", Icons.crop_din_rounded, _mode == CallPipMode.medium),
        _buildSizeMenuItem(CallPipMode.large, "Large", Icons.photo_size_select_large_rounded, _mode == CallPipMode.large),
        _buildSizeMenuItem(CallPipMode.bubble, "Bubble", Icons.circle_outlined, _mode == CallPipMode.bubble),
      ],
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: Colors.amberAccent.withValues(alpha: 0.15),
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.open_in_full_rounded, color: Colors.amberAccent, size: 13),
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

    if (allCards.length == 3) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: allCards[0]),
              const SizedBox(width: 5),
              Expanded(child: allCards[1]),
            ],
          ),
          const SizedBox(height: 5),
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

    if (allCards.length == 4) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: allCards[0]),
              const SizedBox(width: 5),
              Expanded(child: allCards[1]),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(child: allCards[2]),
              const SizedBox(width: 5),
              Expanded(child: allCards[3]),
            ],
          ),
        ],
      );
    }

    return SizedBox(
      height: videoHeight * 1.5,
      child: GridView.builder(
        shrinkWrap: true,
        physics: const BouncingScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 5,
          crossAxisSpacing: 5,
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
      duration: const Duration(milliseconds: 180),
      height: height,
      decoration: BoxDecoration(
        color: Colors.black87,
        borderRadius: BorderRadius.circular(12),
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
                        radius: height > 100 ? 20 : 16,
                        backgroundColor: AppColors.primary,
                        backgroundImage: photoUrl.isNotEmpty ? NetworkImage(photoUrl) : null,
                        child: photoUrl.isEmpty
                            ? Text(
                                name.isNotEmpty ? name[0].toUpperCase() : 'U',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: height > 100 ? 14 : 11,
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
                              SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.5, color: Colors.white70)),
                              SizedBox(height: 4),
                              Text("Waiting...", style: TextStyle(color: Colors.white60, fontSize: 9.5)),
                            ],
                          )
                        : CircleAvatar(
                            radius: height > 100 ? 20 : 16,
                            backgroundColor: AppColors.primary,
                            backgroundImage: photoUrl.isNotEmpty ? NetworkImage(photoUrl) : null,
                            child: photoUrl.isEmpty
                                ? Text(
                                    name.isNotEmpty ? name[0].toUpperCase() : 'U',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: height > 100 ? 14 : 11,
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
              top: 4,
              left: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3.5, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text("👑 Host", style: TextStyle(color: Colors.amberAccent, fontSize: 7.5, fontWeight: FontWeight.bold)),
              ),
            ),
          // Name Tag at bottom
          Positioned(
            bottom: 3,
            left: 5,
            right: 20,
            child: Text(
              name,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                shadows: [Shadow(color: Colors.black, blurRadius: 4)],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // Mic Mute Status Badge
          Positioned(
            bottom: 3,
            right: 3,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: isMuted ? AppColors.danger : Colors.black45,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.mic_rounded,
                color: isMuted ? Colors.redAccent : AppColors.success,
                size: 9,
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
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: color, size: 13),
      ),
    );
  }

  Widget _buildLargeControl({
    required IconData icon,
    required String label,
    required bool isActive,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(6.5),
              decoration: BoxDecoration(
                color: isActive ? color.withValues(alpha: 0.2) : AppColors.surfaceLight,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isActive ? color.withValues(alpha: 0.5) : AppColors.glassBorder,
                  width: 0.8,
                ),
              ),
              child: Icon(icon, color: isActive ? color : AppColors.textSecondary, size: 14),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                color: isActive ? color : AppColors.textSecondary,
                fontSize: 8.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
