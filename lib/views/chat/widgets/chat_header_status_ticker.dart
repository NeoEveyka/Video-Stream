import 'dart:async';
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
  late final AnimationController _pulseController;
  late final Animation<double> _pulseScaleAnim;
  late final Animation<double> _pulseOpacityAnim;
  late final AnimationController _typingWaveController;
  bool _smoothedIsOnline = false;
  Timer? _onlineDebounceTimer;

  @override
  void initState() {
    super.initState();
    _smoothedIsOnline = widget.isOnline;

    // 🌊 1. Horizontal scroll controller (only active when content overflows header width)
    _moveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 6000),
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
  void didUpdateWidget(covariant ChatHeaderStatusTicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isOnline != widget.isOnline) {
      _onlineDebounceTimer?.cancel();
      // ⏱️ 1-second delay smoothing for Active Status so it never flickers on/off rapidly
      _onlineDebounceTimer = Timer(const Duration(milliseconds: 1000), () {
        if (mounted && _smoothedIsOnline != widget.isOnline) {
          setState(() {
            _smoothedIsOnline = widget.isOnline;
          });
        }
      });
    }
  }

  @override
  void dispose() {
    _onlineDebounceTimer?.cancel();
    _moveController.dispose();
    _pulseController.dispose();
    _typingWaveController.dispose();
    super.dispose();
  }

  /// Measures exact intrinsic width of status content to know if it overflows available space
  double _calculateContentWidth(BuildContext context) {
    final textScaler = MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling;
    final textDirection = Directionality.maybeOf(context) ?? TextDirection.ltr;

    if (widget.isTyping) {
      // Floating capsule with 3 bouncing dots (~36px)
      return 36.0;
    }

    if (_smoothedIsOnline) {
      final tp = TextPainter(
        text: const TextSpan(
          text: "Online",
          style: TextStyle(
            fontSize: 12.2,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
        ),
        textDirection: textDirection,
        textScaler: textScaler,
        maxLines: 1,
      )..layout();
      // 14px dot container + 4px gap + text width
      return 14.0 + 4.0 + tp.width;
    }

    final lastSeen = widget.formattedLastSeen.trim();
    if (lastSeen.isEmpty) return 0.0;

    final tp = TextPainter(
      text: TextSpan(
        text: lastSeen,
        style: const TextStyle(
          fontSize: 12.0,
          fontWeight: FontWeight.w400,
          letterSpacing: -0.1,
        ),
      ),
      textDirection: textDirection,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    // 11.5px clock icon + 4px gap + text width
    return 11.5 + 4.0 + tp.width;
  }

  /// Calculates smooth marquee offset: pause at start -> slide to end -> pause at end -> slide back
  double _calculateScrollOffset(double t, double maxScroll) {
    // 1. Pause at the beginning (0% - 22%) so start is clearly readable
    if (t < 0.22) {
      return 0.0;
    }
    // 2. Smoothly scroll to the end (22% - 50%)
    if (t < 0.50) {
      final p = (t - 0.22) / 0.28;
      final curved = Curves.easeInOutCubic.transform(p);
      return -maxScroll * curved;
    }
    // 3. Pause at the end (50% - 72%) so timestamp/date is clearly readable
    if (t < 0.72) {
      return -maxScroll;
    }
    // 4. Smoothly scroll back to the beginning (72% - 100%)
    final p = (t - 0.72) / 0.28;
    final curved = Curves.easeInOutCubic.transform(p);
    return -maxScroll * (1.0 - curved);
  }

  /// Synchronizes animation controller based on whether the text overflows available space
  void _syncMoveAnimation(bool shouldMove, double overflow) {
    if (!mounted) return;

    if (shouldMove) {
      final neededDuration = Duration(
        milliseconds: (4800 + (overflow * 20)).clamp(5000, 9000).toInt(),
      );
      if (_moveController.duration != neededDuration) {
        _moveController.duration = neededDuration;
      }
      if (!_moveController.isAnimating) {
        _moveController.repeat();
      }
    } else {
      if (_moveController.isAnimating) {
        _moveController.stop();
        _moveController.reset();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : 220.0;

        Widget content;
        if (widget.isTyping) {
          content = _buildTypingContent();
        } else if (_smoothedIsOnline) {
          content = _buildOnlineContent();
        } else {
          content = _buildLastSeenContent();
        }

        final contentWidth = _calculateContentWidth(context);
        final overflow = contentWidth - availableWidth;
        final shouldMove = overflow > 1.0;

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _syncMoveAnimation(shouldMove, overflow);
        });

        // 🌟 If content fits within available width, keep it strictly in its place (no movement)
        if (!shouldMove) {
          return SizedBox(
            width: availableWidth,
            height: 20,
            child: Align(
              alignment: Alignment.centerLeft,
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
          );
        }

        // 🌊 If content overflows (not fully visible), smoothly oscillate left & right so user can read everything
        final maxScroll = overflow + 6.0;

        return SizedBox(
          width: availableWidth,
          height: 20,
          child: ClipRect(
            child: AnimatedBuilder(
              animation: _moveController,
              builder: (context, _) {
                final currentOffset = _calculateScrollOffset(
                  _moveController.value,
                  maxScroll,
                );

                final fadeLeft = currentOffset < -2.0;
                final fadeRight = currentOffset > (-maxScroll + 2.0);

                Widget translatedChild = Transform.translate(
                  offset: Offset(currentOffset, 0),
                  child: OverflowBox(
                    minWidth: 0.0,
                    maxWidth: double.infinity,
                    minHeight: 0.0,
                    maxHeight: 20.0,
                    alignment: Alignment.centerLeft,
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
                );

                if (!fadeLeft && !fadeRight) {
                  return translatedChild;
                }

                return ShaderMask(
                  shaderCallback: (Rect bounds) {
                    return LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        fadeLeft ? Colors.transparent : Colors.black,
                        Colors.black,
                        Colors.black,
                        fadeRight ? Colors.transparent : Colors.black,
                      ],
                      stops: const [0.0, 0.05, 0.95, 1.0],
                    ).createShader(bounds);
                  },
                  blendMode: BlendMode.dstIn,
                  child: translatedChild,
                );
              },
            ),
          ),
        );
      },
    );
  }

  /// ✍️ Typing status with animated bouncing floating wave dots
  Widget _buildTypingContent() {
    return Container(
      key: const ValueKey("status_typing"),
      padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 3.0),
      decoration: BoxDecoration(
        color: widget.typingColor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: widget.typingColor.withValues(alpha: 0.28),
          width: 0.8,
        ),
      ),
      child: _buildBouncingTypingDots(),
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
            final phase = (progress - (i * 0.24)) % 1.0;
            final bounceY = -2.8 * (phase < 0.5 ? (1.0 - (phase * 2 - 1).abs()) : 0.0);
            final scale = 0.85 + (0.35 * (phase < 0.5 ? (1.0 - (phase * 2 - 1).abs()) : 0.0));
            return Transform.translate(
              offset: Offset(0, bounceY),
              child: Transform.scale(
                scale: scale,
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 1.8),
                  width: 4.0,
                  height: 4.0,
                  decoration: BoxDecoration(
                    color: widget.typingColor,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: widget.typingColor.withValues(alpha: 0.4),
                        blurRadius: 2,
                        spreadRadius: 0.3,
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
    if (widget.formattedLastSeen.trim().isEmpty) {
      return const SizedBox.shrink();
    }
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
        Text(
          widget.formattedLastSeen,
          style: TextStyle(
            color: widget.textSecondaryColor,
            fontSize: 12.0,
            fontWeight: FontWeight.w400,
            letterSpacing: -0.1,
          ),
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.visible,
        ),
      ],
    );
  }
}
