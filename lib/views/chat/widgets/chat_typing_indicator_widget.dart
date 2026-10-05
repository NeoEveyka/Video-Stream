import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../widgets/fast_network_image.dart';

/// 💭 Authentic iOS / WhatsApp Style Thought Bubble Typing Indicator
/// Exactly matches the iconic thought bubble with animated 3-dot bounce
/// and 2 trailing tail circles for a premium, responsive messaging experience.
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
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Thought bubble colors matching the provided design
    final bubbleColor = isDark ? const Color(0xFF2C3746) : const Color(0xFFD6DBE1);
    final dotColor = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);

    final initial = widget.userName.isNotEmpty
        ? widget.userName[0].toUpperCase()
        : '?';

    final screenWidth = MediaQuery.of(context).size.width;
    final isSmallScreen = screenWidth < 360;

    return Padding(
      padding: EdgeInsets.only(
        left: isSmallScreen ? 6.0 : 12.0,
        right: isSmallScreen ? 24.0 : 48.0,
        bottom: 8.0,
        top: 4.0,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Mini Profile Avatar on Left
          Container(
            width: isSmallScreen ? 24 : 28,
            height: isSmallScreen ? 24 : 28,
            margin: const EdgeInsets.only(bottom: 2, right: 8),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark ? const Color(0xFF1E293B) : const Color(0xFFCBD5E1),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.15),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: ClipOval(
              child: widget.userPhoto != null && widget.userPhoto!.isNotEmpty
                  ? FastNetworkImage(
                      imageUrl: widget.userPhoto!,
                      width: isSmallScreen ? 24 : 28,
                      height: isSmallScreen ? 24 : 28,
                      fit: BoxFit.cover,
                      memCacheWidth: 80,
                    )
                  : Center(
                      child: Text(
                        initial,
                        style: TextStyle(
                          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                          fontSize: isSmallScreen ? 11 : 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
            ),
          ),

          // 💭 Thought Bubble Container Stack (Pill + 2 Trailing Circles)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // 1. Main Capsule/Pill Thought Bubble
              Container(
                constraints: BoxConstraints(
                  minWidth: isSmallScreen ? 64 : 74,
                  maxWidth: isSmallScreen ? 110 : 130,
                  minHeight: isSmallScreen ? 34 : 38,
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: isSmallScreen ? 14 : 18,
                  vertical: isSmallScreen ? 8 : 10,
                ),
                decoration: BoxDecoration(
                  color: bubbleColor,
                  borderRadius: BorderRadius.circular(30),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.08),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Center(
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, child) {
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(3, (index) {
                          // Staggered smooth bouncing sine wave
                          final phaseShift = index * (math.pi / 2.2);
                          final wave = math.sin((_controller.value * 2 * math.pi) - phaseShift);
                          final normalized = ((wave + 1) / 2).clamp(0.0, 1.0);
                          final yOffset = -4.5 * normalized;
                          final dotScale = 0.88 + (0.22 * normalized);
                          final dotOpacity = 0.55 + (0.45 * normalized);

                          return Transform.translate(
                            offset: Offset(0, yOffset),
                            child: Transform.scale(
                              scale: dotScale,
                              child: Container(
                                margin: EdgeInsets.symmetric(
                                  horizontal: isSmallScreen ? 2.5 : 3.5,
                                ),
                                width: isSmallScreen ? 7.0 : 8.5,
                                height: isSmallScreen ? 7.0 : 8.5,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: dotColor.withValues(alpha: dotOpacity),
                                ),
                              ),
                            ),
                          );
                        }),
                      );
                    },
                  ),
                ),
              ),

              const SizedBox(height: 1.5),

              // 2. Trailing Thought Bubble Circles (Medium & Small)
              Padding(
                padding: const EdgeInsets.only(left: 4.0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Medium Tail Circle
                    Container(
                      width: isSmallScreen ? 9.5 : 12.0,
                      height: isSmallScreen ? 9.5 : 12.0,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: bubbleColor,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06),
                            blurRadius: 3,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 1.0),

              // Smallest Tail Circle (Offset to bottom-left)
              Padding(
                padding: const EdgeInsets.only(left: 0.0),
                child: Container(
                  width: isSmallScreen ? 5.5 : 7.0,
                  height: isSmallScreen ? 5.5 : 7.0,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: bubbleColor,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.04),
                        blurRadius: 2,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
