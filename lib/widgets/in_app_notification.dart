import 'package:flutter/material.dart';

enum NotificationType { success, error, info, warning }

/// In-App Notification Service
/// Displays top notifications that slide in from the RIGHT (below header)
/// and slide out to the LEFT after duration.
class InAppNotification {
  const InAppNotification._();

  static void show(
    BuildContext context, {
    required String message,
    String? title,
    NotificationType type = NotificationType.success,
    Duration duration = const Duration(seconds: 3),
  }) {
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;

    late OverlayEntry entry;

    entry = OverlayEntry(
      builder: (ctx) => _TopSlidingNotificationWidget(
        message: message,
        title: title,
        type: type,
        duration: duration,
        onDismiss: () {
          try {
            entry.remove();
          } catch (_) {}
        },
      ),
    );

    overlay.insert(entry);
  }
}

class _TopSlidingNotificationWidget extends StatefulWidget {
  final String message;
  final String? title;
  final NotificationType type;
  final Duration duration;
  final VoidCallback onDismiss;

  const _TopSlidingNotificationWidget({
    required this.message,
    this.title,
    required this.type,
    required this.duration,
    required this.onDismiss,
  });

  @override
  State<_TopSlidingNotificationWidget> createState() =>
      __TopSlidingNotificationWidgetState();
}

class __TopSlidingNotificationWidgetState
    extends State<_TopSlidingNotificationWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );

    // Initial animation: Slide in from RIGHT (1.2, 0.0) -> (0.0, 0.0)
    _slideAnimation = Tween<Offset>(
      begin: const Offset(1.2, 0.0),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    ));

    _controller.forward();

    // Auto-dismiss after duration: Slide out to LEFT (0.0, 0.0) -> (-1.2, 0.0)
    Future.delayed(widget.duration, () {
      if (mounted) {
        _slideOutToLeft();
      }
    });
  }

  void _slideOutToLeft() async {
    setState(() {
      _slideAnimation = Tween<Offset>(
        begin: Offset.zero,
        end: const Offset(-1.2, 0.0),
      ).animate(CurvedAnimation(
        parent: _controller,
        curve: Curves.easeInCubic,
      ));
    });

    _controller.reset();
    await _controller.forward();
    widget.onDismiss();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final topPadding = mediaQuery.padding.top + kToolbarHeight + 8;

    Color bgGradientStart;
    Color bgGradientEnd;
    Color borderColor;
    IconData iconData;

    switch (widget.type) {
      case NotificationType.success:
        bgGradientStart = const Color(0xFF047857);
        bgGradientEnd = const Color(0xFF10B981);
        borderColor = const Color(0xFF34D399);
        iconData = Icons.check_circle_rounded;
        break;
      case NotificationType.error:
        bgGradientStart = const Color(0xFF991B1B);
        bgGradientEnd = const Color(0xFFEF4444);
        borderColor = const Color(0xFFF87171);
        iconData = Icons.error_rounded;
        break;
      case NotificationType.warning:
        bgGradientStart = const Color(0xFFB45309);
        bgGradientEnd = const Color(0xFFF59E0B);
        borderColor = const Color(0xFFFBBF24);
        iconData = Icons.warning_amber_rounded;
        break;
      case NotificationType.info:
        bgGradientStart = const Color(0xFF4C1D95);
        bgGradientEnd = const Color(0xFF7C3AED);
        borderColor = const Color(0xFFA78BFA);
        iconData = Icons.info_rounded;
        break;
    }

    final screenWidth = mediaQuery.size.width;
    final isDesktop = screenWidth >= 700;

    return Positioned(
      top: topPadding,
      right: 16,
      left: isDesktop ? null : 16,
      width: isDesktop ? 380 : null,
      child: SlideTransition(
        position: _slideAnimation,
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  bgGradientStart.withValues(alpha: 0.95),
                  bgGradientEnd.withValues(alpha: 0.95),
                ],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderColor.withValues(alpha: 0.6), width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(iconData, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.title != null)
                        Text(
                          widget.title!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                          ),
                        ),
                      Text(
                        widget.message,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.95),
                          fontSize: 12.5,
                          fontWeight: widget.title != null
                              ? FontWeight.normal
                              : FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: _slideOutToLeft,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    child: const Icon(Icons.close_rounded,
                        color: Colors.white70, size: 16),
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
