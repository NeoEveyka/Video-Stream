import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/call_session_model.dart';
import '../../../providers/direct_call_provider.dart';
import '../../../utils/constants.dart';
import '../../../../main.dart' show appNavigatorKey;
import '../sub_screens/direct_call_screen.dart';

class IncomingCallOverlayWidget extends StatelessWidget {
  const IncomingCallOverlayWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final callProvider = context.watch<DirectCallProvider>();
    final incomingCall = callProvider.incomingCall;

    if (incomingCall == null) {
      return const SizedBox.shrink();
    }

    final isVideo = incomingCall.callType == DirectCallType.video;
    final callerName = incomingCall.callerName.isNotEmpty ? incomingCall.callerName : 'Friend';
    final hasValidPhoto = incomingCall.callerPhoto.trim().isNotEmpty &&
        (incomingCall.callerPhoto.trim().startsWith('http://') ||
            incomingCall.callerPhoto.trim().startsWith('https://'));

    return Positioned(
      top: 40,
      left: 0,
      right: 0,
      child: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0.0, end: 1.0),
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          builder: (context, animVal, child) {
            return Opacity(
              opacity: animVal,
              child: Transform.translate(
                offset: Offset(0, -24 * (1 - animVal)),
                child: child,
              ),
            );
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Material(
                color: Colors.transparent,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF141C24), Color(0xFF1B2734)],
                    ),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: const Color(0xFF00A884).withValues(alpha: 0.45),
                      width: 1.1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.65),
                        blurRadius: 24,
                        spreadRadius: 2,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
              // Caller Avatar
              CircleAvatar(
                radius: 22,
                backgroundColor: AppColors.primary,
                backgroundImage: hasValidPhoto
                    ? CachedNetworkImageProvider(incomingCall.callerPhoto.trim())
                    : null,
                onBackgroundImageError: hasValidPhoto ? (_, _) {} : null,
                child: !hasValidPhoto
                    ? Text(
                        callerName.isNotEmpty ? callerName[0].toUpperCase() : 'U',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                      )
                    : null,
              ),
              const SizedBox(width: 12),

              // Caller Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      callerName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(
                          isVideo ? Icons.videocam_rounded : Icons.phone_in_talk_rounded,
                          color: AppColors.primaryLight,
                          size: 13,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          isVideo ? "Incoming Video Call..." : "Incoming Voice Call...",
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Decline Button (Red)
              InkWell(
                onTap: () {
                  HapticFeedback.mediumImpact();
                  callProvider.declineIncomingCall();
                },
                borderRadius: BorderRadius.circular(22),
                child: Container(
                  padding: const EdgeInsets.all(11),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFFEF4444),
                  ),
                  child: const Icon(Icons.call_end_rounded, color: Colors.white, size: 19),
                ),
              ),
              const SizedBox(width: 10),

              // Accept Button (WhatsApp Emerald Green)
              InkWell(
                onTap: () {
                  HapticFeedback.mediumImpact();
                  appNavigatorKey.currentState?.push(
                    MaterialPageRoute(
                      builder: (_) => DirectCallScreen(call: incomingCall),
                    ),
                  );
                  callProvider.answerCall(incomingCall);
                },
                borderRadius: BorderRadius.circular(22),
                child: Container(
                  padding: const EdgeInsets.all(11),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFF00A884),
                  ),
                  child: Icon(
                    isVideo ? Icons.videocam_rounded : Icons.call_rounded,
                    color: Colors.white,
                    size: 19,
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
);
  }
}
