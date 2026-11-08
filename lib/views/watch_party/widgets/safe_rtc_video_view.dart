import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

/// Safe RTCVideoView wrapper that prevents Windows/Desktop & Mobile texture crashes
/// when an RTCVideoRenderer is uninitialized, textureId is null, disposed, or video track is missing.
class SafeRTCVideoView extends StatelessWidget {
  final RTCVideoRenderer renderer;
  final bool mirror;
  final RTCVideoViewObjectFit objectFit;
  final Widget? fallback;

  const SafeRTCVideoView({
    super.key,
    required this.renderer,
    this.mirror = false,
    this.objectFit = RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
    this.fallback,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<RTCVideoValue>(
      valueListenable: renderer,
      builder: (context, value, _) {
        final hasValidTexture = renderer.textureId != null;
        bool hasVideoTrack = false;
        try {
          hasVideoTrack = renderer.srcObject != null &&
              renderer.srcObject!.getVideoTracks().isNotEmpty &&
              renderer.srcObject!.getVideoTracks().any((t) => t.enabled);
        } catch (_) {}

        if (!hasValidTexture || !hasVideoTrack) {
          return fallback ?? const SizedBox.shrink();
        }

        final hasDimensions = value.width > 0 && value.height > 0;

        try {
          final videoView = RTCVideoView(
            renderer,
            key: ValueKey('safe_rtc_view_${renderer.textureId}'),
            mirror: mirror,
            objectFit: objectFit,
          );

          // If frame dimensions are not yet reported by the platform channel,
          // keep the RTCVideoView mounted so the underlying native texture starts
          // receiving frames, while overlaying fallback until the first frame renders.
          if (!hasDimensions && fallback != null) {
            return Stack(
              fit: StackFit.expand,
              children: [
                videoView,
                fallback!,
              ],
            );
          }

          return videoView;
        } catch (e) {
          debugPrint("SafeRTCVideoView render caught: $e");
          return fallback ?? const SizedBox.shrink();
        }
      },
    );
  }
}
