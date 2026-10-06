import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../services/chat_theme_service.dart';
import '../../../widgets/fast_network_image.dart';

/// 💬 Modern, Sleek Chat Typing Indicator Widget
/// Matches WhatsApp / Telegram / iMessage style with compact bubble,
/// theme-aware background, and smooth 3-dot staggered wave bounce.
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
    final currentTheme = ChatThemeService.instance.currentTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bubbleColor = currentTheme.bubbleColorOther;
    final baseDotColor = isDark
        ? const Color(0xFF94A3B8)
        : const Color(0xFF64748B);

    final initial = widget.userName.isNotEmpty
        ? widget.userName[0].toUpperCase()
        : '?';

    return Padding(
      padding: const EdgeInsets.only(
        left: 8.0,
        right: 48.0,
        bottom: 6.0,
        top: 2.0,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // 1. Mini Profile Avatar
          _buildMiniAvatar(initial, isDark),
          const SizedBox(width: 6),

          // 2. Compact Typing Message Bubble
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 10,
            ),
            decoration: BoxDecoration(
              color: bubbleColor,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(16),
                bottomRight: Radius.circular(16),
                bottomLeft: Radius.circular(4),
              ),
              border: Border.all(
                color: currentTheme.isLight
                    ? const Color(0xFFE5DFD3)
                    : Colors.white.withValues(alpha: 0.08),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: currentTheme.isLight
                      ? const Color(0x120A1128)
                      : Colors.black.withValues(alpha: 0.22),
                  blurRadius: 5,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: List.generate(3, (index) {
                    // Staggered smooth bouncing sine wave
                    final phaseShift = index * (math.pi / 2.5);
                    final wave = math.sin((_controller.value * 2 * math.pi) - phaseShift);
                    final normalized = ((wave + 1) / 2).clamp(0.0, 1.0);
                    final yOffset = -3.5 * normalized;
                    final dotScale = 0.85 + (0.25 * normalized);
                    final dotOpacity = 0.45 + (0.55 * normalized);

                    return Transform.translate(
                      offset: Offset(0, yOffset),
                      child: Transform.scale(
                        scale: dotScale,
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 2.5),
                          width: 6.0,
                          height: 6.0,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: baseDotColor.withValues(alpha: dotOpacity),
                          ),
                        ),
                      ),
                    );
                  }),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniAvatar(String initial, bool isDark) {
    if (widget.userPhoto != null && widget.userPhoto!.isNotEmpty) {
      return Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isDark ? const Color(0xFF1E293B) : const Color(0xFFCBD5E1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 3,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: ClipOval(
          child: FastNetworkImage(
            imageUrl: widget.userPhoto!,
            width: 28,
            height: 28,
            fit: BoxFit.cover,
            memCacheWidth: 80,
          ),
        ),
      );
    }

    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFF0284C7),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
