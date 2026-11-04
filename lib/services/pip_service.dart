import 'package:flutter/services.dart';

class PipService {
  static const MethodChannel _channel =
      MethodChannel('video.play.in.link_saver/pip');

  static final List<Function(bool isInPip)> _pipModeListeners = [];
  static final List<Function(String action)> _pipActionListeners = [];
  static bool _handlerInitialized = false;

  static void _initHandlerIfNeeded() {
    if (_handlerInitialized) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onPipModeChanged') {
        final bool isInPip = call.arguments as bool? ?? false;
        for (final listener in List.of(_pipModeListeners)) {
          listener(isInPip);
        }
      } else if (call.method == 'onPipAction') {
        final String action = call.arguments as String? ?? '';
        for (final listener in List.of(_pipActionListeners)) {
          listener(action);
        }
      }
    });
    _handlerInitialized = true;
  }

  /// Force enter Android Picture-in-Picture mode
  static Future<bool> enterPip() async {
    try {
      final bool? result = await _channel.invokeMethod<bool>('enterPip');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  static bool? _lastSentEnabled;
  static bool? _lastSentIsPlaying;
  static double? _lastSentAspectRatio;
  static bool? _lastSentIsCall;

  /// Inform native Android whether PiP is enabled in settings and if video or live call is active
  static Future<void> setPipEnabled({
    required bool enabled,
    required bool isPlaying,
    double? aspectRatio,
    bool isCall = false,
  }) async {
    if (_lastSentEnabled == enabled &&
        _lastSentIsPlaying == isPlaying &&
        _lastSentAspectRatio == aspectRatio &&
        _lastSentIsCall == isCall) {
      return;
    }
    _lastSentEnabled = enabled;
    _lastSentIsPlaying = isPlaying;
    _lastSentAspectRatio = aspectRatio;
    _lastSentIsCall = isCall;
    try {
      await _channel.invokeMethod('setPipEnabled', {
        'enabled': enabled,
        'isPlaying': isPlaying,
        'aspectRatio': ?aspectRatio,
        'isCall': isCall,
      });
    } catch (_) {}
  }

  /// Check if hardware supports PiP (Android 8.0+)
  static Future<bool> isPipSupported() async {
    try {
      final bool? supported =
          await _channel.invokeMethod<bool>('isPipSupported');
      return supported ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Check if current Activity is rendering inside PiP window
  static Future<bool> isInPip() async {
    try {
      final bool? inPip = await _channel.invokeMethod<bool>('isInPip');
      return inPip ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Listen for native onPictureInPictureModeChanged callbacks
  static void Function() listenPipMode(Function(bool isInPip) onPipModeChanged) {
    _initHandlerIfNeeded();
    _pipModeListeners.add(onPipModeChanged);
    return () => _pipModeListeners.remove(onPipModeChanged);
  }

  /// Listen for remote native PiP actions (Play / Pause button in native PiP window)
  static void Function() listenPipAction(Function(String action) onPipAction) {
    _initHandlerIfNeeded();
    _pipActionListeners.add(onPipAction);
    return () => _pipActionListeners.remove(onPipAction);
  }
}
