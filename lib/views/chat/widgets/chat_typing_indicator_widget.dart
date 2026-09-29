import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../widgets/fast_network_image.dart';

class ChatTypingIndicatorWidget extends StatefulWidget {
  final String userName;
  final String? userPhoto;

  const ChatTypingIndicatorWidget({
    super.key,
    required this.userName,
    this.userPhoto,
  });

  @override
  State<ChatTypingIndicatorWidget> createState() =>
      _ChatTypingIndicatorWidgetState();
}

class _ChatTypingIndicatorWidgetState extends State<ChatTypingIndicatorWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final initial = widget.userName.isNotEmpty
        ? widget.userName[0].toUpperCase()
        : '?';

    return Padding(
      padding: const EdgeInsets.only(left: 8.0, right: 48.0, bottom: 6.0, top: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Mini Avatar on left
          Container(
            width: 28,
            height: 28,
            margin: const EdgeInsets.only(bottom: 2, right: 6),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFF1E293B),
            ),
            child: ClipOval(
              child: widget.userPhoto != null && widget.userPhoto!.isNotEmpty
                  ? FastNetworkImage(
                      imageUrl: widget.userPhoto!,
                      width: 28,
                      height: 28,
                      fit: BoxFit.cover,
                      memCacheWidth: 80,
                    )
                  : Center(
                      child: Text(
                        initial,
                        style: const TextStyle(
                          color: Color(0xFF2AABEE),
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
            ),
          ),

          // Structured Telegram Bubble with 3 Bouncing Dots
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF17212B),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(16),
                bottomRight: Radius.circular(16),
                bottomLeft: Radius.circular(4),
              ),
              border: Border.all(
                color: const Color(0xFF232E3C),
                width: 0.8,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.userName,
                  style: const TextStyle(
                    color: Color(0xFF2AABEE),
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  "typing",
                  style: TextStyle(
                    color: Color(0xFF8E9BAE),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 8),

                // 3 Synchronized Telegram Wave Bouncing Dots
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(3, (index) {
                        final phaseShift = index * (math.pi / 2.5);
                        final wave = math.sin((_controller.value * 2 * math.pi) - phaseShift);
                        final normalized = ((wave + 1) / 2).clamp(0.0, 1.0);
                        final yOffset = -3.5 * normalized;
                        final opacity = 0.35 + (0.65 * normalized);

                        return Transform.translate(
                          offset: Offset(0, yOffset),
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 1.5),
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xFF2AABEE).withValues(alpha: opacity),
                            ),
                          ),
                        );
                      }),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
