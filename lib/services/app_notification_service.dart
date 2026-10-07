import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart' show appNavigatorKey;
import '../providers/direct_call_provider.dart';
import '../services/direct_call_service.dart';
import '../services/direct_chat_service.dart';
import '../services/go_relay_service.dart';
import '../services/cloudflare_db_service.dart';
import '../models/direct_chat_message_model.dart';
import '../models/direct_connection_model.dart';

/// Top-level background entrypoint for Android notification actions (Reply, Mark Read, Call)
@pragma('vm:entry-point')
Future<void> notificationTapBackground(NotificationResponse notificationResponse) async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp();
  } catch (_) {}
  try {
    await AppNotificationService.init(isBackground: true);
  } catch (_) {}
  await AppNotificationService.handleNotificationAction(notificationResponse);
}

/// Top-level background entrypoint for FCM push messages received while app is killed/background
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp();
  } catch (_) {}
  await AppNotificationService.handleRemoteMessage(message);
}

/// Systematic Notification System with Android Inline Quick Reply & Cloud Messaging Framework (CMF/FCM)
class AppNotificationService {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();
  static bool _isInitialized = false;

  static void Function(String payload)? onNotificationTapped;

  // ── Deduplication: Prevent double notifications from same message ID ───────
  // Keeps processed message IDs across isolates and app lifecycles (auto-cleaned after 120s)
  static final Map<String, DateTime> _processedMsgIds = {};
  static const int _maxDedupeEntries = 100;
  static const Duration _dedupeWindow = Duration(seconds: 120);

  static bool isDuplicateMessage(String msgId) {
    if (msgId.isEmpty) return false;
    final now = DateTime.now();

    // 1. In-memory check
    _processedMsgIds.removeWhere((_, ts) => now.difference(ts) > _dedupeWindow);
    if (_processedMsgIds.containsKey(msgId)) return true;

    // Evict oldest if at capacity
    if (_processedMsgIds.length >= _maxDedupeEntries) {
      final oldest = _processedMsgIds.entries
          .reduce((a, b) => a.value.isBefore(b.value) ? a : b)
          .key;
      _processedMsgIds.remove(oldest);
    }
    _processedMsgIds[msgId] = now;

    // 2. Async persistent cross-isolate deduplication (saves to SharedPreferences)
    _persistDedupeId(msgId, now.millisecondsSinceEpoch);
    return false;
  }

  static Future<bool> isDuplicateMessagePersistent(String msgId) async {
    if (msgId.isEmpty) return false;
    final now = DateTime.now();

    // In-memory quick check
    if (_processedMsgIds.containsKey(msgId)) return true;
    _processedMsgIds[msgId] = now;

    try {
      final sp = await SharedPreferences.getInstance();
      await sp.reload();
      final list = sp.getStringList('recent_notified_msg_ids') ?? [];
      final nowMs = now.millisecondsSinceEpoch;
      final valid = <String>[];
      bool found = false;

      for (final item in list) {
        final parts = item.split('|');
        if (parts.length >= 2) {
          final id = parts[0];
          final ts = int.tryParse(parts[1]) ?? 0;
          if (nowMs - ts < 120000) {
            valid.add(item);
            if (id == msgId) found = true;
          }
        } else if (item == msgId) {
          found = true;
        }
      }

      if (found) return true;

      valid.add("$msgId|$nowMs");
      if (valid.length > 100) valid.removeRange(0, valid.length - 100);
      await sp.setStringList('recent_notified_msg_ids', valid);
      return false;
    } catch (_) {
      return false;
    }
  }

  static void _persistDedupeId(String msgId, int timestampMs) {
    unawaited(Future(() async {
      try {
        final sp = await SharedPreferences.getInstance();
        final list = sp.getStringList('recent_notified_msg_ids') ?? [];
        final valid = <String>[];
        for (final item in list) {
          final parts = item.split('|');
          if (parts.length >= 2) {
            final ts = int.tryParse(parts[1]) ?? 0;
            if (timestampMs - ts < 120000) valid.add(item);
          }
        }
        valid.add("$msgId|$timestampMs");
        if (valid.length > 100) valid.removeRange(0, valid.length - 100);
        await sp.setStringList('recent_notified_msg_ids', valid);
      } catch (_) {}
    }));
  }

  // Action IDs for interactive system notifications
  static const String actionReplyId = 'action_reply';
  static const String actionMarkReadId = 'action_mark_read';
  static const String actionCallAcceptId = 'action_call_accept';
  static const String actionCallDeclineId = 'action_call_decline';
  static const String actionCallBackId = 'action_call_back';
  static const String actionReplyMessageId = 'action_reply_message';

  // Dedicated Notification Channels
  static const String chatChannelId = 'chat_messages_channel';
  static const String chatChannelName = 'Chat & Direct Messages';
  static const String chatChannelDescription =
      'Notifications for new direct messages and media from friends with inline quick reply';

  static const String callChannelId = 'incoming_calls_channel';
  static const String callChannelName = 'Incoming Calls';
  static const String callChannelDescription =
      'High-priority heads-up notifications for incoming video and voice calls';

  static const String missedCallChannelId = 'missed_calls_channel';
  static const String missedCallChannelName = 'Missed Calls';
  static const String missedCallChannelDescription =
      'Notifications for missed voice and video calls with quick callback actions';

  static const String alertsChannelId = 'app_alerts_channel';
  static const String alertsChannelName = 'App Alerts & Activity';
  static const String alertsChannelDescription =
      'Notifications for friend connections, party updates, and rewards';

  static const int callNotificationId = 777;

  /// Initialize Local Notification Plugin & Firebase Cloud Messaging with Foreground & Background action handlers
  static Future<void> init({
    void Function(String payload)? onTapped,
    bool isBackground = false,
  }) async {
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

        // Missed Call Channel
        await androidImplementation.createNotificationChannel(
          const AndroidNotificationChannel(
            missedCallChannelId,
            missedCallChannelName,
            description: missedCallChannelDescription,
            importance: Importance.high,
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

      // If running in background isolate (action tap / inline reply), stop here!
      // Do not request UI permissions or set up foreground FCM listeners.
      if (isBackground) {
        _isInitialized = true;
        return;
      }

      // 3. Initialize Firebase Cloud Messaging listeners
      try {
        final messaging = FirebaseMessaging.instance;
        await messaging.requestPermission(
          alert: true,
          badge: true,
          sound: true,
          provisional: false,
        );

        await messaging.setForegroundNotificationPresentationOptions(
          alert: false,
          badge: true,
          sound: false,
        );

        // Listen for foreground FCM messages
        FirebaseMessaging.onMessage.listen((RemoteMessage message) {
          handleRemoteMessage(message);
        });

        // Listen for background-to-foreground opens via notification tap
        FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
          final payload = jsonEncode(message.data);
          onNotificationTapped?.call(payload);
        });

        // Check if app opened from a terminated state notification click
        final initialMessage = await messaging.getInitialMessage();
        if (initialMessage != null) {
          final payload = jsonEncode(initialMessage.data);
          onNotificationTapped?.call(payload);
        }

        // Listen for token refreshes
        messaging.onTokenRefresh.listen((newToken) {
          CloudMessagingFramework.updateCachedToken(newToken);
        });
      } catch (e) {
        debugPrint("Firebase Messaging initialization note: $e");
      }
    } catch (e) {
      debugPrint("AppNotificationService init error: $e");
    }

    _isInitialized = true;
  }

  /// Handle incoming FCM RemoteMessage in foreground, background, or killed state
  static Future<void> handleRemoteMessage(RemoteMessage message) async {
    try {
      debugPrint("📩 [FCM Message Received]: data=${message.data}, notification=${message.notification?.title}");
      final data = message.data;
      final type = data['type']?.toString() ?? 'chat';

      if (type == 'chat') {
        final connectionId = data['connectionId']?.toString() ??
            data['chatId']?.toString() ??
            data['chat_id']?.toString() ??
            '';
        final senderName = data['senderName']?.toString() ??
            data['title']?.toString() ??
            message.notification?.title ??
            'Friend';
        final senderId = data['senderId']?.toString() ??
            data['sender_id']?.toString() ??
            data['fromId']?.toString() ??
            '';
        final messageText = data['text']?.toString() ??
            data['body']?.toString() ??
            message.notification?.body ??
            'Sent a message';
        final senderPhoto = data['senderPhoto']?.toString();

        // Extract original timestamp from FCM data (sender's actual send time)
        DateTime? originalTimestamp;
        try {
          final tsRaw = data['timestamp'];
          if (tsRaw != null) {
            final tsInt = tsRaw is int ? tsRaw : int.tryParse(tsRaw.toString());
            if (tsInt != null && tsInt > 0) {
              originalTimestamp = DateTime.fromMillisecondsSinceEpoch(tsInt);
            }
          }
        } catch (_) {}

        final msgId = data['id']?.toString() ?? data['messageId']?.toString() ?? '';

        // ── Deduplication: Skip if we already processed this message ID ────────
        // Persistent check works across background isolate, main isolate, and WebSocket
        if (msgId.isNotEmpty && await isDuplicateMessagePersistent(msgId)) {
          debugPrint("🔁 [Dedupe] Skipping duplicate FCM message: $msgId");
          return;
        }

        if (msgId.isNotEmpty) {
          // 🚀 1. Instant delivery acknowledgment to Cloudflare D1 (Converts single tick -> double tick for sender)
          unawaited(CloudflareDbService.instance.markMessagesDelivered([msgId]));
          // 🚀 2. Send status over Go relay if active
          try {
            GoRelayService.instance.sendMessageStatus('message_delivered', {
              'id': msgId,
              'chatId': connectionId,
              'connectionId': connectionId,
              'status': 'delivered',
            }, targetId: senderId);
          } catch (_) {}
        }

        // 🚀 3. Save directly into local memory & disk so chat screen immediately renders message text
        try {
          final incomingModel = DirectChatMessageModel.fromMap(data, msgId);
          final finalMsg = incomingModel.text.isNotEmpty
              ? incomingModel
              : incomingModel.copyWith(text: messageText);
          await DirectChatService.instance.handleExternalIncomingMessage(finalMsg);
        } catch (_) {}

        // 4. Only show notification if user is NOT actively viewing this chat in foreground
        final isActivelyViewing = DirectChatService.instance.isCurrentlyViewingChat(connectionId, senderId);
        if (connectionId.isNotEmpty && !isActivelyViewing) {
          await showMessageNotification(
            connectionId: connectionId,
            messageId: msgId,
            senderName: senderName,
            messageText: messageText,
            senderId: senderId,
            senderPhoto: senderPhoto,
            originalTimestamp: originalTimestamp,
          );
        }
      } else if (type == 'call') {
        final callId = data['callId']?.toString() ?? '';
        final callerId = data['callerId']?.toString() ?? '';
        final callerName = data['callerName']?.toString() ??
            message.notification?.title ??
            'Friend';
        final callerPhoto = data['callerPhoto']?.toString() ?? '';
        final isVideo = data['isVideo']?.toString().toLowerCase() == 'true';

        if (callId.isNotEmpty) {
          await showIncomingCallNotification(
            callId: callId,
            callerId: callerId,
            callerName: callerName,
            callerPhoto: callerPhoto,
            isVideo: isVideo,
          );
        }
      } else if (type == 'missed_call') {
        final callerId = data['callerId']?.toString() ?? '';
        final callerName = data['callerName']?.toString() ??
            message.notification?.title ??
            'Friend';
        final callerPhoto = data['callerPhoto']?.toString() ?? '';
        final isVideo = data['isVideo']?.toString().toLowerCase() == 'true';
        final connectionId = data['connectionId']?.toString() ?? data['chatId']?.toString() ?? '';

        await showMissedCallNotification(
          callerId: callerId,
          callerName: callerName,
          callerPhoto: callerPhoto,
          isVideo: isVideo,
          connectionId: connectionId,
        );
      } else if (type == 'call_end' || type == 'call_cancel' || type == 'call_ended') {
        await dismissIncomingCallNotification();
      } else {
        final title = message.notification?.title ??
            data['title']?.toString() ??
            'EV Notification';
        final body = message.notification?.body ??
            data['body']?.toString() ??
            '';
        await showAppNotification(
          title: title,
          body: body,
          payload: jsonEncode(data),
        );
      }
    } catch (e) {
      debugPrint("handleRemoteMessage error: $e");
    }
  }

  /// Central Router for Notification Clicks and Interactive Actions (Inline Reply, Mark Read, Call)
  static Future<void> handleNotificationAction(NotificationResponse response) async {
    await init(isBackground: true);
    final actionId = response.actionId;
    final payloadStr = response.payload;
    final input = response.input;

    debugPrint("🔔 [CMF Notification Action]: actionId=$actionId, input=$input, payload=$payloadStr");

    if (payloadStr == null || payloadStr.isEmpty) return;

    try {
      final data = jsonDecode(payloadStr) as Map<String, dynamic>;

      // ── 1. INLINE QUICK REPLY (Instant WhatsApp / Telegram Style) ─────────
      final isInlineReply = (actionId == actionReplyId) ||
          (input != null && input.trim().isNotEmpty);

      if (isInlineReply) {
        if (input != null && input.trim().isNotEmpty) {
          final connectionId = data['connectionId']?.toString() ??
              data['chatId']?.toString() ??
              data['chat_id']?.toString() ??
              '';
          final senderId = data['senderId']?.toString() ??
              data['sender_id']?.toString() ??
              data['targetUserId']?.toString() ??
              '';
          final senderName = data['senderName']?.toString() ??
              data['title']?.toString() ??
              'Friend';
          final notificationId = response.id ?? (connectionId.hashCode.abs() % 100000);

          if (connectionId.isNotEmpty) {
            try {
              // ⏳ WhatsApp Style: Show sending loading progress state on notification
              await showSendingReplyNotification(
                notificationId: notificationId,
                connectionId: connectionId,
                senderName: senderName,
                replyText: input.trim(),
              );

              // 🚀 1. Dispatch encrypted message over WebSocket + Cloudflare D1
              final success = await DirectChatService.sendQuickReplyFromNotification(
                connectionId: connectionId,
                replyText: input.trim(),
                targetUserId: senderId,
              );

              if (success) {
                // ✨ 2. Instant sent checkmark feedback on notification & auto-dismiss
                await showReplySentNotification(
                  notificationId: notificationId,
                  connectionId: connectionId,
                  senderName: senderName,
                  replyText: input.trim(),
                );
              } else {
                debugPrint("❌ Quick reply returned false from service");
                try {
                  await _notificationsPlugin.cancel(notificationId);
                } catch (_) {}
              }
            } catch (e) {
              debugPrint("Quick reply dispatch error: $e");
              try {
                await _notificationsPlugin.cancel(notificationId);
              } catch (_) {}
            }
          } else {
            debugPrint("⚠️ Inline reply skipped: connectionId is empty in payload");
          }
        } else {
          // User clicked "Reply" button without entering inline text -> open chat screen
          onNotificationTapped?.call(payloadStr);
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
      await init();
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
    String? messageId,
    required String senderName,
    required String messageText,
    String? senderId,
    String? senderPhoto,
    int unreadCount = 1,
    DateTime? originalTimestamp,
  }) async {
    await init();

    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      debugPrint("💬 [ChatMessage]: $senderName - $messageText");
      return;
    }

    // Secondary safety check: ensure this message hasn't already triggered a notification
    if (messageId != null && messageId.isNotEmpty) {
      if (await isDuplicateMessagePersistent(messageId)) {
        debugPrint("🔁 [Dedupe] showMessageNotification skipping duplicate message: $messageId");
        return;
      }
    }

    try {
      final int notificationId = connectionId.hashCode.abs() % 100000;
      final String displayTitle =
          senderName.isNotEmpty ? senderName : "EV Friend";
      // Skip empty or whitespace-only messages (guard against ghost notifications)
      final trimmedBody = messageText.trim();
      if (trimmedBody.isEmpty) return;
      final String displayBody = trimmedBody;

      // Resolve senderId if not provided (extract peer id from connectionId)
      String resolvedSenderId = senderId ?? '';
      if (resolvedSenderId.isEmpty && connectionId.isNotEmpty) {
        try {
          final sp = await SharedPreferences.getInstance();
          final myUid = sp.getString('cf_auth_user_data') != null
              ? (jsonDecode(sp.getString('cf_auth_user_data')!)['uid']?.toString() ?? '')
              : (sp.getString('auth_guest_device_uid') ?? sp.getString('auth_guest_uid') ?? '');
          if (myUid.isNotEmpty) {
            resolvedSenderId = DirectConnectionModel.extractPeerId(connectionId, myUid);
          }
        } catch (_) {}
      }

      final person = Person(
        name: displayTitle,
        key: resolvedSenderId.isNotEmpty ? resolvedSenderId : connectionId,
      );

      // Use original message send timestamp so notification shows correct time
      // (e.g. sender sent at 9:45 AM while receiver was offline → shows 9:45 AM)
      final msgTime = originalTimestamp ?? DateTime.now();

      final messagingStyleInfo = MessagingStyleInformation(
        person,
        conversationTitle: displayTitle,
        groupConversation: false,
        messages: [
          Message(
            displayBody,
            msgTime,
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
        when: msgTime.millisecondsSinceEpoch,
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
            cancelNotification: false,
            showsUserInterface: false,
          ),
          const AndroidNotificationAction(
            actionMarkReadId,
            'Mark as read',
            cancelNotification: true,
            showsUserInterface: false,
          ),
        ],
      );

      final details = NotificationDetails(android: androidDetails);

      final payload = jsonEncode({
        'type': 'chat',
        'connectionId': connectionId,
        'chatId': connectionId,
        'senderId': resolvedSenderId,
        'senderName': displayTitle,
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
    String? callerId,
    required String callerName,
    String? callerPhoto,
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
        summaryText: "HeyEV Direct Call",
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
        'callerId': callerId ?? '',
        'callerName': callerName,
        'callerPhoto': callerPhoto ?? '',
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

  /// Show Missed Call Notification with Call Back & Message Actions (WhatsApp Style)
  static Future<void> showMissedCallNotification({
    required String callerId,
    required String callerName,
    String? callerPhoto,
    required bool isVideo,
    required String connectionId,
  }) async {
    await init();
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;

    try {
      // Dismiss any active incoming call ringing notification
      await dismissIncomingCallNotification();

      final String callTypeStr = isVideo ? "Video Call" : "Voice Call";
      final String displayTitle = callerName.isNotEmpty ? callerName : "Missed Call";
      final String displayBody = "Missed $callTypeStr";

      final int notificationId = callerId.hashCode.abs() % 100000 + 50000;

      final androidDetails = AndroidNotificationDetails(
        missedCallChannelId,
        missedCallChannelName,
        channelDescription: missedCallChannelDescription,
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.missedCall,
        playSound: true,
        enableVibration: true,
        channelShowBadge: true,
        icon: '@mipmap/launcher_icon',
        actions: const <AndroidNotificationAction>[
          AndroidNotificationAction(
            actionCallBackId,
            'Call Back',
            showsUserInterface: true,
          ),
          AndroidNotificationAction(
            actionReplyMessageId,
            'Message',
            showsUserInterface: true,
          ),
        ],
      );

      final details = NotificationDetails(android: androidDetails);

      final payload = jsonEncode({
        'type': 'missed_call',
        'callerId': callerId,
        'callerName': callerName,
        'callerPhoto': callerPhoto ?? '',
        'isVideo': isVideo,
        'chatId': connectionId,
        'connectionId': connectionId,
      });

      await _notificationsPlugin.show(
        notificationId,
        displayTitle,
        displayBody,
        details,
        payload: payload,
      );
    } catch (e) {
      debugPrint("showMissedCallNotification error: $e");
    }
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

  /// Synchronize real FCM device token for push notifications
  static Future<String?> syncDeviceToken(String userId) async {
    if (userId.isEmpty) return null;
    try {
      final sp = await SharedPreferences.getInstance();

      // Clean up any legacy dummy cmf_ tokens stored previously
      final existingCached = sp.getString(_keyCmfToken);
      if (existingCached != null && existingCached.startsWith('cmf_')) {
        await sp.remove(_keyCmfToken);
      }

      String? token;

      // 1. Get real FCM Token from Firebase Messaging with retries
      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS)) {
        for (int attempt = 1; attempt <= 3; attempt++) {
          try {
            token = await FirebaseMessaging.instance.getToken();
            if (token != null && token.isNotEmpty && !token.startsWith('cmf_')) {
              await sp.setString(_keyCmfToken, token);
              break;
            }
          } catch (e) {
            debugPrint("FCM getToken attempt $attempt note: $e");
            if (attempt < 3) {
              await Future.delayed(Duration(milliseconds: 600 * attempt));
            }
          }
        }
      }

      // Check if we have a valid cached token
      token ??= sp.getString(_keyCmfToken);
      if (token != null && token.startsWith('cmf_')) {
        token = null;
      }

      if (token != null && token.isNotEmpty && token.length > 20) {
        // Register REAL token with Cloudflare D1 Database for persistent background push
        unawaited(CloudflareDbService.instance.registerFcmToken(
          userId,
          token,
          platform: !kIsWeb && Platform.isAndroid ? 'android' : (!kIsWeb && Platform.isIOS ? 'ios' : 'desktop'),
        ));

        // Also register with Go Realtime Relay Engine
        final relay = GoRelayService.instance;
        if (relay.isConnected) {
          relay.registerCmfToken(userId, token);
        }

        debugPrint("📲 [REAL FCM Token Synced]: $token for user: $userId");
        return token;
      }

      // If token is null (e.g. desktop Windows or emulator without Google Play Services),
      // only register session token with Go Relay. NEVER save dummy tokens to Cloudflare user_fcm_tokens!
      final platform = !kIsWeb && Platform.isAndroid ? 'android' : (!kIsWeb && Platform.isIOS ? 'ios' : 'client');
      final tempToken = "session_${platform}_${userId}_${DateTime.now().millisecondsSinceEpoch}";
      final relay = GoRelayService.instance;
      if (relay.isConnected) {
        relay.registerCmfToken(userId, tempToken);
      }
      debugPrint("ℹ️ [Session Token Synced for Go Relay]: $tempToken");
      return tempToken;
    } catch (e) {
      debugPrint("syncDeviceToken error: $e");
      return null;
    }
  }

  /// Update token when Firebase issues a refreshed FCM device token
  static Future<void> updateCachedToken(String newToken) async {
    if (newToken.isEmpty || newToken.startsWith('cmf_')) return;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_keyCmfToken, newToken);
      final relay = GoRelayService.instance;
      final currentUser = relay.currentUser;
      if (currentUser != null) {
        if (relay.isConnected) {
          relay.registerCmfToken(currentUser.uid, newToken);
        }
        unawaited(CloudflareDbService.instance.registerFcmToken(
          currentUser.uid,
          newToken,
          platform: !kIsWeb && Platform.isAndroid ? 'android' : (!kIsWeb && Platform.isIOS ? 'ios' : 'desktop'),
        ));
      }
      debugPrint("📲 [FCM Token Refreshed & Synced to Cloudflare]: $newToken");
    } catch (e) {
      debugPrint("updateCachedToken error: $e");
    }
  }

  /// Retrieve active CMF token
  static Future<String?> getDeviceToken() async {
    final sp = await SharedPreferences.getInstance();
    final token = sp.getString(_keyCmfToken);
    if (token != null && token.startsWith('cmf_')) {
      await sp.remove(_keyCmfToken);
      return null;
    }
    return token;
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
