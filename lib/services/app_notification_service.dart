import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart' show appNavigatorKey;
import '../providers/direct_call_provider.dart';
import '../services/direct_call_service.dart';
import '../services/direct_chat_service.dart';
import '../services/go_relay_service.dart';

/// Top-level background entrypoint for Android notification actions (Reply, Mark Read, Call)
@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse notificationResponse) {
  WidgetsFlutterBinding.ensureInitialized();
  AppNotificationService.handleNotificationAction(notificationResponse);
}

/// Systematic Notification System with Android Inline Quick Reply & Cloud Messaging Framework (CMF)
class AppNotificationService {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();
  static bool _isInitialized = false;

  static void Function(String payload)? onNotificationTapped;

  // Action IDs for interactive system notifications
  static const String actionReplyId = 'action_reply';
  static const String actionMarkReadId = 'action_mark_read';
  static const String actionCallAcceptId = 'action_call_accept';
  static const String actionCallDeclineId = 'action_call_decline';

  // Dedicated Notification Channels
  static const String chatChannelId = 'chat_messages_channel';
  static const String chatChannelName = 'Chat & Direct Messages';
  static const String chatChannelDescription =
      'Notifications for new direct messages and media from friends with inline quick reply';

  static const String callChannelId = 'incoming_calls_channel';
  static const String callChannelName = 'Incoming Calls';
  static const String callChannelDescription =
      'High-priority heads-up notifications for incoming video and voice calls';

  static const String alertsChannelId = 'app_alerts_channel';
  static const String alertsChannelName = 'App Alerts & Activity';
  static const String alertsChannelDescription =
      'Notifications for friend connections, party updates, and rewards';

  static const int callNotificationId = 777;

  /// Initialize Local Notification Plugin with Foreground & Background action handlers
  static Future<void> init({void Function(String payload)? onTapped}) async {
    if (onTapped != null) {
      onNotificationTapped = onTapped;
    }

    if (_isInitialized) return;

    // Guard non-mobile platforms (Windows, Linux, Web)
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS && !Platform.isMacOS)) {
      _isInitialized = true;
      return;
    }

    try {
      // 1. Initialize Notification Settings
      const androidSettings =
          AndroidInitializationSettings('@mipmap/launcher_icon');
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
        macOS: darwinSettings,
      );

      await _notificationsPlugin.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          handleNotificationAction(response);
        },
        onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
      );

      // 2. Create Android 8.0+ (API 26+) Channels
      final androidImplementation =
          _notificationsPlugin.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();

      if (androidImplementation != null) {
        // Chat Channel with High Importance & Vibration
        await androidImplementation.createNotificationChannel(
          const AndroidNotificationChannel(
            chatChannelId,
            chatChannelName,
            description: chatChannelDescription,
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
            showBadge: true,
          ),
        );

        // Call Channel with Max Importance, Sound, Vibration, & Badge
        await androidImplementation.createNotificationChannel(
          const AndroidNotificationChannel(
            callChannelId,
            callChannelName,
            description: callChannelDescription,
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
            showBadge: true,
          ),
        );

        // App Alerts Channel
        await androidImplementation.createNotificationChannel(
          const AndroidNotificationChannel(
            alertsChannelId,
            alertsChannelName,
            description: alertsChannelDescription,
            importance: Importance.high,
            playSound: true,
            enableVibration: true,
            showBadge: true,
          ),
        );
      }
    } catch (e) {
      debugPrint("AppNotificationService init error: $e");
    }

    _isInitialized = true;
  }

  /// Central Router for Notification Clicks and Interactive Actions (Inline Reply, Mark Read, Call)
  static Future<void> handleNotificationAction(NotificationResponse response) async {
    final actionId = response.actionId;
    final payloadStr = response.payload;
    final input = response.input;

    debugPrint("🔔 [CMF Notification Action]: actionId=$actionId, input=$input, payload=$payloadStr");

    if (payloadStr == null || payloadStr.isEmpty) return;

    try {
      final data = jsonDecode(payloadStr) as Map<String, dynamic>;

      // ── 1. INLINE QUICK REPLY (WhatsApp Style Sending Loading Feedback) ────
      if (actionId == actionReplyId) {
        if (input != null && input.trim().isNotEmpty) {
          final connectionId = data['connectionId']?.toString() ?? '';
          final senderId = data['senderId']?.toString() ?? '';
          final senderName = data['senderName']?.toString() ?? 'Friend';
          final notificationId = response.id ?? (connectionId.hashCode.abs() % 100000);

          if (connectionId.isNotEmpty) {
            // ⏳ 1. WhatsApp style loading progress state in notification
            await showSendingReplyNotification(
              notificationId: notificationId,
              connectionId: connectionId,
              senderName: senderName,
              replyText: input.trim(),
            );

            // 🚀 2. Dispatch encrypted message over Go WebSocket relay & local outbox
            await DirectChatService.sendQuickReplyFromNotification(
              connectionId: connectionId,
              replyText: input.trim(),
              targetUserId: senderId,
            );

            // ✨ 3. WhatsApp style sent checkmark and auto-dismiss
            await showReplySentNotification(
              notificationId: notificationId,
              connectionId: connectionId,
              senderName: senderName,
              replyText: input.trim(),
            );
          }
        }
      }
      // ── 2. MARK AS READ ACTION ─────────────────────────────────────────────
      else if (actionId == actionMarkReadId) {
        final connectionId = data['connectionId']?.toString() ?? '';
        if (connectionId.isNotEmpty) {
          await DirectChatService.markChatAsReadFromNotification(connectionId);
        }
        if (response.id != null) {
          await _notificationsPlugin.cancel(response.id!);
        } else {
          final nId = connectionId.hashCode.abs() % 100000;
          await _notificationsPlugin.cancel(nId);
        }
      }
      // ── 3. CALL ANSWER ACTION ──────────────────────────────────────────────
      else if (actionId == actionCallAcceptId) {
        onNotificationTapped?.call(payloadStr);
      }
      // ── 4. CALL DECLINE ACTION ─────────────────────────────────────────────
      else if (actionId == actionCallDeclineId) {
        final callId = data['callId']?.toString() ?? '';
        await dismissIncomingCallNotification();
        final navContext = appNavigatorKey.currentContext;
        if (navContext != null && navContext.mounted) {
          navContext.read<DirectCallProvider>().declineIncomingCall();
        } else {
          DirectCallService().declineCall(callId);
        }
      }
      // ── 5. REGULAR NOTIFICATION TAP ────────────────────────────────────────
      else {
        onNotificationTapped?.call(payloadStr);
      }
    } catch (e) {
      debugPrint("handleNotificationAction error: $e");
    }
  }

  /// Request Notification Permissions (Android 13+ & iOS)
  static Future<bool> requestPermission() async {
    try {
      final androidImplementation =
          _notificationsPlugin.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();

      if (androidImplementation != null) {
        final granted =
            await androidImplementation.requestNotificationsPermission();
        return granted ?? true;
      }
      return true;
    } catch (e) {
      debugPrint("requestPermission error: $e");
      return false;
    }
  }

  /// Sync User's Token via Cloud Messaging Framework (CMF / FCM)
  static Future<void> syncFCMToken(String userId) async {
    await CloudMessagingFramework.syncDeviceToken(userId);
  }

  /// ⏳ WhatsApp Style: Show sending loading progress state on notification when user sends reply
  static Future<void> showSendingReplyNotification({
    required int notificationId,
    required String connectionId,
    required String senderName,
    required String replyText,
  }) async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    try {
      final String displayTitle = senderName.isNotEmpty ? senderName : "EV";
      final person = Person(
        name: displayTitle,
        key: connectionId,
      );

      final messagingStyleInfo = MessagingStyleInformation(
        person,
        conversationTitle: displayTitle,
        groupConversation: false,
        messages: [
          Message(
            "⏳ Sending: $replyText",
            DateTime.now(),
            null, // from current user
          ),
        ],
      );

      final androidDetails = AndroidNotificationDetails(
        chatChannelId,
        chatChannelName,
        channelDescription: chatChannelDescription,
        importance: Importance.low,
        priority: Priority.low,
        category: AndroidNotificationCategory.message,
        styleInformation: messagingStyleInfo,
        playSound: false,
        enableVibration: false,
        ongoing: true,
        autoCancel: false,
        showProgress: true,
        indeterminate: true,
        maxProgress: 0,
        progress: 0,
        icon: '@mipmap/launcher_icon',
      );

      await _notificationsPlugin.show(
        notificationId,
        displayTitle,
        "Sending reply...",
        NotificationDetails(android: androidDetails),
      );
    } catch (e) {
      debugPrint("showSendingReplyNotification error: $e");
    }
  }

  /// ✨ WhatsApp Style: Show sent confirmation checkmark state before auto-dismissing
  static Future<void> showReplySentNotification({
    required int notificationId,
    required String connectionId,
    required String senderName,
    required String replyText,
  }) async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    try {
      final String displayTitle = senderName.isNotEmpty ? senderName : "EV";
      final person = Person(
        name: displayTitle,
        key: connectionId,
      );

      final messagingStyleInfo = MessagingStyleInformation(
        person,
        conversationTitle: displayTitle,
        groupConversation: false,
        messages: [
          Message(
            "✓ Sent: $replyText",
            DateTime.now(),
            null, // from current user
          ),
        ],
      );

      final androidDetails = AndroidNotificationDetails(
        chatChannelId,
        chatChannelName,
        channelDescription: chatChannelDescription,
        importance: Importance.low,
        priority: Priority.low,
        category: AndroidNotificationCategory.message,
        styleInformation: messagingStyleInfo,
        playSound: false,
        enableVibration: false,
        ongoing: false,
        autoCancel: true,
        icon: '@mipmap/launcher_icon',
      );

      await _notificationsPlugin.show(
        notificationId,
        displayTitle,
        "Reply sent",
        NotificationDetails(android: androidDetails),
      );

      // Auto dismiss after 1.4 seconds like WhatsApp
      Future.delayed(const Duration(milliseconds: 1400), () async {
        try {
          await _notificationsPlugin.cancel(notificationId);
        } catch (_) {}
      });
    } catch (e) {
      debugPrint("showReplySentNotification error: $e");
    }
  }

  /// Show Phone System Notification for Incoming Chat Message with Inline Quick Reply
  static Future<void> showMessageNotification({
    required String connectionId,
    required String senderName,
    required String messageText,
    String? senderId,
    String? senderPhoto,
    int unreadCount = 1,
  }) async {
    await init();

    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      debugPrint("💬 [ChatMessage]: $senderName - $messageText");
      return;
    }

    try {
      final int notificationId = connectionId.hashCode.abs() % 100000;
      final String displayTitle =
          senderName.isNotEmpty ? senderName : "EV Friend";
      final String displayBody =
          messageText.isNotEmpty ? messageText : "Sent a message";

      final person = Person(
        name: displayTitle,
        key: senderId ?? connectionId,
      );

      final messagingStyleInfo = MessagingStyleInformation(
        person,
        conversationTitle: displayTitle,
        groupConversation: false,
        messages: [
          Message(
            displayBody,
            DateTime.now(),
            person,
          ),
        ],
      );

      final androidDetails = AndroidNotificationDetails(
        chatChannelId,
        chatChannelName,
        channelDescription: chatChannelDescription,
        importance: Importance.max,
        priority: Priority.high,
        category: AndroidNotificationCategory.message,
        styleInformation: messagingStyleInfo,
        playSound: true,
        enableVibration: true,
        autoCancel: true,
        showWhen: true,
        icon: '@mipmap/launcher_icon',
        actions: <AndroidNotificationAction>[
          const AndroidNotificationAction(
            actionReplyId,
            'Reply',
            icon: DrawableResourceAndroidBitmap('@mipmap/launcher_icon'),
            inputs: <AndroidNotificationActionInput>[
              AndroidNotificationActionInput(
                label: 'Type a reply...',
                allowFreeFormInput: true,
              ),
            ],
            allowGeneratedReplies: true,
          ),
          const AndroidNotificationAction(
            actionMarkReadId,
            'Mark as read',
            cancelNotification: true,
          ),
        ],
      );

      final details = NotificationDetails(android: androidDetails);

      final payload = jsonEncode({
        'type': 'chat',
        'connectionId': connectionId,
        'senderId': senderId ?? '',
        'senderName': senderName,
      });

      await _notificationsPlugin.show(
        notificationId,
        displayTitle,
        displayBody,
        details,
        payload: payload,
      );
    } catch (e) {
      debugPrint("showMessageNotification error: $e");
    }
  }

  /// Show Phone System Notification for Incoming Video / Voice Call with Action Buttons
  static Future<void> showIncomingCallNotification({
    required String callId,
    required String callerName,
    required bool isVideo,
  }) async {
    await init();

    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      debugPrint("📞 [IncomingCall]: $callerName is calling ($callId)");
      return;
    }

    try {
      final String callTypeStr = isVideo ? "Video Call" : "Voice Call";
      final String displayTitle = "📞 Incoming $callTypeStr";
      final String displayBody =
          "${callerName.isNotEmpty ? callerName : 'A friend'} is calling you...";

      final bigTextStyleInfo = BigTextStyleInformation(
        displayBody,
        contentTitle: displayTitle,
        summaryText: "LinkStream Direct Call",
      );

      final androidDetails = AndroidNotificationDetails(
        callChannelId,
        callChannelName,
        channelDescription: callChannelDescription,
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.call,
        fullScreenIntent: true,
        ongoing: true,
        autoCancel: false,
        playSound: true,
        enableVibration: true,
        styleInformation: bigTextStyleInfo,
        icon: '@mipmap/launcher_icon',
        actions: <AndroidNotificationAction>[
          const AndroidNotificationAction(
            actionCallDeclineId,
            'Decline',
            cancelNotification: true,
            showsUserInterface: true,
          ),
          const AndroidNotificationAction(
            actionCallAcceptId,
            'Answer',
            cancelNotification: true,
            showsUserInterface: true,
          ),
        ],
      );

      final details = NotificationDetails(android: androidDetails);

      final payload = jsonEncode({
        'type': 'call',
        'callId': callId,
        'callerName': callerName,
        'isVideo': isVideo,
      });

      await _notificationsPlugin.show(
        callNotificationId,
        displayTitle,
        displayBody,
        details,
        payload: payload,
      );
    } catch (e) {
      debugPrint("showIncomingCallNotification error: $e");
    }
  }

  /// Dismiss Incoming Call Notification
  static Future<void> dismissIncomingCallNotification() async {
    try {
      await _notificationsPlugin.cancel(callNotificationId);
    } catch (_) {}
  }

  /// Dismiss specific chat notification when user opens the chat
  static Future<void> dismissChatNotification(String connectionId) async {
    try {
      final int notificationId = connectionId.hashCode.abs() % 100000;
      await _notificationsPlugin.cancel(notificationId);
    } catch (_) {}
  }

  /// Show General App Notification
  static Future<void> showAppNotification({
    int? id,
    required String title,
    required String body,
    String? payload,
  }) async {
    await init();

    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      debugPrint("📢 [AppNotification]: $title - $body");
      return;
    }

    try {
      final int notificationId =
          id ?? DateTime.now().millisecondsSinceEpoch % 100000;

      final androidDetails = const AndroidNotificationDetails(
        alertsChannelId,
        alertsChannelName,
        channelDescription: alertsChannelDescription,
        importance: Importance.high,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
        autoCancel: true,
        showWhen: true,
        icon: '@mipmap/launcher_icon',
      );

      final details = NotificationDetails(android: androidDetails);

      await _notificationsPlugin.show(
        notificationId,
        title,
        body,
        details,
        payload: payload,
      );
    } catch (e) {
      debugPrint("showAppNotification error: $e");
    }
  }

  /// Dismiss all active notifications
  static Future<void> dismissAll() async {
    try {
      await _notificationsPlugin.cancelAll();
    } catch (_) {}
  }

  /// Helper to send Push Notification to a Friend via CMF
  static Future<void> sendPushNotificationToUser({
    required String targetUserId,
    required String title,
    required String body,
    required Map<String, dynamic> data,
  }) async {
    await CloudMessagingFramework.dispatchCloudMessage(
      targetUserId: targetUserId,
      title: title,
      body: body,
      data: data,
    );
  }
}

/// Cloud Messaging Framework (CMF / FCM Architecture)
/// Handles persistent device tokens, push dispatch, and backend push proxying
class CloudMessagingFramework {
  static const String _keyCmfToken = 'cmf_device_token';

  /// Synchronize device token for push notifications
  static Future<String> syncDeviceToken(String userId) async {
    if (userId.isEmpty) return "cmf_guest_token";
    try {
      final sp = await SharedPreferences.getInstance();
      String? token = sp.getString(_keyCmfToken);
      if (token == null || token.isEmpty) {
        final platform = !kIsWeb && Platform.isAndroid
            ? 'android'
            : (!kIsWeb && Platform.isIOS ? 'ios' : 'client');
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final rand = (100000 + (userId.hashCode.abs() % 900000));
        token =
            "cmf_${platform}_${userId.substring(0, userId.length.clamp(0, 8))}_${timestamp}_$rand";
        await sp.setString(_keyCmfToken, token);
      }

      // Register with Go Realtime Relay Engine
      final relay = GoRelayService.instance;
      if (relay.isConnected) {
        relay.registerCmfToken(userId, token);
      }

      debugPrint("📲 [CMF Token Synced]: $token for user: $userId");
      return token;
    } catch (e) {
      debugPrint("syncDeviceToken error: $e");
      return "cmf_fallback_token";
    }
  }

  /// Retrieve active CMF token
  static Future<String?> getDeviceToken() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getString(_keyCmfToken);
  }

  /// Dispatch cloud push notification to a target user
  static Future<bool> dispatchCloudMessage({
    required String targetUserId,
    required String title,
    required String body,
    required Map<String, dynamic> data,
  }) async {
    try {
      final relay = GoRelayService.instance;
      relay.sendPushNotification(
        targetUserId: targetUserId,
        title: title,
        body: body,
        data: data,
      );
      debugPrint("🚀 [CMF Dispatch]: Push payload sent to user $targetUserId via Go Server");
      return true;
    } catch (e) {
      debugPrint("dispatchCloudMessage error: $e");
      return false;
    }
  }
}
