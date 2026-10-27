import 'package:flutter/material.dart';

/// 🌟 ChatHeaderStatusTicker
/// Systematic, animated header status widget that:
/// 1. Smoothly oscillates/moves horizontally back and forth (right to left)
/// 2. Handles Online (with live pulsing emerald dot)
/// 3. Handles typing... (with animated bouncing wave dots)
/// 4. Handles Last Seen timestamps with soft edge fade masks so nothing clips harshly
class ChatHeaderStatusTicker extends StatefulWidget {
  final bool isOnline;
  final bool isTyping;
  final String formattedLastSeen;
  final Color onlineColor;
  final Color typingColor;
  final Color textSecondaryColor;

  const ChatHeaderStatusTicker({
    super.key,
    required this.isOnline,
    required this.isTyping,
    required this.formattedLastSeen,
    this.onlineColor = const Color(0xFF22C55E),
    this.typingColor = const Color(0xFF38BDF8),
    this.textSecondaryColor = const Color(0xFF94A3B8),
  });

  @override
  State<ChatHeaderStatusTicker> createState() => _ChatHeaderStatusTickerState();
}

class _ChatHeaderStatusTickerState extends State<ChatHeaderStatusTicker>
    with TickerProviderStateMixin {
  late final AnimationController _moveController;
  late final Animation<double> _slideAnimation;

  late final AnimationController _pulseController;
  late final Animation<double> _pulseScaleAnim;
  late final Animation<double> _pulseOpacityAnim;

  late final AnimationController _typingWaveController;

  @override
  void initState() {
    super.initState();

    // 🌊 1. Smooth, gentle back-and-forth horizontal oscillation (Right <-> Left)
    _moveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3400),
    )..repeat(reverse: true);

    _slideAnimation = Tween<double>(begin: -8.0, end: 10.0).animate(
      CurvedAnimation(
        parent: _moveController,
        curve: Curves.easeInOutSine,
      ),
    );

    // 💚 2. Live Online Pulsing Dot Animation (Heartbeat / Radar glow)
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();

    _pulseScaleAnim = Tween<double>(begin: 1.0, end: 2.2).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeOutQuad),
    );

    _pulseOpacityAnim = Tween<double>(begin: 0.75, end: 0.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeOutQuad),
    );

    // ✍️ 3. Bouncing typing wave dots animation
    _typingWaveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _moveController.dispose();
    _pulseController.dispose();
    _typingWaveController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth > 0
            ? constraints.maxWidth
            : 220.0;

        Widget content;
        if (widget.isTyping) {
          content = _buildTypingContent();
        } else if (widget.isOnline) {
          content = _buildOnlineContent();
        } else {
          content = _buildLastSeenContent();
        }

        return SizedBox(
          width: availableWidth,
          height: 18,
          child: ClipRect(
            child: ShaderMask(
              shaderCallback: (Rect bounds) {
                return const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    Colors.transparent,
                    Colors.black,
                    Colors.black,
                    Colors.transparent,
                  ],
                  stops: [0.0, 0.03, 0.95, 1.0],
                ).createShader(bounds);
              },
              blendMode: BlendMode.dstIn,
              child: AnimatedBuilder(
                animation: _slideAnimation,
                builder: (context, child) {
                  return Transform.translate(
                    offset: Offset(_slideAnimation.value, 0),
                    child: child,
                  );
                },
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: child,
                  ),
                  child: content,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// ✍️ Typing status with animated bouncing wave dots
  Widget _buildTypingContent() {
    return Row(
      key: const ValueKey("status_typing"),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _buildBouncingTypingDots(),
        const SizedBox(width: 5),
        Text(
          "typing...",
          style: TextStyle(
            color: widget.typingColor,
            fontSize: 12.2,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
          ),
        ),
      ],
    );
  }

  /// 3 Bouncing Dots for typing indicator
  Widget _buildBouncingTypingDots() {
    return AnimatedBuilder(
      animation: _typingWaveController,
      builder: (context, _) {
        final progress = _typingWaveController.value;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final phase = (progress - (i * 0.22)) % 1.0;
            final bounceY = -2.5 * (phase < 0.5 ? (1.0 - (phase * 2 - 1).abs()) : 0.0);
            return Transform.translate(
              offset: Offset(0, bounceY),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 1.2),
                width: 3.5,
                height: 3.5,
                decoration: BoxDecoration(
                  color: widget.typingColor,
                  shape: BoxShape.circle,
                ),
              ),
            );
          }),
        );
      },
    );
  }

  /// 💚 Live Online status with pulsing green radar dot
  Widget _buildOnlineContent() {
    return Row(
      key: const ValueKey("status_online"),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 14,
          height: 14,
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedBuilder(
                animation: _pulseController,
                builder: (context, _) {
                  return Transform.scale(
                    scale: _pulseScaleAnim.value,
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: widget.onlineColor.withValues(
                          alpha: _pulseOpacityAnim.value,
                        ),
                      ),
                    ),
                  );
                },
              ),
              Container(
                width: 6.5,
                height: 6.5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.onlineColor,
                  boxShadow: [
                    BoxShadow(
                      color: widget.onlineColor.withValues(alpha: 0.6),
                      blurRadius: 4,
                      spreadRadius: 0.5,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        Text(
          "Online",
          style: TextStyle(
            color: widget.onlineColor,
            fontSize: 12.2,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
        ),
      ],
    );
  }

  /// 🕒 Offline last seen status with clean clock icon
  Widget _buildLastSeenContent() {
    return Row(
      key: ValueKey("status_${widget.formattedLastSeen}"),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(
          Icons.schedule_rounded,
          size: 11.5,
          color: widget.textSecondaryColor.withValues(alpha: 0.75),
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            widget.formattedLastSeen,
            style: TextStyle(
              color: widget.textSecondaryColor,
              fontSize: 12.0,
              fontWeight: FontWeight.w400,
              letterSpacing: -0.1,
            ),
            maxLines: 1,
            overflow: TextOverflow.visible,
          ),
        ),
      ],
    );
  }
}
