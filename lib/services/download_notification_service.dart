import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class DownloadNotificationService {
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  static bool _isInitialized = false;
  static const int notificationId = 888;
  static const String channelId = 'video_downloads_channel';
  static const String cancelActionId = 'cancel_download_action';
  static VoidCallback? _onCancelRequested;

  static Future<void> init({VoidCallback? onCancelRequested}) async {
    if (onCancelRequested != null) _onCancelRequested = onCancelRequested;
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
        if (response.actionId == cancelActionId ||
            response.payload == 'cancel') {
          _onCancelRequested?.call();
        }
      },
    );
    _isInitialized = true;
  }

  static void setCancelCallback(VoidCallback callback) {
    _onCancelRequested = callback;
  }

  static DateTime _lastNotifyTime = DateTime.fromMillisecondsSinceEpoch(0);

  /// Show live downloading progress notification in Android System Notification Panel
  static Future<void> showProgressNotification({
    required int progressPercent,
    required String statusText,
    required String title,
    String? speedText,
    String? downloadedMbText,
  }) async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    await init();

    // Throttle notification updates to max once per 250ms to prevent Android OS rate-limiting
    final now = DateTime.now();
    if (now.difference(_lastNotifyTime).inMilliseconds < 250 && progressPercent < 100) {
      return;
    }
    _lastNotifyTime = now;

    final String cleanTitle = title.length > 35 ? "${title.substring(0, 35)}..." : title;
    
    // Rich expanded notification info
    final bigTextInfo = BigTextStyleInformation(
      "$statusText\n\n📱 LinkStream Turbo Downloader\n⚡ High-Speed Direct Stream",
      contentTitle: "📥 Downloading: $cleanTitle",
      summaryText: "$progressPercent% • ${speedText ?? 'High-Speed'}",
    );

    final androidDetails = AndroidNotificationDetails(
      channelId,
      'Video Downloads',
      channelDescription: 'Live video download progress in notification panel',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.progress,
      onlyAlertOnce: true,
      showProgress: true,
      maxProgress: 100,
      progress: progressPercent.clamp(0, 100),
      ongoing: true,
      autoCancel: false,
      styleInformation: bigTextInfo,
      actions: const [
        AndroidNotificationAction(
          cancelActionId,
          '❌ Cancel Download',
          showsUserInterface: true,
          cancelNotification: true,
        ),
      ],
    );

    final details = NotificationDetails(android: androidDetails);
    await _notifications.show(
      notificationId,
      "📥 Downloading: $cleanTitle",
      statusText,
      details,
      payload: 'downloading',
    );
  }

  /// Show Download Completed System Notification
  static Future<void> showCompletedNotification({
    required String title,
    required String savedPath,
  }) async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    await init();
    await _notifications.cancel(notificationId);

    const androidDetails = AndroidNotificationDetails(
      'video_download_complete_channel',
      'Download Completed',
      channelDescription: 'Notification when video download completes',
      importance: Importance.high,
      priority: Priority.high,
      ongoing: false,
      autoCancel: true,
    );

    const details = NotificationDetails(android: androidDetails);
    await _notifications.show(
      notificationId + 1,
      "✅ Download Completed",
      "$title saved to Gallery!",
      details,
    );
  }

  /// Show Download Cancelled System Notification
  static Future<void> showCancelledNotification() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    await init();
    await _notifications.cancel(notificationId);

    const androidDetails = AndroidNotificationDetails(
      'video_download_cancel_channel',
      'Download Cancelled',
      channelDescription: 'Notification when video download is cancelled',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      ongoing: false,
      autoCancel: true,
    );

    const details = NotificationDetails(android: androidDetails);
    await _notifications.show(
      notificationId + 2,
      "❌ Download Cancelled",
      "Video download was cancelled.",
      details,
    );
  }

  static Future<void> dismissProgress() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    try {
      await _notifications.cancel(notificationId);
    } catch (_) {}
  }
}
