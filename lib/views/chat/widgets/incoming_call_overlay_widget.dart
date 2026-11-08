import 'package:flutter/material.dart';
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
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Material(
              color: Colors.transparent,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E2028),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.4)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.6),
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
                onTap: () => callProvider.declineIncomingCall(),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.danger,
                  ),
                  child: const Icon(Icons.call_end_rounded, color: Colors.white, size: 18),
                ),
              ),
              const SizedBox(width: 8),

              // Accept Button (Green)
              InkWell(
                onTap: () {
                  appNavigatorKey.currentState?.push(
                    MaterialPageRoute(
                      builder: (_) => DirectCallScreen(call: incomingCall),
                    ),
                  );
                  callProvider.answerCall(incomingCall);
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.success,
                  ),
                  child: Icon(
                    isVideo ? Icons.videocam_rounded : Icons.call_rounded,
                    color: Colors.white,
                    size: 18,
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
);
  }
}
