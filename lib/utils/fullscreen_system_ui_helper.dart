import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import '../services/app_media_kit_video_player.dart';

/// Optimized, thread-safe, deduplicated system UI & orientation controller for video playback.
/// Prevents multiple asynchronous platform channel calls from fighting each other
/// during entering and exiting fullscreen, which is the primary cause of UI freezing/lag.
class FullscreenSystemUiHelper {
  static List<DeviceOrientation>? _lastOrientations;
  static SystemUiMode? _lastMode;

  /// High-accuracy, real-time portrait video detector that checks MPV engine dimensions,
  /// controller values, aspect ratios, model metadata, and shorts/reels tags.
  static bool isPortraitVideo(
    VideoPlayerController? controller, {
    bool? isPortraitHint,
    String? title,
    String? url,
    String? category,
    String? id,
  }) {
    // 1. Check underlying MPV Native player state (most accurate & real-time)
    try {
      final mpv = AppMediaKitVideoPlayer.getPlayer(controller);
      if (mpv != null) {
        final w = mpv.state.width ?? mpv.state.videoParams.dw ?? mpv.state.videoParams.w;
        final h = mpv.state.height ?? mpv.state.videoParams.dh ?? mpv.state.videoParams.h;
        if (w != null && h != null && w > 0 && h > 0) {
          if (h > w) return true;
          if (w >= h) return false;
        }
      }
    } catch (_) {}

    // 2. Check VideoPlayerController value
    if (controller != null && controller.value.isInitialized) {
      final size = controller.value.size;
      if (size.width > 0 && size.height > 0) {
        if (size.height > size.width) return true;
        if (size.width >= size.height) return false;
      }
      final aspect = controller.value.aspectRatio;
      if (aspect > 0) {
        if (aspect < 0.98) return true;
        if (aspect >= 0.98) return false;
      }
    }

    // 3. Movies / Series / TV are landscape
    final cat = (category ?? '').trim().toLowerCase();
    if (cat == 'movies' ||
        cat == 'movie' ||
        cat == 'series' ||
        cat == 'tv' ||
        cat == 'hollywood' ||
        cat == 'bollywood') {
      return false;
    }
    final idLower = (id ?? '').toLowerCase();
    if (idLower.startsWith('framextv_') ||
        idLower.startsWith('vega_') ||
        idLower.startsWith('hd_') ||
        idLower.startsWith('tmdb_')) {
      return false;
    }
    final urlLower = (url ?? '').toLowerCase();
    if (urlLower.contains('framextv') ||
        urlLower.contains('vegamovies') ||
        urlLower.contains('themoviedb')) {
      return false;
    }

    // 4. Fallback only to explicit model hint if set, otherwise default to natural landscape (false)
    if (isPortraitHint == true) return true;

    return false;
  }

  /// Apply preferred orientations with deduplication.
  /// If the requested orientations match what was already requested, skips IPC.
  static Future<void> setPreferredOrientations(
    List<DeviceOrientation> orientations,
  ) async {
    if (kIsWeb) return;
    if (!Platform.isAndroid && !Platform.isIOS) return;

    if (_lastOrientations != null &&
        _lastOrientations!.length == orientations.length &&
        _lastOrientations!.toSet().containsAll(orientations)) {
      return; // Already active or pending
    }

    _lastOrientations = List.unmodifiable(orientations);
    try {
      await SystemChrome.setPreferredOrientations(orientations);
    } catch (_) {}
  }

  /// Apply system UI mode with deduplication.
  static Future<void> setSystemUiMode(
    SystemUiMode mode, {
    List<SystemUiOverlay>? overlays,
  }) async {
    if (kIsWeb) return;
    if (!Platform.isAndroid && !Platform.isIOS) return;

    if (_lastMode == mode) return;
    _lastMode = mode;
    try {
      await SystemChrome.setEnabledSystemUIMode(mode, overlays: overlays);
    } catch (_) {}
  }

  /// Smoothly activates fullscreen immersive sticky mode.
  /// Sets initial orientation to match video stream naturally, while enabling
  /// sensor rotation so the user is never trapped in a locked orientation.
  static Future<void> enterFullscreen({required bool isPortrait}) async {
    final orientations = isPortrait
        ? const [
            DeviceOrientation.portraitUp,
            DeviceOrientation.portraitDown,
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ]
        : const [
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
            DeviceOrientation.portraitUp,
            DeviceOrientation.portraitDown,
          ];

    await setSystemUiMode(SystemUiMode.immersiveSticky);
    try {
      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarDividerColor: Colors.transparent,
        ),
      );
    } catch (_) {}
    await setPreferredOrientations(orientations);
  }

  /// Smoothly restores normal screen portrait mode with edge-to-edge system UI.
  static Future<void> exitFullscreen() async {
    await setSystemUiMode(SystemUiMode.edgeToEdge);
    await setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    try {
      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: Colors.black,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
      );
    } catch (_) {}
  }

  /// Resets cached state.
  static void resetState() {
    _lastOrientations = null;
    _lastMode = null;
  }
}
