import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Centralized Back-to-Top Navigation System.
///
/// Ensures that pressing Back (system gesture, hardware back button, or in-app back buttons)
/// on ANY screen:
/// 1. First scrolls the screen smoothly to the top if scrolled down (offset > threshold).
/// 2. If already at the top (or on subsequent back press), navigates back to the previous screen.
class BackToTopHelper {
  BackToTopHelper._();

  /// Pixel offset threshold to consider a screen "scrolled down".
  static const double defaultThreshold = 25.0;

  /// Inspects [context] for any active vertical [ScrollPosition]s.
  /// If any are scrolled past [threshold], animates them to 0.0 and returns true.
  /// If none are scrolled down, returns false.
  static bool maybeScrollToTop(
    BuildContext context, {
    double threshold = defaultThreshold,
    Duration duration = const Duration(milliseconds: 320),
    Curve curve = Curves.easeOutCubic,
  }) {
    final List<ScrollPosition> scrolledPositions = [];

    void visitor(Element element) {
      if (element is StatefulElement && element.state is ScrollableState) {
        final state = element.state as ScrollableState;
        try {
          final position = state.position;
          if (position.axis == Axis.vertical &&
              position.hasPixels &&
              position.pixels > threshold) {
            scrolledPositions.add(position);
          }
        } catch (_) {}
      }
      element.visitChildren(visitor);
    }

    try {
      context.visitChildElements(visitor);
    } catch (e) {
      debugPrint("BackToTopHelper visitor note: $e");
    }

    if (scrolledPositions.isNotEmpty) {
      try {
        HapticFeedback.selectionClick();
      } catch (_) {}

      for (final pos in scrolledPositions) {
        try {
          // If scrolled very far down, leap closer first for immediate responsiveness
          if (pos.pixels > 2500) {
            pos.jumpTo(900);
          }
          pos.animateTo(
            0.0,
            duration: duration,
            curve: curve,
          );
        } catch (_) {}
      }
      return true;
    }

    return false;
  }

  /// Checks if [context] has any vertical scroll position scrolled past [threshold].
  static bool isScrolledDown(BuildContext context, {double threshold = defaultThreshold}) {
    bool hasScrolled = false;

    void visitor(Element element) {
      if (hasScrolled) return;
      if (element is StatefulElement && element.state is ScrollableState) {
        final state = element.state as ScrollableState;
        try {
          final position = state.position;
          if (position.axis == Axis.vertical &&
              position.hasPixels &&
              position.pixels > threshold) {
            hasScrolled = true;
            return;
          }
        } catch (_) {}
      }
      element.visitChildren(visitor);
    }

    try {
      context.visitChildElements(visitor);
    } catch (_) {}

    return hasScrolled;
  }

  /// Safe pop helper: If screen is scrolled down, scroll to top first;
  /// otherwise pop the current route.
  static void pop(BuildContext context, {ScrollController? controller, dynamic result}) {
    if (controller != null &&
        controller.hasClients &&
        controller.offset > defaultThreshold) {
      try {
        HapticFeedback.selectionClick();
      } catch (_) {}
      if (controller.offset > 2500) {
        controller.jumpTo(900);
      }
      controller.animateTo(
        0.0,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
      return;
    }

    if (maybeScrollToTop(context)) {
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(result);
    }
  }
}

/// A widget wrapper that automatically intercepts back events when the content is scrolled down.
/// If scrolled down, the back event scrolls the content to the top.
/// Once at the top, the next back event performs the normal pop action.
class AutoScrollBackScope extends StatefulWidget {
  final Widget child;
  final ScrollController? controller;
  final VoidCallback? onPop;

  const AutoScrollBackScope({
    super.key,
    required this.child,
    this.controller,
    this.onPop,
  });

  @override
  State<AutoScrollBackScope> createState() => _AutoScrollBackScopeState();
}

class _AutoScrollBackScopeState extends State<AutoScrollBackScope> {
  bool _canPop = true;

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkScrollState();
    });
  }

  @override
  void didUpdateWidget(AutoScrollBackScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onScroll);
      widget.controller?.addListener(_onScroll);
      _checkScrollState();
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    _checkScrollState();
  }

  void _checkScrollState() {
    if (widget.onPop != null) {
      if (_canPop != false && mounted) {
        setState(() => _canPop = false);
      }
      return;
    }

    final bool isScrolled;
    if (widget.controller != null && widget.controller!.hasClients) {
      isScrolled = widget.controller!.offset > BackToTopHelper.defaultThreshold;
    } else {
      isScrolled = BackToTopHelper.isScrolledDown(context);
    }

    final newCanPop = !isScrolled;
    if (_canPop != newCanPop && mounted) {
      setState(() => _canPop = newCanPop);
    }
  }

  bool _scrollToTop() {
    // 1. If explicit controller is passed and scrolled down
    if (widget.controller != null &&
        widget.controller!.hasClients &&
        widget.controller!.offset > BackToTopHelper.defaultThreshold) {
      try {
        HapticFeedback.selectionClick();
      } catch (_) {}
      if (widget.controller!.offset > 2500) {
        widget.controller!.jumpTo(900);
      }
      widget.controller!.animateTo(
        0.0,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
      if (mounted) {
        setState(() => _canPop = true);
      }
      return true;
    }

    // 2. Otherwise search context element tree
    final scrolled = BackToTopHelper.maybeScrollToTop(context);
    if (scrolled && mounted) {
      setState(() => _canPop = true);
    }
    return scrolled;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.axis == Axis.vertical && widget.onPop == null) {
          final isScrolled = notification.metrics.pixels > BackToTopHelper.defaultThreshold;
          final newCanPop = !isScrolled;
          if (_canPop != newCanPop) {
            setState(() => _canPop = newCanPop);
          }
        }
        return false;
      },
      child: PopScope(
        canPop: widget.onPop != null ? false : _canPop,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;

          // Check if content is scrolled down; if so, animate to top and do not pop
          if (_scrollToTop()) {
            return;
          }

          // Already at top: proceed with pop
          if (widget.onPop != null) {
            widget.onPop!();
            return;
          }

          if (mounted && Navigator.of(context).canPop()) {
            setState(() => _canPop = true);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && Navigator.of(context).canPop()) {
                Navigator.of(context).pop(result);
              }
            });
          }
        },
        child: widget.child,
      ),
    );
  }
}
