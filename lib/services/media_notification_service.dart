import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;

class MediaNotificationService {
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  static const MethodChannel _nativeChannel = MethodChannel(
    'video.play.in.link_saver/media_notification',
  );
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
  static void Function(Duration position)? onSeekToTapped;

  static String? _cachedThumbUrl;
  static Uint8List? _cachedThumbBytes;

  static Future<void> init({
    VoidCallback? onRewind10,
    VoidCallback? onPlayPause,
    VoidCallback? onForward10,
    VoidCallback? onStop,
    void Function(Duration position)? onSeekTo,
  }) async {
    if (onRewind10 != null) onRewind10Tapped = onRewind10;
    if (onPlayPause != null) onPlayPauseTapped = onPlayPause;
    if (onForward10 != null) onForward10Tapped = onForward10;
    if (onStop != null) onStopTapped = onStop;
    if (onSeekTo != null) onSeekToTapped = onSeekTo;

    if (_isInitialized) return;

    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      _isInitialized = true;
      return;
    }

    if (Platform.isAndroid) {
      _nativeChannel.setMethodCallHandler((call) async {
        if (call.method == 'onMediaAction') {
          final action = call.arguments?.toString();
          if (action == 'rewind_10') {
            onRewind10Tapped?.call();
          } else if (action == 'play_pause') {
            onPlayPauseTapped?.call();
          } else if (action == 'forward_10') {
            onForward10Tapped?.call();
          } else if (action == 'stop') {
            onStopTapped?.call();
          }
        } else if (call.method == 'onMediaSeek') {
          final posMs = (call.arguments as num?)?.toInt() ?? 0;
          onSeekToTapped?.call(Duration(milliseconds: posMs));
        }
      });
    }

    const androidSettings =
        AndroidInitializationSettings('@mipmap/launcher_icon');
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

  static Future<Uint8List?> _resolveThumbnailBytes(
    String? thumbnailUrl,
  ) async {
    if (thumbnailUrl == null || thumbnailUrl.trim().isEmpty) return null;
    if (!thumbnailUrl.startsWith('http://') &&
        !thumbnailUrl.startsWith('https://')) {
      return null;
    }
    if (_cachedThumbUrl == thumbnailUrl && _cachedThumbBytes != null) {
      return _cachedThumbBytes;
    }
    try {
      final resp = await http
          .get(Uri.parse(thumbnailUrl))
          .timeout(const Duration(seconds: 3));
      if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
        _cachedThumbUrl = thumbnailUrl;
        _cachedThumbBytes = resp.bodyBytes;
        return resp.bodyBytes;
      }
    } catch (_) {}
    return null;
  }

  /// Show active YouTube-style media notification with Play / Pause / Skip / Seekbar / Close controls
  static Future<void> showMediaNotification({
    required String title,
    required String subtitle,
    required bool isPlaying,
    String? thumbnailUrl,
    Duration? position,
    Duration? duration,
    VoidCallback? onRewind10,
    VoidCallback? onPlayPause,
    VoidCallback? onForward10,
    VoidCallback? onStop,
    void Function(Duration position)? onSeekTo,
  }) async {
    onRewind10Tapped = onRewind10;
    if (onPlayPause != null) onPlayPauseTapped = onPlayPause;
    onForward10Tapped = onForward10;
    if (onStop != null) onStopTapped = onStop;
    if (onSeekTo != null) onSeekToTapped = onSeekTo;

    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;

    await init();

    final thumbBytes = await _resolveThumbnailBytes(thumbnailUrl);
    final resolvedTitle =
        title.trim().isNotEmpty ? title.trim() : "CNEVOZ Player";
    final resolvedSubtitle = subtitle.trim().isNotEmpty
        ? subtitle.trim()
        : (isPlaying ? "Playing in background" : "Paused");

    if (Platform.isAndroid) {
      try {
        await _nativeChannel.invokeMethod('showMediaNotification', {
          'title': resolvedTitle,
          'subtitle': resolvedSubtitle,
          'isPlaying': isPlaying,
          'positionMs': position?.inMilliseconds ?? 0,
          'durationMs': duration?.inMilliseconds ?? 0,
          'thumbnailBytes': thumbBytes,
        });
        return;
      } catch (_) {}
    }

    final thumbBitmap =
        thumbBytes != null ? ByteArrayAndroidBitmap(thumbBytes) : null;

    final actions = <AndroidNotificationAction>[
      if (onRewind10 != null)
        const AndroidNotificationAction(
          actionRewind10,
          'Rewind 10s',
          showsUserInterface: false,
          cancelNotification: false,
        ),
      AndroidNotificationAction(
        actionPlayPause,
        isPlaying ? 'Pause' : 'Play',
        showsUserInterface: false,
        cancelNotification: false,
      ),
      if (onForward10 != null)
        const AndroidNotificationAction(
          actionForward10,
          'Forward 10s',
          showsUserInterface: false,
          cancelNotification: false,
        ),
      const AndroidNotificationAction(
        actionStop,
        'Close',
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
      ongoing: false,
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
      resolvedTitle,
      resolvedSubtitle,
      details,
      payload: isPlaying ? 'playing' : 'paused',
    );
  }

  /// Dismiss media notification and deactivate native MediaSession
  static Future<void> dismissMediaNotification() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    if (Platform.isAndroid) {
      try {
        await _nativeChannel.invokeMethod('dismissMediaNotification');
      } catch (_) {}
    }
    try {
      await _notifications.cancel(notificationId);
    } catch (_) {}
  }
}
