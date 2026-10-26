import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../models/watch_party_room_model.dart';
import '../../models/watch_party_participant_model.dart';
import '../../providers/watch_party_provider.dart';
import '../../providers/theme_provider.dart';
import '../../utils/constants.dart';
import '../../services/playback_settings_service.dart';
import 'widgets/sync_video_player_widget.dart';
import 'widgets/draggable_call_pip_widget.dart';
import 'widgets/draggable_mini_movie_pip_widget.dart';
import 'widgets/audio_device_selector_sheet.dart';
import 'widgets/watch_party_chat_widget.dart';
import 'widgets/watch_party_participants_sheet.dart';
import 'widgets/watch_party_change_video_sheet.dart';
import 'widgets/watch_party_invite_sheet.dart';
import 'widgets/safe_rtc_video_view.dart';

class WatchPartyRoomScreen extends StatefulWidget {
  const WatchPartyRoomScreen({super.key});

  @override
  State<WatchPartyRoomScreen> createState() => _WatchPartyRoomScreenState();
}

class _WatchPartyRoomScreenState extends State<WatchPartyRoomScreen> {
  bool _isCallPipVisible = false;
  bool _isFullscreen = false;
  bool _isCallFullscreen = false;
  bool _showFullscreenChat = false;
  bool _showFullscreenControls = true;
  bool _isLeaving = false;
  int _desktopSidebarTab = 0;

  @override
  void initState() {
    super.initState();
    try {
      WakelockPlus.enable();
    } catch (_) {}
    try {
      PlaybackSettingsService.enforceMediaAudioMode();
    } catch (_) {}
  }

  @override
  void dispose() {
    try {
      WakelockPlus.disable();
    } catch (_) {}
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      try {
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
        ]);
        SystemChrome.setEnabledSystemUIMode(
          SystemUiMode.manual,
          overlays: SystemUiOverlay.values,
        );
      } catch (_) {}
    }
    super.dispose();
  }

  void _toggleFullscreen() {
    setState(() {
      _isFullscreen = !_isFullscreen;
      if (_isFullscreen) {
        _isCallFullscreen = false;
      }
    });

    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      try {
        if (_isFullscreen) {
          SystemChrome.setPreferredOrientations([
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ]);
          SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
        } else {
          SystemChrome.setPreferredOrientations([
            DeviceOrientation.portraitUp,
            DeviceOrientation.portraitDown,
          ]);
          SystemChrome.setEnabledSystemUIMode(
            SystemUiMode.manual,
            overlays: SystemUiOverlay.values,
          );
        }
      } catch (_) {}
    }
  }

  void _showExitDialog(BuildContext context, WatchPartyProvider provider) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          provider.isHost ? 'End Watch Party?' : 'Leave Room?',
          style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
        ),
        content: Text(
          provider.isHost
              ? 'Ending the party will close the room for all friends and end the live stream call.'
              : 'Are you sure you want to leave this Watch Party room?',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Cancel', style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              if (!_isLeaving) {
                _isLeaving = true;
                provider.leaveRoom();
                if (mounted && Navigator.canPop(context)) {
                  Navigator.of(context).pop();
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text(
              provider.isHost ? 'End Party' : 'Leave',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _showChangeVideoDialog(BuildContext context, WatchPartyProvider provider) {
    showWatchPartyChangeVideoSheet(context, provider);
  }

  @override
  Widget build(BuildContext context) {
    final partyProvider = context.watch<WatchPartyProvider>();
    final room = partyProvider.currentRoom;

    if (partyProvider.wasKicked) {
      if (!_isLeaving) {
        _isLeaving = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && Navigator.canPop(context)) {
            Navigator.of(context).pop();
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text("🚫 You were removed from the party by the host."),
                backgroundColor: Colors.redAccent,
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
        });
      }
      return const SizedBox.shrink();
    }

    if (room == null || room.status == 'ended') {
      if (!_isLeaving) {
        _isLeaving = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && Navigator.canPop(context)) {
            Navigator.of(context).pop();
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text("🎬 Watch Party has ended."),
                backgroundColor: Colors.indigo,
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
        });
      }
      return const SizedBox.shrink();
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          if (_isCallFullscreen) {
            setState(() => _isCallFullscreen = false);
          } else if (_isFullscreen) {
            _toggleFullscreen();
          } else {
            _showExitDialog(context, partyProvider);
          }
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        resizeToAvoidBottomInset: true,
        appBar: (_isFullscreen || _isCallFullscreen) ? null : _buildAppBar(context, partyProvider, room),
        body: SafeArea(
          top: !_isFullscreen,
          bottom: !_isFullscreen,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = !kIsWeb && Platform.isWindows;
              final isDesktopTheater = isDesktop || constraints.maxWidth >= 750;
              final isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;

              return Stack(
                children: [
                  if (_isCallFullscreen)
                    _buildCallFullscreenLayout(partyProvider, room)
                  else if (_isFullscreen)
                    _buildFullscreenLayout(partyProvider, room)
                  else if (isDesktopTheater)
                    _buildDesktopTheaterLayout(partyProvider, room)
                  else
                    _buildPortraitLayout(partyProvider, room),

                  if (!_isCallFullscreen && _isCallPipVisible && !isKeyboardOpen)
                    DraggableCallPipWidget(
                      key: const ValueKey('party_draggable_call_pip'),
                      provider: partyProvider,
                      room: room,
                      onClose: () => setState(() => _isCallPipVisible = false),
                      onToggleCallFullscreen: () => setState(() {
                        _isCallFullscreen = true;
                        if (_isFullscreen) {
                          _toggleFullscreen();
                        }
                      }),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  // ── Desktop Theater Layout (PC / Wide Screen) ──────────────────────────────
  Widget _buildDesktopTheaterLayout(WatchPartyProvider partyProvider, WatchPartyRoomModel room) {
    return Row(
      children: [
        // 1. Left Main Stage: Bounded Video Player + Controls
        Expanded(
          child: Column(
            children: [
              // Main Video Canvas
              Expanded(
                child: Container(
                  color: Colors.black,
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.black,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white12),
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black87,
                              blurRadius: 24,
                              offset: Offset(0, 6),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: SyncVideoPlayerWidget(
                          provider: partyProvider,
                          room: room,
                          onToggleFullscreen: _toggleFullscreen,
                          isFullscreen: false,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Bottom Desktop Strip: Title, Sync Badge & Controls
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: const BoxDecoration(
                  color: Color(0xFF11141D),
                  border: Border(top: BorderSide(color: Colors.white10)),
                ),
                child: Row(
                  children: [
                    // Video Title & Lockstep Sync Indicator
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            room.videoTitle.isNotEmpty ? room.videoTitle : 'Live Synced Stream',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: room.isPlaying ? AppColors.success : Colors.amberAccent,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                room.isPlaying ? "Synced • Live Playing" : "Synced • Paused",
                                style: TextStyle(
                                  color: room.isPlaying ? AppColors.success : Colors.amberAccent,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  "• ${partyProvider.syncStatusText}",
                                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Change Video Button (Host & Permitted Controllers)
                    if (partyProvider.canControlPlayback) ...[
                      ElevatedButton.icon(
                        onPressed: () => _showChangeVideoDialog(context, partyProvider),
                        icon: const Icon(Icons.video_library_rounded, size: 14),
                        label: const Text("Change Video", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],

                    // Fullscreen Toggle Button
                    IconButton(
                      onPressed: _toggleFullscreen,
                      icon: const Icon(Icons.fullscreen_rounded, color: Colors.white70),
                      tooltip: "Fullscreen",
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // 2. Right Sidebar: Structured Chat & Live Room Participants
        Container(
          width: 360,
          decoration: const BoxDecoration(
            color: Color(0xFF0F1118),
            border: Border(left: BorderSide(color: Colors.white10)),
          ),
          child: Column(
            children: [
              // Sidebar Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: const BoxDecoration(
                  color: Color(0xFF151822),
                  border: Border(bottom: BorderSide(color: Colors.white10)),
                ),
                child: Row(
                  children: [
                    // Room Code with Copy
                    InkWell(
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: room.roomCode));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Room Code #${room.roomCode} copied to clipboard!')),
                        );
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.copy_rounded, size: 12, color: AppColors.primaryLight),
                            const SizedBox(width: 4),
                            Text(
                              "#${room.roomCode}",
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
                    ),
                    const Spacer(),

                    // Participants count
                    InkWell(
                      onTap: () => showWatchPartyParticipantsSheet(context, partyProvider),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.people_rounded, size: 13, color: AppColors.primaryLight),
                            const SizedBox(width: 4),
                            Text(
                              "${partyProvider.totalParticipantsCount} Joined",
                              style: TextStyle(
                                color: AppColors.primaryLight,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Tab Switcher: Chat vs Live Room
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => setState(() => _desktopSidebarTab = 0),
                        borderRadius: BorderRadius.circular(9),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          decoration: BoxDecoration(
                            color: _desktopSidebarTab == 0 ? AppColors.primary : Colors.transparent,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          alignment: Alignment.center,
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.chat_bubble_rounded, color: Colors.white, size: 13),
                              SizedBox(width: 5),
                              Text("Live Chat", style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: InkWell(
                        onTap: () => setState(() => _desktopSidebarTab = 1),
                        borderRadius: BorderRadius.circular(9),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          decoration: BoxDecoration(
                            color: _desktopSidebarTab == 1 ? AppColors.primary : Colors.transparent,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          alignment: Alignment.center,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.videocam_rounded, color: Colors.white, size: 14),
                              const SizedBox(width: 5),
                              Text("Call (${partyProvider.participants.length})", style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Sidebar Body
              Expanded(
                child: _desktopSidebarTab == 0
                    ? WatchPartyChatWidget(provider: partyProvider)
                    : _buildDesktopCallPanel(partyProvider, room),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Desktop Live Call Mesh Panel ───────────────────────────────────────────
  Widget _buildDesktopCallPanel(WatchPartyProvider partyProvider, WatchPartyRoomModel room) {
    final participants = partyProvider.participants;
    final you = partyProvider.currentUser;

    return Column(
      children: [
        // Quick Action Bar: Mic, Camera, Push-to-Talk, Float PiP
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFF181C28),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              // Mic Button (Hold to Talk, Release to Mute)
              Listener(
                onPointerDown: (_) {
                  HapticFeedback.mediumImpact();
                  partyProvider.setPushToTalkActive(true);
                },
                onPointerUp: (_) {
                  HapticFeedback.lightImpact();
                  partyProvider.setPushToTalkActive(false);
                },
                onPointerCancel: (_) {
                  partyProvider.setPushToTalkActive(false);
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
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color: !partyProvider.isAudioMuted
                        ? const Color(0xFF25D366).withValues(alpha: 0.25)
                        : Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: !partyProvider.isAudioMuted
                          ? const Color(0xFF25D366)
                          : Colors.white24,
                      width: !partyProvider.isAudioMuted ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        !partyProvider.isAudioMuted
                            ? Icons.mic_rounded
                            : Icons.mic_off_rounded,
                        size: 15,
                        color: !partyProvider.isAudioMuted
                            ? const Color(0xFF25D366)
                            : const Color(0xFFEF4444),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        !partyProvider.isAudioMuted
                            ? (partyProvider.isPushToTalkTalking ? "Speaking..." : "Mic ON 🎙️")
                            : "Mic OFF 🔇",
                        style: TextStyle(
                          color: !partyProvider.isAudioMuted
                              ? const Color(0xFF25D366)
                              : Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
              // Camera Toggle
              IconButton(
                onPressed: () => partyProvider.toggleCamera(),
                icon: Icon(
                  partyProvider.isVideoOff ? Icons.videocam_off_rounded : Icons.videocam_rounded,
                  color: partyProvider.isVideoOff ? AppColors.danger : Colors.tealAccent,
                  size: 20,
                ),
                tooltip: partyProvider.isVideoOff ? "Turn On Camera" : "Turn Off Camera",
              ),
              // Re-open Floating PiP Button
              IconButton(
                onPressed: () => setState(() => _isCallPipVisible = true),
                icon: const Icon(Icons.picture_in_picture_alt_rounded, color: Colors.amberAccent, size: 18),
                tooltip: "Pop-out Video Call Box",
              ),
            ],
          ),
        ),

        // Voice & Camera Status Card Banner
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF141722),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  partyProvider.isVideoOff ? Icons.mic_rounded : Icons.videocam_rounded,
                  color: AppColors.primaryLight,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      partyProvider.isVideoOff ? "Voice Call Active" : "Video Call Active",
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _isCallPipVisible ? "Floating Video Window is open" : "Floating Video Window is minimized",
                      style: const TextStyle(color: Colors.white54, fontSize: 10),
                    ),
                  ],
                ),
              ),
              if (!_isCallPipVisible)
                ElevatedButton.icon(
                  onPressed: () => setState(() => _isCallPipVisible = true),
                  icon: const Icon(Icons.picture_in_picture_alt_rounded, size: 13),
                  label: const Text("Show", style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
            ],
          ),
        ),

        // Participants List Header
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(
            children: [
              const Text("ROOM MEMBERS", style: TextStyle(color: Colors.white54, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
              const Spacer(),
              Text("${participants.length} Online", style: TextStyle(color: AppColors.primaryLight, fontSize: 10, fontWeight: FontWeight.bold)),
            ],
          ),
        ),

        // Participants List
        Expanded(
          child: participants.isEmpty
              ? const Center(child: Text("No members in room yet", style: TextStyle(color: Colors.white54, fontSize: 12)))
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  itemCount: participants.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final p = participants[index];
                    final isSelf = p.uid == you?.uid;

                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF141722),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 14,
                            backgroundColor: p.role == 'host' ? Colors.amber.shade700 : AppColors.primary,
                            child: Text(
                              p.displayName.isNotEmpty ? p.displayName[0].toUpperCase() : 'U',
                              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      isSelf ? "${p.displayName} (You)" : p.displayName,
                                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    if (p.role == 'host') ...[
                                      const SizedBox(width: 4),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                        decoration: BoxDecoration(
                                          color: Colors.amber.withValues(alpha: 0.2),
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: const Text("HOST", style: TextStyle(color: Colors.amberAccent, fontSize: 8, fontWeight: FontWeight.bold)),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  p.isMuted ? "Mic Muted" : "Active / Listening",
                                  style: TextStyle(
                                    color: p.isMuted ? Colors.white38 : AppColors.success,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            p.isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                            size: 16,
                            color: p.isMuted ? AppColors.danger : AppColors.success,
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            p.isVideoOff ? Icons.videocam_off_rounded : Icons.videocam_rounded,
                            size: 16,
                            color: p.isVideoOff ? Colors.white30 : Colors.tealAccent,
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ── Portrait Layout (Mobile) ───────────────────────────────────────────────
  Widget _buildPortraitLayout(WatchPartyProvider partyProvider, WatchPartyRoomModel room) {
    final isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    final screenH = MediaQuery.of(context).size.height;

    return Column(
      children: [
        // 1. Synced Video Player Canvas (16:9 constrained)
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 14,
            vertical: isKeyboardOpen ? 2 : 4,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: isKeyboardOpen
                  ? (screenH * 0.25).clamp(120.0, 200.0)
                  : (screenH * 0.38).clamp(160.0, 340.0),
            ),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: SyncVideoPlayerWidget(
                key: const ValueKey('party_portrait_sync_video_player'),
                provider: partyProvider,
                room: room,
                onToggleFullscreen: _toggleFullscreen,
                isFullscreen: false,
              ),
            ),
          ),
        ),

        // 2. Structured Stream Info & Voice Control Card
        Visibility(
          visible: !isKeyboardOpen,
          maintainState: true,
          maintainAnimation: true,
          maintainSize: false,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.glassBorder),
              boxShadow: [
                BoxShadow(
                  color: ThemeProvider.isCurrentLight
                      ? Colors.black.withValues(alpha: 0.04)
                      : Colors.black.withValues(alpha: 0.25),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Upper Row: Title, Playback status, Change Video
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: room.isPlaying ? AppColors.success : AppColors.warning,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            room.videoTitle.isNotEmpty ? room.videoTitle : 'Live Synced Stream',
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 1),
                          Text(
                            room.isPlaying ? "Synced • Live Playing" : "Synced • Paused",
                            style: TextStyle(
                              color: room.isPlaying ? AppColors.success : AppColors.warning,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (partyProvider.canControlPlayback) ...[
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: () => _showChangeVideoDialog(context, partyProvider),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppColors.primary.withValues(alpha: 0.3),
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.video_library_rounded,
                                size: 12,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Change',
                                style: TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),

                const SizedBox(height: 6),
                Divider(height: 1, thickness: 0.6, color: AppColors.glassBorder),
                const SizedBox(height: 6),

                // Lower Row: Quick Voice Strip (Participants, Status, Mic, Speaker, Cam, PiP)
                Row(
                  children: [
                    InkWell(
                      onTap: () => showWatchPartyParticipantsSheet(context, partyProvider),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: partyProvider.participants.length > 1
                              ? AppColors.success.withValues(alpha: 0.15)
                              : (ThemeProvider.isCurrentLight
                                  ? const Color(0xFFFEF3C7)
                                  : Colors.amber.withValues(alpha: 0.2)),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: partyProvider.participants.length > 1
                                ? AppColors.success.withValues(alpha: 0.4)
                                : Colors.amber.withValues(alpha: 0.4),
                            width: 0.7,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.people_alt_rounded,
                              size: 11,
                              color: partyProvider.participants.length > 1
                                  ? AppColors.success
                                  : (ThemeProvider.isCurrentLight ? const Color(0xFFB45309) : Colors.amberAccent),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              "${partyProvider.totalParticipantsCount}",
                              style: TextStyle(
                                color: partyProvider.participants.length > 1
                                    ? AppColors.success
                                    : (ThemeProvider.isCurrentLight ? const Color(0xFFB45309) : Colors.amberAccent),
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    Expanded(
                      child: Text(
                        partyProvider.activeSpeakerName != null
                            ? "${partyProvider.activeSpeakerName} is speaking..."
                            : (!partyProvider.isAudioMuted ? "Mic Active 🎙️" : "Mic Muted 🔇"),
                        style: TextStyle(
                          color: !partyProvider.isAudioMuted ? AppColors.success : AppColors.textMuted,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),

                    // Mic Quick Button (Hold to Speak, Release to Mute)
                    Listener(
                      onPointerDown: (_) {
                        HapticFeedback.mediumImpact();
                        partyProvider.setPushToTalkActive(true);
                      },
                      onPointerUp: (_) {
                        HapticFeedback.lightImpact();
                        partyProvider.setPushToTalkActive(false);
                      },
                      onPointerCancel: (_) {
                        partyProvider.setPushToTalkActive(false);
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
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: !partyProvider.isAudioMuted
                                ? AppColors.success.withValues(alpha: 0.25)
                                : AppColors.surfaceLight,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: !partyProvider.isAudioMuted ? AppColors.success : AppColors.glassBorder,
                              width: !partyProvider.isAudioMuted ? 1.4 : 0.8,
                            ),
                            boxShadow: !partyProvider.isAudioMuted
                                ? [
                                    BoxShadow(
                                      color: AppColors.success.withValues(alpha: 0.3),
                                      blurRadius: 6,
                                    ),
                                  ]
                                : null,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                !partyProvider.isAudioMuted ? Icons.mic_rounded : Icons.mic_off_rounded,
                                size: 13,
                                color: !partyProvider.isAudioMuted ? AppColors.success : AppColors.danger,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                !partyProvider.isAudioMuted ? "HOLD: ON" : "HOLD TO TALK",
                                style: TextStyle(
                                  color: !partyProvider.isAudioMuted ? AppColors.success : AppColors.textSecondary,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),

                    // Speaker Button
                    InkWell(
                      onTap: () => AudioDeviceSelectorSheet.showAudioOutputSelector(context, partyProvider),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceLight,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.glassBorder, width: 0.8),
                        ),
                        child: Icon(
                          partyProvider.isSpeakerOn ? Icons.volume_up_rounded : Icons.phone_in_talk_rounded,
                          size: 13,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),

                    // Camera Toggle Button
                    InkWell(
                      onTap: () {
                        partyProvider.toggleCamera();
                        if (partyProvider.isVideoOff) {
                          setState(() => _isCallPipVisible = true);
                        }
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: !partyProvider.isVideoOff
                              ? AppColors.primary.withValues(alpha: 0.2)
                              : AppColors.surfaceLight,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: !partyProvider.isVideoOff ? AppColors.primary : AppColors.glassBorder,
                            width: 0.8,
                          ),
                        ),
                        child: Icon(
                          partyProvider.isVideoOff ? Icons.videocam_off_rounded : Icons.videocam_rounded,
                          size: 13,
                          color: partyProvider.isVideoOff ? AppColors.textMuted : AppColors.primary,
                        ),
                      ),
                    ),

                    // Pop-out Floating Call Box Button
                    const SizedBox(width: 5),
                    InkWell(
                      onTap: () => setState(() => _isCallPipVisible = !_isCallPipVisible),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: _isCallPipVisible ? AppColors.primary.withValues(alpha: 0.2) : AppColors.surfaceLight,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: _isCallPipVisible ? AppColors.primary : AppColors.glassBorder,
                            width: 0.8,
                          ),
                        ),
                        child: Icon(
                          Icons.picture_in_picture_alt_rounded,
                          size: 13,
                          color: _isCallPipVisible ? AppColors.primary : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 2),

        // 3. Integrated Realtime Live Chat & Reactions (Stable Keyed Node)
        Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 14,
              vertical: isKeyboardOpen ? 2 : 4,
            ),
            child: WatchPartyChatWidget(
              key: const ValueKey('party_live_chat_widget_main'),
              provider: partyProvider,
            ),
          ),
        ),
      ],
    );
  }

  // ── Fullscreen Movie Layout ────────────────────────────────────────────────
  Widget _buildFullscreenLayout(WatchPartyProvider partyProvider, WatchPartyRoomModel room) {
    return Stack(
      children: [
        Positioned.fill(
          child: SyncVideoPlayerWidget(
            provider: partyProvider,
            room: room,
            onToggleFullscreen: _toggleFullscreen,
            isFullscreen: true,
            onToggleChat: () => setState(() => _showFullscreenChat = !_showFullscreenChat),
            isChatOpen: _showFullscreenChat,
            onControlsVisibilityChanged: (visible) {
              if (mounted) setState(() => _showFullscreenControls = visible);
            },
          ),
        ),

        if (_showFullscreenChat) ...[
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _showFullscreenChat = false),
              child: Container(
                color: Colors.black45,
              ),
            ),
          ),
          Positioned(
            top: 50,
            right: 16,
            bottom: 30,
            width: (MediaQuery.of(context).size.width - 32).clamp(280.0, 360.0),
            child: WatchPartyChatWidget(
              provider: partyProvider,
              onClose: () => setState(() => _showFullscreenChat = false),
            ),
          ),
        ],

        // Call PiP Re-open button if hidden
        if (!_isCallPipVisible)
          Positioned(
            top: 16,
            right: 16,
            child: AnimatedOpacity(
              opacity: _showFullscreenControls ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 220),
              child: IgnorePointer(
                ignoring: !_showFullscreenControls,
                child: InkWell(
                  onTap: () => setState(() => _isCallPipVisible = true),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white24),
                    ),
                    child: const Icon(Icons.phone_in_talk_rounded, color: Colors.tealAccent, size: 16),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  // ── Fullscreen Live Video Call Layout (With Mini Movie PiP) ─────────────────
  Widget _buildCallFullscreenLayout(WatchPartyProvider partyProvider, WatchPartyRoomModel room) {
    final isHost = partyProvider.isHost;
    final youName = isHost ? room.hostName : (room.guestName ?? 'You');
    final friendName = isHost ? (room.guestName ?? 'Waiting for Friend...') : room.hostName;
    final isFriendJoined = room.guestId != null || partyProvider.participants.length > 1;

    final participants = partyProvider.participants;
    final otherMembers = participants.where((p) => p.uid != partyProvider.currentUser?.uid).toList();

    return Stack(
      children: [
        Positioned.fill(
          child: Container(
            color: const Color(0xFF0A0F1D),
            child: Column(
              children: [
                // Top Systematic Header Row
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                  decoration: BoxDecoration(
                    color: AppColors.surface.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Row(
                    children: [
                      // Back to Movie Button
                      InkWell(
                        onTap: () => setState(() => _isCallFullscreen = false),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.arrow_back_rounded, color: Colors.white, size: 14),
                              SizedBox(width: 4),
                              Text("Movie View", style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ),
                      const Spacer(),

                      // Members List Button
                      InkWell(
                        onTap: () => showWatchPartyParticipantsSheet(context, partyProvider),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.35)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.people_rounded, size: 13, color: AppColors.primaryLight),
                              const SizedBox(width: 3),
                              Text(
                                "👥 ${partyProvider.totalParticipantsCount}",
                                style: TextStyle(color: AppColors.primaryLight, fontWeight: FontWeight.bold, fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),

                      // Room Code Badge
                      InkWell(
                        onTap: () => WatchPartyInviteSheet.show(context, provider: partyProvider, room: room),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.35)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                "Code: ${room.roomCode}",
                                style: TextStyle(color: AppColors.primaryLight, fontWeight: FontWeight.bold, fontSize: 11),
                              ),
                              const SizedBox(width: 4),
                              Icon(Icons.share_rounded, color: AppColors.primaryLight, size: 11),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),

                      // Chat Drawer Toggle
                      InkWell(
                        onTap: () => setState(() => _showFullscreenChat = !_showFullscreenChat),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                          decoration: BoxDecoration(
                            color: _showFullscreenChat
                                ? AppColors.primary.withValues(alpha: 0.3)
                                : Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _showFullscreenChat ? AppColors.primaryLight : Colors.white12,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _showFullscreenChat ? "Hide" : "Chat",
                                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Center Stage: Dynamic Adaptive Multi-Member Grid
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    child: _buildAdaptiveCallFullscreenGrid(
                      partyProvider: partyProvider,
                      room: room,
                      youName: youName,
                      friendName: friendName,
                      isFriendJoined: isFriendJoined,
                      otherMembers: otherMembers,
                      isHost: isHost,
                    ),
                  ),
                ),

                // Bottom Call Controller Bar
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  margin: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  decoration: BoxDecoration(
                    color: AppColors.surface.withValues(alpha: 0.95),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.35)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.5),
                        blurRadius: 20,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Listener(
                        onPointerDown: (_) {
                          HapticFeedback.mediumImpact();
                          partyProvider.setPushToTalkActive(true);
                        },
                        onPointerUp: (_) {
                          HapticFeedback.lightImpact();
                          partyProvider.setPushToTalkActive(false);
                        },
                        onPointerCancel: (_) {
                          partyProvider.setPushToTalkActive(false);
                        },
                        child: _buildCallActionCircle(
                          icon: Icons.mic_rounded,
                          label: partyProvider.isPushToTalkTalking
                              ? "Speaking..."
                              : "Hold to Talk",
                          isActive: partyProvider.isPushToTalkTalking,
                          color: partyProvider.isPushToTalkTalking
                              ? Colors.greenAccent
                              : Colors.tealAccent,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text("🎙️ Press & Hold to speak (Walkie-Talkie)"),
                                duration: Duration(milliseconds: 800),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                          onLongPress: () => AudioDeviceSelectorSheet.showAudioInputSelector(context, partyProvider),
                        ),
                      ),
                      _buildCallActionCircle(
                        icon: partyProvider.isVideoOff ? Icons.videocam_off_rounded : Icons.videocam_rounded,
                        label: partyProvider.isVideoOff ? "Cam On" : "Cam Off",
                        isActive: !partyProvider.isVideoOff,
                        color: Colors.tealAccent,
                        onTap: () => partyProvider.toggleCamera(),
                      ),
                      if (!partyProvider.isVideoOff)
                        _buildCallActionCircle(
                          icon: Icons.flip_camera_ios_rounded,
                          label: "Flip",
                          isActive: true,
                          color: Colors.amberAccent,
                          onTap: () => partyProvider.switchCamera(),
                        ),
                      _buildCallActionCircle(
                        icon: partyProvider.isSpeakerOn ? Icons.volume_up_rounded : Icons.phone_in_talk_rounded,
                        label: "Speaker",
                        isActive: partyProvider.isSpeakerOn,
                        color: Colors.blueAccent,
                        onTap: () => AudioDeviceSelectorSheet.showAudioOutputSelector(context, partyProvider),
                        onLongPress: () => AudioDeviceSelectorSheet.showAudioOutputSelector(context, partyProvider),
                      ),
                      _buildCallActionCircle(
                        icon: Icons.people_rounded,
                        label: "Members",
                        isActive: true,
                        color: AppColors.primaryLight,
                        onTap: () => showWatchPartyParticipantsSheet(context, partyProvider),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // Draggable Mini Floating Movie PiP Widget
        DraggableMiniMoviePipWidget(
          provider: partyProvider,
          room: room,
          onExpandMovie: () => setState(() => _isCallFullscreen = false),
        ),

        // Fullscreen Chat Drawer Overlay
        if (_showFullscreenChat) ...[
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _showFullscreenChat = false),
              child: Container(
                color: Colors.black45,
              ),
            ),
          ),
          Positioned(
            top: 50,
            right: 16,
            bottom: 85,
            width: (MediaQuery.of(context).size.width - 32).clamp(280.0, 360.0),
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A).withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.4), width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.6),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    color: Colors.black38,
                    child: Row(
                      children: [
                        Icon(Icons.chat_bubble_rounded, color: AppColors.primaryLight, size: 16),
                        const SizedBox(width: 8),
                        const Text(
                          "Live Party Chat 💬",
                          style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                        ),
                        const Spacer(),
                        InkWell(
                          onTap: () => setState(() => _showFullscreenChat = false),
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                              color: Colors.white12,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.close_rounded, color: Colors.white, size: 16),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: WatchPartyChatWidget(provider: partyProvider),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  // ── Adaptive Multi-User Video Grid ──────────────────────────────────────────
  Widget _buildAdaptiveCallFullscreenGrid({
    required WatchPartyProvider partyProvider,
    required WatchPartyRoomModel room,
    required String youName,
    required String friendName,
    required bool isFriendJoined,
    required List<WatchPartyParticipantModel> otherMembers,
    required bool isHost,
  }) {
    Widget buildLocalCard() {
      final isSpeaking = !partyProvider.isAudioMuted &&
          (partyProvider.callService.isLocalSpeaking || partyProvider.isPushToTalkTalking);
      return _buildFullscreenVideoCard(
        name: "$youName (You)",
        photoUrl: partyProvider.currentUser?.photoUrl ?? '',
        renderer: partyProvider.callService.localRenderer,
        isLocal: true,
        isVideoOff: partyProvider.isVideoOff,
        isMuted: partyProvider.isAudioMuted,
        isSpeaking: isSpeaking,
        isWaiting: false,
        isHost: isHost,
      );
    }

    Widget buildMemberCard(WatchPartyParticipantModel member) {
      final renderer = partyProvider.callService.remoteRenderers[member.uid] ??
          partyProvider.callService.remoteRenderer;
      final hasVideo = !member.isVideoOff &&
          renderer.srcObject != null &&
          renderer.srcObject!.getVideoTracks().isNotEmpty;
      final isSpeaking = member.isSpeaking ||
          partyProvider.callService.speakingPeerUids.contains(member.uid);

      return _buildFullscreenVideoCard(
        name: member.displayName,
        photoUrl: member.photoUrl,
        renderer: renderer,
        isLocal: false,
        isVideoOff: !hasVideo,
        isMuted: member.isMuted,
        isSpeaking: isSpeaking,
        isWaiting: false,
        isHost: member.isHost,
      );
    }

    // 1. Single User Waiting State
    if (otherMembers.isEmpty) {
      if (!isFriendJoined) {
        return Stack(
          children: [
            Positioned.fill(child: buildLocalCard()),
            Positioned(
              left: 20,
              right: 20,
              bottom: 24,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.35)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.5),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.tealAccent),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            "Waiting for friends to join...",
                            style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            "Share Room Code #${room.roomCode} with friends",
                            style: const TextStyle(color: Colors.white70, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: room.roomCode));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Room Code #${room.roomCode} copied!')),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 13, color: Colors.white),
                      label: const Text("Copy", style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      }

      // Guest is registered in 2-person room model
      final renderer = partyProvider.callService.remoteRenderer;
      final hasVideo = renderer.srcObject != null &&
          renderer.srcObject!.getVideoTracks().isNotEmpty;
      return Column(
        children: [
          Expanded(
            child: _buildFullscreenVideoCard(
              name: friendName,
              photoUrl: '',
              renderer: renderer,
              isLocal: false,
              isVideoOff: !hasVideo,
              isMuted: false,
              isSpeaking: false,
              isWaiting: false,
              isHost: !isHost,
            ),
          ),
          const SizedBox(height: 8),
          Expanded(child: buildLocalCard()),
        ],
      );
    }

    // 2. Dual Participants (2 Total: You + 1 Friend)
    if (otherMembers.length == 1) {
      return Column(
        children: [
          Expanded(child: buildMemberCard(otherMembers.first)),
          const SizedBox(height: 8),
          Expanded(child: buildLocalCard()),
        ],
      );
    }

    // 3. Triple Participants (3 Total: You + 2 Friends) -> 2 Top + 1 Bottom
    if (otherMembers.length == 2) {
      return Column(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(child: buildLocalCard()),
                const SizedBox(width: 8),
                Expanded(child: buildMemberCard(otherMembers[0])),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: buildMemberCard(otherMembers[1]),
          ),
        ],
      );
    }

    // 4. Quad Participants (4 Total: You + 3 Friends) -> 2x2 Balanced Grid
    if (otherMembers.length == 3) {
      return Column(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(child: buildLocalCard()),
                const SizedBox(width: 8),
                Expanded(child: buildMemberCard(otherMembers[0])),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Row(
              children: [
                Expanded(child: buildMemberCard(otherMembers[1])),
                const SizedBox(width: 8),
                Expanded(child: buildMemberCard(otherMembers[2])),
              ],
            ),
          ),
        ],
      );
    }

    // 5. 5+ Participants -> Systematic 2-Column Grid
    return GridView.builder(
      physics: const BouncingScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.05,
      ),
      itemCount: 1 + otherMembers.length,
      itemBuilder: (context, index) {
        if (index == 0) {
          return buildLocalCard();
        }
        return buildMemberCard(otherMembers[index - 1]);
      },
    );
  }

  // ── Modern High-End Video & Voice Card ──────────────────────────────────────
  Widget _buildFullscreenVideoCard({
    required String name,
    String photoUrl = '',
    required RTCVideoRenderer renderer,
    required bool isLocal,
    required bool isVideoOff,
    required bool isMuted,
    required bool isWaiting,
    bool isSpeaking = false,
    bool isHost = false,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: const Color(0xFF141A29),
        borderRadius: BorderRadius.circular(22),
        border: isSpeaking
            ? Border.all(color: const Color(0xFF10B981), width: 2.2)
            : Border.all(color: Colors.white12, width: 1.2),
        boxShadow: isSpeaking
            ? [
                BoxShadow(
                  color: const Color(0xFF10B981).withValues(alpha: 0.35),
                  blurRadius: 18,
                  spreadRadius: 2,
                ),
              ]
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // Video Canvas or Avatar/Waiting View
          Positioned.fill(
            child: (!isVideoOff && renderer.srcObject != null && !isWaiting)
                ? SafeRTCVideoView(
                    renderer: renderer,
                    mirror: isLocal,
                    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                    fallback: Center(
                      child: _buildAvatarView(name: name, photoUrl: photoUrl, isSpeaking: isSpeaking),
                    ),
                  )
                : Center(
                    child: isWaiting
                        ? const Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 28,
                                height: 28,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white70),
                              ),
                              SizedBox(height: 10),
                              Text(
                                "Waiting for friends to join...",
                                style: TextStyle(color: Colors.white70, fontSize: 12),
                              ),
                            ],
                          )
                        : _buildAvatarView(name: name, photoUrl: photoUrl, isSpeaking: isSpeaking),
                  ),
          ),

          // Host Badge (Top Left)
          if (isHost)
            Positioned(
              top: 10,
              left: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.5)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text("👑", style: TextStyle(fontSize: 10)),
                    SizedBox(width: 3),
                    Text(
                      "Host",
                      style: TextStyle(color: Colors.amberAccent, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),

          // Speaking Pill Indicator (Top Right)
          if (isSpeaking)
            Positioned(
              top: 10,
              right: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF10B981).withValues(alpha: 0.5),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.graphic_eq_rounded, color: Colors.white, size: 12),
                    SizedBox(width: 4),
                    Text(
                      "Speaking",
                      style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),

          // Participant Name & Audio State Tag (Bottom Left)
          Positioned(
            bottom: 10,
            left: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                    color: isMuted ? AppColors.danger : (isSpeaking ? const Color(0xFF10B981) : Colors.white70),
                    size: 13,
                  ),
                  const SizedBox(width: 5),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 110),
                    child: Text(
                      name,
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Camera Off Pill (Bottom Right)
          if (isVideoOff && !isWaiting)
            Positioned(
              bottom: 10,
              right: 10,
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white12),
                ),
                child: const Icon(Icons.videocam_off_rounded, color: Colors.white60, size: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAvatarView({required String name, required String photoUrl, required bool isSpeaking}) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: isSpeaking
            ? Border.all(color: const Color(0xFF10B981), width: 2.5)
            : Border.all(color: Colors.white12, width: 1.5),
        boxShadow: isSpeaking
            ? [
                BoxShadow(
                  color: const Color(0xFF10B981).withValues(alpha: 0.4),
                  blurRadius: 14,
                  spreadRadius: 2,
                ),
              ]
            : null,
      ),
      child: CircleAvatar(
        radius: 34,
        backgroundColor: AppColors.primary.withValues(alpha: 0.8),
        backgroundImage: photoUrl.isNotEmpty ? CachedNetworkImageProvider(photoUrl) : null,
        onBackgroundImageError: photoUrl.isNotEmpty ? (_, _) {} : null,
        child: photoUrl.isEmpty
            ? Text(
                name.isNotEmpty ? name[0].toUpperCase() : 'U',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              )
            : null,
      ),
    );
  }

  Widget _buildCallActionCircle({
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
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withValues(alpha: 0.18),
                border: Border.all(color: color.withValues(alpha: 0.5), width: 1.2),
              ),
              child: Icon(icon, size: 20, color: color),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    WatchPartyProvider provider,
    WatchPartyRoomModel room,
  ) {
    final isMultiple = provider.totalParticipantsCount > 1;

    return AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      leadingWidth: 54,
      leading: Padding(
        padding: const EdgeInsets.only(left: 12),
        child: Center(
          child: InkWell(
            onTap: () => _showExitDialog(context, provider),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.glassBorder),
                boxShadow: [
                  BoxShadow(
                    color: ThemeProvider.isCurrentLight
                        ? Colors.black.withValues(alpha: 0.05)
                        : Colors.black.withValues(alpha: 0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                color: AppColors.textPrimary,
                size: 16,
              ),
            ),
          ),
        ),
      ),
      title: InkWell(
        onTap: () => WatchPartyInviteSheet.show(context, provider: provider, room: room),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.glassBorder),
            boxShadow: [
              BoxShadow(
                color: ThemeProvider.isCurrentLight
                    ? Colors.black.withValues(alpha: 0.05)
                    : Colors.black.withValues(alpha: 0.25),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.tag_rounded, color: AppColors.primary, size: 14),
              const SizedBox(width: 4),
              Text(
                room.roomCode,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.share_rounded, color: AppColors.primary, size: 13),
            ],
          ),
        ),
      ),
      actions: [
        // Live Group Member Count Badge & Participants Sheet Opener
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Center(
            child: InkWell(
              onTap: () => showWatchPartyParticipantsSheet(context, provider),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: isMultiple
                      ? AppColors.success.withValues(alpha: 0.15)
                      : (ThemeProvider.isCurrentLight
                          ? const Color(0xFFFEF3C7)
                          : const Color(0xFF78350F).withValues(alpha: 0.35)),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isMultiple
                        ? AppColors.success.withValues(alpha: 0.45)
                        : (ThemeProvider.isCurrentLight
                            ? const Color(0xFFF59E0B).withValues(alpha: 0.5)
                            : const Color(0xFFF59E0B).withValues(alpha: 0.4)),
                    width: 0.9,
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
                        color: isMultiple
                            ? AppColors.success
                            : (ThemeProvider.isCurrentLight ? const Color(0xFFD97706) : const Color(0xFFFBBF24)),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      isMultiple
                          ? '${provider.totalParticipantsCount} Watching'
                          : '1 (Waiting)',
                      style: TextStyle(
                        color: isMultiple
                            ? (ThemeProvider.isCurrentLight ? const Color(0xFF16A34A) : AppColors.success)
                            : (ThemeProvider.isCurrentLight ? const Color(0xFFB45309) : const Color(0xFFFBBF24)),
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
