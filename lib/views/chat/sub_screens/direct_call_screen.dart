import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:provider/provider.dart';
import '../../../models/call_session_model.dart';
import '../../../providers/direct_call_provider.dart';
import '../../watch_party/widgets/safe_rtc_video_view.dart';
import '../../../widgets/cnevoz_brand_header.dart';
import '../../../utils/constants.dart';
import '../../../utils/responsive_util.dart';
import 'widgets/direct_call_desktop_view.dart';

/// Systematic High-Fidelity Audio & Video Call Screen matching exact CNEVOZ design specifications
class DirectCallScreen extends StatefulWidget {
  final CallSessionModel call;

  const DirectCallScreen({super.key, required this.call});

  @override
  State<DirectCallScreen> createState() => _DirectCallScreenState();
}

class _DirectCallScreenState extends State<DirectCallScreen>
    with TickerProviderStateMixin {
  // PiP local preview dragging & swapping
  Offset _localPipOffset = const Offset(20, 110);
  bool _isSwapped = false;
  bool _showControls = true;
  bool _isCoverFit = true;
  String? _toastMessage;
  Timer? _toastTimer;
  Timer? _hideControlsTimer;

  // Effects & Video Filters
  bool _isBeautyOn = false;
  bool _isBlurOn = false;
  int _selectedFilterIndex =
      0; // 0 = Normal, 1 = Warm, 2 = Cool, 3 = Golden, 4 = Noir, 5 = Vivid
  bool _showFiltersPanel = false;

  // Visualizer & Pulse animation
  late final AnimationController _pulseController;
  late final AnimationController _waveController;

  bool _isValidImageUrl(String? url) {
    if (url == null) return false;
    final trimmed = url.trim();
    if (trimmed.isEmpty) return false;
    return trimmed.startsWith('http://') || trimmed.startsWith('https://');
  }

  // Manual video mode override (e.g. upgraded from voice call)
  bool? _isManualVideoMode;

  @override
  void initState() {
    super.initState();
    if (ResponsiveUtil.isNativeDesktop || kIsWeb) {
      _isCoverFit =
          false; // Default to natural contain fit on PC to prevent stretched/flat ("chapta") video
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final prov = context.read<DirectCallProvider>();
        prov.setPipActive(false);
        setState(() {
          _selectedFilterIndex = prov.localFilterIndex;
          _isBlurOn = prov.localIsBlurOn;
          _isBeautyOn = prov.localIsBeautyOn;
        });
      }
    });

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();

    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();

    _startHideControlsTimer();
  }

  void _startHideControlsTimer() {
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(seconds: 6), () {
      if (mounted && _showControls && !_showFiltersPanel) {
        setState(() => _showControls = false);
      }
    });
  }

  void _toggleControls() {
    setState(() {
      _showControls = !_showControls;
      if (!_showControls) {
        _showFiltersPanel = false;
      }
    });
    if (_showControls) {
      _startHideControlsTimer();
    } else {
      _hideControlsTimer?.cancel();
    }
  }

  void _showToast(String message) {
    HapticFeedback.lightImpact();
    setState(() => _toastMessage = message);
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(milliseconds: 2000), () {
      if (mounted) {
        setState(() => _toastMessage = null);
      }
    });
  }

  void _toggleAspectFit() {
    setState(() {
      _isCoverFit = !_isCoverFit;
    });
    _showToast(_isCoverFit ? "Fill Screen (Cover)" : "Original Aspect (Fit)");
  }

  @override
  void dispose() {
    _hideControlsTimer?.cancel();
    _toastTimer?.cancel();
    _pulseController.dispose();
    _waveController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final callProvider = context.watch<DirectCallProvider>();
    final activeCall = callProvider.currentCall ?? widget.call;

    // Determine if this is currently a video call
    final bool isVideoCall =
        _isManualVideoMode ??
        (activeCall.callType == DirectCallType.video ||
            !callProvider.isVideoOff);

    final isConnected =
        activeCall.status == DirectCallStatus.connected ||
        callProvider.isConnected;
    final isCaller = activeCall.callerId == callProvider.currentUser?.uid;
    final otherUserName = isCaller
        ? (activeCall.receiverName.isNotEmpty
              ? activeCall.receiverName
              : 'Elyka')
        : (activeCall.callerName.isNotEmpty ? activeCall.callerName : 'Elyka');
    final otherUserPhoto = isCaller
        ? activeCall.receiverPhoto
        : activeCall.callerPhoto;

    final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);

    // Auto-pop when call ends
    if (!callProvider.isInCall && callProvider.currentCall == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      });
    }

    final screenSize = MediaQuery.of(context).size;
    final isDesktop =
        ResponsiveUtil.isDesktop(context) ||
        (!isMobile && screenSize.width >= 800);
    final pipWidth = isMobile ? 120.0 : 160.0;
    final pipHeight = isMobile ? 165.0 : 135.0;
    final clampedX = _localPipOffset.dx.clamp(
      12.0,
      (screenSize.width - pipWidth - 12.0).clamp(12.0, screenSize.width),
    );
    final clampedY = _localPipOffset.dy.clamp(
      80.0,
      (screenSize.height - pipHeight - 110.0).clamp(80.0, screenSize.height),
    );

    final hasRemoteVideo =
        isConnected &&
        !callProvider.isRemoteVideoOff &&
        callProvider.callService.remoteRenderer.srcObject != null;
    final hasLocalVideo =
        !callProvider.isVideoOff &&
        callProvider.callService.localRenderer.srcObject != null;

    final callShortcuts = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.keyM): () {
        HapticFeedback.lightImpact();
        callProvider.toggleMute();
      },
      const SingleActivator(LogicalKeyboardKey.keyV): () async {
        HapticFeedback.lightImpact();
        if (!isVideoCall) {
          setState(() => _isManualVideoMode = true);
        }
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
            backgroundColor: const Color(0xFF0F0E11),
            body: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _toggleControls,
              onDoubleTap: _toggleAspectFit,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // ═══════════════════════════════════════════════════════════
                  // MAIN VIEW: DESKTOP PC vs MOBILE VIEW
                  // ═══════════════════════════════════════════════════════════
                  if (isDesktop)
                    DirectCallDesktopView(
                      callProvider: callProvider,
                      activeCall: activeCall,
                      otherUserName: otherUserName,
                      otherUserPhoto: otherUserPhoto,
                      isConnected: isConnected,
                      isVideoCall: isVideoCall,
                      hasRemoteVideo: hasRemoteVideo,
                      hasLocalVideo: hasLocalVideo,
                      isCoverFit: _isCoverFit,
                      isBeautyOn: _isBeautyOn,
                      isBlurOn: _isBlurOn,
                      selectedFilterIndex: _selectedFilterIndex,
                      onToggleAspectFit: _toggleAspectFit,
                      onToggleBeauty: () {
                        final next = !_isBeautyOn;
                        setState(() => _isBeautyOn = next);
                        callProvider.setFilterState(isBeautyOn: next);
                        _showToast(
                          next ? 'Beauty Glow: ON' : 'Beauty Glow: OFF',
                        );
                      },
                      onToggleBlur: () {
                        final next = !_isBlurOn;
                        setState(() => _isBlurOn = next);
                        callProvider.setFilterState(isBlurOn: next);
                        _showToast(
                          next ? 'Background Blur: ON' : 'Background Blur: OFF',
                        );
                      },
                      onSelectFilter: (idx) {
                        setState(() => _selectedFilterIndex = idx);
                        callProvider.setFilterState(filterIndex: idx);
                      },
                      onMinimizeToPip: () {
                        HapticFeedback.lightImpact();
                        callProvider.setPipActive(true);
                        Navigator.of(context).pop();
                      },
                      onShowOptions: () => _showCallOptionsSheet(
                        context,
                        callProvider,
                        isVideoCall,
                      ),
                      pulseController: _pulseController,
                      waveController: _waveController,
                      applyFilter: _applyVideoFilterToFeed,
                    )
                  else if (isVideoCall)
                    _buildVideoCallBody(
                      context,
                      callProvider: callProvider,
                      activeCall: activeCall,
                      otherUserName: otherUserName,
                      otherUserPhoto: otherUserPhoto,
                      isConnected: isConnected,
                      hasRemoteVideo: hasRemoteVideo,
                      hasLocalVideo: hasLocalVideo,
                      isMobile: isMobile,
                      clampedX: clampedX,
                      clampedY: clampedY,
                      pipWidth: pipWidth,
                      pipHeight: pipHeight,
                    )
                  else
                    _buildAudioCallBody(
                      context,
                      callProvider: callProvider,
                      activeCall: activeCall,
                      otherUserName: otherUserName,
                      otherUserPhoto: otherUserPhoto,
                      isConnected: isConnected,
                    ),

                  // ═══════════════════════════════════════════════════════════
                  // FLOATING TOAST NOTIFICATION
                  // ═══════════════════════════════════════════════════════════
                  if (_toastMessage != null)
                    Positioned(
                      top: MediaQuery.paddingOf(context).top + 76,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xEB000000),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white24,
                              width: 0.8,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.4),
                                blurRadius: 12,
                              ),
                            ],
                          ),
                          child: Text(
                            _toastMessage!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ),
                    ),

                  // ═══════════════════════════════════════════════════════════
                  // BOTTOM FILTER SELECTOR DRAWER (When filter button is tapped)
                  // ═══════════════════════════════════════════════════════════
                  if (isVideoCall && _showFiltersPanel)
                    Positioned(
                      bottom: MediaQuery.paddingOf(context).bottom + 110,
                      left: 16,
                      right: 16,
                      child: _buildFilterSelectorDrawer(),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 1. AUDIO CALL VIEW (Exact Screenshot 1 Representation)
  // ═════════════════════════════════════════════════════════════
  Widget _buildAudioCallBody(
    BuildContext context, {
    required DirectCallProvider callProvider,
    required CallSessionModel activeCall,
    required String otherUserName,
    required String otherUserPhoto,
    required bool isConnected,
  }) {
    final bool isRinging =
        activeCall.status == DirectCallStatus.ringing || callProvider.isRinging;
    return Stack(
      fit: StackFit.expand,
      children: [
        // ── 1. Blurred Background Portrait (Pre-filtered with ImageFiltered in RepaintBoundary for 60/120fps smooth call) ──
        Positioned.fill(
          child: RepaintBoundary(
            child: _isValidImageUrl(otherUserPhoto)
                ? ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: Transform.scale(
                      scale: 1.15,
                      child: CachedNetworkImage(
                        imageUrl: otherUserPhoto.trim(),
                        fit: BoxFit.cover,
                        memCacheWidth: 200,
                        errorWidget: (_, _, _) => _buildSolidDarkBackground(),
                      ),
                    ),
                  )
                : _buildSolidDarkBackground(),
          ),
        ),
        // Dark Warm Vignette (Direct solid gradient, zero GPU blur stall)
        Positioned.fill(
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.55),
                  const Color(0xFF140F0D).withValues(alpha: 0.65),
                  Colors.black.withValues(alpha: 0.85),
                ],
                stops: const [0.0, 0.5, 1.0],
              ),
            ),
          ),
        ),

        // ── 2. Content Structure ──────────────────────────────────────────
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Column(
              children: [
                const SizedBox(height: 10),

                // Systematic Structured Top Navigation Bar (Collapse Arrow | Home Screen CNEVOZ Logo | 3 Dots)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10.0,
                    vertical: 6.0,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14),
                      width: 1.0,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.25),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () {
                                HapticFeedback.lightImpact();
                                callProvider.setPipActive(true);
                                Navigator.of(context).pop();
                              },
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white.withValues(alpha: 0.10),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.15),
                                    width: 0.8,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  color: Colors.white,
                                  size: 26,
                                ),
                              ),
                            ),
                          ),
                          const CnevozBrandHeader(
                            iconSize: 28,
                            fontSize: 16,
                            showBadge: true,
                            showTag: true,
                            tagText: "VOICE",
                            brandColor: Colors.white,
                          ),
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () => _showCallOptionsSheet(
                                context,
                                callProvider,
                                false,
                              ),
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white.withValues(alpha: 0.10),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.15),
                                    width: 0.8,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.more_vert_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                ),

                const Spacer(flex: 2),

                // Contact Avatar with Elegant Golden/Bronze Ring
                Center(
                  child: Container(
                    width: 160,
                    height: 160,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFFD4A574).withValues(alpha: 0.85),
                        width: 2.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(
                            0xFFD4A574,
                          ).withValues(alpha: 0.25),
                          blurRadius: 26,
                          spreadRadius: 2,
                        ),
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.5),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: _isValidImageUrl(otherUserPhoto)
                          ? CachedNetworkImage(
                              imageUrl: otherUserPhoto.trim(),
                              fit: BoxFit.cover,
                              placeholder: (_, _) =>
                                  _buildInitials(otherUserName),
                              errorWidget: (_, _, _) =>
                                  _buildInitials(otherUserName),
                            )
                          : _buildInitials(otherUserName),
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // Contact Name
                Text(
                  otherUserName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 27,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
                  ),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 6),

                // Call Duration or Calling Status
                Text(
                  isConnected
                      ? callProvider.formatDuration()
                      : (isRinging ? "Ringing..." : "Calling..."),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.72),
                    fontSize: 16,
                    fontWeight: FontWeight.w400,
                    letterSpacing: 0.5,
                  ),
                ),

                const SizedBox(height: 22),

                // Symmetrical Neon Blue Audio Soundwave Visualizer
                AnimatedAudioWaveformWidget(
                  animation: _waveController,
                  isActive: isConnected && !callProvider.isAudioMuted,
                ),

                const Spacer(flex: 3),

                // ── Controls Grid: 2 Rows x 3 Columns ─────────────────────
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: Column(
                    children: [
                      // Row 1: Mute | Speaker | Add Call
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _buildCircularCallButton(
                            icon: callProvider.isAudioMuted
                                ? Icons.mic_off_rounded
                                : Icons.mic_rounded,
                            label: "Mute",
                            isActive: callProvider.isAudioMuted,
                            activeBgColor: Colors.white.withValues(alpha: 0.22),
                            activeIconColor: const Color(0xFFEF4444),
                            onTap: () {
                              HapticFeedback.lightImpact();
                              callProvider.toggleMute();
                            },
                          ),
                          _buildCircularCallButton(
                            icon: Icons.volume_up_rounded,
                            label: "Speaker",
                            isActive: callProvider.isSpeakerOn,
                            activeBgColor: const Color(
                              0xFF99D6F9,
                            ), // Light pastel cyan
                            activeIconColor: const Color(
                              0xFF0F172A,
                            ), // Dark navy
                            activeLabelColor: const Color(0xFF99D6F9),
                            onTap: () {
                              HapticFeedback.lightImpact();
                              callProvider.toggleSpeaker();
                            },
                          ),
                          _buildCircularCallButton(
                            icon: Icons.add_rounded,
                            label: "Add Call",
                            onTap: () =>
                                _showAddCallSheet(context, otherUserName),
                          ),
                        ],
                      ),

                      const SizedBox(height: 24),

                      // Row 2: Video Call | Message | More
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _buildCircularCallButton(
                            icon: Icons.videocam_rounded,
                            label: "Video Call",
                            onTap: () async {
                              HapticFeedback.mediumImpact();
                              setState(() => _isManualVideoMode = true);
                              await callProvider.toggleCamera();
                              _showToast("Switching to Video Call...");
                            },
                          ),
                          _buildCircularCallButton(
                            icon: Icons.chat_bubble_rounded,
                            label: "Message",
                            onTap: () => _showQuickChatSheet(
                              context,
                              otherUserName,
                              activeCall,
                            ),
                          ),
                          _buildCircularCallButton(
                            icon: Icons.more_horiz_rounded,
                            label: "More",
                            onTap: () => _showCallOptionsSheet(
                              context,
                              callProvider,
                              false,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const Spacer(flex: 2),

                // ── Big Red End Call Action ───────────────────────────────
                _buildEndCallButton(callProvider),

                const SizedBox(height: 18),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 2. VIDEO CALL VIEW (Exact Screenshot 2 Representation)
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildVideoCallBody(
    BuildContext context, {
    required DirectCallProvider callProvider,
    required CallSessionModel activeCall,
    required String otherUserName,
    required String otherUserPhoto,
    required bool isConnected,
    required bool hasRemoteVideo,
    required bool hasLocalVideo,
    required bool isMobile,
    required double clampedX,
    required double clampedY,
    required double pipWidth,
    required double pipHeight,
  }) {
    final bool isRinging =
        activeCall.status == DirectCallStatus.ringing || callProvider.isRinging;
    return Stack(
      fit: StackFit.expand,
      children: [
        // ── 1. Fullscreen Main Video (Caller Preview when Calling, or Remote/Swapped when Connected)
        Positioned.fill(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 400),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: KeyedSubtree(
              key: ValueKey<String>(
                !isConnected
                    ? 'pre_connect_fullscreen_local_${callProvider.isFrontCamera}_$hasLocalVideo'
                    : 'connected_fullscreen_${_isSwapped}_$hasRemoteVideo',
              ),
              child: _applyVideoFilterToFeed(
                filterIndex: !isConnected
                    ? _selectedFilterIndex
                    : (!_isSwapped
                        ? callProvider.remoteFilterIndex
                        : _selectedFilterIndex),
                isBlurOn: !isConnected
                    ? _isBlurOn
                    : (!_isSwapped ? callProvider.remoteIsBlurOn : _isBlurOn),
                isBeautyOn: !isConnected
                    ? _isBeautyOn
                    : (!_isSwapped
                        ? callProvider.remoteIsBeautyOn
                        : _isBeautyOn),
                child: !isConnected
                    ? (hasLocalVideo
                          ? SafeRTCVideoView(
                              key: const ValueKey('pre_connect_fullscreen_video'),
                              renderer: callProvider.callService.localRenderer,
                              mirror: callProvider.isFrontCamera,
                              objectFit: _isCoverFit
                                  ? RTCVideoViewObjectFit.RTCVideoViewObjectFitCover
                                  : RTCVideoViewObjectFit
                                        .RTCVideoViewObjectFitContain,
                              fallback: _buildVideoAvatarFallback(
                                otherUserName,
                                otherUserPhoto,
                              ),
                            )
                          : _buildVideoAvatarFallback(
                              otherUserName,
                              otherUserPhoto,
                            ))
                    : (!_isSwapped
                          ? (hasRemoteVideo
                                ? SafeRTCVideoView(
                                    key: const ValueKey('video_call_remote_main'),
                                    renderer:
                                        callProvider.callService.remoteRenderer,
                                    objectFit: _isCoverFit
                                        ? RTCVideoViewObjectFit
                                              .RTCVideoViewObjectFitCover
                                        : RTCVideoViewObjectFit
                                              .RTCVideoViewObjectFitContain,
                                    fallback: _buildVideoAvatarFallback(
                                      otherUserName,
                                      otherUserPhoto,
                                    ),
                                  )
                                : _buildVideoAvatarFallback(
                                    otherUserName,
                                    otherUserPhoto,
                                  ))
                          : (hasLocalVideo
                                ? SafeRTCVideoView(
                                    key: const ValueKey('video_call_local_swapped'),
                                    renderer:
                                        callProvider.callService.localRenderer,
                                    mirror: callProvider.isFrontCamera,
                                    objectFit: _isCoverFit
                                        ? RTCVideoViewObjectFit
                                              .RTCVideoViewObjectFitCover
                                        : RTCVideoViewObjectFit
                                              .RTCVideoViewObjectFitContain,
                                    fallback: _buildVideoAvatarFallback(
                                      "You",
                                      callProvider.currentUser?.photoUrl ?? '',
                                    ),
                                  )
                                : _buildVideoAvatarFallback(
                                    "You",
                                    callProvider.currentUser?.photoUrl ?? '',
                                  ))),
              ),
            ),
          ),
        ),

        // Subtle Top & Bottom Vignette for High-Contrast UI Readability
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.55),
                    Colors.transparent,
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.70),
                  ],
                  stops: const [0.0, 0.18, 0.72, 1.0],
                ),
              ),
            ),
          ),
        ),

        // ── 2. Systematic Frosted Glass Header Pod (Back | Name + Status | Home Screen Logo | Options)
        AnimatedPositioned(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          top: _showControls ? 0 : -100,
          left: 0,
          right: 0,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 14.0,
                vertical: 8.0,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10.0,
                  vertical: 8.0,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.14),
                    width: 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.35),
                      blurRadius: 18,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // A. Tactile Circular Back / Minimize Button
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              callProvider.setPipActive(true);
                              Navigator.of(context).pop();
                            },
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.10),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.15),
                                  width: 0.8,
                                ),
                              ),
                              child: const Icon(
                                Icons.arrow_back_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(width: 10),

                        // B. Contact Info & Call Status (Expanded so it never overflows or collides)
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                otherUserName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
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
                                      color: isConnected
                                          ? const Color(0xFF22C55E)
                                          : (isRinging
                                                ? const Color(0xFF38BDF8)
                                                : const Color(0xFFEAB308)),
                                      boxShadow: [
                                        BoxShadow(
                                          color:
                                              (isConnected
                                                      ? const Color(0xFF22C55E)
                                                      : (isRinging
                                                            ? const Color(
                                                                0xFF38BDF8,
                                                              )
                                                            : const Color(
                                                                0xFFEAB308,
                                                              )))
                                                  .withValues(alpha: 0.7),
                                          blurRadius: 6,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      isConnected
                                          ? "${callProvider.formatDuration()} • HD"
                                          : (isRinging
                                                ? "Ringing..."
                                                : "Calling..."),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: 0.82,
                                        ),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        // C. Camera Switch Button (Properly structured on right side of header)
                        if (isMobile && hasLocalVideo) ...[
                          const SizedBox(width: 10),
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () {
                                HapticFeedback.lightImpact();
                                callProvider.switchCamera();
                              },
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white.withValues(alpha: 0.10),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.15),
                                    width: 0.8,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.flip_camera_ios_rounded,
                                  color: Colors.white,
                                  size: 19,
                                ),
                              ),
                            ),
                          ),
                        ],

                      ],
                    ),
                ),
            ),
          ),
        ),

        // ── 3. Floating Picture-in-Picture (Hidden while calling, smoothly pops in on connect) ──────
        Positioned(
          left: clampedX,
          top: clampedY,
          child: AnimatedScale(
            scale: isConnected ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutBack,
            alignment: Alignment.center,
            child: AnimatedOpacity(
              opacity: isConnected ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeInOut,
              child: IgnorePointer(
                ignoring: !isConnected,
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
                color: const Color(0xFF13151D),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.65),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.20),
                    blurRadius: 10,
                    spreadRadius: 0.5,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // PiP Stream (Only bound when connected to avoid double WebRTC texture binding)
                    if (isConnected)
                      _applyVideoFilterToFeed(
                      filterIndex: _isSwapped
                          ? callProvider.remoteFilterIndex
                          : _selectedFilterIndex,
                      isBlurOn: _isSwapped
                          ? callProvider.remoteIsBlurOn
                          : _isBlurOn,
                      isBeautyOn: _isSwapped
                          ? callProvider.remoteIsBeautyOn
                          : _isBeautyOn,
                      child: !_isSwapped
                          ? (hasLocalVideo
                                ? SafeRTCVideoView(
                                    renderer:
                                        callProvider.callService.localRenderer,
                                    mirror: callProvider.isFrontCamera,
                                    objectFit: RTCVideoViewObjectFit
                                        .RTCVideoViewObjectFitCover,
                                    fallback: _buildVideoAvatarFallback(
                                      "You",
                                      callProvider.currentUser?.photoUrl ?? '',
                                    ),
                                  )
                                : _buildVideoAvatarFallback(
                                    "You",
                                    callProvider.currentUser?.photoUrl ?? '',
                                  ))
                          : (hasRemoteVideo
                                ? SafeRTCVideoView(
                                    renderer:
                                        callProvider.callService.remoteRenderer,
                                    objectFit: RTCVideoViewObjectFit
                                        .RTCVideoViewObjectFitCover,
                                    fallback: _buildVideoAvatarFallback(
                                      otherUserName,
                                      otherUserPhoto,
                                    ),
                                  )
                                : _buildVideoAvatarFallback(
                                    otherUserName,
                                    otherUserPhoto,
                                  )),
                    ),

                    // Crisp Border Overlay (Renders seamlessly on top of video feed with no corner bleeding)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.32),
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Top Subtle Identity Badge ("You" or other user)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.60),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.22),
                            width: 0.7,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 5.5,
                              height: 5.5,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color:
                                    (!_isSwapped
                                        ? hasLocalVideo
                                        : hasRemoteVideo)
                                    ? const Color(0xFF22C55E)
                                    : const Color(0xFFEAB308),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              !_isSwapped ? "You" : otherUserName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Camera Flip Icon on Bottom Right of the PiP Card
                    if (!_isSwapped && isMobile && hasLocalVideo)
                      Positioned(
                        bottom: 8,
                        right: 8,
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              callProvider.switchCamera();
                            },
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.black.withValues(alpha: 0.65),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.35),
                                  width: 1.0,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.40),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.flip_camera_ios_rounded,
                                color: Colors.white,
                                size: 16,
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
          ),
        ),
      ),

        // ── 4. Left Vertical Floating Quick Action Bar (Beauty | Blur | Filters)
        AnimatedPositioned(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          left: _showControls ? 16 : -80,
          top: MediaQuery.of(context).size.height * 0.42,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 1. Beauty
              _buildFloatingEffectButton(
                icon: Icons.auto_awesome_rounded,
                label: "Beauty",
                isActive: _isBeautyOn,
                onTap: () {
                  final next = !_isBeautyOn;
                  setState(() => _isBeautyOn = next);
                  callProvider.setFilterState(isBeautyOn: next);
                  _showToast(next ? "Beauty Glow: ON" : "Beauty Glow: OFF");
                },
              ),
              const SizedBox(height: 18),

              // 2. Blur
              _buildFloatingEffectButton(
                icon: Icons.portrait_rounded,
                label: "Blur",
                isActive: _isBlurOn,
                onTap: () {
                  final next = !_isBlurOn;
                  setState(() => _isBlurOn = next);
                  callProvider.setFilterState(isBlurOn: next);
                  _showToast(
                    next ? "Background Blur: ON" : "Background Blur: OFF",
                  );
                },
              ),
              const SizedBox(height: 18),

              // 3. Filters
              _buildFloatingEffectButton(
                icon: Icons.auto_fix_high_rounded,
                label: "Filters",
                isActive: _showFiltersPanel || _selectedFilterIndex > 0,
                onTap: () {
                  setState(() => _showFiltersPanel = !_showFiltersPanel);
                },
              ),
            ],
          ),
        ),

        // ── 5. Bottom Horizontal Control Bar (5 Buttons) ──────────────────
        AnimatedPositioned(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          bottom: _showControls
              ? (MediaQuery.paddingOf(context).bottom + 20)
              : -120,
          left: 0,
          right: 0,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    // 1. Mute
                    _buildVideoBottomBtn(
                      icon: callProvider.isAudioMuted
                          ? Icons.mic_off_rounded
                          : Icons.mic_rounded,
                      label: "Mute",
                      isActive: callProvider.isAudioMuted,
                      activeBgColor: Colors.white.withValues(alpha: 0.25),
                      activeIconColor: const Color(0xFFEF4444),
                      onTap: () {
                        HapticFeedback.lightImpact();
                        callProvider.toggleMute();
                      },
                    ),

                    // 2. Camera Off
                    _buildVideoBottomBtn(
                      icon: callProvider.isVideoOff
                          ? Icons.videocam_off_rounded
                          : Icons.videocam_rounded,
                      label: "Camera Off",
                      isActive: callProvider.isVideoOff,
                      activeBgColor: Colors.white.withValues(alpha: 0.25),
                      activeIconColor: const Color(0xFFEF4444),
                      onTap: () async {
                        HapticFeedback.lightImpact();
                        await callProvider.toggleCamera();
                      },
                    ),

                    // 3. End Call (Vibrant Red)
                    _buildVideoEndCallBtn(callProvider),

                    // 4. Speaker
                    _buildVideoBottomBtn(
                      icon: Icons.volume_up_rounded,
                      label: "Speaker",
                      isActive: callProvider.isSpeakerOn,
                      activeBgColor: const Color(
                        0xFF99D6F9,
                      ).withValues(alpha: 0.35),
                      activeIconColor: const Color(0xFF99D6F9),
                      onTap: () {
                        HapticFeedback.lightImpact();
                        callProvider.toggleSpeaker();
                      },
                    ),

                    // 5. More
                    _buildVideoBottomBtn(
                      icon: Icons.more_horiz_rounded,
                      label: "More",
                      onTap: () =>
                          _showCallOptionsSheet(context, callProvider, true),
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

  // ═══════════════════════════════════════════════════════════════════════════
  // REUSABLE WIDGETS & BUTTON BUILDERS
  // ═══════════════════════════════════════════════════════════════════════════

  /// Audio Screen Circular Call Button with Label
  Widget _buildCircularCallButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool isActive = false,
    Color? activeBgColor,
    Color? activeIconColor,
    Color? activeLabelColor,
  }) {
    final bgColor = isActive
        ? (activeBgColor ?? Colors.white.withValues(alpha: 0.25))
        : Colors.white.withValues(alpha: 0.13);
    final iconColor = isActive
        ? (activeIconColor ?? Colors.white)
        : Colors.white;
    final labelColor = isActive
        ? (activeLabelColor ?? Colors.white)
        : Colors.white.withValues(alpha: 0.85);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(35),
          child: Container(
            width: 66,
            height: 66,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: bgColor,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.12),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(icon, color: iconColor, size: 28),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: TextStyle(
            color: labelColor,
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.2,
          ),
        ),
      ],
    );
  }

  /// Big Red End Call Button for Audio Screen
  Widget _buildEndCallButton(DirectCallProvider callProvider) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: () async {
            HapticFeedback.mediumImpact();
            await callProvider.endCall();
            if (mounted && Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
          },
          borderRadius: BorderRadius.circular(36),
          child: Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFFFF3B30), // Authentic vibrant coral red
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFF3B30).withValues(alpha: 0.45),
                  blurRadius: 22,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: const Icon(
              Icons.call_end_rounded,
              color: Colors.white,
              size: 32,
            ),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          "End Call",
          style: TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.3,
          ),
        ),
      ],
    );
  }

  /// Video Call Left Floating Quick Action Button
  Widget _buildFloatingEffectButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool isActive = false,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            onTap();
          },
          borderRadius: BorderRadius.circular(25),
          child: Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isActive
                  ? const Color(0xFFD4A574).withValues(alpha: 0.4)
                  : Colors.black.withValues(alpha: 0.40),
              border: Border.all(
                color: isActive
                    ? const Color(0xFFD4A574)
                    : Colors.white.withValues(alpha: 0.22),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Icon(
              icon,
              color: isActive ? const Color(0xFFD4A574) : Colors.white,
              size: 24,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: TextStyle(
            color: isActive ? const Color(0xFFD4A574) : Colors.white,
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            shadows: const [Shadow(color: Color(0xCC000000), blurRadius: 4)],
          ),
        ),
      ],
    );
  }

  /// Video Call Bottom 5-Button Control
  Widget _buildVideoBottomBtn({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool isActive = false,
    Color? activeBgColor,
    Color? activeIconColor,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(30),
          child: Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isActive
                  ? (activeBgColor ?? Colors.white.withValues(alpha: 0.25))
                  : Colors.black.withValues(alpha: 0.45),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.16),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(
              icon,
              color: isActive
                  ? (activeIconColor ?? Colors.white)
                  : Colors.white,
              size: 26,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.9),
            fontSize: 12,
            fontWeight: FontWeight.w500,
            shadows: const [Shadow(color: Color(0xCC000000), blurRadius: 4)],
          ),
        ),
      ],
    );
  }

  /// Video Call Vibrant Red End Call Button
  Widget _buildVideoEndCallBtn(DirectCallProvider callProvider) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: () async {
            HapticFeedback.mediumImpact();
            await callProvider.endCall();
            if (mounted && Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
          },
          borderRadius: BorderRadius.circular(34),
          child: Container(
            width: 66,
            height: 66,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFFFF3B30),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFF3B30).withValues(alpha: 0.5),
                  blurRadius: 18,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: const Icon(
              Icons.call_end_rounded,
              color: Colors.white,
              size: 30,
            ),
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          "End Call",
          style: TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w500,
            shadows: [Shadow(color: Color(0xCC000000), blurRadius: 4)],
          ),
        ),
      ],
    );
  }

  /// Video Filter Selector Drawer
  Widget _buildFilterSelectorDrawer() {
    final filters = [
      {"name": "Original", "color": Colors.white},
      {"name": "Warm Glow", "color": const Color(0xFFFFD1A4)},
      {"name": "Cool Breeze", "color": const Color(0xFFBAE6FD)},
      {"name": "Golden Hour", "color": const Color(0xFFFDE68A)},
      {"name": "Noir B&W", "color": Colors.grey},
      {"name": "Vivid", "color": const Color(0xFFF472B6)},
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xF014141E),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white24, width: 1),
      ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: List.generate(filters.length, (index) {
                final isSelected = _selectedFilterIndex == index;
                final f = filters[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6.0),
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      setState(() {
                        _selectedFilterIndex = index;
                      });
                      context.read<DirectCallProvider>().setFilterState(
                        filterIndex: index,
                      );
                      _showToast("Filter applied: ${f['name']}");
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? const Color(0xFFD4A574)
                            : Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isSelected
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.15),
                        ),
                      ),
                      child: Text(
                        f['name'] as String,
                        style: TextStyle(
                          color: isSelected ? Colors.black : Colors.white,
                          fontSize: 12,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
    );
  }

  /// Apply Real-Time Color Filters, Beauty Overlay & Background Blur to a Video Feed
  Widget _applyVideoFilterToFeed({
    required Widget child,
    required int filterIndex,
    required bool isBlurOn,
    required bool isBeautyOn,
  }) {
    Widget filtered = child;

    // 1. Color Matrix Filters
    if (filterIndex == 1) {
      // Warm Glow
      filtered = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          1.15,
          0,
          0,
          0,
          15,
          0,
          1.05,
          0,
          0,
          8,
          0,
          0,
          0.9,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ]),
        child: filtered,
      );
    } else if (filterIndex == 2) {
      // Cool Breeze
      filtered = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          0.9,
          0,
          0,
          0,
          0,
          0,
          1.05,
          0,
          0,
          5,
          0,
          0,
          1.2,
          0,
          20,
          0,
          0,
          0,
          1,
          0,
        ]),
        child: filtered,
      );
    } else if (filterIndex == 3) {
      // Golden Hour
      filtered = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          1.2,
          0,
          0,
          0,
          20,
          0,
          1.1,
          0,
          0,
          15,
          0,
          0,
          0.75,
          0,
          -10,
          0,
          0,
          0,
          1,
          0,
        ]),
        child: filtered,
      );
    } else if (filterIndex == 4) {
      // Noir B&W
      filtered = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          0.33,
          0.59,
          0.11,
          0,
          0,
          0.33,
          0.59,
          0.11,
          0,
          0,
          0.33,
          0.59,
          0.11,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ]),
        child: filtered,
      );
    } else if (filterIndex == 5) {
      // Vivid
      filtered = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          1.2,
          0,
          0,
          0,
          0,
          0,
          1.2,
          0,
          0,
          0,
          0,
          0,
          1.2,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ]),
        child: filtered,
      );
    }

    // 2. Beauty Filter Overlay (Soft Warm Radiance Glow)
    if (isBeautyOn) {
      filtered = Stack(
        fit: StackFit.expand,
        children: [
          filtered,
          Container(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.center,
                radius: 1.1,
                colors: [
                  const Color(0xFFFFE0B2).withValues(alpha: 0.14),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ],
      );
    }

    // 3. Smart Portrait Background Blur (Keeps face & subject sharp, blurs surrounding background)
    if (isBlurOn) {
      filtered = Stack(
        fit: StackFit.expand,
        children: [
          // Base: Crystal clear original video feed
          filtered,

          // Portrait Bokeh Mask: Face & torso center remain 100% sharp, outer room is smoothly blurred
          Positioned.fill(
            child: ShaderMask(
              shaderCallback: (bounds) {
                return RadialGradient(
                  center: const Alignment(0, -0.15),
                  radius: 0.75,
                  colors: [
                    Colors.transparent,
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.45),
                    Colors.black,
                  ],
                  stops: const [0.0, 0.42, 0.68, 1.0],
                ).createShader(bounds);
              },
              blendMode: BlendMode.dstIn,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Container(
                  color: Colors.black.withValues(alpha: 0.04),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return filtered;
  }

  /// Solid Dark Fallback Canvas
  Widget _buildSolidDarkBackground() {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.15),
          radius: 1.2,
          colors: [Color(0xFF231C18), Color(0xFF0F0E11)],
        ),
      ),
    );
  }

  /// Smooth, high-fidelity connecting / receiving overlay for video calls
  Widget _buildConnectingVideoOverlay({
    required String name,
    required String photo,
    required bool isRinging,
    required bool hasLocalVideo,
  }) {
    return Positioned.fill(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28.0),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 26),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: hasLocalVideo ? 0.70 : 0.45),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(
                color: const Color(0xFFD4A574).withValues(alpha: 0.35),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.55),
                  blurRadius: 30,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Animated Glowing Avatar with Ripple Halo
                AnimatedBuilder(
                  animation: _pulseController,
                  builder: (context, child) {
                    final scale = 1.0 + (_pulseController.value * 0.08);
                    final ringOpacity = (1.0 - _pulseController.value) * 0.5;
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        // Ripple Ring
                        Container(
                          width: 124 * scale,
                          height: 124 * scale,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFFD4A574).withValues(alpha: ringOpacity),
                              width: 1.5,
                            ),
                          ),
                        ),
                        // Main Avatar Pod
                        Container(
                          width: 100,
                          height: 100,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFFD4A574),
                              width: 2.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFD4A574).withValues(alpha: 0.30),
                                blurRadius: 20,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          child: ClipOval(
                            child: _isValidImageUrl(photo)
                                ? CachedNetworkImage(
                                    imageUrl: photo.trim(),
                                    fit: BoxFit.cover,
                                    placeholder: (_, _) => _buildInitials(name, fontSize: 32),
                                    errorWidget: (_, _, _) => _buildInitials(name, fontSize: 32),
                                  )
                                : _buildInitials(name, fontSize: 32),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),

                // Contact Name
                Text(
                  name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.3,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 12),

                // Dynamic Smooth Status Pill with Animated Spinner
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6.5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.15),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.0,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            isRinging ? const Color(0xFF38BDF8) : const Color(0xFFD4A574),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isRinging ? "Ringing..." : "Connecting HD Video Call...",
                        style: TextStyle(
                          color: isRinging ? const Color(0xFF38BDF8) : const Color(0xFFE2E8F0),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Encryption & Quality Badge
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.lock_outline_rounded,
                      size: 11,
                      color: Colors.white.withValues(alpha: 0.50),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      "Ultra HD 1080p • 48kHz Studio Audio • E2EE",
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.50),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Video Fallback Avatar when Camera is off or connecting
  Widget _buildVideoAvatarFallback(String name, String photo) {
    final bool hasValidPhoto = _isValidImageUrl(photo);
    return Stack(
      fit: StackFit.expand,
      children: [
        if (hasValidPhoto)
          Positioned.fill(
            child: Opacity(
              opacity: 0.20,
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 25, sigmaY: 25),
                child: CachedNetworkImage(
                  imageUrl: photo.trim(),
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        Container(
          color: hasValidPhoto ? Colors.black.withValues(alpha: 0.65) : const Color(0xFF141318),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 104,
                  height: 104,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFD4A574).withValues(alpha: 0.85),
                      width: 2.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFD4A574).withValues(alpha: 0.25),
                        blurRadius: 22,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: hasValidPhoto
                        ? CachedNetworkImage(
                            imageUrl: photo.trim(),
                            fit: BoxFit.cover,
                            placeholder: (_, _) => _buildInitials(name),
                            errorWidget: (_, _, _) => _buildInitials(name),
                          )
                        : _buildInitials(name),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.videocam_off_rounded, size: 12, color: Colors.white.withValues(alpha: 0.6)),
                      const SizedBox(width: 4),
                      Text(
                        'Camera muted',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.6),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Text Initials Fallback Avatar
  Widget _buildInitials(String name, {double fontSize = 38}) {
    return Container(
      color: const Color(0xFF2A2421),
      alignment: Alignment.center,
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : 'C',
        style: TextStyle(
          color: const Color(0xFFD4A574),
          fontSize: fontSize,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // MODAL SHEETS (Add Call, Message, Options Diagnostics)
  // ═══════════════════════════════════════════════════════════════════════════

  void _showAddCallSheet(BuildContext context, String currentParticipant) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          decoration: BoxDecoration(
            color: const Color(0xFF1E1D24).withValues(alpha: 0.95),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    "Add Participant to Call",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    "You are currently on a call with $currentParticipant",
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.7),
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 20),
                  ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFFD4A574).withValues(alpha: 0.2),
                      ),
                      child: const Icon(
                        Icons.link_rounded,
                        color: Color(0xFFD4A574),
                      ),
                    ),
                    title: const Text(
                      "Copy Call Invite Link",
                      style: TextStyle(color: Colors.white),
                    ),
                    subtitle: const Text(
                      "Share with friends to join room",
                      style: TextStyle(color: Colors.white60, fontSize: 12),
                    ),
                    onTap: () {
                      Clipboard.setData(
                        const ClipboardData(
                          text: "https://cnevoz.app/call/join",
                        ),
                      );
                      Navigator.pop(ctx);
                      _showToast("Call invite link copied!");
                    },
                  ),
                  ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.blueAccent.withValues(alpha: 0.2),
                      ),
                      child: const Icon(
                        Icons.group_add_rounded,
                        color: Colors.blueAccent,
                      ),
                    ),
                    title: const Text(
                      "Invite Contacts",
                      style: TextStyle(color: Colors.white),
                    ),
                    subtitle: const Text(
                      "Choose from your direct chat contacts",
                      style: TextStyle(color: Colors.white60, fontSize: 12),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showToast("Opening contacts list...");
                    },
                  ),
                ],
              ),
        );
      },
    );
  }

  void _showQuickChatSheet(
    BuildContext context,
    String recipientName,
    CallSessionModel activeCall,
  ) {
    final textController = TextEditingController();
    HapticFeedback.lightImpact();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            decoration: BoxDecoration(
              color: const Color(0xFF1E1D24).withValues(alpha: 0.95),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                  border: Border.all(color: Colors.white12),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          "Quick Message to $recipientName",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.white70,
                          ),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: textController,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: "Type a message...",
                        hintStyle: TextStyle(
                          color: Colors.white.withValues(alpha: 0.45),
                        ),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.08),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                        suffixIcon: IconButton(
                          icon: const Icon(
                            Icons.send_rounded,
                            color: Color(0xFFD4A574),
                          ),
                          onPressed: () {
                            final text = textController.text.trim();
                            if (text.isNotEmpty) {
                              Navigator.pop(ctx);
                              _showToast("Message sent to $recipientName");
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        _buildQuickReplyChip(
                          "Can you hear me?",
                          textController,
                        ),
                        _buildQuickReplyChip(
                          "Switching to video",
                          textController,
                        ),
                        _buildQuickReplyChip(
                          "Hold on 1 minute",
                          textController,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
        );
      },
    );
  }

  Widget _buildQuickReplyChip(String text, TextEditingController controller) {
    return ActionChip(
      label: Text(
        text,
        style: const TextStyle(color: Colors.white, fontSize: 11.5),
      ),
      backgroundColor: Colors.white.withValues(alpha: 0.1),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      side: BorderSide.none,
      onPressed: () {
        controller.text = text;
      },
    );
  }

  void _showCallOptionsSheet(
    BuildContext context,
    DirectCallProvider provider,
    bool isVideoCall,
  ) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          decoration: BoxDecoration(
            color: const Color(0xFF1E1D24).withValues(alpha: 0.96),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    "Call Settings & Tools",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Mode Switcher: Voice vs Video
                  ListTile(
                    leading: Icon(
                      isVideoCall
                          ? Icons.phone_rounded
                          : Icons.videocam_rounded,
                      color: const Color(0xFFD4A574),
                    ),
                    title: Text(
                      isVideoCall
                          ? "Switch to Voice Only Call"
                          : "Switch to Video Call",
                      style: const TextStyle(color: Colors.white),
                    ),
                    subtitle: Text(
                      isVideoCall
                          ? "Turns off camera and switches layout"
                          : "Enables camera feed",
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 12,
                      ),
                    ),
                    onTap: () async {
                      Navigator.pop(ctx);
                      setState(() {
                        _isManualVideoMode = !isVideoCall;
                      });
                      if (isVideoCall) {
                        if (!provider.isVideoOff) {
                          await provider.toggleCamera();
                        }
                      } else {
                        if (provider.isVideoOff) {
                          await provider.toggleCamera();
                        }
                      }
                      _showToast(
                        !isVideoCall
                            ? "Switched to Video Mode"
                            : "Switched to Voice Mode",
                      );
                    },
                  ),

                  // Aspect Ratio Toggle
                  if (isVideoCall)
                    ListTile(
                      leading: const Icon(
                        Icons.aspect_ratio_rounded,
                        color: Colors.white70,
                      ),
                      title: Text(
                        _isCoverFit
                            ? "Aspect Ratio: Fill Screen (Cover)"
                            : "Aspect Ratio: Fit",
                        style: const TextStyle(color: Colors.white),
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        _toggleAspectFit();
                      },
                    ),

                  // Diagnostics Info Row
                  ListTile(
                    leading: const Icon(
                      Icons.network_check_rounded,
                      color: Color(0xFF22C55E),
                    ),
                    title: const Text(
                      "WebRTC Quality Diagnostics",
                      style: TextStyle(color: Colors.white),
                    ),
                    subtitle: Text(
                      "HD Stream • Latency: ${provider.roundTripTimeMs > 0 ? '${provider.roundTripTimeMs}ms' : 'Optimal'} • DTLS-SRTP 256-bit",
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 12,
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showToast("Network is HD and Stable");
                    },
                  ),
                ],
              ),
        );
      },
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// 3. CNEVOZ BRAND LOGO WIDGET (Systematic Home Screen CnevozBrandHeader)
// ═════════════════════════════════════════════════════════════════════════════
class CnevozBrandLogoWidget extends StatelessWidget {
  final bool isCentered;
  final String tagText;

  const CnevozBrandLogoWidget({
    super.key,
    this.isCentered = false,
    this.tagText = "CALL",
  });

  @override
  Widget build(BuildContext context) {
    return CnevozBrandHeader(
      iconSize: isCentered ? 28 : 24,
      fontSize: isCentered ? 16 : 14,
      showBadge: true,
      showTag: true,
      tagText: tagText,
      brandColor: Colors.white,
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// 4. ANIMATED AUDIO WAVEFORM VISUALIZER (Cyan/Neon Blue Oscillating Equalizer)
// ═════════════════════════════════════════════════════════════════════════════
class AnimatedAudioWaveformWidget extends StatelessWidget {
  final AnimationController animation;
  final bool isActive;

  const AnimatedAudioWaveformWidget({
    super.key,
    required this.animation,
    required this.isActive,
  });

  @override
  Widget build(BuildContext context) {
    // 31 Symmetrical Bars & Dots
    const int totalBars = 31;
    final centerIndex = (totalBars - 1) / 2;

    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: List.generate(totalBars, (index) {
              // Distance from center determines baseline height
              final distFromCenter = (index - centerIndex).abs();
              final normDist =
                  distFromCenter / centerIndex; // 0.0 at center, 1.0 at edges

              // Harmonic oscillations
              final phase = index * 0.45;
              final wave = math.sin((animation.value * 2 * math.pi) + phase);
              final dynamicFactor = isActive ? (0.3 + 0.7 * (wave.abs())) : 0.2;

              // Center peak height ~28px, edges taper down to small 4px dots
              final maxHeight = 28.0 * (1.0 - (normDist * 0.88));
              final height = (maxHeight * dynamicFactor).clamp(4.0, 32.0);
              final isDot = height <= 5.0 || normDist > 0.85;

              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2.0),
                child: Container(
                  width: isDot ? 4.0 : 3.0,
                  height: isDot ? 4.0 : height,
                  decoration: BoxDecoration(
                    color: const Color(0xFF38BDF8), // Sky blue glow
                    borderRadius: BorderRadius.circular(3),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(
                          0xFF38BDF8,
                        ).withValues(alpha: isActive ? 0.6 : 0.25),
                        blurRadius: isActive ? 6 : 2,
                        spreadRadius: isActive ? 1 : 0,
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        );
      },
    );
  }
}
