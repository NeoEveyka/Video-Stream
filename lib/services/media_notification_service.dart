import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;

class MediaNotificationService {
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  static bool _isInitialized = false;
  static const int notificationId = 999;
  static const String channelId = 'media_playback_controls_channel_v2';

  static const String actionRewind10 = 'action_rewind_10';
  static const String actionPlayPause = 'action_play_pause';
  static const String actionForward10 = 'action_forward_10';
  static const String actionStop = 'action_stop';

  static VoidCallback? onRewind10Tapped;
  static VoidCallback? onPlayPauseTapped;
  static VoidCallback? onForward10Tapped;
  static VoidCallback? onStopTapped;

  static String? _cachedThumbUrl;
  static Uint8List? _cachedThumbBytes;

  static Future<void> init({
    VoidCallback? onRewind10,
    VoidCallback? onPlayPause,
    VoidCallback? onForward10,
    VoidCallback? onStop,
  }) async {
    if (onRewind10 != null) onRewind10Tapped = onRewind10;
    if (onPlayPause != null) onPlayPauseTapped = onPlayPause;
    if (onForward10 != null) onForward10Tapped = onForward10;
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
        if (actionId == actionRewind10) {
          onRewind10Tapped?.call();
        } else if (actionId == actionPlayPause) {
          onPlayPauseTapped?.call();
        } else if (actionId == actionForward10) {
          onForward10Tapped?.call();
        } else if (actionId == actionStop) {
          onStopTapped?.call();
        }
      },
    );
    _isInitialized = true;
  }

  static Future<ByteArrayAndroidBitmap?> _resolveThumbnailBitmap(
    String? thumbnailUrl,
  ) async {
    if (thumbnailUrl == null || thumbnailUrl.trim().isEmpty) return null;
    if (!thumbnailUrl.startsWith('http://') &&
        !thumbnailUrl.startsWith('https://')) {
      return null;
    }
    if (_cachedThumbUrl == thumbnailUrl && _cachedThumbBytes != null) {
      return ByteArrayAndroidBitmap(_cachedThumbBytes!);
    }
    try {
      final resp = await http
          .get(Uri.parse(thumbnailUrl))
          .timeout(const Duration(seconds: 3));
      if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
        _cachedThumbUrl = thumbnailUrl;
        _cachedThumbBytes = resp.bodyBytes;
        return ByteArrayAndroidBitmap(resp.bodyBytes);
      }
    } catch (_) {}
    return null;
  }

  /// Show active media notification with Play / Pause / Skip / Stop controls in Android Status Bar
  static Future<void> showMediaNotification({
    required String title,
    required String subtitle,
    required bool isPlaying,
    String? thumbnailUrl,
    VoidCallback? onRewind10,
    VoidCallback? onPlayPause,
    VoidCallback? onForward10,
    VoidCallback? onStop,
  }) async {
    onRewind10Tapped = onRewind10;
    if (onPlayPause != null) onPlayPauseTapped = onPlayPause;
    onForward10Tapped = onForward10;
    if (onStop != null) onStopTapped = onStop;

    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;

    await init();

    final thumbBitmap = await _resolveThumbnailBitmap(thumbnailUrl);

    final actions = <AndroidNotificationAction>[
      if (onRewind10 != null)
        const AndroidNotificationAction(
          actionRewind10,
          '⏪ 10s',
          showsUserInterface: false,
          cancelNotification: false,
        ),
      AndroidNotificationAction(
        actionPlayPause,
        isPlaying ? '⏸ Pause' : '▶ Play',
        showsUserInterface: false,
        cancelNotification: false,
      ),
      if (onForward10 != null)
        const AndroidNotificationAction(
          actionForward10,
          '10s ⏩',
          showsUserInterface: false,
          cancelNotification: false,
        ),
      const AndroidNotificationAction(
        actionStop,
        '✕ Stop',
        showsUserInterface: false,
        cancelNotification: true,
      ),
    ];

    final androidDetails = AndroidNotificationDetails(
      channelId,
      'Media Playback Controls',
      channelDescription: 'Media controls for background audio and video playback',
      importance: Importance.low,
      priority: Priority.low,
      ongoing: isPlaying,
      autoCancel: false,
      onlyAlertOnce: true,
      showWhen: false,
      silent: true,
      visibility: NotificationVisibility.public,
      category: AndroidNotificationCategory.transport,
      largeIcon: thumbBitmap,
      styleInformation: const MediaStyleInformation(),
      actions: actions,
    );

    final details = NotificationDetails(android: androidDetails);
    await _notifications.show(
      notificationId,
      title.isNotEmpty ? title : "Background Media Player",
      subtitle.isNotEmpty ? subtitle : (isPlaying ? "Playing in background" : "Paused"),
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
