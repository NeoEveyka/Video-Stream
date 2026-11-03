import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../../../../models/call_session_model.dart';
import '../../../../providers/direct_call_provider.dart';
import '../../../watch_party/widgets/safe_rtc_video_view.dart';
import '../../../../widgets/cnevoz_brand_header.dart';

/// Professional, Systematic PC / Desktop Calling Experience
/// Solves "chapta" (stretched/squished) video call UI by guaranteeing
/// natural aspect-ratio preservation, balanced side-by-side grid,
/// in-call desktop chat sidebar, and an executive floating dock.
class DirectCallDesktopView extends StatefulWidget {
  final DirectCallProvider callProvider;
  final CallSessionModel activeCall;
  final String otherUserName;
  final String otherUserPhoto;
  final bool isConnected;
  final bool isVideoCall;
  final bool hasRemoteVideo;
  final bool hasLocalVideo;
  final bool isCoverFit;
  final bool isBeautyOn;
  final bool isBlurOn;
  final int selectedFilterIndex;
  final VoidCallback onToggleAspectFit;
  final VoidCallback onToggleBeauty;
  final VoidCallback onToggleBlur;
  final ValueChanged<int> onSelectFilter;
  final VoidCallback onMinimizeToPip;
  final VoidCallback onShowOptions;
  final AnimationController pulseController;
  final AnimationController waveController;
  final Widget Function({
    required Widget child,
    required int filterIndex,
    required bool isBlurOn,
    required bool isBeautyOn,
  }) applyFilter;

  const DirectCallDesktopView({
    super.key,
    required this.callProvider,
    required this.activeCall,
    required this.otherUserName,
    required this.otherUserPhoto,
    required this.isConnected,
    required this.isVideoCall,
    required this.hasRemoteVideo,
    required this.hasLocalVideo,
    required this.isCoverFit,
    required this.isBeautyOn,
    required this.isBlurOn,
    required this.selectedFilterIndex,
    required this.onToggleAspectFit,
    required this.onToggleBeauty,
    required this.onToggleBlur,
    required this.onSelectFilter,
    required this.onMinimizeToPip,
    required this.onShowOptions,
    required this.pulseController,
    required this.waveController,
    required this.applyFilter,
  });

  @override
  State<DirectCallDesktopView> createState() => _DirectCallDesktopViewState();
}

class _DirectCallDesktopViewState extends State<DirectCallDesktopView> {
  bool _isGridMode = true; // Side-by-side grid vs Spotlight mode
  bool _isSwapped = false; // Swap feeds in spotlight mode
  bool _isChatOpen = false; // Slide-in in-call chat panel
  bool _showFilterMenu = false; // Filter popover
  final TextEditingController _chatController = TextEditingController();
  final ScrollController _chatScrollController = ScrollController();
  final List<Map<String, String>> _messages = [];

  @override
  void initState() {
    super.initState();
    _messages.add({
      'sender': widget.otherUserName,
      'text': 'Call connected in HD quality. Welcome!',
      'time': 'Now',
    });
  }

  @override
  void dispose() {
    _chatController.dispose();
    _chatScrollController.dispose();
    super.dispose();
  }

  void _sendMessage([String? quickText]) {
    final text = (quickText ?? _chatController.text).trim();
    if (text.isEmpty) return;

    HapticFeedback.lightImpact();
    setState(() {
      _messages.add({
        'sender': 'You',
        'text': text,
        'time': 'Now',
      });
      if (quickText == null) {
        _chatController.clear();
      }
    });

    Future.delayed(const Duration(milliseconds: 100), () {
      if (_chatScrollController.hasClients) {
        _chatScrollController.animateTo(
          _chatScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // ── 1. Ambient Background (Soft Blurred Glow) ───────────────────────
        Positioned.fill(
          child: widget.otherUserPhoto.isNotEmpty
              ? CachedNetworkImage(
                  imageUrl: widget.otherUserPhoto,
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) => _buildAmbientDarkCanvas(),
                )
              : _buildAmbientDarkCanvas(),
        ),
        Positioned.fill(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 55, sigmaY: 55),
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    const Color(0xFF0C0E14).withValues(alpha: 0.90),
                    const Color(0xFF10131E).withValues(alpha: 0.88),
                    const Color(0xFF090A0F).withValues(alpha: 0.94),
                  ],
                ),
              ),
            ),
          ),
        ),

        // ── 2. Systematic Main Desktop Structure ─────────────────────────────
        SafeArea(
          child: Column(
            children: [
              // Top Bar
              _buildDesktopTopBar(),

              // Stage Viewport (Video / Audio + In-Call Chat Sidebar)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                  child: Row(
                    children: [
                      // Video / Audio Stage
                      Expanded(
                        child: widget.isVideoCall
                            ? _buildDesktopVideoStage()
                            : _buildDesktopAudioStage(),
                      ),

                      // In-Call Chat Side Drawer
                      if (_isChatOpen) ...[
                        const SizedBox(width: 14),
                        _buildDesktopInCallChatDrawer(),
                      ],
                    ],
                  ),
                ),
              ),

              // Filter Popover
              if (widget.isVideoCall && _showFilterMenu)
                _buildDesktopFilterPalette(),

              // Bottom Desktop Dock
              _buildDesktopControlDock(),
              const SizedBox(height: 14),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAmbientDarkCanvas() {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.2),
          radius: 1.2,
          colors: [
            Color(0xFF1E212D),
            Color(0xFF0D0F17),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // DESKTOP TOP BAR (Branding, Name, Duration, Layout & Ratio Toggles)
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildDesktopTopBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            height: 58,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.42),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white12, width: 1.0),
            ),
            child: Row(
              children: [
                // Minimize to PiP Button
                Tooltip(
                  message: "Minimize Call to PiP",
                  child: InkWell(
                    onTap: widget.onMinimizeToPip,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: const Icon(
                        Icons.picture_in_picture_alt_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 12),

                // Participant Info & Status
                ClipOval(
                  child: Container(
                    width: 34,
                    height: 34,
                    color: const Color(0xFF2A2A38),
                    child: widget.otherUserPhoto.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: widget.otherUserPhoto,
                            fit: BoxFit.cover,
                            errorWidget: (_, _, _) => _buildMiniInitials(widget.otherUserName),
                          )
                        : _buildMiniInitials(widget.otherUserName),
                  ),
                ),

                const SizedBox(width: 10),

                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      widget.otherUserName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: widget.isConnected
                                ? const Color(0xFF22C55E)
                                : (widget.callProvider.isRinging
                                    ? const Color(0xFF38BDF8)
                                    : const Color(0xFFEAB308)),
                            boxShadow: [
                              BoxShadow(
                                color: (widget.isConnected
                                        ? const Color(0xFF22C55E)
                                        : (widget.callProvider.isRinging
                                            ? const Color(0xFF38BDF8)
                                            : const Color(0xFFEAB308)))
                                    .withValues(alpha: 0.6),
                                blurRadius: 4,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          widget.isConnected
                              ? "${widget.callProvider.formatDuration()} • 1080p HD"
                              : (widget.callProvider.isRinging ? "Ringing..." : "Connecting..."),
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.8),
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.lock_outline_rounded,
                                size: 10,
                                color: Colors.white.withValues(alpha: 0.7),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                "Encrypted",
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.7),
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                const Spacer(),

                // Center Brand Header
                const CnevozBrandHeader(
                  iconSize: 24,
                  fontSize: 13.5,
                  showBadge: true,
                  showTag: true,
                  tagText: "CALL",
                  brandColor: Colors.white,
                ),

                const Spacer(),

                // Layout Switcher (Grid vs Spotlight)
                if (widget.isVideoCall) ...[
                  Tooltip(
                    message: _isGridMode
                        ? "Switch to Spotlight Stage View (G)"
                        : "Switch to Side-by-Side Grid (G)",
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _isGridMode = !_isGridMode);
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: _isGridMode
                              ? const Color(0xFF6366F1).withValues(alpha: 0.25)
                              : Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _isGridMode
                                ? const Color(0xFF818CF8)
                                : Colors.white12,
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _isGridMode
                                  ? Icons.grid_view_rounded
                                  : Icons.splitscreen_rounded,
                              size: 15,
                              color: _isGridMode
                                  ? const Color(0xFF818CF8)
                                  : Colors.white70,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              _isGridMode ? "Grid 1:1" : "Spotlight",
                              style: TextStyle(
                                color: _isGridMode ? Colors.white : Colors.white70,
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(width: 8),

                  // Aspect Ratio Mode (Contain vs Cover)
                  Tooltip(
                    message: widget.isCoverFit
                        ? "Original Aspect (Fit - No Distortion)"
                        : "Fill Screen (Cover)",
                    child: InkWell(
                      onTap: widget.onToggleAspectFit,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: !widget.isCoverFit
                              ? const Color(0xFF10B981).withValues(alpha: 0.2)
                              : Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: !widget.isCoverFit
                                ? const Color(0xFF34D399)
                                : Colors.white12,
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              widget.isCoverFit
                                  ? Icons.fullscreen_rounded
                                  : Icons.fit_screen_rounded,
                              size: 15,
                              color: !widget.isCoverFit
                                  ? const Color(0xFF34D399)
                                  : Colors.white70,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              widget.isCoverFit ? "Fill" : "Aspect Fit",
                              style: TextStyle(
                                color: !widget.isCoverFit ? Colors.white : Colors.white70,
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(width: 8),
                ],

                // In-Call Chat Drawer Toggle
                Tooltip(
                  message: "Toggle In-Call Chat (C)",
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _isChatOpen = !_isChatOpen);
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: _isChatOpen
                            ? const Color(0xFFD4A574).withValues(alpha: 0.25)
                            : Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _isChatOpen
                              ? const Color(0xFFD4A574)
                              : Colors.white12,
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 15,
                            color: _isChatOpen
                                ? const Color(0xFFD4A574)
                                : Colors.white70,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            "Chat",
                            style: TextStyle(
                              color: _isChatOpen ? Colors.white : Colors.white70,
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                // Options (3 dots)
                Tooltip(
                  message: "Call Settings & Audio Devices",
                  child: InkWell(
                    onTap: widget.onShowOptions,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: const Icon(
                        Icons.more_vert_rounded,
                        color: Colors.white70,
                        size: 18,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMiniInitials(String name) {
    return Center(
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : 'U',
        style: const TextStyle(
          color: Color(0xFFD4A574),
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // DESKTOP VIDEO STAGE (Side-by-Side Grid or Spotlight Mode)
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildDesktopVideoStage() {
    final objectFit = widget.isCoverFit
        ? RTCVideoViewObjectFit.RTCVideoViewObjectFitCover
        : RTCVideoViewObjectFit.RTCVideoViewObjectFitContain;

    if (_isGridMode) {
      // ── Side-by-Side Grid Mode: 2 equal 16:9 widescreen cards ──────────
      return Row(
        children: [
          // 1. Remote Participant Card
          Expanded(
            child: _buildVideoCard(
              title: widget.otherUserName,
              photo: widget.otherUserPhoto,
              hasVideo: widget.hasRemoteVideo,
              renderer: widget.callProvider.callService.remoteRenderer,
              objectFit: objectFit,
              filterIndex: widget.callProvider.remoteFilterIndex,
              isBlurOn: widget.callProvider.remoteIsBlurOn,
              isBeautyOn: widget.callProvider.remoteIsBeautyOn,
              mirror: false,
              isMuted: false,
              isLocal: false,
            ),
          ),

          const SizedBox(width: 14),

          // 2. Local Participant Card ("You")
          Expanded(
            child: _buildVideoCard(
              title: "You",
              photo: widget.callProvider.currentUser?.photoUrl ?? '',
              hasVideo: widget.hasLocalVideo,
              renderer: widget.callProvider.callService.localRenderer,
              objectFit: objectFit,
              filterIndex: widget.selectedFilterIndex,
              isBlurOn: widget.isBlurOn,
              isBeautyOn: widget.isBeautyOn,
              mirror: widget.callProvider.isFrontCamera,
              isMuted: widget.callProvider.isAudioMuted,
              isLocal: true,
            ),
          ),
        ],
      );
    } else {
      // ── Spotlight Mode: Prominent Center Stage + Docked 16:9 PiP Card ─────
      final mainHasVideo = !_isSwapped ? widget.hasRemoteVideo : widget.hasLocalVideo;
      final mainRenderer = !_isSwapped
          ? widget.callProvider.callService.remoteRenderer
          : widget.callProvider.callService.localRenderer;
      final mainTitle = !_isSwapped ? widget.otherUserName : "You";
      final mainPhoto = !_isSwapped
          ? widget.otherUserPhoto
          : (widget.callProvider.currentUser?.photoUrl ?? '');
      final mainMirror = !_isSwapped ? false : widget.callProvider.isFrontCamera;

      final pipHasVideo = !_isSwapped ? widget.hasLocalVideo : widget.hasRemoteVideo;
      final pipRenderer = !_isSwapped
          ? widget.callProvider.callService.localRenderer
          : widget.callProvider.callService.remoteRenderer;
      final pipTitle = !_isSwapped ? "You" : widget.otherUserName;
      final pipPhoto = !_isSwapped
          ? (widget.callProvider.currentUser?.photoUrl ?? '')
          : widget.otherUserPhoto;
      final pipMirror = !_isSwapped ? widget.callProvider.isFrontCamera : false;

      return Stack(
        children: [
          // Main Center Stage
          Positioned.fill(
            child: _buildVideoCard(
              title: mainTitle,
              photo: mainPhoto,
              hasVideo: mainHasVideo,
              renderer: mainRenderer,
              objectFit: objectFit,
              filterIndex: !_isSwapped
                  ? widget.callProvider.remoteFilterIndex
                  : widget.selectedFilterIndex,
              isBlurOn: !_isSwapped
                  ? widget.callProvider.remoteIsBlurOn
                  : widget.isBlurOn,
              isBeautyOn: !_isSwapped
                  ? widget.callProvider.remoteIsBeautyOn
                  : widget.isBeautyOn,
              mirror: mainMirror,
              isMuted: false,
              isLocal: _isSwapped,
            ),
          ),

          // Pinned 16:9 Desktop Picture-in-Picture Card (Top Right)
          Positioned(
            top: 14,
            right: 14,
            width: 250,
            height: 148,
            child: GestureDetector(
              onTap: () {
                HapticFeedback.mediumImpact();
                setState(() => _isSwapped = !_isSwapped);
              },
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.65),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: _buildVideoCard(
                  title: pipTitle,
                  photo: pipPhoto,
                  hasVideo: pipHasVideo,
                  renderer: pipRenderer,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  filterIndex: _isSwapped
                      ? widget.callProvider.remoteFilterIndex
                      : widget.selectedFilterIndex,
                  isBlurOn: _isSwapped
                      ? widget.callProvider.remoteIsBlurOn
                      : widget.isBlurOn,
                  isBeautyOn: _isSwapped
                      ? widget.callProvider.remoteIsBeautyOn
                      : widget.isBeautyOn,
                  mirror: pipMirror,
                  isMuted: !_isSwapped ? widget.callProvider.isAudioMuted : false,
                  isLocal: !_isSwapped,
                  isPip: true,
                ),
              ),
            ),
          ),
        ],
      );
    }
  }

  /// Systematic 16:9 Aspect-Preserving Desktop Video Card
  Widget _buildVideoCard({
    required String title,
    required String photo,
    required bool hasVideo,
    required RTCVideoRenderer renderer,
    required RTCVideoViewObjectFit objectFit,
    required int filterIndex,
    required bool isBlurOn,
    required bool isBeautyOn,
    required bool mirror,
    required bool isMuted,
    required bool isLocal,
    bool isPip = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF13141C),
        borderRadius: BorderRadius.circular(isPip ? 14 : 20),
        border: Border.all(
          color: isPip
              ? Colors.white.withValues(alpha: 0.3)
              : Colors.white.withValues(alpha: 0.12),
          width: isPip ? 1.5 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: isPip ? 12 : 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Live WebRTC Stream with Aspect Ratio Preservation
          widget.applyFilter(
            filterIndex: filterIndex,
            isBlurOn: isBlurOn,
            isBeautyOn: isBeautyOn,
            child: hasVideo
                ? SafeRTCVideoView(
                    renderer: renderer,
                    mirror: mirror,
                    objectFit: objectFit,
                    fallback: _buildVideoAvatarFallback(title, photo),
                  )
                : _buildVideoAvatarFallback(title, photo),
          ),

          // 2. Top-Left Badge (Participant Name & Resolution)
          Positioned(
            top: 10,
            left: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white24, width: 0.8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isLocal ? Icons.person_rounded : Icons.account_circle_rounded,
                    size: 13,
                    color: const Color(0xFFD4A574),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (!isLocal) ...[
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        "HD",
                        style: TextStyle(
                          color: Color(0xFFA5B4FC),
                          fontSize: 8.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // 3. Bottom-Left Badge (Microphone Status)
          Positioned(
            bottom: 10,
            left: 10,
            child: Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isMuted
                    ? const Color(0xFFEF4444).withValues(alpha: 0.85)
                    : Colors.black.withValues(alpha: 0.65),
                border: Border.all(
                  color: isMuted ? Colors.transparent : Colors.white24,
                  width: 0.8,
                ),
              ),
              child: Icon(
                isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                size: 12,
                color: isMuted ? Colors.white : const Color(0xFF22C55E),
              ),
            ),
          ),

          // 4. Top-Right Actions (Mirror / Flip Toggle for Local User or Swap for PiP)
          if (isLocal && !isPip)
            Positioned(
              top: 10,
              right: 10,
              child: Tooltip(
                message: "Switch / Flip Camera",
                child: InkWell(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    widget.callProvider.switchCamera();
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white24, width: 0.8),
                    ),
                    child: const Icon(
                      Icons.flip_camera_ios_rounded,
                      size: 13,
                      color: Colors.white70,
                    ),
                  ),
                ),
              ),
            ),

          if (isPip)
            Positioned(
              bottom: 8,
              right: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: Colors.white24, width: 0.6),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.swap_horiz_rounded, size: 11, color: Colors.white70),
                    SizedBox(width: 3),
                    Text(
                      "Swap",
                      style: TextStyle(color: Colors.white, fontSize: 9.5),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildVideoAvatarFallback(String name, String photo) {
    return Container(
      color: const Color(0xFF13141D),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 86,
              height: 86,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color(0xFFD4A574).withValues(alpha: 0.6),
                  width: 2.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFD4A574).withValues(alpha: 0.25),
                    blurRadius: 18,
                  ),
                ],
              ),
              child: ClipOval(
                child: photo.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: photo,
                        fit: BoxFit.cover,
                        errorWidget: (_, _, _) => _buildInitials(name),
                      )
                    : _buildInitials(name),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              name,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              "Camera is currently off",
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.6),
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInitials(String name) {
    return Container(
      color: const Color(0xFF2A2421),
      alignment: Alignment.center,
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : 'C',
        style: const TextStyle(
          color: Color(0xFFD4A574),
          fontSize: 32,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // DESKTOP AUDIO STAGE (Executive Conference Pod)
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildDesktopAudioStage() {
    return Center(
      child: Container(
        width: 540,
        padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 32),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: Colors.white.withValues(alpha: 0.14), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.5),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Avatar with Animated Pulse Rings
            AnimatedBuilder(
              animation: widget.pulseController,
              builder: (context, _) {
                final scale = 1.0 + (widget.pulseController.value * 0.08);
                return Transform.scale(
                  scale: scale,
                  child: Container(
                    width: 110,
                    height: 110,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFFD4A574).withValues(alpha: 0.8),
                        width: 2.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFD4A574).withValues(alpha: 0.35),
                          blurRadius: 24,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: widget.otherUserPhoto.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: widget.otherUserPhoto,
                              fit: BoxFit.cover,
                              errorWidget: (_, _, _) => _buildInitials(widget.otherUserName),
                            )
                          : _buildInitials(widget.otherUserName),
                    ),
                  ),
                );
              },
            ),

            const SizedBox(height: 20),

            // Participant Name
            Text(
              widget.otherUserName,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.3,
              ),
            ),

            const SizedBox(height: 6),

            // Call Duration & Encrypted Voice Pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.shield_rounded, size: 13, color: Color(0xFF34D399)),
                  const SizedBox(width: 5),
                  Text(
                    widget.isConnected
                        ? "${widget.callProvider.formatDuration()} • 48kHz HD Audio"
                        : "Calling...",
                    style: const TextStyle(
                      color: Color(0xFF34D399),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Animated Acoustic Wave Bars
            AnimatedBuilder(
              animation: widget.waveController,
              builder: (context, _) {
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(12, (index) {
                    final factor = (index % 4) + 1;
                    final height = 8.0 + (factor * 5.0 * widget.waveController.value);
                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2.5),
                      width: 4,
                      height: height.clamp(6.0, 28.0),
                      decoration: BoxDecoration(
                        color: const Color(0xFFD4A574).withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    );
                  }),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // IN-CALL DESKTOP CHAT DRAWER (Slide-in Right Sidebar)
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildDesktopInCallChatDrawer() {
    return Container(
      width: 330,
      decoration: BoxDecoration(
        color: const Color(0xFF111420).withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white12, width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 20,
            offset: const Offset(-4, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 10, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.chat_bubble_rounded, size: 15, color: Color(0xFFD4A574)),
                    SizedBox(width: 7),
                    Text(
                      "In-Call Messages",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18, color: Colors.white70),
                  onPressed: () => setState(() => _isChatOpen = false),
                  tooltip: "Close Chat",
                ),
              ],
            ),
          ),

          const Divider(height: 1, color: Colors.white12),

          // Quick Replies
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildQuickPill("Can you hear me?"),
                  const SizedBox(width: 6),
                  _buildQuickPill("Clear video!"),
                  const SizedBox(width: 6),
                  _buildQuickPill("Wait a sec"),
                  const SizedBox(width: 6),
                  _buildQuickPill("Switching cams"),
                ],
              ),
            ),
          ),

          // Messages List
          Expanded(
            child: ListView.builder(
              controller: _chatScrollController,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              itemCount: _messages.length,
              itemBuilder: (context, i) {
                final msg = _messages[i];
                final isMe = msg['sender'] == 'You';
                return Align(
                  alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: isMe
                          ? const Color(0xFF6366F1).withValues(alpha: 0.8)
                          : Colors.white.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment:
                          isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                      children: [
                        Text(
                          msg['sender']!,
                          style: TextStyle(
                            color: isMe
                                ? Colors.white.withValues(alpha: 0.8)
                                : const Color(0xFFD4A574),
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          msg['text']!,
                          style: const TextStyle(color: Colors.white, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          // Chat Input Bar
          Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Colors.white12)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _chatController,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    onSubmitted: (_) => _sendMessage(),
                    decoration: InputDecoration(
                      hintText: "Type in-call message...",
                      hintStyle: TextStyle(
                        color: Colors.white.withValues(alpha: 0.4),
                        fontSize: 12,
                      ),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.08),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.send_rounded, color: Color(0xFFD4A574), size: 20),
                  onPressed: () => _sendMessage(),
                  tooltip: "Send Message",
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickPill(String text) {
    return InkWell(
      onTap: () => _sendMessage(text),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white12),
        ),
        child: Text(
          text,
          style: const TextStyle(color: Colors.white70, fontSize: 10.5),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // DESKTOP FILTER PALETTE POPOVER
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildDesktopFilterPalette() {
    final filters = [
      {"name": "Original", "color": Colors.white},
      {"name": "Warm Glow", "color": const Color(0xFFFFD1A4)},
      {"name": "Cool Breeze", "color": const Color(0xFFBAE6FD)},
      {"name": "Golden Hour", "color": const Color(0xFFFDE68A)},
      {"name": "Noir B&W", "color": Colors.grey},
      {"name": "Vivid", "color": const Color(0xFFF472B6)},
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white24, width: 1.0),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(filters.length, (index) {
          final isSel = widget.selectedFilterIndex == index;
          final f = filters[index];
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4.0),
            child: InkWell(
              onTap: () => widget.onSelectFilter(index),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: isSel
                      ? const Color(0xFFD4A574)
                      : Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSel ? Colors.white : Colors.white12,
                  ),
                ),
                child: Text(
                  f['name'] as String,
                  style: TextStyle(
                    color: isSel ? Colors.black : Colors.white,
                    fontSize: 11,
                    fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // FLOATING BOTTOM DESKTOP CONTROL DOCK (Keyboard Shortcuts & Tactile Buttons)
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildDesktopControlDock() {
    return Center(
      child: Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: Colors.white.withValues(alpha: 0.16), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.5),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 1. Mic
            _buildDockButton(
              icon: widget.callProvider.isAudioMuted
                  ? Icons.mic_off_rounded
                  : Icons.mic_rounded,
              label: "Mute",
              shortcut: "[M]",
              isActive: widget.callProvider.isAudioMuted,
              activeColor: const Color(0xFFEF4444),
              onTap: () {
                HapticFeedback.lightImpact();
                widget.callProvider.toggleMute();
              },
            ),

            const SizedBox(width: 8),

            // 2. Camera Toggle
            if (widget.isVideoCall) ...[
              _buildDockButton(
                icon: widget.callProvider.isVideoOff
                    ? Icons.videocam_off_rounded
                    : Icons.videocam_rounded,
                label: "Camera",
                shortcut: "[V]",
                isActive: widget.callProvider.isVideoOff,
                activeColor: const Color(0xFFEF4444),
                onTap: () async {
                  HapticFeedback.lightImpact();
                  await widget.callProvider.toggleCamera();
                },
              ),
              const SizedBox(width: 8),
            ],

            // 3. Speaker / Audio Output
            _buildDockButton(
              icon: Icons.volume_up_rounded,
              label: "Speaker",
              isActive: widget.callProvider.isSpeakerOn,
              activeColor: const Color(0xFF99D6F9),
              onTap: () {
                HapticFeedback.lightImpact();
                widget.callProvider.toggleSpeaker();
              },
            ),

            const SizedBox(width: 8),

            // 4. Beauty Glow
            if (widget.isVideoCall) ...[
              _buildDockButton(
                icon: Icons.auto_awesome_rounded,
                label: "Beauty",
                isActive: widget.isBeautyOn,
                activeColor: const Color(0xFFD4A574),
                onTap: widget.onToggleBeauty,
              ),
              const SizedBox(width: 8),

              // 5. Blur
              _buildDockButton(
                icon: Icons.portrait_rounded,
                label: "Blur",
                isActive: widget.isBlurOn,
                activeColor: const Color(0xFF38BDF8),
                onTap: widget.onToggleBlur,
              ),
              const SizedBox(width: 8),

              // 6. Filter Palette
              _buildDockButton(
                icon: Icons.auto_fix_high_rounded,
                label: "Filters",
                isActive: _showFilterMenu,
                activeColor: const Color(0xFFF472B6),
                onTap: () => setState(() => _showFilterMenu = !_showFilterMenu),
              ),
              const SizedBox(width: 8),
            ],

            // 7. Divider
            Container(width: 1, height: 26, color: Colors.white24),
            const SizedBox(width: 12),

            // 8. End Call Button (Bold Red)
            Tooltip(
              message: "End Call (Esc)",
              child: InkWell(
                onTap: () async {
                  HapticFeedback.mediumImpact();
                  await widget.callProvider.endCall();
                  if (mounted && Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  }
                },
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFF3B30), Color(0xFFDC2626)],
                    ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFFF3B30).withValues(alpha: 0.45),
                        blurRadius: 12,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.call_end_rounded, color: Colors.white, size: 20),
                      SizedBox(width: 7),
                      Text(
                        "End Call",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDockButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    String? shortcut,
    bool isActive = false,
    Color? activeColor,
  }) {
    final color = isActive ? (activeColor ?? Colors.white) : Colors.white70;
    return Tooltip(
      message: shortcut != null ? "$label $shortcut" : label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: isActive
                ? (activeColor ?? Colors.white).withValues(alpha: 0.18)
                : Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isActive ? (activeColor ?? Colors.white) : Colors.white12,
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: color),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (shortcut != null) ...[
                const SizedBox(width: 3),
                Text(
                  shortcut,
                  style: TextStyle(
                    color: color.withValues(alpha: 0.6),
                    fontSize: 9.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
