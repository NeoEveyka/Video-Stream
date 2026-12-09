import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../services/chat_theme_service.dart';
import '../../../widgets/fast_network_image.dart';

/// 💬 Modern, Sleek Chat Typing Indicator Widget
/// Structured like Telegram / WhatsApp / iMessage with compact bubble,
/// mini avatar with online accent, theme-aware bubble, and smooth 3-dot staggered wave bounce.
class ChatTypingIndicatorWidget extends StatefulWidget {
  final String userName;
  final String? userPhoto;
  final ChatThemeModel? currentTheme;
  final String? chatId;

  const ChatTypingIndicatorWidget({
    super.key,
    required this.userName,
    this.userPhoto,
    this.currentTheme,
    this.chatId,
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
      duration: const Duration(milliseconds: 1250),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentTheme = widget.currentTheme ??
        ChatThemeService.instance.getEffectiveTheme(widget.chatId);

    final bubbleColor = currentTheme.bubbleColorOther;
    final dotColor = currentTheme.accentColor;

    final initial = widget.userName.isNotEmpty
        ? widget.userName[0].toUpperCase()
        : '?';

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      builder: (context, enterVal, child) {
        return Opacity(
          opacity: enterVal,
          child: Transform.translate(
            offset: Offset(0, 8 * (1 - enterVal)),
            child: child,
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.only(
          left: 6.0,
          right: 48.0,
          bottom: 4.0,
          top: 4.0,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // 1. Mini Profile Avatar with subtle online ring
            _buildMiniAvatar(initial, Theme.of(context).brightness == Brightness.dark, currentTheme),
            const SizedBox(width: 8),

            // 2. Structured Typing Message Bubble (label + 3 floating bouncing wave dots)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 13,
                vertical: 9,
              ),
              decoration: BoxDecoration(
                gradient: currentTheme.isLight
                    ? null
                    : LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          bubbleColor,
                          Color.lerp(bubbleColor, currentTheme.accentColor, 0.08) ?? bubbleColor,
                        ],
                      ),
                color: currentTheme.isLight ? bubbleColor : null,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(18),
                  topRight: Radius.circular(18),
                  bottomRight: Radius.circular(18),
                  bottomLeft: Radius.circular(5),
                ),
                border: Border.all(
                  color: currentTheme.isLight
                      ? const Color(0xFFE2E8F0)
                      : currentTheme.accentColor.withValues(alpha: 0.22),
                  width: 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: currentTheme.isLight
                        ? const Color(0x120A1128)
                        : Colors.black.withValues(alpha: 0.24),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    "typing",
                    style: TextStyle(
                      color: currentTheme.textSecondary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(width: 7),
                  AnimatedBuilder(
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
                          final yOffset = -3.4 * normalized;
                          final dotScale = 0.85 + (0.28 * normalized);
                          final dotOpacity = 0.45 + (0.55 * normalized);

                          return Transform.translate(
                            offset: Offset(0, yOffset),
                            child: Transform.scale(
                              scale: dotScale,
                              child: Container(
                                margin: const EdgeInsets.symmetric(horizontal: 2.0),
                                width: 6.0,
                                height: 6.0,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    colors: [
                                      dotColor.withValues(alpha: dotOpacity),
                                      currentTheme.secondaryGlow.withValues(alpha: dotOpacity),
                                    ],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: dotColor.withValues(alpha: 0.32 * normalized),
                                      blurRadius: 3,
                                      spreadRadius: 0.4,
                                    ),
                                  ],
                                ),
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
      ),
    );
  }

  Widget _buildMiniAvatar(String initial, bool isDark, ChatThemeModel currentTheme) {
    if (widget.userPhoto != null && widget.userPhoto!.isNotEmpty) {
      return Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: currentTheme.accentColor.withValues(alpha: 0.4),
            width: 1.2,
          ),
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
            width: 30,
            height: 30,
            fit: BoxFit.cover,
            memCacheWidth: 80,
          ),
        ),
      );
    }

    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: currentTheme.accentColor,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.2),
          width: 1.2,
        ),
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
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

/// 🫧 Animated Floating 3-Dots Typing Indicator
/// Staggered sine-wave bouncing dots with subtle glow and scaling.
/// Can be rendered as floating dots or within a sleek floating capsule.
class ChatFloatingTypingDots extends StatefulWidget {
  final Color color;
  final double dotSize;
  final double spacing;
  final bool showBackground;
  final EdgeInsetsGeometry? padding;

  const ChatFloatingTypingDots({
    super.key,
    this.color = const Color(0xFF10B981),
    this.dotSize = 4.2,
    this.spacing = 2.0,
    this.showBackground = true,
    this.padding,
  });

  @override
  State<ChatFloatingTypingDots> createState() => _ChatFloatingTypingDotsState();
}

class _ChatFloatingTypingDotsState extends State<ChatFloatingTypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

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
    final dotsWidget = AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: List.generate(3, (index) {
            final phaseShift = index * (math.pi / 2.5);
            final wave = math.sin((_controller.value * 2 * math.pi) - phaseShift);
            final normalized = ((wave + 1) / 2).clamp(0.0, 1.0);
            final yOffset = -3.2 * normalized;
            final dotScale = 0.82 + (0.32 * normalized);
            final opacity = 0.45 + (0.55 * normalized);

            return Transform.translate(
              offset: Offset(0, yOffset),
              child: Transform.scale(
                scale: dotScale,
                child: Container(
                  margin: EdgeInsets.symmetric(horizontal: widget.spacing),
                  width: widget.dotSize,
                  height: widget.dotSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.color.withValues(alpha: opacity),
                    boxShadow: [
                      BoxShadow(
                        color: widget.color.withValues(alpha: 0.35 * normalized),
                        blurRadius: 3,
                        spreadRadius: 0.4,
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        );
      },
    );

    if (!widget.showBackground) return dotsWidget;

    return Container(
      padding: widget.padding ??
          const EdgeInsets.symmetric(horizontal: 7.0, vertical: 2.5),
      decoration: BoxDecoration(
        color: widget.color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: widget.color.withValues(alpha: 0.28),
          width: 0.8,
        ),
      ),
      child: dotsWidget,
    );
  }
}
