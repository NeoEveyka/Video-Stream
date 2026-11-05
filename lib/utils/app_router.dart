import 'package:flutter/material.dart';
import 'back_to_top_helper.dart';

/// Centralized smooth navigation helpers.
/// Use these instead of raw [Navigator.push] for consistent animations.
class AppRouter {
  AppRouter._();

  /// Slide+fade forward push (standard navigation)
  static Future<T?> push<T>(BuildContext context, Widget page) {
    return Navigator.push<T>(
      context,
      _slideRoute<T>(page),
    );
  }

  /// Slide from bottom — for modals, detail sheets
  static Future<T?> pushModal<T>(BuildContext context, Widget page) {
    return Navigator.push<T>(
      context,
      _slideUpRoute<T>(page),
    );
  }

  /// Fade-only — for same-level navigation (e.g., auth flow)
  static Future<T?> pushFade<T>(BuildContext context, Widget page) {
    return Navigator.push<T>(
      context,
      _fadeRoute<T>(page),
    );
  }

  /// Replace current screen (no back stack)
  static Future<T?> pushReplacement<T>(BuildContext context, Widget page) {
    return Navigator.pushReplacement<T, dynamic>(
      context,
      _slideRoute<T>(page),
    );
  }

  /// Go back with haptic; scrolls to top first if content is scrolled down
  static void pop(BuildContext context, [dynamic result]) {
    if (BackToTopHelper.maybeScrollToTop(context)) {
      return;
    }
    if (Navigator.canPop(context)) {
      Navigator.pop(context, result);
    }
  }

  // ── Private builders ────────────────────────────────────────────────────

  static PageRouteBuilder<T> _slideRoute<T>(Widget page) {
    return PageRouteBuilder<T>(
      pageBuilder: (_, _, _) => page,
      transitionDuration: const Duration(milliseconds: 280),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      transitionsBuilder: (_, anim, secAnim, child) {
        final slideIn = Tween<Offset>(
          begin: const Offset(0.06, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(
          parent: anim,
          curve: Curves.fastEaseInToSlowEaseOut,
          reverseCurve: Curves.fastOutSlowIn,
        ));

        final fadeIn = Tween<double>(begin: 0.0, end: 1.0).animate(
          CurvedAnimation(
            parent: anim,
            curve: const Interval(0, 0.7, curve: Curves.easeOut),
          ),
        );

        final scaleOut = Tween<double>(begin: 1.0, end: 0.96).animate(
          CurvedAnimation(parent: secAnim, curve: Curves.fastEaseInToSlowEaseOut),
        );

        final fadeOut = Tween<double>(begin: 1.0, end: 0.7).animate(
          CurvedAnimation(parent: secAnim, curve: Curves.easeOut),
        );

        return ScaleTransition(
          scale: scaleOut,
          child: FadeTransition(
            opacity: fadeOut,
            child: SlideTransition(
              position: slideIn,
              child: FadeTransition(opacity: fadeIn, child: child),
            ),
          ),
        );
      },
    );
  }

  static PageRouteBuilder<T> _slideUpRoute<T>(Widget page) {
    return PageRouteBuilder<T>(
      pageBuilder: (_, _, _) => page,
      transitionDuration: const Duration(milliseconds: 300),
      reverseTransitionDuration: const Duration(milliseconds: 240),
      transitionsBuilder: (_, anim, _, child) {
        final slide = Tween<Offset>(
          begin: const Offset(0, 1),
          end: Offset.zero,
        ).animate(CurvedAnimation(
          parent: anim,
          curve: Curves.fastEaseInToSlowEaseOut,
          reverseCurve: Curves.easeIn,
        ));

        return SlideTransition(position: slide, child: child);
      },
    );
  }

  static PageRouteBuilder<T> _fadeRoute<T>(Widget page) {
    return PageRouteBuilder<T>(
      pageBuilder: (_, _, _) => page,
      transitionDuration: const Duration(milliseconds: 220),
      transitionsBuilder: (_, anim, _, child) {
        return FadeTransition(
          opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
          child: child,
        );
      },
    );
  }
}
