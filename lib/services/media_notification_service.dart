import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class MediaNotificationService {
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  static bool _isInitialized = false;
  static const int notificationId = 999;
  static const String channelId = 'media_playback_controls_channel';

  static const String actionPlayPause = 'action_play_pause';
  static const String actionStop = 'action_stop';

  static VoidCallback? onPlayPauseTapped;
  static VoidCallback? onStopTapped;

  static Future<void> init({
    VoidCallback? onPlayPause,
    VoidCallback? onStop,
  }) async {
    if (onPlayPause != null) onPlayPauseTapped = onPlayPause;
    if (onStop != null) onStopTapped = onStop;

    if (_isInitialized) return;

    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      _isInitialized = true;
      return;
    }

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidSettings);

    await _notifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (response) {
        final actionId = response.actionId ?? response.payload;
        if (actionId == actionPlayPause) {
          onPlayPauseTapped?.call();
        } else if (actionId == actionStop) {
          onStopTapped?.call();
        }
      },
    );
    _isInitialized = true;
  }

  /// Show active media notification with Play / Pause / Stop controls in Android Status Bar
  static Future<void> showMediaNotification({
    required String title,
    required String subtitle,
    required bool isPlaying,
    VoidCallback? onPlayPause,
    VoidCallback? onStop,
  }) async {
    if (onPlayPause != null) onPlayPauseTapped = onPlayPause;
    if (onStop != null) onStopTapped = onStop;

    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;

    await init();

    final androidDetails = AndroidNotificationDetails(
      channelId,
      'Media Playback Controls',
      channelDescription: 'Media controls for background audio and video playback',
      importance: Importance.high,
      priority: Priority.high,
      ongoing: isPlaying,
      autoCancel: false,
      onlyAlertOnce: true,
      showWhen: false,
      actions: [
        AndroidNotificationAction(
          actionPlayPause,
          isPlaying ? '⏸ Pause' : '▶ Play',
          showsUserInterface: true,
          cancelNotification: false,
        ),
        const AndroidNotificationAction(
          actionStop,
          '❌ Stop',
          showsUserInterface: true,
          cancelNotification: true,
        ),
      ],
    );

    final details = NotificationDetails(android: androidDetails);
    await _notifications.show(
      notificationId,
      title.isNotEmpty ? title : "Background Media Player",
      subtitle.isNotEmpty ? subtitle : (isPlaying ? "Playing..." : "Paused"),
      details,
      payload: isPlaying ? 'playing' : 'paused',
    );
  }

  /// Dismiss media notification
  static Future<void> dismissMediaNotification() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    try {
      await _notifications.cancel(notificationId);
    } catch (_) {}
  }
}
