import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class R2UploadNotificationService {
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  static bool _isInitialized = false;
  static const int notificationId = 999;
  static const String channelId = 'r2_uploads_channel';
  static DateTime _lastNotifyTime = DateTime.fromMillisecondsSinceEpoch(0);

  static Future<void> init() async {
    if (_isInitialized) return;
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      _isInitialized = true;
      return;
    }
    try {
      const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidSettings);
      await _notifications.initialize(initSettings);
      _isInitialized = true;
    } catch (e) {
      debugPrint("R2 notification init error: $e");
    }
  }

  /// Show live uploading progress notification in Android Phone System Notification Panel
  static Future<void> showProgressNotification({
    required int currentLecture,
    required int totalLectures,
    required int percent,
    required String topicName,
  }) async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    await init();

    final now = DateTime.now();
    if (now.difference(_lastNotifyTime).inMilliseconds < 200 && percent < 100) {
      return;
    }
    _lastNotifyTime = now;

    final String cleanTitle = topicName.length > 30 ? "${topicName.substring(0, 30)}..." : topicName;
    final int clampedPercent = percent.clamp(0, 100);

    final bigTextInfo = BigTextStyleInformation(
      "Uploading Lecture $currentLecture of $totalLectures ($clampedPercent%)\n\n☁️ Cloudflare R2 Direct Stream Storage\n⚡ Fast Edge Network Backup",
      contentTitle: "☁️ Uploading to R2: $cleanTitle",
      summaryText: "$clampedPercent% • $currentLecture/$totalLectures Lectures",
    );

    final androidDetails = AndroidNotificationDetails(
      channelId,
      'R2 Upload Progress',
      channelDescription: 'Live Cloudflare R2 lecture upload status in notification panel',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.progress,
      onlyAlertOnce: true,
      showProgress: true,
      maxProgress: 100,
      progress: clampedPercent,
      ongoing: true,
      autoCancel: false,
      styleInformation: bigTextInfo,
    );

    try {
      await _notifications.show(
        notificationId,
        "☁️ Uploading to R2: $cleanTitle",
        "Uploading Lecture $currentLecture of $totalLectures ($clampedPercent%)",
        NotificationDetails(android: androidDetails),
        payload: 'r2_uploading',
      );
    } catch (e) {
      debugPrint("Notification show error: $e");
    }
  }

  /// Show completion notification in Android Notification Panel
  static Future<void> showCompleteNotification({
    required int totalLectures,
    required String topicName,
  }) async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    await init();

    final String cleanTitle = topicName.length > 30 ? "${topicName.substring(0, 30)}..." : topicName;

    const androidDetails = AndroidNotificationDetails(
      channelId,
      'R2 Upload Progress',
      channelDescription: 'Live Cloudflare R2 lecture upload status in notification panel',
      importance: Importance.high,
      priority: Priority.high,
      ongoing: false,
      autoCancel: true,
    );

    try {
      await _notifications.show(
        notificationId,
        "🎉 Cloudflare R2 Backup Complete!",
        "Successfully uploaded all $totalLectures lectures for '$cleanTitle' to R2!",
        const NotificationDetails(android: androidDetails),
        payload: 'r2_complete',
      );
    } catch (e) {
      debugPrint("Notification complete error: $e");
    }
  }
}
