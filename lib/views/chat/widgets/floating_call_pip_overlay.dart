import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/call_session_model.dart';
import '../../../providers/direct_call_provider.dart';
import '../../../utils/constants.dart';
import '../../../../main.dart' show appNavigatorKey;
import '../sub_screens/direct_call_screen.dart';

class FloatingCallPipOverlay extends StatefulWidget {
  const FloatingCallPipOverlay({super.key});

  @override
  State<FloatingCallPipOverlay> createState() => _FloatingCallPipOverlayState();
}

class _FloatingCallPipOverlayState extends State<FloatingCallPipOverlay> {
  Offset _bubbleOffset = const Offset(20, 120);

  String _formatDuration(int totalSecs) {
    final mins = (totalSecs ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSecs % 60).toString().padLeft(2, '0');
    return "$mins:$secs";
  }

  @override
  Widget build(BuildContext context) {
    final callProvider = context.watch<DirectCallProvider>();

    // Only show if user is in active call and PIP mode is active (DirectCallScreen minimized)
    if (!callProvider.isInCall || callProvider.currentCall == null || !callProvider.isPipActive) {
      return const SizedBox.shrink();
    }

    final activeCall = callProvider.currentCall!;
    final isCaller = activeCall.callerId == callProvider.currentUser?.uid;
    final otherName = isCaller
        ? (activeCall.receiverName.isNotEmpty ? activeCall.receiverName : 'Friend')
        : (activeCall.callerName.isNotEmpty ? activeCall.callerName : 'Friend');
    final isVideo = activeCall.callType == DirectCallType.video;

    final screenSize = MediaQuery.of(context).size;
    final clampedX = _bubbleOffset.dx.clamp(10.0, screenSize.width - 180.0);
    final clampedY = _bubbleOffset.dy.clamp(50.0, screenSize.height - 120.0);

    return Positioned(
      left: clampedX,
      top: clampedY,
      child: Material(
        color: Colors.transparent,
        child: GestureDetector(
          onPanUpdate: (details) {
            setState(() {
              _bubbleOffset += details.delta;
            });
          },
          onTap: () {
            callProvider.setPipActive(false);
            appNavigatorKey.currentState?.push(
              MaterialPageRoute(
                builder: (_) => DirectCallScreen(call: activeCall),
              ),
            );
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF1B1F28),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: Colors.greenAccent.withValues(alpha: 0.6),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.greenAccent.withValues(alpha: 0.2),
                  blurRadius: 16,
                  spreadRadius: 2,
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.5),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Live pulsating green dot
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Colors.greenAccent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),

                // Icon
                Icon(
                  isVideo ? Icons.videocam_rounded : Icons.phone_in_talk_rounded,
                  color: Colors.white,
                  size: 16,
                ),
                const SizedBox(width: 6),

                // Name & Duration
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      otherName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      _formatDuration(callProvider.callDurationSeconds),
                      style: const TextStyle(
                        color: Colors.greenAccent,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 8),

                // End Call shortcut button
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    callProvider.endCall();
                  },
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: const BoxDecoration(
                      color: AppColors.danger,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.call_end_rounded,
                      color: Colors.white,
                      size: 13,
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
}
