import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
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
import '../services/chat_encryption_service.dart';
import '../models/direct_chat_message_model.dart';
import '../models/direct_connection_model.dart';

/// Internal data model for persistent notification conversation history (WhatsApp style bundling)
class _NotificationHistoryItem {
  final String text;
  final int timestamp;
  final bool isMe;
  final String? messageId;
  final String? senderName;
  final String? status; // 'sending', 'sent', 'failed'

  _NotificationHistoryItem({
    required this.text,
    required this.timestamp,
    required this.isMe,
    this.messageId,
    this.senderName,
    this.status,
  });

  Map<String, dynamic> toJson() => {
        'text': text,
        'ts': timestamp,
        'me': isMe,
        if (messageId != null) 'id': messageId,
        if (senderName != null) 'name': senderName,
        if (status != null) 'st': status,
      };

  factory _NotificationHistoryItem.fromJson(Map<String, dynamic> json) {
    return _NotificationHistoryItem(
      text: json['text']?.toString() ?? '',
      timestamp: json['ts'] is int
          ? json['ts'] as int
          : (int.tryParse(json['ts']?.toString() ?? '') ??
              DateTime.now().millisecondsSinceEpoch),
      isMe: json['me'] == true,
      messageId: json['id']?.toString(),
      senderName: json['name']?.toString(),
      status: json['st']?.toString(),
    );
  }
}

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
  try {
    AppNotificationService.isBackgroundIsolate = true;
    await AppNotificationService.init(isBackground: true);
  } catch (_) {}
  await AppNotificationService.handleRemoteMessage(message);
}

/// Systematic Notification System with Android Inline Quick Reply & Cloud Messaging Framework (CMF/FCM)
class AppNotificationService {
  static bool _isBackgroundIsolate = false;
  static set isBackgroundIsolate(bool val) => _isBackgroundIsolate = val;

  /// Returns true ONLY if app is running in foreground UI with active user view
  static bool get isAppActivelyInForeground {
    if (_isBackgroundIsolate) return false;
    try {
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == null || state != AppLifecycleState.resumed) {
        return false;
      }
      return DirectChatService.instance.isAppInForeground;
    } catch (_) {
      return false;
    }
  }
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();
  static bool _isInitialized = false;

  static void Function(String payload)? onNotificationTapped;
  static String? _pendingTapPayload;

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
  static const String actionCallHangupId = 'action_call_hangup';
  static const String actionCallBackId = 'action_call_back';
  static const String actionReplyMessageId = 'action_reply_message';

  // Dedicated Notification Channels
  static const String chatChannelId = 'chat_messages_channel_v3';
  static const String chatChannelName = 'Chat & Direct Messages';
  static const String chatChannelDescription =
      'Notifications for new direct messages and media from friends with inline quick reply';

  static const String callChannelId = 'incoming_calls_channel_v2';
  static const String callChannelName = 'Incoming Calls';
  static const String callChannelDescription =
      'High-priority heads-up notifications for incoming video and voice calls';

  static const String missedCallChannelId = 'missed_calls_channel';
  static const String missedCallChannelName = 'Missed Calls';
  static const String missedCallChannelDescription =
      'Notifications for missed voice and video calls with quick callback actions';

  static const String alertsChannelId = 'app_alerts_channel_v2';
  static const String alertsChannelName = 'App Alerts & Activity';
  static const String alertsChannelDescription =
      'Notifications for friend connections, party updates, and rewards';

  static const int callNotificationId = 777;
  static const int ongoingCallNotificationId = 778;

  /// Initialize Local Notification Plugin & Firebase Cloud Messaging with Foreground & Background action handlers
  static Future<void> init({
    void Function(String payload)? onTapped,
    bool isBackground = false,
  }) async {
    if (onTapped != null) {
      onNotificationTapped = onTapped;
      if (_pendingTapPayload != null) {
        final p = _pendingTapPayload!;
        _pendingTapPayload = null;
        onTapped(p);
      }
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
          AndroidInitializationSettings('ic_notification');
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
        // Chat Channel with High Importance
        try {
          await androidImplementation.createNotificationChannel(
            const AndroidNotificationChannel(
              chatChannelId,
              chatChannelName,
              description: chatChannelDescription,
              importance: Importance.max,
              playSound: true,
              sound: RawResourceAndroidNotificationSound('material_chat_pop'),
              enableVibration: true,
              showBadge: true,
            ),
          );
        } catch (_) {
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
        }

        // Also register legacy channel ids so notifications sent with legacy IDs still play sound & vibrate
        try {
          await androidImplementation.createNotificationChannel(
            const AndroidNotificationChannel(
              'chat_messages_channel_v2',
              chatChannelName,
              description: chatChannelDescription,
              importance: Importance.max,
              playSound: true,
              enableVibration: true,
              showBadge: true,
            ),
          );
          await androidImplementation.createNotificationChannel(
            const AndroidNotificationChannel(
              'chat_messages_channel',
              chatChannelName,
              description: chatChannelDescription,
              importance: Importance.max,
              playSound: true,
              enableVibration: true,
              showBadge: true,
            ),
          );
        } catch (_) {}

        // Call Channel with Max Importance, Phone Ringtone, Vibration, & Badge
        await androidImplementation.createNotificationChannel(
          const AndroidNotificationChannel(
            callChannelId,
            callChannelName,
            description: callChannelDescription,
            importance: Importance.max,
            playSound: true,
            sound: RawResourceAndroidNotificationSound('phone_ring'),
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

        // App Alerts Channel with Custom Pop Sound
        await androidImplementation.createNotificationChannel(
          const AndroidNotificationChannel(
            alertsChannelId,
            alertsChannelName,
            description: alertsChannelDescription,
            importance: Importance.high,
            playSound: true,
            sound: RawResourceAndroidNotificationSound('material_chat_pop'),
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

      // Proactively request Android 13+ (POST_NOTIFICATIONS) runtime permission on startup
      if (androidImplementation != null) {
        try {
          await androidImplementation.requestNotificationsPermission();
        } catch (e) {
          debugPrint("Android requestNotificationsPermission note: $e");
        }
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
          if (onNotificationTapped != null) {
            onNotificationTapped!(payload);
          } else {
            _pendingTapPayload = payload;
          }
        }

        // Check if app opened from a terminated state local notification click
        try {
          final launchDetails =
              await _notificationsPlugin.getNotificationAppLaunchDetails();
          if (launchDetails != null && launchDetails.didNotificationLaunchApp) {
            final payload = launchDetails.notificationResponse?.payload;
            if (payload != null && payload.isNotEmpty) {
              debugPrint("🚀 [App Launched from Local Notification]: payload=$payload");
              if (onNotificationTapped != null) {
                onNotificationTapped!(payload);
              } else {
                _pendingTapPayload = payload;
              }
            }
          }
        } catch (e) {
          debugPrint("getNotificationAppLaunchDetails error: $e");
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
        // 🔒 CRITICAL VERIFICATION: Ensure the active user on this device is the true recipient!
        final sp = await SharedPreferences.getInstance();
        await sp.reload();

        // Support both registered account users and guest mode device users
        String currentUid = '';
        final rawUser = sp.getString('cf_auth_user_data');
        if (rawUser != null && rawUser.isNotEmpty) {
          try {
            final userJson = jsonDecode(rawUser) as Map<String, dynamic>;
            currentUid = userJson['uid']?.toString() ?? '';
          } catch (_) {}
        }
        if (currentUid.isEmpty) {
          currentUid = sp.getString('auth_guest_device_uid') ??
              sp.getString('auth_guest_uid') ??
              '';
        }

        final targetRecipient = data['recipientId']?.toString() ??
            data['receiverId']?.toString() ??
            data['recipient_id']?.toString() ??
            data['receiver_id']?.toString() ??
            '';

        final connectionId = data['connectionId']?.toString() ??
            data['chatId']?.toString() ??
            data['chat_id']?.toString() ??
            '';

        // If recipientId is present and active user is identified, ensure it matches
        if (currentUid.isNotEmpty && targetRecipient.isNotEmpty && targetRecipient.trim().toLowerCase() != currentUid.trim().toLowerCase()) {
          debugPrint("🚫 [FCM Dropped]: Message targeted to $targetRecipient but active user is $currentUid. Ignoring.");
          return;
        }

        // If connectionId is canonical (uid1_uid2), verify currentUid is one of the participants
        if (currentUid.isNotEmpty && connectionId.isNotEmpty) {
          final pair = DirectConnectionModel.parseUserIds(connectionId);
          if (pair != null) {
            final u1 = pair.$1.trim().toLowerCase();
            final u2 = pair.$2.trim().toLowerCase();
            final cur = currentUid.trim().toLowerCase();
            if (u1 != cur && u2 != cur) {
              debugPrint("🚫 [FCM Dropped]: Connection $connectionId does not belong to active user $currentUid. Ignoring.");
              return;
            }
          }
        }
        final senderName = data['senderName']?.toString() ??
            data['title']?.toString() ??
            message.notification?.title ??
            'Friend';
        final senderId = data['senderId']?.toString() ??
            data['sender_id']?.toString() ??
            data['fromId']?.toString() ??
            '';
        String messageText = data['previewText']?.toString() ?? '';
        if (messageText.isEmpty) {
          final rawText = data['text']?.toString() ??
              data['body']?.toString() ??
              message.notification?.body ??
              '';
          if (rawText.isNotEmpty && connectionId.isNotEmpty) {
            messageText = ChatEncryptionService.decryptText(rawText, connectionId);
          } else {
            messageText = rawText;
          }
        }
        if (messageText.isEmpty) {
          final mType = data['type']?.toString() ?? data['messageType']?.toString() ?? '';
          if (mType == 'image') {
            messageText = '📷 Photo';
          } else if (mType == 'video') {
            messageText = '🎥 Video';
          } else if (mType == 'audio') {
            messageText = '🎤 Audio';
          } else {
            messageText = 'Sent a message';
          }
        }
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

        if (msgId.isNotEmpty) {
          // 🚀 1. Instant delivery acknowledgment to Cloudflare D1 (Converts single tick -> double tick for sender)
          // Awaited with a short timeout so background/killed isolates don't exit before the ack completes.
          try {
            await CloudflareDbService.instance
                .markMessagesDelivered([msgId])
                .timeout(const Duration(seconds: 4));
          } catch (_) {}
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
          final finalMsg = (messageText.isNotEmpty)
              ? incomingModel.copyWith(
                  text: messageText,
                  chatId: connectionId.isNotEmpty ? connectionId : incomingModel.chatId,
                  receiverId: currentUid.isNotEmpty ? currentUid : incomingModel.receiverId,
                )
              : incomingModel.copyWith(
                  chatId: connectionId.isNotEmpty ? connectionId : incomingModel.chatId,
                  receiverId: currentUid.isNotEmpty ? currentUid : incomingModel.receiverId,
                );
          await DirectChatService.instance.handleExternalIncomingMessage(finalMsg);
        } catch (e) {
          debugPrint("handleRemoteMessage save error: $e");
        }

        // 4. Only show notification if user is NOT currently inside this chat screen
        final isInsideChat = DirectChatService.instance.isInsideChatScreen(connectionId, senderId);
        if (connectionId.isNotEmpty && !isInsideChat) {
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

        // 🛡️ When app is actively in foreground UI, the in-app IncomingCallOverlayWidget
        // and in-app sound service are already handling it.
        // But when app is killed or backgrounded, we MUST show system heads-up notification!
        if (!isAppActivelyInForeground && callId.isNotEmpty) {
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
        await dismissOngoingCallNotification();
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

      // ── 1. INLINE QUICK REPLY (Systematic & Logical WhatsApp Style) ─────────
      final isInlineReply = (actionId == actionReplyId) ||
          (input != null && input.trim().isNotEmpty);

      if (isInlineReply) {
        if (input != null && input.trim().isNotEmpty) {
          final replyText = input.trim();
          final rawConnectionId = data['connectionId']?.toString() ??
              data['chatId']?.toString() ??
              data['chat_id']?.toString() ??
              '';
          final normChatId = normalizeChatId(rawConnectionId);
          final senderId = data['senderId']?.toString() ??
              data['sender_id']?.toString() ??
              data['targetUserId']?.toString() ??
              '';
          final senderName = data['senderName']?.toString() ??
              data['title']?.toString() ??
              'Friend';
          int notificationId = getChatNotificationId(normChatId);
          if (data['notificationId'] != null) {
            final pid = int.tryParse(data['notificationId'].toString());
            if (pid != null && pid > 0) notificationId = pid;
          } else if (response.id != null && response.id! > 0) {
            notificationId = response.id!;
          }

          if (normChatId.isNotEmpty) {
            final replyMsgId = "reply_${DateTime.now().millisecondsSinceEpoch}";
            try {
              // 1. WhatsApp Style: Append reply to conversation history with 'sent' status
              final history = await _loadNotificationHistory(normChatId);
              history.add(_NotificationHistoryItem(
                text: replyText,
                timestamp: DateTime.now().millisecondsSinceEpoch,
                isMe: true,
                messageId: replyMsgId,
                status: 'sent',
              ));
              await _saveNotificationHistory(normChatId, history);

              // 2. Immediately re-render notification to display user's outgoing reply (100% silent, 0ms latency)
              await _showConversationNotification(
                notificationId: notificationId,
                connectionId: normChatId,
                senderName: senderName,
                senderId: senderId,
                history: history,
              );

              // 3. Fast Dual Dispatch (WebSocket Relay + Cloudflare D1 Serverless) - AWAITED so background isolate stays alive!
              try {
                final success = await DirectChatService.sendQuickReplyFromNotification(
                  connectionId: normChatId,
                  replyText: replyText,
                  targetUserId: senderId,
                );
                if (!success) {
                  final updatedHistory = await _loadNotificationHistory(normChatId);
                  final itemIdx = updatedHistory.indexWhere((i) => i.messageId == replyMsgId);
                  if (itemIdx >= 0) {
                    updatedHistory[itemIdx] = _NotificationHistoryItem(
                      text: replyText,
                      timestamp: updatedHistory[itemIdx].timestamp,
                      isMe: true,
                      messageId: replyMsgId,
                      status: 'failed',
                    );
                    await _saveNotificationHistory(normChatId, updatedHistory);
                    await _showConversationNotification(
                      notificationId: notificationId,
                      connectionId: normChatId,
                      senderName: senderName,
                      senderId: senderId,
                      history: updatedHistory,
                    );
                  }
                }
              } catch (e) {
                debugPrint("Background quick reply dispatch error: $e");
              }
            } catch (e) {
              debugPrint("Quick reply dispatch error: $e");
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
          await clearChatNotification(connectionId);
        } else if (response.id != null) {
          await _notificationsPlugin.cancel(response.id!);
        }
      }
      // ── 3. CALL ANSWER ACTION ──────────────────────────────────────────────
      else if (actionId == actionCallAcceptId) {
        await dismissIncomingCallNotification();
        if (onNotificationTapped != null) {
          onNotificationTapped!(payloadStr);
        } else {
          _pendingTapPayload = payloadStr;
        }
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
      // ── 4b. ONGOING CALL HANG UP ACTION ────────────────────────────────────
      else if (actionId == actionCallHangupId) {
        final callId = data['callId']?.toString() ?? '';
        await dismissOngoingCallNotification();
        final navContext = appNavigatorKey.currentContext;
        if (navContext != null && navContext.mounted) {
          navContext.read<DirectCallProvider>().endCall();
        } else {
          DirectCallService().endCall(callId);
        }
      }
      // ── 5. REGULAR NOTIFICATION TAP ────────────────────────────────────────
      else {
        if (onNotificationTapped != null) {
          onNotificationTapped!(payloadStr);
        } else {
          _pendingTapPayload = payloadStr;
        }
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

  /// Check if notifications are currently enabled in Android system settings
  static Future<bool> areNotificationsEnabled() async {
    try {
      final androidImplementation =
          _notificationsPlugin.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      if (androidImplementation != null) {
        final enabled = await androidImplementation.areNotificationsEnabled();
        return enabled ?? true;
      }
      return true;
    } catch (_) {
      return true;
    }
  }

  /// Sync User's Token via Cloud Messaging Framework (CMF / FCM)
  static Future<void> syncFCMToken(String userId) async {
    await CloudMessagingFramework.syncDeviceToken(userId);
  }

  /// Safely unregister User's Token on Logout
  static Future<void> unregisterFCMToken(String userId) async {
    await CloudMessagingFramework.unregisterDeviceToken(userId);
  }

  // ── WhatsApp Conversation History Management ──────────────────────────────
  static String normalizeChatId(String connectionId) {
    if (connectionId.isEmpty) return '';
    return DirectConnectionModel.canonicalize(connectionId);
  }

  static int getChatNotificationId(String connectionId) {
    final norm = normalizeChatId(connectionId);
    return norm.hashCode.abs() % 100000;
  }

  static Future<List<_NotificationHistoryItem>> _loadNotificationHistory(String connectionId) async {
    final norm = normalizeChatId(connectionId);
    if (norm.isEmpty) return [];
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.reload();
      final key = 'notif_conv_history_$norm';
      final jsonStr = sp.getString(key);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final List<dynamic> list = jsonDecode(jsonStr);
        return list
            .map((item) => _NotificationHistoryItem.fromJson(Map<String, dynamic>.from(item)))
            .where((item) => item.text.trim().isNotEmpty)
            .toList();
      }
    } catch (e) {
      debugPrint("Error loading notification history: $e");
    }
    return [];
  }

  static Future<void> _saveNotificationHistory(String connectionId, List<_NotificationHistoryItem> items) async {
    final norm = normalizeChatId(connectionId);
    if (norm.isEmpty) return;
    try {
      final sp = await SharedPreferences.getInstance();
      final key = 'notif_conv_history_$norm';
      // Keep at most 20 recent messages for notification performance & Android binder size limit
      final toSave = items.length > 20 ? items.sublist(items.length - 20) : items;
      final jsonStr = jsonEncode(toSave.map((i) => i.toJson()).toList());
      await sp.setString(key, jsonStr);
    } catch (e) {
      debugPrint("Error saving notification history: $e");
    }
  }

  /// Clear active notification and its conversation history for a specific chat
  static Future<void> clearChatNotification(String connectionId) async {
    if (connectionId.isEmpty) return;
    try {
      final norm = normalizeChatId(connectionId);
      final notificationId = getChatNotificationId(norm);
      await _notificationsPlugin.cancel(notificationId, tag: norm);
      await _notificationsPlugin.cancel(notificationId);

      final sp = await SharedPreferences.getInstance();
      await sp.remove('notif_conv_history_$norm');
      if (connectionId != norm) {
        await sp.remove('notif_conv_history_$connectionId');
        await _notificationsPlugin.cancel(connectionId.hashCode.abs() % 100000, tag: connectionId);
        await _notificationsPlugin.cancel(connectionId.hashCode.abs() % 100000);
      }
    } catch (_) {}
  }

  /// Retrieve Person object representing device user (Me) for Android MessagingStyle
  static Future<Person> _getLocalUserPerson() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.reload();
      final customName = sp.getString('auth_custom_name');
      if (customName != null && customName.trim().isNotEmpty) {
        return Person(name: customName.trim(), key: 'me');
      }
      final rawUser = sp.getString('cf_auth_user_data');
      if (rawUser != null && rawUser.isNotEmpty) {
        final data = jsonDecode(rawUser) as Map<String, dynamic>;
        final name = data['displayName']?.toString() ?? data['name']?.toString();
        if (name != null && name.trim().isNotEmpty) {
          return Person(name: name.trim(), key: data['uid']?.toString() ?? 'me');
        }
      }
    } catch (_) {}
    return const Person(name: 'You', key: 'me');
  }

  /// Render or update conversation notification with full message thread (WhatsApp style)
  static Future<void> _showConversationNotification({
    required int notificationId,
    required String connectionId,
    required String senderName,
    required String senderId,
    required List<_NotificationHistoryItem> history,
  }) async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    if (!_isInitialized) {
      await init(isBackground: true);
    }
    try {
      final String displayTitle = senderName.isNotEmpty ? senderName : "Friend";
      final localUser = await _getLocalUserPerson();
      final peerPerson = Person(
        name: displayTitle,
        key: senderId.isNotEmpty ? senderId : connectionId,
      );

      final List<Message> messagingItems = history.map((item) {
        final time = DateTime.fromMillisecondsSinceEpoch(item.timestamp);
        if (item.isMe) {
          final prefix = item.status == 'failed'
              ? '⚠️ '
              : (item.status == 'sending' ? '⏳ ' : '');
          return Message(
            '$prefix${item.text}',
            time,
            localUser,
          );
        } else {
          return Message(
            item.text,
            time,
            peerPerson,
          );
        }
      }).toList();

      final messagingStyleInfo = MessagingStyleInformation(
        localUser,
        conversationTitle: null,
        groupConversation: false,
        messages: messagingItems,
      );

      final androidDetails = AndroidNotificationDetails(
        chatChannelId,
        chatChannelName,
        channelDescription: chatChannelDescription,
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.message,
        styleInformation: messagingStyleInfo,
        playSound: false,
        enableVibration: false,
        onlyAlertOnce: true,
        silent: true,
        ongoing: false,
        autoCancel: false, // Prevents Android OS / OEM managers from dismissing notification on inline reply
        showWhen: true,
        tag: connectionId,
        when: history.isNotEmpty ? history.last.timestamp : DateTime.now().millisecondsSinceEpoch,
        groupKey: 'com.linkstream.chat_messages',
        actions: <AndroidNotificationAction>[
          const AndroidNotificationAction(
            actionReplyId,
            'Reply',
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

      final payload = jsonEncode({
        'type': 'chat',
        'connectionId': connectionId,
        'chatId': connectionId,
        'senderId': senderId,
        'targetUserId': senderId,
        'senderName': displayTitle,
        'notificationId': notificationId,
      });

      await _notificationsPlugin.show(
        notificationId,
        displayTitle,
        history.isNotEmpty ? history.last.text : displayTitle,
        NotificationDetails(android: androidDetails),
        payload: payload,
      );
    } catch (e) {
      debugPrint("_showConversationNotification error: $e");
    }
  }

  /// Show Phone System Notification for Incoming Chat Message with Inline Quick Reply (WhatsApp Style Threading)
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
    if (!_isInitialized) {
      await init(isBackground: true);
    }

    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      debugPrint("💬 [ChatMessage]: $senderName - $messageText");
      return;
    }

    // Never show a system notification if user is currently inside this chat screen
    if (DirectChatService.instance.isInsideChatScreen(connectionId, senderId)) {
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
      final normChatId = normalizeChatId(connectionId);
      final int notificationId = getChatNotificationId(normChatId);
      final String displayTitle =
          senderName.isNotEmpty ? senderName : "Friend";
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

      final localUser = await _getLocalUserPerson();
      final peerPerson = Person(
        name: displayTitle,
        key: resolvedSenderId.isNotEmpty ? resolvedSenderId : normChatId,
      );

      final msgTime = originalTimestamp ?? DateTime.now();

      // ── WhatsApp Multiple Message Bundling ────────────────────────────────
      // Load accumulated message history for this conversation
      final history = await _loadNotificationHistory(normChatId);

      // Avoid duplicate insertion in conversation history
      final isAlreadyPresent = messageId != null &&
          messageId.isNotEmpty &&
          history.any((item) => item.messageId == messageId);

      if (!isAlreadyPresent) {
        history.add(_NotificationHistoryItem(
          text: displayBody,
          timestamp: msgTime.millisecondsSinceEpoch,
          isMe: false,
          messageId: messageId,
          senderName: displayTitle,
        ));
        await _saveNotificationHistory(normChatId, history);
      }

      // Convert stored history to Android MessagingStyle Messages
      final List<Message> messagingItems = history.map((item) {
        final time = DateTime.fromMillisecondsSinceEpoch(item.timestamp);
        if (item.isMe) {
          final prefix = item.status == 'failed'
              ? '⚠️ '
              : (item.status == 'sending' ? '⏳ ' : '');
          return Message(
            '$prefix${item.text}',
            time,
            localUser,
          );
        } else {
          return Message(
            item.text,
            time,
            peerPerson,
          );
        }
      }).toList();

      final messagingStyleInfo = MessagingStyleInformation(
        localUser,
        conversationTitle: null,
        groupConversation: false,
        messages: messagingItems,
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
        tag: normChatId,
        when: msgTime.millisecondsSinceEpoch,
        groupKey: 'com.linkstream.chat_messages',
        actions: <AndroidNotificationAction>[
          const AndroidNotificationAction(
            actionReplyId,
            'Reply',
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
        'targetUserId': resolvedSenderId,
        'senderName': displayTitle,
        'senderPhoto': senderPhoto ?? '',
        'notificationId': notificationId,
      });

      await _notificationsPlugin.show(
        notificationId,
        displayTitle,
        displayBody,
        details,
        payload: payload,
      );
    } catch (e) {
      debugPrint("showMessageNotification primary error: $e. Trying fallback notification...");
      try {
        final normChatId = normalizeChatId(connectionId);
        final int notificationId = getChatNotificationId(normChatId);
        final String displayTitle = senderName.isNotEmpty ? senderName : "Friend";
        final String displayBody = messageText.trim();
        final fallbackDetails = AndroidNotificationDetails(
          chatChannelId,
          chatChannelName,
          channelDescription: chatChannelDescription,
          importance: Importance.max,
          priority: Priority.high,
          category: AndroidNotificationCategory.message,
          playSound: true,
          enableVibration: true,
          autoCancel: true,
          tag: normChatId,
          styleInformation: BigTextStyleInformation(displayBody, contentTitle: displayTitle),
        );
        await _notificationsPlugin.show(
          notificationId,
          displayTitle,
          displayBody,
          NotificationDetails(android: fallbackDetails),
          payload: jsonEncode({
            'type': 'chat',
            'connectionId': connectionId,
            'chatId': connectionId,
            'senderId': senderId ?? '',
            'senderName': displayTitle,
            'notificationId': notificationId,
          }),
        );
      } catch (fallbackErr) {
        debugPrint("showMessageNotification fallback error: $fallbackErr");
      }
    }
  }

  static String? _activeNotifiedCallId;
  static int? _activeNotifiedCallTimeMs;

  /// Show Phone System Notification for Incoming Video / Voice Call with Action Buttons
  static Future<void> showIncomingCallNotification({
    required String callId,
    String? callerId,
    required String callerName,
    String? callerPhoto,
    required bool isVideo,
  }) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (_activeNotifiedCallId == callId &&
        _activeNotifiedCallTimeMs != null &&
        (nowMs - _activeNotifiedCallTimeMs! < 45000)) {
      debugPrint("📞 [showIncomingCallNotification]: Suppressed duplicate notification for $callId");
      return;
    }
    _activeNotifiedCallId = callId;
    _activeNotifiedCallTimeMs = nowMs;

    if (!_isInitialized) {
      await init(isBackground: true);
    }

    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      debugPrint("📞 [IncomingCall]: $callerName is calling ($callId)");
      return;
    }

    try {
      final String callTypeStr = isVideo ? "Video Call" : "Voice Call";
      final String displayTitle = callerName.isNotEmpty ? callerName : "Friend";
      final String displayBody = "Incoming $callTypeStr...";

      // Fetch caller avatar photo for WhatsApp-style call notification largeIcon
      AndroidBitmap<Object>? callerAvatarBitmap;
      if (callerPhoto != null &&
          callerPhoto.trim().isNotEmpty &&
          (callerPhoto.trim().startsWith('http://') || callerPhoto.trim().startsWith('https://'))) {
        try {
          final resp = await http
              .get(Uri.parse(callerPhoto.trim()))
              .timeout(const Duration(milliseconds: 1500));
          if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
            callerAvatarBitmap = ByteArrayAndroidBitmap(resp.bodyBytes);
          }
        } catch (_) {}
      }

      final bigTextStyleInfo = BigTextStyleInformation(
        displayBody,
        contentTitle: displayTitle,
        summaryText: "CNEVOZ $callTypeStr",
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
        timeoutAfter: 45000,
        playSound: true,
        enableVibration: true,
        sound: const RawResourceAndroidNotificationSound('phone_ring'),
        audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
        visibility: NotificationVisibility.public,
        color: const Color(0xFF00A884),
        subText: "CNEVOZ",
        ticker: "Incoming $callTypeStr from $displayTitle",
        largeIcon: callerAvatarBitmap,
        channelBypassDnd: true,
        styleInformation: bigTextStyleInfo,
        actions: <AndroidNotificationAction>[
          const AndroidNotificationAction(
            actionCallDeclineId,
            'Decline',
            cancelNotification: true,
            showsUserInterface: true,
            titleColor: Color(0xFFEF4444),
          ),
          const AndroidNotificationAction(
            actionCallAcceptId,
            'Answer',
            cancelNotification: true,
            showsUserInterface: true,
            titleColor: Color(0xFF10B981),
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
    _activeNotifiedCallId = null;
    _activeNotifiedCallTimeMs = null;
    try {
      await _notificationsPlugin.cancel(callNotificationId);
    } catch (_) {}
  }

  /// Show WhatsApp-style Ongoing Call Notification with Live Chronometer & Hang Up Action
  static Future<void> showOngoingCallNotification({
    required String callId,
    required String callerName,
    required bool isVideo,
  }) async {
    if (!_isInitialized) {
      await init(isBackground: true);
    }
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    try {
      final callTypeStr = isVideo ? "Ongoing video call" : "Ongoing voice call";
      final displayTitle = callerName.isNotEmpty ? callerName : "CNEVOZ Call";
      final androidDetails = AndroidNotificationDetails(
        callChannelId,
        callChannelName,
        channelDescription: callChannelDescription,
        importance: Importance.low,
        priority: Priority.low,
        category: AndroidNotificationCategory.call,
        ongoing: true,
        autoCancel: false,
        onlyAlertOnce: true,
        usesChronometer: true,
        playSound: false,
        enableVibration: false,
        color: const Color(0xFF00A884),
        subText: "CNEVOZ",
        visibility: NotificationVisibility.public,
        actions: const <AndroidNotificationAction>[
          AndroidNotificationAction(
            actionCallHangupId,
            'Hang Up',
            cancelNotification: true,
            showsUserInterface: false,
            titleColor: Color(0xFFEF4444),
          ),
        ],
      );
      await _notificationsPlugin.show(
        ongoingCallNotificationId,
        displayTitle,
        callTypeStr,
        NotificationDetails(android: androidDetails),
        payload: jsonEncode({'type': 'ongoing_call', 'callId': callId}),
      );
    } catch (e) {
      debugPrint("showOngoingCallNotification error: $e");
    }
  }

  /// Dismiss Ongoing Call Notification
  static Future<void> dismissOngoingCallNotification() async {
    try {
      await _notificationsPlugin.cancel(ongoingCallNotificationId);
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
    if (!_isInitialized) {
      await init(isBackground: true);
    }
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
      final norm = normalizeChatId(connectionId);
      final int notifId = getChatNotificationId(norm);
      await _notificationsPlugin.cancel(notifId, tag: norm);
      await _notificationsPlugin.cancel(notifId);
      if (connectionId != norm) {
        await _notificationsPlugin.cancel(connectionId.hashCode.abs() % 100000, tag: connectionId);
        await _notificationsPlugin.cancel(connectionId.hashCode.abs() % 100000);
      }
    } catch (_) {}
  }

  /// Show General App Notification
  static Future<void> showAppNotification({
    int? id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!_isInitialized) {
      await init(isBackground: true);
    }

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

  /// Safely unregister and clear device token on user logout
  static Future<void> unregisterDeviceToken(String userId) async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.remove(_keyCmfToken);
      if (userId.isNotEmpty) {
        await CloudflareDbService.instance.unregisterFcmToken(userId);
      }
      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS)) {
        try {
          await FirebaseMessaging.instance.deleteToken();
        } catch (_) {}
      }
      debugPrint("📲 [Device Token Unregistered on Logout] for: $userId");
    } catch (e) {
      debugPrint("unregisterDeviceToken error: $e");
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
